<?php
/**
 * Plan Purchase Endpoint — Hardened against forged client payment callbacks.
 *
 * - Free plans (`amt <= 0`) can be activated directly with prepared statements.
 * - Paid plans (`amt > 0`) REQUIRE a server-verified `status = 'paid'` record
 *   in `tbl_razorpay_orders` matching the authenticated user, plan ID, and
 *   transaction ID (or must be fulfilled via `/api/razorpay_verify_payment.php`).
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/RazorpayHelper.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
$uid = (int)lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$planId = isset($data['plan_id']) && is_numeric($data['plan_id']) ? (int)$data['plan_id'] : 0;
$transactionId = trim((string)($data['transaction_id'] ?? ''));
$pname = trim((string)($data['pname'] ?? ''));
$pMethodId = isset($data['p_method_id']) && is_numeric($data['p_method_id']) ? (int)$data['p_method_id'] : 0;

if ($planId <= 0 || $pname === '') {
    lc_json_response(400, false, 'Valid plan_id and payment method name are required.');
}

$plan = lc_row(
    $dating,
    'SELECT id, title, amt, day_limit, description, status FROM tbl_plan WHERE id = ? AND status = 1 LIMIT 1',
    'i',
    array($planId)
);

if (!$plan) {
    lc_json_response(404, false, 'Selected plan was not found or is inactive.');
}

$planAmt = round((float)$plan['amt'], 2);

if ($planAmt > 0.0) {
    if ($transactionId === '') {
        lc_json_response(
            403,
            false,
            'Paid plans require server-verified payment confirmation.',
            array('code' => 'PAYMENT_VERIFICATION_REQUIRED')
        );
    }

    lc_razorpay_ensure_table($dating);
    $verifiedOrder = lc_row(
        $dating,
        "SELECT id, order_id, payment_id, status FROM tbl_razorpay_orders
         WHERE uid = ? AND purpose = 'plan' AND reference_id = ? AND payment_id = ? AND status = 'paid'
         LIMIT 1",
        'iis',
        array($uid, $planId, $transactionId)
    );

    if (!$verifiedOrder) {
        lc_json_response(
            403,
            false,
            'Unverified payment transaction. Please complete checkout through Razorpay.',
            array('code' => 'PAYMENT_VERIFICATION_REQUIRED')
        );
    }

    // Already verified and fulfilled atomically by razorpay_verify_payment.php / webhook.
    lc_json_response(200, true, 'Plan Purchase Successfully!', array(
        'plan_id' => (string)$planId,
        'transaction_id' => $transactionId,
    ));
}

// Genuinely free plan (`amt <= 0`): activate inside a transaction with prepared statements.
$datetime = gmdate('Y-m-d H:i:s');
$currentDate = gmdate('Y-m-d');
$dayLimit = max(1, (int)($plan['day_limit'] ?? 30));
$tillDate = gmdate('Y-m-d', strtotime('+' . $dayLimit . ' day'));
$titles = (string)$plan['title'];
$planDesc = (string)($plan['description'] ?? '');
$txRef = $transactionId !== '' ? substr($transactionId, 0, 64) : 'FREE_' . $uid . '_' . time();
$notifTitle = 'Plan Purchased Successfully';
$notifDesc = $titles . ' Plan active from ' . $currentDate . ' to ' . $tillDate . '.';

$dating->begin_transaction();
try {
    $nStmt = lc_statement(
        $dating,
        'INSERT INTO tbl_notification (uid, datetime, title, description) VALUES (?, ?, ?, ?)',
        'isss',
        array($uid, $datetime, $notifTitle, $notifDesc)
    );
    $nStmt->close();

    $hStmt = lc_statement(
        $dating,
        'INSERT INTO plan_purchase_history (uid, plan_id, p_name, t_date, amount, day, plan_title, plan_description, expire_date, start_date, trans_id, p_method_id)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        'iissdisssssi',
        array($uid, $planId, 'Free', $datetime, 0.0, $dayLimit, $titles, $planDesc, $tillDate, $currentDate, $txRef, $pMethodId > 0 ? $pMethodId : 11)
    );
    $historyId = (int)$hStmt->insert_id;
    $hStmt->close();

    $uStmt = lc_statement(
        $dating,
        'UPDATE tbl_user SET plan_start_date = ?, plan_end_date = ?, plan_id = ?, is_subscribe = 1, history_id = ? WHERE id = ?',
        'ssiii',
        array($currentDate, $tillDate, $planId, $historyId, $uid)
    );
    $uStmt->close();

    $dating->commit();
    lc_json_response(200, true, 'Plan Purchase Successfully!', array(
        'plan_id' => (string)$planId,
        'expire_date' => $tillDate,
    ));
} catch (Throwable $e) {
    $dating->rollback();
    error_log('plan_purchase.php error: ' . $e->getMessage());
    lc_json_response(500, false, 'Unable to activate plan right now.');
}
