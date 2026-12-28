<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$profileId = lc_parse_user_id($data['profile_id'] ?? null);

if ($profileId === null || $profileId <= 0 || $profileId === $uid) {
    lc_json_response(400, false, 'Valid profile_id is required.');
}

if (lc_is_blocked_between($dating, $uid, $profileId)) {
    lc_json_response(403, false, 'Profile is unavailable.');
}

$existing = lc_row(
    $dating,
    "SELECT id FROM tbl_action WHERE uid = ? AND profile_id = ? AND action = 'VIEW' LIMIT 1",
    'ii',
    array($uid, $profileId)
);

if ($existing) {
    lc_json_response(200, false, 'Profile View Already!');
}

$stmt = lc_statement(
    $dating,
    "INSERT INTO tbl_action (uid, profile_id, action) VALUES (?, ?, 'VIEW')",
    'ii',
    array($uid, $profileId)
);
$stmt->close();

lc_json_response(200, true, 'Profile View Successfully!!!');
