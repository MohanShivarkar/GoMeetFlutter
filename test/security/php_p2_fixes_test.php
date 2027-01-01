<?php
/**
 * LoveCloud P1-02 / P1-03 / P1-06 / P2-03 / P2-04 Regression Suite
 *
 * Tests against local dev MySQL (`gomeet_dev` on 127.0.0.1:3308) and an
 * ephemeral local `php -S` HTTP server — NEVER touches production.
 */

$root = dirname(__DIR__, 2);
require_once $root . '/admin_panel/inc/SessionAuth.php';
require_once $root . '/admin_panel/inc/Gomeet.php';
require_once $root . '/admin_panel/inc/DiscoveryMatch.php';
require_once $root . '/admin_panel/inc/RazorpayHelper.php';
require_once $root . '/admin_panel/api/razorpay_webhook.php';

$passed = 0;
$failed = 0;

function p2_assert($cond, $label)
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

function p2_http_req($baseUrl, $method, $path, $body = null, $token = '')
{
    $headers = array('Content-Type: application/json');
    if ($token !== '') {
        $headers[] = 'Authorization: Bearer ' . $token;
    }
    $ctx = stream_context_create(array(
        'http' => array(
            'method' => $method,
            'header' => implode("\r\n", $headers) . "\r\n",
            'content' => $body !== null ? (is_string($body) ? $body : json_encode($body)) : '',
            'ignore_errors' => true,
            'timeout' => 8,
        ),
    ));
    $raw = @file_get_contents($baseUrl . $path, false, $ctx);
    $status = 0;
    if (!empty($http_response_header[0]) && preg_match('/\s(\d{3})\s/', $http_response_header[0], $m)) {
        $status = (int)$m[1];
    }
    return array('status' => $status, 'raw' => (string)$raw, 'json' => json_decode((string)$raw, true));
}

echo "=== 1. Static Checks (P2-01, P2-02, P2-04) ===\n";
$mediaJs = file_get_contents($root . '/web/chat_media_helper.js');
$mp4Pos = strpos($mediaJs, 'audio/mp4;codecs=mp4a.40.2');
$webmPos = strpos($mediaJs, 'audio/webm;codecs=opus');
p2_assert($mp4Pos !== false && $webmPos !== false && $mp4Pos < $webmPos, 'P2-01: chat_media_helper.js prefers audio/mp4 before audio/webm');

$agoraJs = file_get_contents($root . '/web/agora_web_helper.js');
p2_assert(strpos($agoraJs, 'iphone|ipad|ipod') !== false, 'P2-02: agora_web_helper.js detects iOS WebKit for H.264');
p2_assert(strpos($agoraJs, 'window.firebase.firestore') === false, 'P2-02: agora_web_helper.js removed dead compat firestore presence block');

$swJs = file_get_contents($root . '/web/firebase-messaging-sw.js');
p2_assert(strpos($swJs, 'offline.html') !== false && file_exists($root . '/web/offline.html'), 'P2-04: offline.html exists and wired into SW navigation fallback');

echo "\n=== 2. Local DB & HTTP E2E Tests ===\n";
$dbHost = getenv('DB_HOST') ?: '127.0.0.1';
$dbUser = getenv('DB_USER') ?: 'root';
$dbPass = getenv('DB_PASS');
if ($dbPass === false) {
    $dbPass = 'Sabc@123';
}
$dbName = getenv('DB_NAME') ?: 'gomeet_dev';
$dbPort = (int)(getenv('DB_PORT') ?: 3308);

$mysqli = @new mysqli($dbHost, $dbUser, $dbPass, $dbName, $dbPort);
if ($mysqli->connect_errno) {
    echo "  [SKIP] Local MySQL ({$dbHost}:{$dbPort}/{$dbName}) unavailable: {$mysqli->connect_error}\n";
    exit($failed > 0 ? 1 : 0);
}
$mysqli->set_charset('utf8mb4');

