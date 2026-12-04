<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserSafety.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

// Requires an active Bearer session token PLUS either:
// - current password confirmation (for password-based accounts), OR
// - explicit `confirm_phrase: "DELETE"` + registered `confirm_identifier` (for passwordless OTP/social accounts).
$data = lc_request_json();
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$password = is_string($data['password'] ?? null) ? $data['password'] : '';
$confirmPhrase = is_string($data['confirm_phrase'] ?? null) ? $data['confirm_phrase'] : '';
$confirmIdentifier = is_string($data['confirm_identifier'] ?? null) ? $data['confirm_identifier'] : '';

if ($password === '' && strtoupper(trim($confirmPhrase)) !== 'DELETE') {
    lc_json_response(422, false, 'Please confirm account deletion to continue.');
}

try {
    $media = lc_delete_account($dating, $uid, $password, $confirmPhrase, $confirmIdentifier);
    try {
        lc_remove_uploaded_media($dating, $media);
    } catch (Throwable $cleanupError) {
        // The account is already deleted; orphaned files are logged, not fatal.
        error_log('Account media cleanup failed: ' . $cleanupError->getMessage());
    }
    lc_json_response(200, true, 'Account Delete Successfully!!');
} catch (DomainException $exception) {
    $statusCode = $exception->getCode() === 422 ? 422 : 403;
    $extra = array();
    if (stripos($exception->getMessage(), 'DELETE') !== false) {
        $extra['code'] = 'CONFIRM_DELETE_REQUIRED';
    } elseif ($statusCode === 422) {
        $extra['code'] = 'PASSWORD_REQUIRED';
    }
    lc_json_response($statusCode, false, $exception->getMessage(), $extra);
} catch (InvalidArgumentException $exception) {
    lc_json_response(404, false, $exception->getMessage());
} catch (Throwable $exception) {
    error_log('Account deletion failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to delete your account. Please try again.');
}
