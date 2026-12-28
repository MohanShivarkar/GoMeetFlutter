<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);

$getplan = lc_row(
    $dating,
    'SELECT plan_id, is_subscribe FROM tbl_user WHERE id = ? AND status = 1 LIMIT 1',
    'i',
    array($uid)
);

if (!$getplan) {
    lc_json_response(404, false, 'User account not found.');
}

$planId = (int)($getplan['plan_id'] ?? 0);
$isSubscribe = (string)($getplan['is_subscribe'] ?? '0');

$planinfo = $planId > 0
    ? lc_row($dating, 'SELECT title, description, direct_chat, Like_menu, audio_video, filter_include FROM tbl_plan WHERE id = ? LIMIT 1', 'i', array($planId))
    : null;

echo json_encode(array(
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => 'Home Data Get Successfully!!!',
    'direct_chat' => empty($planinfo['direct_chat']) ? '0' : (string)$planinfo['direct_chat'],
    'Like_menu' => empty($planinfo['Like_menu']) ? '0' : (string)$planinfo['Like_menu'],
    'audio_video' => empty($planinfo['audio_video']) ? '0' : (string)$planinfo['audio_video'],
    'filter_include' => empty($planinfo['filter_include']) ? '0' : (string)$planinfo['filter_include'],
    'plan_name' => empty($planinfo['title']) ? 'FREE' : (string)$planinfo['title'],
    'plan_id' => (string)$planId,
    'plan_description' => empty($planinfo['description']) ? '' : (string)$planinfo['description'],
    'is_subscribe' => $isSubscribe,
));
