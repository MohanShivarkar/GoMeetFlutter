<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);

$user = lc_row($dating, 'SELECT wallet FROM tbl_user WHERE id = ? AND status = 1 LIMIT 1', 'i', array($uid));
if (!$user) {
    lc_json_response(404, false, 'User account not found.');
}

$rows = lc_rows(
    $dating,
    'SELECT message, status, amt FROM wallet_report WHERE uid = ? ORDER BY id DESC LIMIT 200',
    'i',
    array($uid)
);

echo json_encode(array(
    'Walletitem' => $rows,
    'wallet' => (string)($user['wallet'] ?? '0'),
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => 'Wallet Report Get Successfully!',
));
