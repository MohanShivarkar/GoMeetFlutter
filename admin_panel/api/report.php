<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserSafety.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

// Request contract (unchanged): uid = reporting user, reporter_id = reported
// profile, comment = reason. Optional: block = true to also block the profile.
$data = lc_request_json();
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$profileId = lc_parse_user_id($data['reporter_id'] ?? null);
$comment = lc_normalize_report_comment($data['comment'] ?? '');
$alsoBlock = isset($data['block']) && in_array(strtolower((string)$data['block']), array('1', 'true', 'yes'), true);

if ($profileId === null) {
    lc_json_response(400, false, 'A valid user and profile are required.');
}
if ($comment === '') {
    lc_json_response(422, false, 'Please choose a reason for the report.');
}

try {
    $result = lc_save_report($dating, $uid, $profileId, $comment, $alsoBlock);
    lc_json_response(200, true, 'Report Done Successfully!', array(
        'report_created' => $result['created'],
        'blocked' => $result['blocked'],
    ));
} catch (InvalidArgumentException $exception) {
    lc_json_response($uid === $profileId ? 422 : 404, false, $exception->getMessage());
} catch (Throwable $exception) {
    error_log('Report failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to submit the report. Please try again.');
}