// Apply Migration 008 safely via mysql statements
$mig008 = file_get_contents($root . '/admin_panel/migrations/008_audit_indexes_and_cleanup.sql');
$mig008Applied = $mysqli->multi_query($mig008);
if ($mig008Applied) {
    do {
        if ($res = $mysqli->store_result()) {
            $res->free();
        }
    } while ($mysqli->more_results() && $mysqli->next_result());
}
p2_assert($mig008Applied && $mysqli->errno === 0, 'P2-03: Migration 008 applies cleanly on gomeet_dev');

$dupCheck = $mysqli->query("SELECT COUNT(*) AS c FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'tbl_user_sessions' AND INDEX_NAME = 'idx_sessions_uid_revoked_exp'")->fetch_assoc();
p2_assert((int)($dupCheck['c'] ?? -1) === 0, 'P2-03: Duplicate index idx_sessions_uid_revoked_exp dropped');

// Save original tbl_setting row
$origSet = $mysqli->query('SELECT fmode, rcredit FROM tbl_setting LIMIT 1')->fetch_assoc();
$origFmode = $origSet['fmode'] ?? 'Yes';
$origRcredit = $origSet['rcredit'] ?? 10;

// Pick free port and launch local php -S
$sock = @stream_socket_server('tcp://127.0.0.1:0', $errno, $errstr);
$port = (int)substr(strrchr(stream_socket_get_name($sock, false), ':'), 1);
fclose($sock);

putenv('DB_HOST=' . $dbHost);
putenv('DB_USER=' . $dbUser);
putenv('DB_PASS=' . $dbPass);
putenv('DB_NAME=' . $dbName);
putenv('DB_PORT=' . $dbPort);
putenv('LOVECLOUD_ENV=development');
putenv('LOVECLOUD_MEDIA_SIGNING_SECRET=test-secret-0123456789abcdef');
putenv('AGORA_APP_ID=dfbc153e47e34ecba358f528b5880ad7');
$docRoot = $root . '/admin_panel';
$proc = proc_open(
    array(PHP_BINARY, '-S', "127.0.0.1:{$port}", '-t', $docRoot),
    array(0 => array('pipe', 'r'), 1 => array('pipe', 'w'), 2 => array('pipe', 'w')),
    $pipes,
    $docRoot,
    null
);
$baseUrl = "http://127.0.0.1:{$port}";
for ($w = 0; $w < 20; $w++) {
    $fp = @fsockopen('127.0.0.1', $port, $e1, $e2, 0.25);
    if ($fp) { fclose($fp); break; }
    usleep(100000);
}

$createdUids = array();
$createdOrderIds = array();
$createdEventIds = array();
$createdPlanIds = array();
$createdPkgIds = array();
$tempLogCleanup = null;

