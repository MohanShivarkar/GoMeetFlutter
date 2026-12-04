<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserSafety.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = lc_request_json();
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);

try {
    list($byMe, $byOther) = lc_block_ids($dating, $uid);
    lc_json_response(200, true, 'Block Id List Founded!', array(
        'block_by_me' => $byMe,
        'block_by_other' => $byOther,
    ));
} catch (Throwable $exception) {
    error_log('Block id list failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to load block status. Please try again.');
}
