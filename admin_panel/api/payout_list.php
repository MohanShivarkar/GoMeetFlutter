<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);

$rows = lc_rows(
    $dating,
    'SELECT id AS payout_id, amt, coin, status, proof, r_date, r_type, acc_number, bank_name, acc_name, ifsc_code, upi_id, paypal_id
     FROM payout_setting
     WHERE uid = ?
     ORDER BY id DESC
     LIMIT 100',
    'i',
    array($uid)
);

echo json_encode(array(
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => empty($rows) ? 'Payout List Not Found!!' : 'Payout List Get Successfully!!!',
    'Payoutlist' => $rows,
));
