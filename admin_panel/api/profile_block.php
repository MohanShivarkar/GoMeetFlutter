<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json');

$data = json_decode(file_get_contents('php://input'), true);
$uid = lc_require_authenticated_uid($dating, is_array($data) ? ($data['uid'] ?? null) : null);
$profileId = lc_parse_user_id(is_array($data) ? ($data['profile_id'] ?? null) : null);
if ($profileId === null) {
    http_response_code(400);
    echo json_encode(array(
        'ResponseCode' => '400',
        'Result' => 'false',
        'ResponseMsg' => 'A valid user and profile are required.',
    ));
    exit();
}
if ($uid === $profileId) {
    http_response_code(422);
    echo json_encode(array(
        'ResponseCode' => '422',
        'Result' => 'false',
        'ResponseMsg' => 'You cannot block your own profile.',
    ));
    exit();
}

try {
    $created = lc_save_block_action($dating, $uid, $profileId);
    if (!$created) {
        echo json_encode(array(
            'ResponseCode' => '401',
            'Result' => 'false',
            'ResponseMsg' => 'Profile BLOCK Already!',
        ));
        exit();
    }

    echo json_encode(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Profile BLOCK Successfully!!!',
    ));
} catch (InvalidArgumentException $exception) {
    http_response_code(404);
    echo json_encode(array(
        'ResponseCode' => '404',
        'Result' => 'false',
        'ResponseMsg' => 'This profile is no longer available.',
    ));
} catch (Throwable $exception) {
    error_log('Profile block failed: ' . $exception->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to block this profile. Please try again.',
    ));
}
