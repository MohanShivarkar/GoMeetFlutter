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
$purpose = strtolower(trim((string)($data['purpose'] ?? '')));

if (!in_array($purpose, ['plan', 'wallet', 'package'], true)) {
    http_response_code(400);
    echo json_encode([
        'ResponseCode' => '400',
        'Result' => 'false',
        'ResponseMsg' => 'Invalid payment purpose. Expected plan, wallet, or package.',
    ]);
    exit;
}

$creds = lc_razorpay_credentials($dating);
if ($creds['key_id'] === '' || $creds['key_secret'] === '') {
    http_response_code(503);
    echo json_encode([
        'ResponseCode' => '503',
        'Result' => 'false',
        'ResponseMsg' => 'Razorpay is not configured on the server yet.',
    ]);
    exit;
}

$uStmt = $dating->prepare("SELECT id, name, email, mobile, ccode, wallet FROM tbl_user WHERE id = ? LIMIT 1");
$uStmt->bind_param('i', $uid);
$uStmt->execute();
$user = $uStmt->get_result()->fetch_assoc();
$uStmt->close();

if (!$user) {
    http_response_code(404);
    echo json_encode([
        'ResponseCode' => '404',
        'Result' => 'false',
        'ResponseMsg' => 'User account not found.',
    ]);
    exit;
}

$referenceId = 0;
$payableAmount = 0.0;
$walletUsed = 0.0;
$description = 'LoveCloud Payment';

if ($purpose === 'plan') {
    $referenceId = (int)($data['plan_id'] ?? 0);
    if ($referenceId <= 0) {
        http_response_code(400);
        echo json_encode(['ResponseCode' => '400', 'Result' => 'false', 'ResponseMsg' => 'Please select a valid plan.']);
        exit;
    }
    $pStmt = $dating->prepare("SELECT id, title, amt FROM tbl_plan WHERE id = ? LIMIT 1");
    $pStmt->bind_param('i', $referenceId);
    $pStmt->execute();
    $plan = $pStmt->get_result()->fetch_assoc();
    $pStmt->close();

    if (!$plan) {
        http_response_code(404);
        echo json_encode(['ResponseCode' => '404', 'Result' => 'false', 'ResponseMsg' => 'Selected plan was not found.']);
        exit;
    }
    $payableAmount = round((float)$plan['amt'], 2);
    $description = 'LoveCloud ' . trim((string)$plan['title']) . ' Plan';
} elseif ($purpose === 'package') {
    $referenceId = (int)($data['package_id'] ?? 0);
    if ($referenceId <= 0) {
        http_response_code(400);
        echo json_encode(['ResponseCode' => '400', 'Result' => 'false', 'ResponseMsg' => 'Please select a valid coin package.']);
        exit;
    }
    $kStmt = $dating->prepare("SELECT id, coin, amt FROM tbl_package WHERE id = ? LIMIT 1");
    $kStmt->bind_param('i', $referenceId);
    $kStmt->execute();
    $pkg = $kStmt->get_result()->fetch_assoc();
    $kStmt->close();

    if (!$pkg) {
        http_response_code(404);
        echo json_encode(['ResponseCode' => '404', 'Result' => 'false', 'ResponseMsg' => 'Selected coin package was not found.']);
        exit;
    }
    $pkgAmt = round((float)$pkg['amt'], 2);
    $requestedWallet = max(0.0, round((float)($data['wall_amt'] ?? 0), 2));
    $availableWallet = max(0.0, round((float)($user['wallet'] ?? 0), 2));
    $walletUsed = min($requestedWallet, $availableWallet, $pkgAmt);
    $payableAmount = round($pkgAmt - $walletUsed, 2);
    $description = 'LoveCloud ' . (int)$pkg['coin'] . ' Coins Pack';
} else {
    $payableAmount = round((float)($data['amount'] ?? 0), 2);
    if ($payableAmount < 1 || $payableAmount > 100000) {
        http_response_code(400);
        echo json_encode([
            'ResponseCode' => '400',
            'Result' => 'false',
            'ResponseMsg' => 'Please enter a valid top-up amount between 1 and 100000.',
        ]);
        exit;
    }
    $description = 'LoveCloud Wallet Top-Up';
}

if ($payableAmount < 1) {
    http_response_code(400);
    echo json_encode([
        'ResponseCode' => '400',
        'Result' => 'false',
        'ResponseMsg' => 'Payable amount must be at least 1.',
    ]);
    exit;
}

$currency = lc_razorpay_currency($set);
$amountPaise = (int)round($payableAmount * 100);
$receipt = 'lc_' . $purpose . '_' . $uid . '_' . time();

$orderRes = lc_razorpay_create_order(
    $creds['key_id'],
    $creds['key_secret'],
    $amountPaise,
    $currency,
    $receipt,
    [
        'uid' => (string)$uid,
        'purpose' => $purpose,
        'reference_id' => (string)$referenceId,
        'app' => 'LoveCloud',
    ]
);

if (!$orderRes['ok']) {
    http_response_code(502);
    echo json_encode([
        'ResponseCode' => '502',
        'Result' => 'false',
        'ResponseMsg' => $orderRes['error'] ?? 'Could not initialize Razorpay checkout.',
    ]);
    exit;
}

$order = $orderRes['order'];
$orderId = (string)$order['id'];

lc_razorpay_ensure_table($dating);

$ins = $dating->prepare(
    "INSERT INTO tbl_razorpay_orders (order_id, uid, purpose, reference_id, amount_paise, amount_display, wallet_used, currency, status)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'created')"
);
$ins->bind_param(
    'sisiidds',
    $orderId,
    $uid,
    $purpose,
    $referenceId,
    $amountPaise,
    $payableAmount,
    $walletUsed,
    $currency
);
$ins->execute();
$ins->close();

$rawMobile = preg_replace('/[^0-9]/', '', (string)($user['mobile'] ?? ''));
$rawCcode = preg_replace('/[^0-9+]/', '', (string)($user['ccode'] ?? ''));
$contact = $rawMobile !== '' ? ($rawCcode !== '' ? $rawCcode . $rawMobile : $rawMobile) : '';

echo json_encode([
    'ResponseCode' => '200',
    'Result' => 'true',
    'ResponseMsg' => 'Razorpay order created successfully.',
    'key_id' => $creds['key_id'],
    'mode' => $creds['mode'],
    'order_id' => $orderId,
    'amount' => $amountPaise,
    'amount_display' => $payableAmount,
    'wallet_used' => $walletUsed,
    'currency' => $currency,
    'purpose' => $purpose,
    'description' => $description,
    'prefill' => [
        'name' => trim((string)($user['name'] ?? 'LoveCloud User')),
        'email' => trim((string)($user['email'] ?? '')),
        'contact' => $contact,
    ],
]);
