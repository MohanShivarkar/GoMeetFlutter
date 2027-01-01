<?php
/**
 * LoveCloud Local Security & Reliability Hardening Test Suite.
 *
 * Runs strictly against local code and optional local dev MySQL (`127.0.0.1`).
 * Never connects to production, never initiates real payments.
 */

$root = dirname(dirname(__DIR__));
require_once $root . '/admin_panel/inc/TotpMfa.php';
require_once $root . '/admin_panel/inc/ErrorTracker.php';
require_once $root . '/admin_panel/inc/FeatureFlags.php';
require_once $root . '/admin_panel/api/razorpay_webhook.php';

$passed = 0;
$failed = 0;

function assert_true(bool $cond, string $label): void
{
    global $passed, $failed;
    if ($cond) {
        $passed++;
        echo "  [PASS] {$label}\n";
    } else {
        $failed++;
        echo "  [FAIL] {$label}\n";
    }
}

echo "=== 1. TOTP 2FA (RFC 6238) & AES-256-GCM Secret Security ===\n";
$secret = lc_totp_generate_secret();
assert_true(strlen($secret) >= 26 && preg_match('/^[A-Z2-7]+$/', $secret) === 1, 'Base32 TOTP secret generation');
$decoded = lc_totp_base32_decode($secret);
assert_true(lc_totp_base32_encode($decoded) === $secret, 'Base32 encode/decode round-trip');

$enc = lc_mfa_encrypt_secret($secret);
assert_true(
    strpos($enc, 'gcm:') === 0 || strpos($enc, 'sodium:') === 0 || strpos($enc, 'hmacctr:') === 0,
    'TOTP secret encrypted with authenticated cipher (never plaintext)'
);
assert_true(lc_mfa_decrypt_secret($enc) === $secret, 'Encrypted TOTP secret decrypt round-trip matches');
$tampered = substr($enc, 0, -4) . (substr($enc, -4) === 'AAAA' ? 'BBBB' : 'AAAA');
assert_true(lc_mfa_decrypt_secret($tampered) === '', 'Authenticated cipher rejects tampered ciphertext');

$nowTs = 1770000000;
$step = (int)floor($nowTs / LC_MFA_PERIOD);
$validCode = lc_totp_code_for_step($secret, $step);
assert_true(preg_match('/^\d{6}$/', $validCode) === 1, 'TOTP generates 6-digit code');
$matchedStep = lc_totp_verify_code($secret, $validCode, 0, $nowTs);
assert_true($matchedStep === $step, 'TOTP accepts valid code for current time step');
assert_true(lc_totp_verify_code($secret, $validCode, $step, $nowTs) === null, 'TOTP rejects replayed code (same time step)');
assert_true(lc_totp_verify_code($secret, '000000', 0, $nowTs) === null || $validCode === '000000', 'TOTP rejects wrong code');

$uri = lc_totp_otpauth_uri('user@example.com', $secret);
assert_true(strpos($uri, 'otpauth://totp/LoveCloud') === 0 && strpos($uri, 'secret=' . $secret) !== false, 'otpauth:// URI formatted properly');

$recovery = lc_mfa_generate_recovery_codes(8);
assert_true(count($recovery['plain']) === 8 && count($recovery['hashes']) === 8, 'Generates 8 recovery codes + SHA-256 hashes');
assert_true(hash('sha256', str_replace('-', '', $recovery['plain'][0])) === $recovery['hashes'][0], 'Recovery code hash verification matches');

