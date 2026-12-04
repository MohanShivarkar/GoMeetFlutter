<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data)) {
    $data = array();
}

$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$profileId = lc_parse_user_id($data['profile_id'] ?? null);
if ($profileId === null) {
    http_response_code(400);
    echo json_encode(array(
        'ResponseCode' => '400',
        'Result' => 'false',
        'ResponseMsg' => 'A valid user and profile are required.',
    ));
    exit();
}

try {
    $viewer = lc_user($dating, $uid);
    $otherProfile = lc_user($dating, $profileId);
    if (!$viewer || (int)$viewer['status'] !== 1 || !$otherProfile || (int)$otherProfile['status'] !== 1) {
        http_response_code(404);
        echo json_encode(array(
            'ResponseCode' => '404',
            'Result' => 'false',
            'ResponseMsg' => 'This profile is no longer available.',
        ));
        exit();
    }

    $blocked = lc_row(
        $dating,
        "SELECT id FROM tbl_action WHERE action = 'BLOCK' AND ((uid = ? AND profile_id = ?) OR (uid = ? AND profile_id = ?)) LIMIT 1",
        'iiii',
        array($uid, $profileId, $profileId, $uid)
    );
    if ($blocked !== null) {
        http_response_code(403);
        echo json_encode(array(
            'ResponseCode' => '403',
            'Result' => 'false',
            'ResponseMsg' => 'This profile is unavailable.',
        ));
        exit();
    }

    $coordinates = lc_resolve_coordinates($viewer, $data['lats'] ?? null, $data['longs'] ?? null);
    $payload = lc_profile_payload($viewer, $otherProfile, $coordinates);
    $payload['height'] = $otherProfile['height'] ?? '';

    $rgoal = !empty($otherProfile['relation_goal'])
        ? lc_row($dating, 'SELECT title, subtitle FROM relation_goal WHERE id = ?', 'i', array((int)$otherProfile['relation_goal']))
        : null;
    $payload['relation_title'] = $rgoal['title'] ?? '';
    $payload['relation_subtitle'] = $rgoal['subtitle'] ?? '';

    $religion = !empty($otherProfile['religion'])
        ? lc_row($dating, 'SELECT title FROM tbl_religion WHERE id = ?', 'i', array((int)$otherProfile['religion']))
        : null;
    $payload['religion_title'] = $religion['title'] ?? '';

    $interestList = array();
    $interestIds = array_values(array_filter(array_map('intval', explode(',', (string)($otherProfile['interest'] ?? '')))));
    if (!empty($interestIds)) {
        $placeholders = implode(',', array_fill(0, count($interestIds), '?'));
        $interestList = lc_rows(
            $dating,
            "SELECT title, img FROM tbl_interest WHERE id IN ($placeholders)",
            str_repeat('i', count($interestIds)),
            $interestIds
        );
    }
    $payload['interest_list'] = $interestList;

    $languageList = array();
    $languageIds = array_values(array_filter(array_map('intval', explode(',', (string)($otherProfile['language'] ?? '')))));
    if (!empty($languageIds)) {
        $placeholders = implode(',', array_fill(0, count($languageIds), '?'));
        $languageList = lc_rows(
            $dating,
            "SELECT title, img FROM tbl_language WHERE id IN ($placeholders)",
            str_repeat('i', count($languageIds)),
            $languageIds
        );
    }
    $payload['language_list'] = $languageList;

    echo json_encode(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Profile Information Get Successfully!!!',
        'profileinfo' => $payload,
    ));
} catch (Throwable $exception) {
    error_log('Profile info failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to load profile details. Please try again.',
    ));
}
