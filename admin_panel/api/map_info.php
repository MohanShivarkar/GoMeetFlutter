<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = json_decode(file_get_contents('php://input'), true);
$uid = lc_require_authenticated_uid($dating, is_array($data) ? ($data['uid'] ?? null) : null);
$coordinates = lc_coordinates(
    is_array($data) ? ($data['lats'] ?? null) : null,
    is_array($data) ? ($data['longs'] ?? null) : null
);
if ($coordinates === null) {
    http_response_code(400);
    echo json_encode(array(
        'ResponseCode' => '400',
        'Result' => 'false',
        'ResponseMsg' => 'A valid user and location are required for map search.',
        'profilelist' => array(),
    ));
    exit();
}

$radius = is_array($data) && is_numeric($data['radius_search'] ?? null)
    ? max(1, min(500, (float)$data['radius_search']))
    : 50;
try {
    $profiles = lc_discovery_profiles(
        $dating,
        $uid,
        $coordinates[0],
        $coordinates[1],
        array('radius_search' => $radius),
        true
    );
    echo json_encode(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Map profiles loaded.',
        'profilelist' => $profiles,
    ));
} catch (InvalidArgumentException $exception) {
    http_response_code(404);
    echo json_encode(array(
        'ResponseCode' => '404',
        'Result' => 'false',
        'ResponseMsg' => 'User is unavailable.',
        'profilelist' => array(),
    ));
} catch (Throwable $exception) {
    error_log('Map discovery failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to load map profiles. Please try again.',
        'profilelist' => array(),
    ));
}