echo "\n=== 2. ErrorTracker Secret/PII Redaction & Correlation ID ===\n";
$reqId = lc_request_id();
assert_true(strpos($reqId, 'lc_') === 0 && strlen($reqId) >= 12, 'Generates unique X-Request-Id correlation ID');
$scrubbed = lc_scrub_sensitive(array(
    'uid' => 42,
    'password' => 'MySecretPass123!',
    'auth_token' => 'tok_abc123',
    'razorpay_signature' => 'sig_xyz',
    'otp' => '654321',
    'nested' => array('key_secret' => 'rzp_live_secret', 'safe_note' => 'ok'),
));
assert_true($scrubbed['uid'] === 42 && $scrubbed['nested']['safe_note'] === 'ok', 'Preserves non-sensitive fields');
assert_true($scrubbed['password'] === '[REDACTED]', 'Redacts password');
assert_true($scrubbed['auth_token'] === '[REDACTED]', 'Redacts auth_token');
assert_true($scrubbed['razorpay_signature'] === '[REDACTED]', 'Redacts razorpay_signature');
assert_true($scrubbed['otp'] === '[REDACTED]', 'Redacts otp');
assert_true($scrubbed['nested']['key_secret'] === '[REDACTED]', 'Redacts nested key_secret');

echo "\n=== 3. FeatureFlags Safe Defaults & Fallback ===\n";
$flagResult = lc_get_feature_flags(null);
assert_true($flagResult['source'] === 'defaults', 'Gracefully falls back to defaults when DB is unavailable');
assert_true($flagResult['flags']['video_calling'] === true && $flagResult['flags']['experimental_ui'] === false, 'Safe production defaults preserved');

echo "\n=== 4. Razorpay Webhook Security Validation ===\n";
$secretWh = 'whsec_test_local_secret_12345';
$ts = 1770000100;
$capturedPayload = json_encode(array(
    'event' => 'payment.captured',
    'created_at' => $ts - 10,
    'payload' => array(
        'payment' => array(
            'entity' => array(
                'id' => 'pay_test_001',
                'order_id' => 'order_test_001',
                'status' => 'captured',
                'amount' => 19900,
                'currency' => 'INR',
            ),
        ),
    ),
));
$validSig = hash_hmac('sha256', $capturedPayload, $secretWh);

$r1 = lc_process_razorpay_webhook(null, array(), $capturedPayload, $validSig, 'evt_1', '', $ts);
assert_true($r1['http_code'] === 503 && $r1['body']['code'] === 'WEBHOOK_SECRET_NOT_CONFIGURED', 'Rejects when webhook secret is unconfigured (503)');

$r2 = lc_process_razorpay_webhook(null, array(), $capturedPayload, '', 'evt_1', $secretWh, $ts);
assert_true($r2['http_code'] === 400 && $r2['body']['code'] === 'MISSING_SIGNATURE', 'Rejects missing signature header (400)');

$r3 = lc_process_razorpay_webhook(null, array(), $capturedPayload, 'forged_sig_deadbeef', 'evt_1', $secretWh, $ts);
assert_true($r3['http_code'] === 400 && $r3['body']['code'] === 'INVALID_SIGNATURE', 'Rejects invalid HMAC signature (400)');

$r4 = lc_process_razorpay_webhook(null, array(), '', $validSig, 'evt_1', $secretWh, $ts);
assert_true($r4['http_code'] === 400 && $r4['body']['code'] === 'EMPTY_BODY', 'Rejects empty request body (400)');

$stalePayload = json_encode(array('event' => 'payment.captured', 'created_at' => $ts - 900));
$staleSig = hash_hmac('sha256', $stalePayload, $secretWh);
$r5 = lc_process_razorpay_webhook(null, array(), $stalePayload, $staleSig, 'evt_stale', $secretWh, $ts);
assert_true($r5['http_code'] === 400 && $r5['body']['code'] === 'STALE_EVENT', 'Rejects replayed webhook older than 300s (400)');

$otherEvent = json_encode(array('event' => 'payment.authorized', 'created_at' => $ts - 5));
$otherSig = hash_hmac('sha256', $otherEvent, $secretWh);
$r6 = lc_process_razorpay_webhook(null, array(), $otherEvent, $otherSig, 'evt_other', $secretWh, $ts);
assert_true($r6['http_code'] === 200 && ($r6['body']['ignored'] ?? '') === 'payment.authorized', 'Safely ignores non-capture events (200)');

