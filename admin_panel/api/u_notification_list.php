<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);

$rows = lc_rows(
    $dating,
    'SELECT id, uid, datetime, title, description FROM tbl_notification WHERE uid = ? ORDER BY id DESC LIMIT 100',
    'i',
    array($uid)
);

if (empty($rows)) {
    echo json_encode(array(
        'NotificationData' => array(),
        'ResponseCode' => '200',
        'Result' => 'false',
        'ResponseMsg' => 'Notification Not Found!!',
    ));
} else {
    echo json_encode(array(
        'NotificationData' => $rows,
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Notification List Get Successfully!!',
    ));
}
