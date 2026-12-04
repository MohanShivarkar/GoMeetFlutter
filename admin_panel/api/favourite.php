<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = json_decode(file_get_contents('php://input'), true);
$uid = lc_require_authenticated_uid($dating, is_array($data) ? ($data['uid'] ?? null) : null);

try {
    $profiles = lc_relationship_profiles(
        $dating,
        $uid,
        $data['lats'] ?? null,
        $data['longs'] ?? null,
        'mutual'
    );
    echo json_encode(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Mutual matches loaded.',
        'favlist' => $profiles,
    ));
} catch (InvalidArgumentException $exception) {
    http_response_code(404);
    echo json_encode(array(
        'ResponseCode' => '404',
        'Result' => 'false',
        'ResponseMsg' => 'User is unavailable.',
        'favlist' => array(),
    ));
} catch (Throwable $exception) {
    error_log('Mutual match list failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to load matches. Please try again.',
        'favlist' => array(),
    ));
}
