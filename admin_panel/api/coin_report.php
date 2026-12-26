<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');
$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data)) {
    $data = array();
}
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);

// Single user lookup (eliminates redundant tbl_user existence + coin queries)
$user = lc_row($dating, 'SELECT id, coin FROM tbl_user WHERE id = ? LIMIT 1', 'i', array($uid));
if ($user === null) {
    echo json_encode(array(
        'ResponseCode' => '401',
        'Result' => 'false',
        'ResponseMsg' => 'Request To Update Own Device!!!!',
    ));
    exit();
}

$rows = lc_rows(
    $dating,
    'SELECT message, status, amt FROM coin_report WHERE uid = ? ORDER BY id DESC',
    'i',
    array($uid)
);

echo json_encode(array(
    'Coinitem' => $rows,
    'coin' => (string)($user['coin'] ?? '0'),
    'coin_amt' => $set['coin_amt'],
    'coin_limit' => $set['coin_limit'],
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => 'Coin Report Get Successfully!',
));
