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

    $lat = is_array($data) ? ($data['lats'] ?? null) : null;
    $long = is_array($data) ? ($data['longs'] ?? null) : null;
    $profiles = lc_discovery_profiles($dating, $uid, $lat, $long, is_array($data) ? $data : array(), false, $viewer);
    $matches = lc_relationship_profiles($dating, $uid, $lat, $long, 'mutual', $viewer);
    $metadata = lc_home_metadata($dating, $viewer, is_array($set) ? $set : array());

    echo json_encode(array_merge(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Home data loaded.',
        'profilelist' => $profiles,
        'totalliked' => $matches,
    ), $metadata));
} catch (Throwable $exception) {
    error_log('Home discovery failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to load profiles. Please try again.',
    ));
}
