<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserSafety.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = lc_request_json();
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);

try {
    $profiles = lc_blocked_profiles($dating, $uid, $data['lats'] ?? null, $data['longs'] ?? null);
    lc_json_response(
        200,
        true,
        empty($profiles) ? 'No blocked profiles found' : 'blocked profile Get Successfully!!!',
        array('blocklist' => $profiles)
    );
} catch (InvalidArgumentException $exception) {
    lc_json_response(404, false, 'User is unavailable.');
} catch (Throwable $exception) {
    error_log('Block list failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to load blocked profiles. Please try again.');
}
