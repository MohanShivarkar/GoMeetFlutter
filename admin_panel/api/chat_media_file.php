<?php
/**
 * CORS-safe & Authorization-aware Chat Media Reader/Downloader for images,
 * voice notes, and documents stored under admin_panel/images/chat_media/{roomId}/.
 *
 * Authorization checks:
 * 1. If a Bearer token is provided, verifies the authenticated user is a member
 *    of `{uidA}_{uidB}` (cross-room access returns 403 MEDIA_ACCESS_DENIED).
 * 2. If signed URL params (`u`, `exp`, `sig`) are provided, verifies HMAC-SHA256
 *    signature, expiry, and room membership.
 * 3. When `LOVECLOUD_REQUIRE_MEDIA_AUTH=1` is set, rejects unsigned/unauthenticated
 *    requests with 401 AUTH_REQUIRED.
 */
require_once __DIR__ . '/_cors.php';

$rawPath = isset($_GET['path']) ? trim((string)$_GET['path']) : '';
$download = isset($_GET['download']) && ($_GET['download'] === '1' || $_GET['download'] === 'true');
$requestedName = isset($_GET['name']) ? trim((string)$_GET['name']) : '';

if ($rawPath === '' || strpos($rawPath, '..') !== false) {
    http_response_code(400);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(array('ResponseCode' => '400', 'Result' => 'false', 'ResponseMsg' => 'Invalid media path.'));
    exit;
}

$normalized = ltrim(str_replace('\\', '/', $rawPath), '/');
if (!preg_match('#^images/chat_media/([0-9]+)_([0-9]+)/[A-Za-z0-9._-]+$#', $normalized, $matches)) {
    http_response_code(400);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(array('ResponseCode' => '400', 'Result' => 'false', 'ResponseMsg' => 'Invalid media path format.'));
    exit;
}

$roomUserA = (int)$matches[1];
$roomUserB = (int)$matches[2];
$requireStrictAuth = (getenv('LOVECLOUD_REQUIRE_MEDIA_AUTH') === '1');

// Check signed URL or Bearer authorization
$sig = isset($_GET['sig']) ? trim((string)$_GET['sig']) : '';
$exp = isset($_GET['exp']) && is_numeric($_GET['exp']) ? (int)$_GET['exp'] : 0;
$signedUid = isset($_GET['u']) && is_numeric($_GET['u']) ? (int)$_GET['u'] : 0;
$hasBearerHeader = !empty($_SERVER['HTTP_AUTHORIZATION']) || !empty($_SERVER['REDIRECT_HTTP_AUTHORIZATION']) || !empty($_SERVER['HTTP_X_AUTH_TOKEN']);

$authorized = false;
if ($sig !== '' || $exp > 0 || $signedUid > 0) {
    $mediaSecret = trim((string)(getenv('LOVECLOUD_MEDIA_SIGNING_SECRET') ?: ''));
    if ($mediaSecret === '') {
        $saFile = dirname(__DIR__) . '/inc/firebase_service_account.json';
        if (is_file($saFile)) {
            $mediaSecret = hash('sha256', (string)@file_get_contents($saFile));
        }
    }
    if ($mediaSecret === '' || $exp < time() || ($signedUid !== $roomUserA && $signedUid !== $roomUserB)) {
        http_response_code(403);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array('ResponseCode' => '403', 'Result' => 'false', 'code' => 'MEDIA_ACCESS_DENIED', 'ResponseMsg' => 'Media link expired or unauthorized.'));
        exit;
    }
    $expectedSig = hash_hmac('sha256', $normalized . '|' . $signedUid . '|' . $exp, $mediaSecret);
    if (!hash_equals($expectedSig, $sig)) {
        http_response_code(403);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array('ResponseCode' => '403', 'Result' => 'false', 'code' => 'MEDIA_ACCESS_DENIED', 'ResponseMsg' => 'Invalid media signature.'));
        exit;
    }
    $authorized = true;
} elseif ($hasBearerHeader || $requireStrictAuth) {
    require dirname(__DIR__) . '/inc/Connection.php';
    require_once dirname(__DIR__) . '/inc/SessionAuth.php';
    $rawToken = lc_extract_bearer_token();
    $session = $rawToken !== null ? lc_validate_session_token($dating, $rawToken) : null;
    if ($session === null) {
        http_response_code(401);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array('ResponseCode' => '401', 'Result' => 'false', 'code' => 'AUTH_REQUIRED', 'ResponseMsg' => 'Authentication required to access private chat media.'));
        exit;
    }
    $callerUid = (int)$session['uid'];
    if ($callerUid !== $roomUserA && $callerUid !== $roomUserB) {
        http_response_code(403);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array('ResponseCode' => '403', 'Result' => 'false', 'code' => 'MEDIA_ACCESS_DENIED', 'ResponseMsg' => 'You are not a member of this conversation.'));
        exit;
    }
    $authorized = true;
}

$baseDir = realpath(dirname(__DIR__) . DIRECTORY_SEPARATOR . 'images' . DIRECTORY_SEPARATOR . 'chat_media');
$fullPath = realpath(dirname(__DIR__) . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $normalized));

if ($baseDir === false || $fullPath === false || strpos($fullPath, $baseDir) !== 0 || !is_file($fullPath)) {
    http_response_code(404);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(array('ResponseCode' => '404', 'Result' => 'false', 'ResponseMsg' => 'Media file not found.'));
    exit;
}

$ext = strtolower(pathinfo($fullPath, PATHINFO_EXTENSION));
$mimeMap = array(
    'jpg'  => 'image/jpeg',
    'jpeg' => 'image/jpeg',
    'png'  => 'image/png',
    'webp' => 'image/webp',
    'gif'  => 'image/gif',
    'webm' => 'audio/webm',
    'ogg'  => 'audio/ogg',
    'mp3'  => 'audio/mpeg',
    'wav'  => 'audio/wav',
    'm4a'  => 'audio/mp4',
    'aac'  => 'audio/aac',
    'pdf'  => 'application/pdf',
    'txt'  => 'text/plain; charset=utf-8',
    'csv'  => 'text/csv; charset=utf-8',
    'zip'  => 'application/zip',
    'doc'  => 'application/msword',
    'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls'  => 'application/vnd.ms-excel',
    'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt'  => 'application/vnd.ms-powerpoint',
    'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
);
$contentType = isset($mimeMap[$ext]) ? $mimeMap[$ext] : 'application/octet-stream';
$safeName = $requestedName !== '' ? preg_replace('/[^A-Za-z0-9._ -]/', '_', basename($requestedName)) : basename($fullPath);
$size = filesize($fullPath);

header('X-Content-Type-Options: nosniff');
header('Content-Type: ' . $contentType);
header('Content-Length: ' . $size);
header('Accept-Ranges: bytes');
header('Cache-Control: private, no-transform, max-age=3600');
header('Content-Disposition: ' . ($download ? 'attachment' : 'inline') . '; filename="' . $safeName . '"');

readfile($fullPath);
exit;
