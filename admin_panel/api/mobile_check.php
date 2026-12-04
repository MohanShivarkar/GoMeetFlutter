<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/UserAuth.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $data = lc_request_json();
    $mobile = isset($data['mobile']) ? trim(strip_tags((string)$data['mobile'])) : '';
    $ccode = lc_normalize_ccode(isset($data['ccode']) ? (string)$data['ccode'] : '');

    if ($mobile === '' || $ccode === '') {
        echo json_encode(array(
            'ResponseCode' => '401',
            'Result' => 'false',
            'ResponseMsg' => 'Please enter your mobile number and country code.',
        ));
        exit();
    }

    $existing = lc_row(
        $dating,
        'SELECT id FROM tbl_user WHERE mobile = ? AND ccode = ? LIMIT 1',
        'ss',
        array($mobile, $ccode)
    );

    if ($existing !== null) {
        echo json_encode(array(
            'ResponseCode' => '401',
            'Result' => 'false',
            'ResponseMsg' => 'Already Exist Mobile Number!',
        ));
    } else {
        echo json_encode(array(
            'ResponseCode' => '200',
            'Result' => 'true',
            'ResponseMsg' => 'New Number!',
        ));
    }
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to check mobile number right now.');
}
