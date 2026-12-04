<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/ProfileMedia.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = lc_request_json();
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$rawImg = $data['img'] ?? '';

if (!is_string($rawImg) || trim($rawImg) === '') {
    lc_json_response(422, false, 'Please select a photo to upload.');
}

$savedPath = null;

try {
    $existing = lc_require_active_user($dating, $uid);
    $previousPic = trim((string)($existing['profile_pic'] ?? ''));

    $savedPath = lc_save_base64_profile_pic($rawImg);

    // Keep other_pic valid if it was empty/placeholder so discovery eligibility stays intact.
    $existingOtherPics = lc_profile_images($existing);
    if (empty($existingOtherPics)) {
        $stmt = lc_statement(
            $dating,
            'UPDATE tbl_user SET profile_pic = ?, other_pic = ? WHERE id = ? AND status = 1',
            'ssi',
            array($savedPath, $savedPath, $uid)
        );
    } else {
        $stmt = lc_statement(
            $dating,
            'UPDATE tbl_user SET profile_pic = ? WHERE id = ? AND status = 1',
            'si',
            array($savedPath, $uid)
        );
    }
    $stmt->close();

    if ($previousPic !== '' && $previousPic !== $savedPath && !in_array($previousPic, $existingOtherPics, true)) {
        try {
            lc_remove_uploaded_media($dating, array($previousPic));
        } catch (Throwable $cleanupErr) {
            error_log('Old profile_pic cleanup failed: ' . $cleanupErr->getMessage());
        }
    }

    $updatedUser = lc_user($dating, $uid);
    lc_json_response(200, true, 'Profile Image Upload Successfully!!', array('UserLogin' => lc_sanitize_user_for_client($updatedUser)));
} catch (InvalidArgumentException $exception) {
    if ($savedPath !== null) {
        $abs = dirname(__DIR__) . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $savedPath);
        if (is_file($abs)) {
            @unlink($abs);
        }
    }
    $code = $exception->getMessage() === 'User is unavailable.' ? 404 : 422;
    lc_json_response($code, false, $exception->getMessage());
} catch (Throwable $exception) {
    if ($savedPath !== null) {
        $abs = dirname(__DIR__) . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $savedPath);
        if (is_file($abs)) {
            @unlink($abs);
        }
    }
    error_log('Profile image upload failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to upload your profile photo. Please try again.');
}
