<?php
/**
 * Razorpay Server-to-Server Webhook Endpoint (`POST /api/razorpay_webhook.php`)
 *
 * Ensures orders are fulfilled idempotently even if a mobile browser closes
 * after UPI/card capture before the client verify call finishes.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require dirname(dirname(__FILE__)) . '/inc/Gomeet.php';
require_once dirname(dirname(__FILE__)) . '/inc/RazorpayHelper.php';

header('Content-Type: application/json; charset=utf-8');

$rawBody = file_get_contents('php://input');
$sigHeader = $_SERVER['HTTP_X_RAZORPAY_SIGNATURE'] ?? '';

$creds = lc_razorpay_credentials($dating);
$secret = $creds['webhook_secret'] !== '' ? $creds['webhook_secret'] : $creds['key_secret'];

if ($secret === '' || $sigHeader === '') {
    http_response_code(400);
    echo json_encode(['ok' => false, 'error' => 'Missing webhook signature or secret.']);
    exit;
}

$expected = hash_hmac('sha256', $rawBody, $secret);
if (!hash_equals($expected, $sigHeader)) {
    http_response_code(400);
    echo json_encode(['ok' => false, 'error' => 'Invalid webhook signature.']);
    exit;
}

$event = json_decode($rawBody, true);
if (!is_array($event)) {
    http_response_code(400);
    echo json_encode(['ok' => false, 'error' => 'Malformed JSON payload.']);
    exit;
}

$eventName = (string)($event['event'] ?? '');
if ($eventName !== 'payment.captured' && $eventName !== 'order.paid') {
    echo json_encode(['ok' => true, 'ignored' => $eventName]);
    exit;
}

$paymentEntity = $event['payload']['payment']['entity'] ?? null;
$orderId = is_array($paymentEntity) ? trim((string)($paymentEntity['order_id'] ?? '')) : '';
$paymentId = is_array($paymentEntity) ? trim((string)($paymentEntity['id'] ?? '')) : '';

if ($orderId === '' || $paymentId === '') {
    echo json_encode(['ok' => true, 'ignored' => 'missing_order_or_payment_id']);
    exit;
}

lc_razorpay_ensure_table($dating);

$stmt = $dating->prepare("SELECT * FROM tbl_razorpay_orders WHERE order_id = ? LIMIT 1");
$stmt->bind_param('s', $orderId);
$stmt->execute();
$orderRow = $stmt->get_result()->fetch_assoc();
$stmt->close();

if (!$orderRow) {
    // Could be an order from another app sharing the same Razorpay account (e.g. sadikstudio.in)
    echo json_encode(['ok' => true, 'ignored' => 'unknown_order']);
    exit;
}

$res = lc_razorpay_fulfill_order($dating, $set, $orderRow, $paymentId, 'webhook:' . $sigHeader);
echo json_encode($res);
