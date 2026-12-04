<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserSafety.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = lc_request_json();
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$profileId = lc_parse_user_id($data['profile_id'] ?? null);
if ($profileId === null) {
    lc_json_response(400, false, 'A valid user and profile are required.');
}

try {
    lc_unblock_profile($dating, $uid, $profileId);
    // Idempotent: unblocking an already-unblocked profile is still a success.
    lc_json_response(200, true, 'Unblock Profile Successfully!!');
} catch (InvalidArgumentException $exception) {
    lc_json_response(422, false, $exception->getMessage());
} catch (Throwable $exception) {
    error_log('Unblock failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to unblock this profile. Please try again.');
}
