<?php
/**
 * Identity Document Upload — Hardened with magic-byte image validation,
 * 5 MB size cap, prepared statements, and password-stripped response.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$rawImg = trim((string)($data['img'] ?? ''));

if ($rawImg === '') {
    lc_json_response(422, false, 'Identity document image is required.');
}

$cleaned = preg_replace('#^data:image/[a-zA-Z0-9.+-]+;base64,#', '', $rawImg);
$cleaned = str_replace(' ', '+', $cleaned);
$bytes = base64_decode($cleaned, true);

if ($bytes === false || strlen($bytes) < 16) {
    lc_json_response(422, false, 'Invalid image encoding.');
}
if (strlen($bytes) > 5 * 1024 * 1024) {
    lc_json_response(413, false, 'Identity image must be 5 MB or smaller.');
}

// Validate magic bytes (JPEG, PNG, or WebP only)
$ext = null;
if (substr($bytes, 0, 3) === "\xFF\xD8\xFF") {
    $ext = 'jpg';
} elseif (substr($bytes, 0, 8) === "\x89PNG\r\n\x1A\n") {
    $ext = 'png';
} elseif (strlen($bytes) >= 12 && substr($bytes, 0, 4) === 'RIFF' && substr($bytes, 8, 4) === 'WEBP') {
    $ext = 'webp';
}

if ($ext === null) {
    lc_json_response(422, false, 'Only JPEG, PNG, or WebP identity images are allowed.');
}

$dir = dirname(dirname(__FILE__)) . '/images/profile';
if (!is_dir($dir)) {
    @mkdir($dir, 0755, true);
}

$filename = 'id_' . $uid . '_' . bin2hex(random_bytes(8)) . '.' . $ext;
$relativePath = 'images/profile/' . $filename;
$fullPath = $dir . '/' . $filename;

if (@file_put_contents($fullPath, $bytes) === false) {
    lc_json_response(500, false, 'Unable to store identity document right now.');
}

$upd = lc_statement(
    $dating,
    'UPDATE tbl_user SET identity_picture = ?, is_verify = 1 WHERE id = ? AND status = 1',
    'si',
    array($relativePath, $uid)
);
$upd->close();

$user = lc_row($dating, 'SELECT * FROM tbl_user WHERE id = ? LIMIT 1', 'i', array($uid));

echo json_encode(array(
    'UserLogin' => lc_sanitize_user_for_client($user),
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => 'Identity Document Upload Successfully!!',
));
