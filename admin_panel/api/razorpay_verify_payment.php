<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require dirname(dirname(__FILE__)) . '/inc/Gomeet.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/RazorpayHelper.php';

header('Content-Type: application/json; charset=utf-8');

$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data)) {
    $data = [];
}

$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$orderId = trim((string)($data['razorpay_order_id'] ?? ''));
$paymentId = trim((string)($data['razorpay_payment_id'] ?? ''));
$signature = trim((string)($data['razorpay_signature'] ?? ''));

if ($orderId === '' || $paymentId === '' || $signature === '') {
    http_response_code(400);
    echo json_encode([
        'ResponseCode' => '400',
        'Result' => 'false',
        'ResponseMsg' => 'Missing Razorpay verification details.',
    ]);
    exit;
}

$creds = lc_razorpay_credentials($dating);
if ($creds['key_secret'] === '') {
    http_response_code(503);
    echo json_encode([
        'ResponseCode' => '503',
        'Result' => 'false',
        'ResponseMsg' => 'Razorpay server secret is not configured.',
    ]);
    exit;
}

lc_razorpay_ensure_table($dating);

$stmt = $dating->prepare("SELECT * FROM tbl_razorpay_orders WHERE order_id = ? AND uid = ? LIMIT 1");
$stmt->bind_param('si', $orderId, $uid);
$stmt->execute();
$orderRow = $stmt->get_result()->fetch_assoc();
$stmt->close();

if (!$orderRow) {
    http_response_code(404);
    echo json_encode([
        'ResponseCode' => '404',
        'Result' => 'false',
        'ResponseMsg' => 'Payment order not found for this account.',
    ]);
    exit;
}

if (!lc_razorpay_verify_signature($orderId, $paymentId, $signature, $creds['key_secret'])) {
    $fStmt = $dating->prepare("UPDATE tbl_razorpay_orders SET status = 'failed' WHERE order_id = ? AND status = 'created'");
    $fStmt->bind_param('s', $orderId);
    $fStmt->execute();
    $fStmt->close();

    http_response_code(400);
    echo json_encode([
        'ResponseCode' => '400',
        'Result' => 'false',
        'ResponseMsg' => 'Payment signature verification failed.',
    ]);
    exit;
}

$fulfilled = lc_razorpay_fulfill_order($dating, $set, $orderRow, $paymentId, $signature);
if (!$fulfilled['ok']) {
    http_response_code(500);
    echo json_encode([
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => $fulfilled['message'] ?? 'Payment verified but fulfillment failed.',
    ]);
    exit;
}

echo json_encode(array_merge([
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => $fulfilled['message'] ?? 'Payment verified successfully!',
], $fulfilled));
