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
        ));
        exit();
    }

    $settings = is_array($set) ? $set : array();
    $planState = lc_effective_plan_state($dating, $viewer, $settings);
    if (!$planState['filter_include']) {
        lc_json_response(
            403,
            false,
            'Upgrade to a premium plan to use advanced filters.',
            array('code' => 'PLAN_REQUIRED', 'feature' => 'filter_include')
        );
    }

    $lat = $data['lats'] ?? null;
    $long = $data['longs'] ?? null;
    $profiles = lc_discovery_profiles($dating, $uid, $lat, $long, $data, false, $viewer);
    $matches = lc_relationship_profiles($dating, $uid, $lat, $long, 'mutual', $viewer);
    $metadata = lc_home_metadata($dating, $viewer, $settings);

    echo json_encode(array_merge(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Filtered profiles loaded.',
        'profilelist' => $profiles,
        'totalliked' => $matches,
    ), $metadata));
} catch (Throwable $exception) {
    error_log('Filtered discovery failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to load profiles. Please try again.',
    ));
}
