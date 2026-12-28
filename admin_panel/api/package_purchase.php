<?php
/**
 * Coin Package Purchase Endpoint — Wallet-Only Atomic Fulfillment.
 *
 * - Direct calls to this endpoint are strictly limited to 100% Wallet Pay.
 * - Uses `SELECT ... FOR UPDATE` inside a MySQL transaction and debits the
 *   authoritative server-side `tbl_package.amt` (never trusting client `wall_amt`).
 * - Any purchase requiring external payment MUST go through
 *   `/api/razorpay_create_order.php` + `/api/razorpay_verify_payment.php`.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$packageId = isset($data['package_id']) && is_numeric($data['package_id']) ? (int)$data['package_id'] : 0;

if ($packageId <= 0) {
    lc_json_response(400, false, 'A valid package_id is required.');
}

$pkg = lc_row(
    $dating,
    'SELECT id, coin, amt, status FROM tbl_package WHERE id = ? AND status = 1 LIMIT 1',
    'i',
    array($packageId)
);

if (!$pkg) {
    lc_json_response(404, false, 'Selected coin package was not found.');
}

$pkgCoins = (int)$pkg['coin'];
$pkgAmt = round((float)$pkg['amt'], 2);
if ($pkgCoins <= 0 || $pkgAmt < 0) {
    lc_json_response(422, false, 'Invalid package configuration.');
}

$today = gmdate('Y-m-d');
$dating->begin_transaction();
try {
    $lockStmt = $dating->prepare('SELECT wallet, coin FROM tbl_user WHERE id = ? AND status = 1 FOR UPDATE');
    $lockStmt->bind_param('i', $uid);
    $lockStmt->execute();
    $user = $lockStmt->get_result()->fetch_assoc();
    $lockStmt->close();

    if (!$user) {
        $dating->rollback();
        lc_json_response(404, false, 'User account not found.');
    }

    $currentWallet = round((float)$user['wallet'], 2);
    $currentCoins = (int)$user['coin'];

    if ($pkgAmt > 0 && $currentWallet < $pkgAmt) {
        $dating->rollback();
        lc_json_response(
            402,
            false,
            'Insufficient wallet balance. Please complete payment through Razorpay Checkout.',
            array(
                'code' => 'INSUFFICIENT_WALLET_BALANCE',
                'wallet' => (string)$currentWallet,
                'required' => (string)$pkgAmt,
            )
        );
    }

    $newWallet = round($currentWallet - $pkgAmt, 2);
    $newCoins = $currentCoins + $pkgCoins;

    $upd = lc_statement(
        $dating,
        'UPDATE tbl_user SET wallet = ?, coin = ? WHERE id = ?',
        'dii',
        array($newWallet, $newCoins, $uid)
    );
    $upd->close();

    if ($pkgAmt > 0) {
        $wRep = lc_statement(
            $dating,
            'INSERT INTO wallet_report (uid, message, status, amt, tdate) VALUES (?, ?, ?, ?, ?)',
            'issds',
            array($uid, 'Wallet Used in Package Purchase', 'Debit', $pkgAmt, $today)
        );
        $wRep->close();
    }

    $cRep = lc_statement(
        $dating,
        'INSERT INTO coin_report (uid, message, status, amt, tdate) VALUES (?, ?, ?, ?, ?)',
        'issis',
        array($uid, 'Coin Balance Added!!', 'Credit', $pkgCoins, $today)
    );
    $cRep->close();

    $dating->commit();
    lc_json_response(200, true, 'Package Purchase Successfully!', array(
        'coin' => (string)$newCoins,
        'wallet' => (string)$newWallet,
    ));
} catch (Throwable $e) {
    $dating->rollback();
    error_log('package_purchase.php error: ' . $e->getMessage());
    lc_json_response(500, false, 'Unable to complete coin purchase right now.');
}
