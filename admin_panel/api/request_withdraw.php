<?php
/**
 * Coin Withdrawal Request Endpoint — Hardened with prepared statements,
 * positive amount checks, and `SELECT ... FOR UPDATE` race-condition protection.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$rType = trim(strip_tags((string)($data['r_type'] ?? '')));
$coinVal = isset($data['coin']) && is_numeric($data['coin']) ? (int)$data['coin'] : 0;

if ($rType === '' || $coinVal <= 0) {
    lc_json_response(400, false, 'Valid payout method and positive coin amount are required.');
}

$allowedTypes = array('UPI', 'BANK Transfer', 'Paypal');
if (!in_array($rType, $allowedTypes, true)) {
    lc_json_response(422, false, 'Unsupported payout method.');
}

$accNumber = substr(trim(strip_tags((string)($data['acc_number'] ?? ''))), 0, 64);
$bankName = substr(trim(strip_tags((string)($data['bank_name'] ?? ''))), 0, 120);
$accName = substr(trim(strip_tags((string)($data['acc_name'] ?? ''))), 0, 120);
$ifscCode = substr(trim(strip_tags((string)($data['ifsc_code'] ?? ''))), 0, 32);
$upiId = substr(trim(strip_tags((string)($data['upi_id'] ?? ''))), 0, 120);
$paypalId = substr(trim(strip_tags((string)($data['paypal_id'] ?? ''))), 0, 120);

if ($rType === 'UPI' && $upiId === '') {
    lc_json_response(422, false, 'Please provide a valid UPI ID.');
}
if ($rType === 'Paypal' && $paypalId === '') {
    lc_json_response(422, false, 'Please provide a valid PayPal email/ID.');
}
if ($rType === 'BANK Transfer' && ($accNumber === '' || $bankName === '' || $accName === '' || $ifscCode === '')) {
    lc_json_response(422, false, 'Please fill in all bank account details.');
}

$coinLimit = max(1, (int)($set['coin_limit'] ?? 1000));
$coinPrice = max(0.0, (float)($set['coin_amt'] ?? 0));
if ($coinVal < $coinLimit) {
    lc_json_response(422, false, 'Minimum withdrawal required is ' . $coinLimit . ' coins.');
}

$payoutAmt = round($coinVal * $coinPrice, 2);
$today = gmdate('Y-m-d');
$timestamp = gmdate('Y-m-d H:i:s');

$dating->begin_transaction();
try {
    $lockStmt = $dating->prepare('SELECT coin FROM tbl_user WHERE id = ? AND status = 1 FOR UPDATE');
    $lockStmt->bind_param('i', $uid);
    $lockStmt->execute();
    $user = $lockStmt->get_result()->fetch_assoc();
    $lockStmt->close();

    if (!$user) {
        $dating->rollback();
        lc_json_response(404, false, 'User account not found.');
    }

    $currentCoins = (int)$user['coin'];
    if ($coinVal > $currentCoins) {
        $dating->rollback();
        lc_json_response(422, false, "You can't withdraw more coins than your current balance.");
    }

    $remainingCoins = $currentCoins - $coinVal;

    $upd = lc_statement($dating, 'UPDATE tbl_user SET coin = ? WHERE id = ?', 'ii', array($remainingCoins, $uid));
    $upd->close();

    $cRep = lc_statement(
        $dating,
        'INSERT INTO coin_report (uid, message, status, amt, tdate) VALUES (?, ?, ?, ?, ?)',
        'issis',
        array($uid, 'Coin Balance Withdraw!!', 'Debit', $coinVal, $today)
    );
    $cRep->close();

    $pStmt = lc_statement(
        $dating,
        'INSERT INTO payout_setting (uid, amt, status, r_date, r_type, acc_number, bank_name, acc_name, ifsc_code, upi_id, paypal_id, coin)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        'idsssssssssi',
        array($uid, $payoutAmt, 'pending', $timestamp, $rType, $accNumber, $bankName, $accName, $ifscCode, $upiId, $paypalId, $coinVal)
    );
    $pStmt->close();

    $dating->commit();
    lc_json_response(200, true, 'Withdraw Request Submit Successfully!!', array(
        'coin' => (string)$remainingCoins,
        'amt' => (string)$payoutAmt,
    ));
} catch (Throwable $e) {
    $dating->rollback();
    error_log('request_withdraw.php error: ' . $e->getMessage());
    lc_json_response(500, false, 'Unable to submit withdrawal request right now.');
}
