<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = json_decode(file_get_contents('php://input'), true);
$uid = lc_require_authenticated_uid($dating, is_array($data) ? ($data['uid'] ?? null) : null);

try {
    $viewer = lc_user($dating, $uid);
    if (!$viewer || (int)$viewer['status'] !== 1) {
        http_response_code(404);
        echo json_encode(array(
            'ResponseCode' => '404',
            'Result' => 'false',
            'ResponseMsg' => 'User is unavailable.',
            'likemelist' => array(),
        ));
        exit();
    }

    $planState = lc_effective_plan_state($dating, $viewer, is_array($set) ? $set : array());
    if (!$planState['like_menu']) {
        lc_json_response(
            403,
            false,
            'Upgrade to a premium plan to see who liked you.',
            array('code' => 'PLAN_REQUIRED', 'feature' => 'like_menu', 'likemelist' => array())
        );
    }

    $profiles = lc_relationship_profiles(
        $dating,
        $uid,
        $data['lats'] ?? null,
        $data['longs'] ?? null,
        'incoming',
        $viewer
    );
    echo json_encode(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Incoming likes loaded.',
        'likemelist' => $profiles,
    ));
} catch (InvalidArgumentException $exception) {
    http_response_code(404);
    echo json_encode(array(
        'ResponseCode' => '404',
        'Result' => 'false',
        'ResponseMsg' => 'User is unavailable.',
        'likemelist' => array(),
    ));
} catch (Throwable $exception) {
    error_log('Incoming likes failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to load likes. Please try again.',
        'likemelist' => array(),
    ));
}