$nonCaptured = json_encode(array(
    'event' => 'payment.captured',
    'created_at' => $ts - 5,
    'payload' => array('payment' => array('entity' => array(
        'id' => 'pay_2', 'order_id' => 'ord_2', 'status' => 'failed', 'amount' => 19900, 'currency' => 'INR'
    ))),
));
$nonCapSig = hash_hmac('sha256', $nonCaptured, $secretWh);
$r7 = lc_process_razorpay_webhook(null, array(), $nonCaptured, $nonCapSig, 'evt_nc', $secretWh, $ts);
assert_true($r7['http_code'] === 200 && strpos((string)($r7['body']['ignored'] ?? ''), 'non_captured_status') === 0, 'Rejects/ignores forged payment with status != captured');

echo "\n=== 5. DB-Backed Webhook Idempotency, Amount & Currency Verification (Local Dev MySQL) ===\n";
mysqli_report(MYSQLI_REPORT_OFF);
$db = @new mysqli('127.0.0.1', 'root', 'Sabc@123', 'gomeet_dev', 3308);
if (!$db || $db->connect_errno) {
    $db = @new mysqli('127.0.0.1', 'root', '', 'gomeet_local', 3306);
}
if ($db && !$db->connect_errno) {
    echo "  Connected to local dev DB (" . $db->server_info . ")\n";
    lc_razorpay_ensure_table($db);
    $testOrderId = 'order_sec_test_' . bin2hex(random_bytes(4));
    $ins = $db->prepare(
        "INSERT INTO tbl_razorpay_orders (order_id, uid, purpose, reference_id, amount_paise, amount_display, currency, status) VALUES (?, 999999, 'wallet', 0, 19900, 199.00, 'INR', 'created')"
    );
    $ins->bind_param('s', $testOrderId);
    $ins->execute();
    $ins->close();

    // 5a: Unknown order
    $unkBody = json_encode(array(
        'event' => 'payment.captured',
        'created_at' => $ts - 5,
        'payload' => array('payment' => array('entity' => array(
            'id' => 'pay_unk', 'order_id' => 'order_does_not_exist_xyz', 'status' => 'captured', 'amount' => 19900, 'currency' => 'INR'
        ))),
    ));
    $unkEvt = 'evt_unk_' . bin2hex(random_bytes(4));
    $rUnk = lc_process_razorpay_webhook($db, array(), $unkBody, hash_hmac('sha256', $unkBody, $secretWh), $unkEvt, $secretWh, $ts);
    assert_true($rUnk['http_code'] === 200 && ($rUnk['body']['ignored'] ?? '') === 'unknown_order', 'Unknown order safely ignored without crediting');

    // 5b: Duplicate event idempotency
    $rDup = lc_process_razorpay_webhook($db, array(), $unkBody, hash_hmac('sha256', $unkBody, $secretWh), $unkEvt, $secretWh, $ts);
    assert_true($rDup['http_code'] === 200 && !empty($rDup['body']['duplicate_event']), 'Duplicate X-Razorpay-Event-Id deduplicated cleanly');

    // 5c: Amount mismatch rejected
    $amtBody = json_encode(array(
        'event' => 'payment.captured',
        'created_at' => $ts - 5,
        'payload' => array('payment' => array('entity' => array(
            'id' => 'pay_amt', 'order_id' => $testOrderId, 'status' => 'captured', 'amount' => 100, 'currency' => 'INR'
        ))),
    ));
    $amtEvt = 'evt_amt_' . bin2hex(random_bytes(4));
    $rAmt = lc_process_razorpay_webhook($db, array(), $amtBody, hash_hmac('sha256', $amtBody, $secretWh), $amtEvt, $secretWh, $ts);
    assert_true($rAmt['http_code'] === 400 && ($rAmt['body']['code'] ?? '') === 'AMOUNT_MISMATCH', 'Rejects amount mismatch (100 vs 19900 paise)');

    // 5d: Currency mismatch rejected
    $curBody = json_encode(array(
        'event' => 'payment.captured',
        'created_at' => $ts - 5,
        'payload' => array('payment' => array('entity' => array(
            'id' => 'pay_cur', 'order_id' => $testOrderId, 'status' => 'captured', 'amount' => 19900, 'currency' => 'USD'
        ))),
    ));
    $curEvt = 'evt_cur_' . bin2hex(random_bytes(4));
    $rCur = lc_process_razorpay_webhook($db, array(), $curBody, hash_hmac('sha256', $curBody, $secretWh), $curEvt, $secretWh, $ts);
    assert_true($rCur['http_code'] === 400 && ($rCur['body']['code'] ?? '') === 'CURRENCY_MISMATCH', 'Rejects currency mismatch (USD vs INR)');

    // Cleanup synthetic test records
    $del1 = $db->prepare('DELETE FROM tbl_razorpay_orders WHERE order_id = ?');
    $del1->bind_param('s', $testOrderId);
    $del1->execute();
    $del1->close();
    $del2 = $db->prepare('DELETE FROM tbl_razorpay_webhook_events WHERE event_id IN (?, ?, ?)');
    $del2->bind_param('sss', $unkEvt, $amtEvt, $curEvt);
    $del2->execute();
    $del2->close();
    $db->close();
} else {
    echo "  [SKIP] Local dev MySQL unavailable — skipped DB-backed webhook assertions.\n";
}