try {
    $run = (string)time() . mt_rand(100, 999);
    // Create synthetic paid plan (all features enabled)
    $mysqli->query("INSERT INTO tbl_plan (title, amt, day_limit, description, filter_include, direct_chat, chat, Like_menu, audio_video, status)
        VALUES ('TestPlan_{$run}', 199, 30, 'Test plan', 1, 1, 1, 1, 1, 1)");
    $planId = (int)$mysqli->insert_id;
    $createdPlanIds[] = $planId;

    // Create synthetic coin package
    $mysqli->query("INSERT INTO tbl_package (coin, amt, status) VALUES (50, 99, 1)");
    $pkgId = (int)$mysqli->insert_id;
    $createdPkgIds[] = $pkgId;

    // Create referrer user
    $refCode = mt_rand(800000, 899999);
    $mysqli->query("INSERT INTO tbl_user (name, mobile, password, rdate, status, ccode, code, wallet, email, gender, lats, longs, birth_date, search_preference, radius_search, relation_goal, interest, language, religion, other_pic, coin, user_type)
        VALUES ('Referrer_{$run}', '990001{$run}', 'hash', NOW(), 1, '+91', {$refCode}, 5.00, 'ref_{$run}@example.test', 'MALE', '19.076012', '72.877654', '1995-01-01', 'BOTH', '50', 1, '1', '1', 1, 'images/a.jpg', 0, 'REAL_USER')");
    $referrerUid = (int)$mysqli->insert_id;
    $createdUids[] = $referrerUid;

    // Create free/expired user referring to referrer
    $uCode = mt_rand(900000, 999999);
    $mysqli->query("INSERT INTO tbl_user (name, mobile, password, rdate, status, ccode, code, refercode, wallet, email, gender, lats, longs, birth_date, search_preference, radius_search, relation_goal, interest, language, religion, other_pic, plan_id, is_subscribe, plan_end_date, coin, user_type)
        VALUES ('FreeUser_{$run}', '990002{$run}', 'hash', NOW(), 1, '+91', {$uCode}, {$refCode}, 10.00, 'free_{$run}@example.test', 'FEMALE', '19.076123', '72.877789', '1996-05-05', 'BOTH', '50', 1, '1', '1', 1, 'images/b.jpg', {$planId}, 1, DATE_SUB(CURDATE(), INTERVAL 5 DAY), 100, 'REAL_USER')");
    $freeUid = (int)$mysqli->insert_id;
    $createdUids[] = $freeUid;
    $freeToken = lc_issue_session_token($mysqli, $freeUid)['token'];

    // Create active paid subscriber
    $sCode = mt_rand(700000, 799999);
    $mysqli->query("INSERT INTO tbl_user (name, mobile, password, rdate, status, ccode, code, wallet, email, gender, lats, longs, birth_date, search_preference, radius_search, relation_goal, interest, language, religion, other_pic, plan_id, is_subscribe, plan_end_date, coin, user_type)
        VALUES ('PaidUser_{$run}', '990003{$run}', 'hash', NOW(), 1, '+91', {$sCode}, 0, 'paid_{$run}@example.test', 'MALE', '19.086123', '72.887789', '1994-03-03', 'BOTH', '50', 1, '1', '1', 1, 'images/c.jpg', {$planId}, 1, DATE_ADD(CURDATE(), INTERVAL 20 DAY), 0, 'REAL_USER')");
    $paidUid = (int)$mysqli->insert_id;
    $createdUids[] = $paidUid;
    $paidToken = lc_issue_session_token($mysqli, $paidUid)['token'];

    // --- P1-02: Plan Expiry & Server-Side Entitlements ---
    $mysqli->query("UPDATE tbl_setting SET fmode = 'No', rcredit = 15");
    $info = p2_http_req($baseUrl, 'POST', '/api/user_info.php', array('uid' => $freeUid), $freeToken);
    p2_assert($info['status'] === 200 && ($info['json']['is_subscribe'] ?? '') === '0' && ($info['json']['plan_expired'] ?? '') === '1', 'P1-02: user_info.php marks expired plan as is_subscribe=0, plan_expired=1');

    $fltFree = p2_http_req($baseUrl, 'POST', '/api/filter.php', array('uid' => $freeUid), $freeToken);
    p2_assert($fltFree['status'] === 403 && ($fltFree['json']['code'] ?? '') === 'PLAN_REQUIRED', 'P1-02: filter.php returns 403 PLAN_REQUIRED for expired/free user when fmode=No');

    $likeFree = p2_http_req($baseUrl, 'POST', '/api/like_me.php', array('uid' => $freeUid), $freeToken);
    p2_assert($likeFree['status'] === 403 && ($likeFree['json']['code'] ?? '') === 'PLAN_REQUIRED', 'P1-02: like_me.php returns 403 PLAN_REQUIRED for expired/free user when fmode=No');

    $agoraFree = p2_http_req($baseUrl, 'POST', '/api/agora_token.php', array('uid' => $freeUid, 'channel' => "{$freeUid}_{$paidUid}"), $freeToken);
    p2_assert($agoraFree['status'] === 403 && ($agoraFree['json']['code'] ?? '') === 'PLAN_REQUIRED', 'P1-02: agora_token.php returns 403 PLAN_REQUIRED for expired/free user when fmode=No');

    $fltPaid = p2_http_req($baseUrl, 'POST', '/api/filter.php', array('uid' => $paidUid), $paidToken);
    p2_assert($fltPaid['status'] === 200, 'P1-02: filter.php allows active paid subscriber');

    $mysqli->query("UPDATE tbl_setting SET fmode = 'Yes'");
    $fltFreeMode = p2_http_req($baseUrl, 'POST', '/api/filter.php', array('uid' => $freeUid), $freeToken);
    p2_assert($fltFreeMode['status'] === 200, 'P1-02: filter.php honors fmode=Yes for free user');

    // --- P1-06: Referrer rcredit payout (once on paid plan fulfillment) ---
    $setRow = $mysqli->query('SELECT * FROM tbl_setting LIMIT 1')->fetch_assoc();
    lc_razorpay_ensure_table($mysqli);
    $ordPlan = "order_p2_plan_{$run}";
    $createdOrderIds[] = $ordPlan;
    $mysqli->query("INSERT INTO tbl_razorpay_orders (order_id, uid, purpose, reference_id, amount_paise, amount_display, wallet_used, currency, status)
        VALUES ('{$ordPlan}', {$freeUid}, 'plan', {$planId}, 19900, 199.00, 0.00, 'INR', 'created')");
    $orderRow = $mysqli->query("SELECT * FROM tbl_razorpay_orders WHERE order_id = '{$ordPlan}'")->fetch_assoc();
    $ful1 = lc_razorpay_fulfill_order($mysqli, $setRow, $orderRow, "pay_p2_plan_{$run}", 'sig1');
    p2_assert(!empty($ful1['ok']) && !empty($ful1['referrer_credited']), 'P1-06: Referrer credited on first paid plan fulfillment');
    $refWallet1 = (float)$mysqli->query("SELECT wallet FROM tbl_user WHERE id = {$referrerUid}")->fetch_assoc()['wallet'];
    p2_assert(abs($refWallet1 - 20.0) < 0.01, 'P1-06: Referrer wallet increased by rcredit (5 -> 20)');

    // Second plan purchase by same referred user must NOT double-credit referrer
    $ordPlan2 = "order_p2_plan2_{$run}";
    $createdOrderIds[] = $ordPlan2;
    $mysqli->query("INSERT INTO tbl_razorpay_orders (order_id, uid, purpose, reference_id, amount_paise, amount_display, wallet_used, currency, status)
        VALUES ('{$ordPlan2}', {$freeUid}, 'plan', {$planId}, 19900, 199.00, 0.00, 'INR', 'created')");
    $orderRow2 = $mysqli->query("SELECT * FROM tbl_razorpay_orders WHERE order_id = '{$ordPlan2}'")->fetch_assoc();
    $ful2 = lc_razorpay_fulfill_order($mysqli, $setRow, $orderRow2, "pay_p2_plan2_{$run}", 'sig2');
    $refWallet2 = (float)$mysqli->query("SELECT wallet FROM tbl_user WHERE id = {$referrerUid}")->fetch_assoc()['wallet'];
    p2_assert(empty($ful2['referrer_credited']) && abs($refWallet2 - 20.0) < 0.01, 'P1-06: Second plan purchase does not double-credit referrer');

    // --- P1-03: Razorpay Refund Webhook Reversal (plan, wallet, package + idempotency) ---
    $whSecret = 'whsec_test_p2_reversal';
    $evPlanId = "evt_ref_plan_{$run}";
    $createdEventIds[] = $evPlanId;
    $payloadPlan = json_encode(array(
        'event' => 'refund.processed',
        'created_at' => time(),
        'payload' => array(
            'refund' => array('entity' => array('payment_id' => "pay_p2_plan_{$run}")),
            'payment' => array('entity' => array('id' => "pay_p2_plan_{$run}", 'order_id' => $ordPlan)),
        ),
    ));
    $sigPlan = hash_hmac('sha256', $payloadPlan, $whSecret);
    $revPlan = lc_process_razorpay_webhook($mysqli, $setRow, $payloadPlan, $sigPlan, $evPlanId, $whSecret);
    $uAfterRev = $mysqli->query("SELECT is_subscribe, plan_id FROM tbl_user WHERE id = {$freeUid}")->fetch_assoc();
    p2_assert($revPlan['http_code'] === 200 && !empty($revPlan['body']['reversed']) && (int)$uAfterRev['is_subscribe'] === 0, 'P1-03: refund.processed revokes active plan');

    // Replay same event -> duplicate_event: true
    $revDup = lc_process_razorpay_webhook($mysqli, $setRow, $payloadPlan, $sigPlan, $evPlanId, $whSecret);
    p2_assert($revDup['http_code'] === 200 && !empty($revDup['body']['duplicate_event']), 'P1-03: Replayed refund webhook is idempotent');

    // Wallet reversal
    $ordWallet = "order_p2_wal_{$run}";
    $createdOrderIds[] = $ordWallet;
    $mysqli->query("UPDATE tbl_user SET wallet = 100.00 WHERE id = {$freeUid}");
    $mysqli->query("INSERT INTO tbl_razorpay_orders (order_id, uid, purpose, reference_id, amount_paise, amount_display, wallet_used, currency, status, payment_id)
        VALUES ('{$ordWallet}', {$freeUid}, 'wallet', 0, 5000, 50.00, 0.00, 'INR', 'paid', 'pay_p2_wal_{$run}')");
    $evWalId = "evt_ref_wal_{$run}";
    $createdEventIds[] = $evWalId;
    $payloadWal = json_encode(array(
        'event' => 'payment.refunded',
        'created_at' => time(),
        'payload' => array('payment' => array('entity' => array('id' => "pay_p2_wal_{$run}", 'order_id' => $ordWallet))),
    ));
    $revWal = lc_process_razorpay_webhook($mysqli, $setRow, $payloadWal, hash_hmac('sha256', $payloadWal, $whSecret), $evWalId, $whSecret);
    $walAfter = (float)$mysqli->query("SELECT wallet FROM tbl_user WHERE id = {$freeUid}")->fetch_assoc()['wallet'];
    p2_assert($revWal['http_code'] === 200 && abs($walAfter - 50.0) < 0.01, 'P1-03: payment.refunded debits wallet safely (100 -> 50)');

    // Package reversal (deduct coins, restore wallet_used)
    $ordPkg = "order_p2_pkg_{$run}";
    $createdOrderIds[] = $ordPkg;
    $mysqli->query("UPDATE tbl_user SET wallet = 20.00, coin = 100 WHERE id = {$freeUid}");
    $mysqli->query("INSERT INTO tbl_razorpay_orders (order_id, uid, purpose, reference_id, amount_paise, amount_display, wallet_used, currency, status, payment_id)
        VALUES ('{$ordPkg}', {$freeUid}, 'package', {$pkgId}, 8900, 89.00, 10.00, 'INR', 'paid', 'pay_p2_pkg_{$run}')");
    $evPkgId = "evt_ref_pkg_{$run}";
    $createdEventIds[] = $evPkgId;
    $payloadPkg = json_encode(array(
        'event' => 'payment.dispute.created',
        'created_at' => time(),
        'payload' => array('dispute' => array('entity' => array('payment_id' => "pay_p2_pkg_{$run}"))),
    ));
    $revPkg = lc_process_razorpay_webhook($mysqli, $setRow, $payloadPkg, hash_hmac('sha256', $payloadPkg, $whSecret), $evPkgId, $whSecret);
    $pkgUserAfter = $mysqli->query("SELECT wallet, coin FROM tbl_user WHERE id = {$freeUid}")->fetch_assoc();
    p2_assert($revPkg['http_code'] === 200 && (int)$pkgUserAfter['coin'] === 50 && abs((float)$pkgUserAfter['wallet'] - 30.0) < 0.01, 'P1-03: payment.dispute.created reverses coins (100->50) and restores wallet_used (20->30)');

    // --- P2-03: map_info.php GPS privacy rounding & radius cap ---
    $mapRes = p2_http_req($baseUrl, 'POST', '/api/map_info.php', array(
        'uid' => $freeUid,
        'lats' => '19.0761',
        'longs' => '72.8777',
        'radius_search' => 99999,
    ), $freeToken);
    $foundPaid = null;
    foreach (($mapRes['json']['profilelist'] ?? array()) as $p) {
        if ((int)($p['profile_id'] ?? 0) === $paidUid) {
            $foundPaid = $p;
            break;
        }
    }
    p2_assert($mapRes['status'] === 200 && $foundPaid !== null, 'P2-03: map_info.php succeeds with capped huge radius');
    p2_assert(
        $foundPaid !== null &&
        preg_match('/^-?\d+\.\d{2}$/', (string)$foundPaid['profile_lat']) === 1 &&
        preg_match('/^-?\d+\.\d{2}$/', (string)$foundPaid['profile_longs']) === 1,
        'P2-03: map_info.php rounds returned GPS coordinates to 2 decimal places'
    );

    // --- P2-04: client_error.php ---
    $ceGet = p2_http_req($baseUrl, 'GET', '/api/client_error.php');
    p2_assert($ceGet['status'] === 405, 'P2-04: client_error.php rejects GET with 405');

    $ceBig = p2_http_req($baseUrl, 'POST', '/api/client_error.php', str_repeat('a', 9000));
    p2_assert($ceBig['status'] === 413, 'P2-04: client_error.php rejects >8KB payload with 413');

    $ceOk = p2_http_req($baseUrl, 'POST', '/api/client_error.php', array(
        'source' => 'unit_test',
        'correlation_id' => 'lc-test-123',
        'environment' => 'development',
        'release' => '1.0.17',
        'message' => 'Test error Bearer secret1234567890',
    ));
    p2_assert($ceOk['status'] === 202 && !empty($ceOk['json']['ok']), 'P2-04: client_error.php accepts sanitized error report with 202');
    $logPath = $root . '/admin_panel/logs/client_errors.log';
    if (file_exists($logPath)) {
        $logContent = file_get_contents($logPath);
        p2_assert(strpos($logContent, 'secret1234567890') === false && strpos($logContent, '[REDACTED]') !== false, 'P2-04: client_error.php scrubs Bearer tokens before logging');
    }
} finally {
    // Always restore original settings and clean up synthetic test records
    $stmt = $mysqli->prepare('UPDATE tbl_setting SET fmode = ?, rcredit = ?');
    $stmt->bind_param('sd', $origFmode, $origRcredit);
    $stmt->execute();
    $stmt->close();

    foreach ($createdOrderIds as $oid) {
        $esc = $mysqli->real_escape_string($oid);
        $mysqli->query("DELETE FROM tbl_razorpay_orders WHERE order_id = '{$esc}'");
    }
    foreach ($createdEventIds as $eid) {
        $esc = $mysqli->real_escape_string($eid);
        $mysqli->query("DELETE FROM tbl_razorpay_webhook_events WHERE event_id = '{$esc}'");
    }
    foreach ($createdUids as $cuid) {
        $mysqli->query("DELETE FROM tbl_user_sessions WHERE uid = {$cuid}");
        $mysqli->query("DELETE FROM tbl_notification WHERE uid = {$cuid}");
        $mysqli->query("DELETE FROM wallet_report WHERE uid = {$cuid}");
        $mysqli->query("DELETE FROM coin_report WHERE uid = {$cuid}");
        $mysqli->query("DELETE FROM plan_purchase_history WHERE uid = {$cuid}");
        $mysqli->query("DELETE FROM tbl_user WHERE id = {$cuid}");
    }
    foreach ($createdPlanIds as $pid) {
        $mysqli->query("DELETE FROM tbl_plan WHERE id = {$pid}");
    }
    foreach ($createdPkgIds as $pkgid) {
        $mysqli->query("DELETE FROM tbl_package WHERE id = {$pkgid}");
    }
    $mysqli->query("DELETE FROM tbl_api_rate_limits WHERE bucket = 'client_error'");

    if (is_resource($proc)) {
        proc_terminate($proc);
        foreach ($pipes as $pipe) {
            if (is_resource($pipe)) {
                fclose($pipe);
            }
        }
        proc_close($proc);
    }
    $mysqli->close();
}

echo "\nResults: {$passed} passed, {$failed} failed.\n";
exit($failed > 0 ? 1 : 0);
