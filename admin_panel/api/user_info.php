<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);

$viewer = lc_row(
    $dating,
    'SELECT id, plan_id, is_subscribe, plan_end_date, history_id FROM tbl_user WHERE id = ? AND status = 1 LIMIT 1',
    'i',
    array($uid)
);

if (!$viewer) {
    lc_json_response(404, false, 'User account not found.');
}

$planState = lc_effective_plan_state($dating, $viewer, is_array($set) ? $set : array());

echo json_encode(array(
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => 'Home Data Get Successfully!!!',
    'direct_chat' => $planState['direct_chat'] ? '1' : '0',
    'Like_menu' => $planState['like_menu'] ? '1' : '0',
    'audio_video' => $planState['audio_video'] ? '1' : '0',
    'filter_include' => $planState['filter_include'] ? '1' : '0',
    'plan_name' => $planState['plan_title'],
    'plan_id' => (string)$planState['plan_id'],
    'plan_description' => $planState['plan_description'],
    'is_subscribe' => (string)$planState['is_subscribe'],
    'plan_expired' => $planState['expired'] ? '1' : '0',
    'expire_date' => $planState['expire_date'],
));
