<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/SessionAuth.php';
require_once dirname(__DIR__) . '/inc/ChatMedia.php';

header('Content-Type: application/json; charset=utf-8');

if (!isset($dating) || !($dating instanceof mysqli) || $dating->connect_errno) {
    lc_json_response(500, false, 'Database connection unavailable.');
}

try {
    $uid = lc_require_authenticated_uid($dating, $_POST['uid'] ?? null);
    $receiverId = lc_parse_user_id($_POST['receiver_id'] ?? null);
    if ($receiverId === null) {
        lc_json_response(422, false, 'A valid receiver_id is required.');
    }
    if ($receiverId === $uid) {
        lc_json_response(422, false, 'Cannot send attachments to yourself.');
    }

    $receiver = lc_user($dating, $receiverId);
    if (!$receiver || (int)$receiver['status'] !== 1) {
        lc_json_response(404, false, 'Recipient account not found or inactive.');
    }

    if (lc_is_blocked_between($dating, $uid, $receiverId)) {
        lc_json_response(403, false, 'You cannot send attachments to this user.');
    }

    $mediaType = $_POST['media_type'] ?? 'file';
    $durationMs = isset($_POST['duration_ms']) ? max(0, (int)$_POST['duration_ms']) : 0;

    $fileKey = isset($_FILES['media']) ? 'media' : (isset($_FILES['file']) ? 'file' : null);
    if ($fileKey === null || !isset($_FILES[$fileKey])) {
        lc_json_response(422, false, 'No attachment file was uploaded.');
    }

    $file = $_FILES[$fileKey];
    $err = isset($file['error']) ? (int)$file['error'] : UPLOAD_ERR_NO_FILE;
    if ($err !== UPLOAD_ERR_OK) {
        if ($err === UPLOAD_ERR_INI_SIZE || $err === UPLOAD_ERR_FORM_SIZE) {
            lc_json_response(413, false, 'Attachment exceeds the maximum allowed size.');
        }
        lc_json_response(400, false, 'Attachment upload failed. Please try again.');
    }

    $tmpName = $file['tmp_name'] ?? '';
    if ($tmpName === '' || !is_file($tmpName)) {
        lc_json_response(400, false, 'Uploaded file could not be read.');
    }

    $bytes = @file_get_contents($tmpName);
    $originalName = isset($_POST['file_name']) && trim((string)$_POST['file_name']) !== ''
        ? (string)$_POST['file_name']
        : (string)($file['name'] ?? '');

    $meta = lc_validate_chat_media($bytes, $mediaType, $originalName);
    $roomId = lc_chat_room_id($uid, $receiverId);
    $relativePath = lc_save_chat_media($roomId, $bytes, $meta['ext']);
    $displayName = lc_chat_sanitize_filename($originalName, $meta['ext']);
    $signedUrl = null;
    try {
        $signedParams = lc_chat_sign_media_params($relativePath, $uid);
        $signedUrl = 'chat_media_file.php?' . http_build_query($signedParams);
    } catch (Throwable $ignore) {}

    lc_json_response(200, true, 'Media uploaded successfully.', array(
        'media' => array(
            'roomId' => $roomId,
            'mediaType' => $meta['media_type'],
            'mediaUrl' => $relativePath,
            'signedUrl' => $signedUrl,
            'fileName' => $displayName,
            'mimeType' => $meta['mime'],
            'fileSize' => $meta['size'],
            'durationMs' => $meta['media_type'] === 'audio' ? $durationMs : null,
        ),
    ));
} catch (InvalidArgumentException $e) {
    lc_json_response(422, false, $e->getMessage());
} catch (Throwable $e) {
    error_log('chat_media_upload.php error: ' . $e->getMessage());
    lc_json_response(500, false, 'Unable to upload attachment right now.');
}
