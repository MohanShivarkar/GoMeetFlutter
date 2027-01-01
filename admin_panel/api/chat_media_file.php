<?php
/**
 * Authorization-Enforced Private Chat Media Reader, Downloader & URL Signer
 * for images, voice notes, and documents stored under admin_panel/images/chat_media/{roomId}/.
 *
 * Security invariants (Fail-Closed):
 * 1. EVERY request MUST authenticate via EITHER:
 *    - A valid Bearer session token belonging to room participant `{uidA}` or `{uidB}`, OR
 *    - Valid HMAC-SHA256 signed URL params (`u`, `exp`, `sig`) bound to `{path, uid, exp}`
 *      where `u` is a participant of `{uidA}_{uidB}` and `exp >= time()`.
 * 2. Unauthenticated requests ALWAYS return HTTP 401 AUTH_REQUIRED.
 * 3. Cross-room or tampered/expired signatures ALWAYS return HTTP 403 MEDIA_ACCESS_DENIED.
 * 4. Passing `?sign=1&path=...` with a valid Bearer token returns a short-lived signed URL
 *    for browser <img>/<audio>/<a download> tags that cannot attach Authorization headers.
 */
require_once __DIR__ . '/_cors.php';
require_once dirname(__DIR__) . '/inc/ChatMedia.php';

$rawPath = isset($_GET['path']) ? trim((string)$_GET['path']) : '';
$download = isset($_GET['download']) && ($_GET['download'] === '1' || $_GET['download'] === 'true');
$signOnly = isset($_GET['sign']) && ($_GET['sign'] === '1' || $_GET['sign'] === 'true');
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

$sig = isset($_GET['sig']) ? trim((string)$_GET['sig']) : '';
$exp = isset($_GET['exp']) && is_numeric($_GET['exp']) ? (int)$_GET['exp'] : 0;
$signedUid = isset($_GET['u']) && is_numeric($_GET['u']) ? (int)$_GET['u'] : 0;
$hasBearerHeader = !empty($_SERVER['HTTP_AUTHORIZATION']) || !empty($_SERVER['REDIRECT_HTTP_AUTHORIZATION']) || !empty($_SERVER['HTTP_X_AUTH_TOKEN']);

$authorized = false;
$verifiedUid = 0;

if (!$signOnly && ($sig !== '' || $exp > 0 || $signedUid > 0)) {
    if ($signedUid !== $roomUserA && $signedUid !== $roomUserB) {
        http_response_code(403);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array('ResponseCode' => '403', 'Result' => 'false', 'code' => 'MEDIA_ACCESS_DENIED', 'ResponseMsg' => 'Media link unauthorized for this conversation.'));
        exit;
    }
    if (!lc_chat_verify_media_signature($normalized, $signedUid, $exp, $sig)) {
        http_response_code(403);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array('ResponseCode' => '403', 'Result' => 'false', 'code' => 'MEDIA_ACCESS_DENIED', 'ResponseMsg' => 'Media link expired or signature invalid.'));
        exit;
    }
    $authorized = true;
    $verifiedUid = $signedUid;
} elseif ($hasBearerHeader) {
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
    $verifiedUid = $callerUid;
}

if (!$authorized) {
    http_response_code(401);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(array('ResponseCode' => '401', 'Result' => 'false', 'code' => 'AUTH_REQUIRED', 'ResponseMsg' => 'Authentication required to access private chat media.'));
    exit;
}

$baseDir = realpath(dirname(__DIR__) . DIRECTORY_SEPARATOR . 'images' . DIRECTORY_SEPARATOR . 'chat_media');
$fullPath = realpath(dirname(__DIR__) . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $normalized));

if (
    $baseDir === false ||
    $fullPath === false ||
    strpos($fullPath, $baseDir . DIRECTORY_SEPARATOR) !== 0 ||
    !is_file($fullPath)
) {
    http_response_code(404);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(array('ResponseCode' => '404', 'Result' => 'false', 'ResponseMsg' => 'Media file not found.'));
    exit;
}

if ($signOnly) {
    try {
        $params = lc_chat_sign_media_params($normalized, $verifiedUid);
        if ($download) {
            $params['download'] = '1';
        }
        if ($requestedName !== '') {
            $params['name'] = $requestedName;
        }
        header('Content-Type: application/json; charset=utf-8');
        header('Cache-Control: private, no-store');
        echo json_encode(array(
            'ResponseCode' => '200',
            'Result' => 'true',
            'ResponseMsg' => 'Media URL signed.',
            'signed_url' => 'chat_media_file.php?' . http_build_query($params),
            'expires_at' => (int)$params['exp'],
        ));
    } catch (Throwable $e) {
        http_response_code(503);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array('ResponseCode' => '503', 'Result' => 'false', 'ResponseMsg' => 'Media signing is unavailable.'));
    }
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
