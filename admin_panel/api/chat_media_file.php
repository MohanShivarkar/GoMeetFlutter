<?php
/**
 * CORS-safe chat media reader/downloader for images, voice notes, and files
 * stored under admin_panel/images/chat_media/{roomId}/.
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
if (!preg_match('#^images/chat_media/[0-9]+_[0-9]+/[A-Za-z0-9._-]+$#', $normalized)) {
    http_response_code(400);
    header('Content-Type: application/json; charset=utf-8');
    echo json_encode(array('ResponseCode' => '400', 'Result' => 'false', 'ResponseMsg' => 'Invalid media path format.'));
    exit;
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
header('Cache-Control: private, max-age=86400');
header('Content-Disposition: ' . ($download ? 'attachment' : 'inline') . '; filename="' . $safeName . '"');

readfile($fullPath);
exit;