echo "\n=== 6. Static Security Invariants Across Hardened PHP APIs ===\n";
$walletUp = file_get_contents($root . '/admin_panel/api/wallet_up.php');
assert_true(strpos($walletUp, 'PAYMENT_VERIFICATION_REQUIRED') !== false && strpos($walletUp, 'lc_json_response(') !== false && strpos($walletUp, '403') !== false, 'wallet_up.php fails closed with 403 PAYMENT_VERIFICATION_REQUIRED');

$planPurchase = file_get_contents($root . '/admin_panel/api/plan_purchase.php');
assert_true(strpos($planPurchase, 'tbl_razorpay_orders') !== false && strpos($planPurchase, 'PAYMENT_VERIFICATION_REQUIRED') !== false, 'plan_purchase.php requires verified Razorpay order for paid plans');

$editProfile = file_get_contents($root . '/admin_panel/api/edit_profile.php');
assert_true(strpos($editProfile, 'password_hash(') !== false, 'edit_profile.php hashes passwords with password_hash()');

$regUser = file_get_contents($root . '/admin_panel/api/reg_user.php');
assert_true(strpos($regUser, 'lc_hash_user_password(') !== false && strpos($regUser, 'lc_sanitize_user_for_client') !== false, 'reg_user.php hashes passwords securely and strips password from response');

$userLogin = file_get_contents($root . '/admin_panel/api/user_login.php');
assert_true(strpos($userLogin, 'lc_verify_user_password_detailed(') !== false && strpos($userLogin, 'lc_upgrade_user_password_if_needed(') !== false, 'user_login.php verifies passwords and upgrades legacy hashes after auth');

$identityDoc = file_get_contents($root . '/admin_panel/api/identity_doc.php');
assert_true(strpos($identityDoc, 'lc_sanitize_user_for_client') !== false && strpos($identityDoc, '\xFF\xD8\xFF') !== false && strpos($identityDoc, 'WEBP') !== false, 'identity_doc.php validates image magic bytes and strips sensitive fields');

$chatMedia = file_get_contents($root . '/admin_panel/api/chat_media_file.php');
$chatMediaInc = file_get_contents($root . '/admin_panel/inc/ChatMedia.php');
assert_true(
    strpos($chatMedia, 'MEDIA_ACCESS_DENIED') !== false &&
    strpos($chatMedia, 'AUTH_REQUIRED') !== false &&
    strpos($chatMedia, 'lc_chat_verify_media_signature') !== false &&
    strpos($chatMediaInc, 'hash_equals') !== false,
    'chat_media_file.php enforces room membership and HMAC signed URL verification'
);

echo "\nSummary: {$passed} passed, {$failed} failed.\n";
exit($failed > 0 ? 1 : 0);
