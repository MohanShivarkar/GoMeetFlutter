<?php
/**
 * Legacy Wallet Top-Up Endpoint — Hardened (Fail-Closed).
 *
 * Direct client-side wallet crediting is disabled to prevent forged balance
 * inflation. All wallet top-ups MUST be created via `/api/razorpay_create_order.php`
 * and verified server-side via `/api/razorpay_verify_payment.php` or
 * `/api/razorpay_webhook.php`.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
lc_require_authenticated_uid($dating, $data['uid'] ?? null);

lc_json_response(
    403,
    false,
    'Direct wallet top-up is disabled. Please complete payment through verified Razorpay Checkout.',
    array('code' => 'PAYMENT_VERIFICATION_REQUIRED')
);
