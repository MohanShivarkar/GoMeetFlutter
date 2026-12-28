<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);

$wallet = lc_row($dating, 'SELECT code FROM tbl_user WHERE id = ? AND status = 1 LIMIT 1', 'i', array($uid));
if (!$wallet) {
    lc_json_response(404, false, 'Not Exist User!');
}

echo json_encode(array(
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => 'Wallet Balance Get Successfully!',
    'code' => $wallet['code'],
    'signupcredit' => $set['scredit'] ?? '0',
    'refercredit' => $set['rcredit'] ?? '0',
));
