<?php
/**
 * LoveCloud P0-03 to P0-09 Security Regression Test Suite
 *
 * Tests against local dev MySQL (`gomeet_dev` on 127.0.0.1:3308) and an
 * ephemeral local `php -S` HTTP server — NEVER touches production.
 *
 * Verifies:
 * - P0-03: forget_password.php fails closed without valid otp_token (401 OTP_REQUIRED)
 * - P0-04: giftbuy.php rejects unknown gift items (422 INVALID_GIFT) & ignores client coin=0
 * - P0-05: paymentgateway.php strips secret attributes (preserves only public Razorpay key_id)
 * - P0-06: chat_media_file.php enforces Bearer/HMAC auth (401 unauth, 403 cross-room/tampered/expired, 200 member/signed)
 * - P0-07: notify_call_whatsapp.php rejects GET (405), rejects non-matches (403), never exposes phone number
 * - P0-09: db_test.php & firebase_accesstoken.dart removed, .htaccess hardened, Connection/TotpMfa/ChatMedia fail closed in prod
 *
 * Run: php test/security/php_p0_security_fixes_test.php
 */

$root = dirname(__DIR__, 2);
require_once $root . '/admin_panel/inc/UserAuth.php';
require_once $root . '/admin_panel/inc/SessionAuth.php';
require_once $root . '/admin_panel/inc/ChatMedia.php';
require_once $root . '/admin_panel/inc/TotpMfa.php';

$passed = 0;
$failed = 0;

function p0_assert($cond, $label)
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

echo "=== 1. P0-09: Debug/Secret Hygiene & Fail-Closed Production Guards ===\n";

p0_assert(!file_exists($root . '/admin_panel/inc/db_test.php'), 'admin_panel/inc/db_test.php deleted');
p0_assert(!file_exists($root . '/lib/firebase_accesstoken.dart'), 'lib/firebase_accesstoken.dart deleted');

$connSrc = file_get_contents($root . '/admin_panel/inc/Connection.php');
p0_assert(strpos($connSrc, 'Sabc@123') === false, 'Connection.php has no hardcoded DB fallback password');

$rootHtaccess = file_get_contents($root . '/admin_panel/.htaccess');
p0_assert(strpos($rootHtaccess, '|json)') !== false, 'admin_panel/.htaccess blocks direct .json file downloads');

$imgHtaccess = file_get_contents($root . '/admin_panel/images/.htaccess');
p0_assert(strpos($imgHtaccess, 'php_flag engine off') !== false && strpos($imgHtaccess, 'chat_media/') !== false && strpos($imgHtaccess, 'profile/id_') !== false, 'admin_panel/images/.htaccess disables PHP execution and blocks chat_media/ & KYC id_ files');

$corsSrc = file_get_contents($root . '/admin_panel/api/_cors.php');
p0_assert(strpos($corsSrc, 'Access-Control-Allow-Credentials') === false && strpos($corsSrc, 'X-Request-Id') !== false, '_cors.php removes invalid ACAO:*+ACAC:true and allows X-Request-Id');

// Verify TotpMfa and ChatMedia fail closed when LOVECLOUD_ENV=production without keys
$prevEnv = getenv('LOVECLOUD_ENV');
$prevMfa = getenv('LOVECLOUD_MFA_KEY');
$prevMedia = getenv('LOVECLOUD_MEDIA_SIGNING_SECRET');
putenv('LOVECLOUD_ENV=production');
putenv('LOVECLOUD_MFA_KEY=');
putenv('LOVECLOUD_MEDIA_SIGNING_SECRET=');

$mfaThrew = false;
try {
    lc_mfa_encryption_key();
} catch (RuntimeException $e) {
    $mfaThrew = true;
}
p0_assert($mfaThrew, 'TotpMfa fails closed in production when LOVECLOUD_MFA_KEY is unset');
p0_assert(lc_chat_media_signing_secret() === '', 'ChatMedia signing secret fails closed in production when secrets are unset');

// Restore env
putenv($prevEnv === false ? 'LOVECLOUD_ENV' : 'LOVECLOUD_ENV=' . $prevEnv);
putenv($prevMfa === false ? 'LOVECLOUD_MFA_KEY' : 'LOVECLOUD_MFA_KEY=' . $prevMfa);
putenv($prevMedia === false ? 'LOVECLOUD_MEDIA_SIGNING_SECRET' : 'LOVECLOUD_MEDIA_SIGNING_SECRET=' . $prevMedia);

echo "\n=== 2. P0-03 to P0-07: Live Local HTTP E2E Security Tests ===\n";

$dbHost = getenv('DB_HOST') ?: '127.0.0.1';
$dbUser = getenv('DB_USER') ?: 'root';
$dbPass = getenv('DB_PASS');
if ($dbPass === false) {
    $dbPass = 'Sabc@123';
}
$dbName = getenv('DB_NAME') ?: 'gomeet_dev';
$dbPort = (int)(getenv('DB_PORT') ?: 3308);

if (!in_array($dbHost, array('127.0.0.1', 'localhost'), true) || $dbName !== 'gomeet_dev') {
    fwrite(STDERR, "Refusing to run against non-dev host/db.\n");
    exit(1);
}

$db = @new mysqli($dbHost, $dbUser, $dbPass, $dbName, $dbPort);
if ($db->connect_errno) {
    echo "  [FAIL] Local dev MySQL unavailable: {$db->connect_error}\n";
    exit(1);
}
$db->set_charset('utf8mb4');

putenv('DB_HOST=' . $dbHost);
putenv('DB_USER=' . $dbUser);
putenv('DB_PASS=' . $dbPass);
putenv('DB_NAME=' . $dbName);
putenv('DB_PORT=' . $dbPort);

function p0_http($method, $url, $payload = null, $bearerToken = null)
{
    $headers = array();
    $content = '';
    if ($payload !== null) {
        $headers[] = "Content-Type: application/json\r\n";
        $content = json_encode($payload);
    }
    if ($bearerToken !== null && $bearerToken !== '') {
        $headers[] = "Authorization: Bearer {$bearerToken}\r\n";
    }
    $ctx = stream_context_create(array(
        'http' => array(
            'method' => $method,
            'header' => implode('', $headers),
            'content' => $content,
            'ignore_errors' => true,
            'timeout' => 10,
        ),
    ));
    $raw = @file_get_contents($url, false, $ctx);
    $status = 0;
    if (isset($http_response_header) && is_array($http_response_header)) {
        foreach ($http_response_header as $hdr) {
            if (preg_match('/^HTTP\/\S+\s+(\d{3})/', $hdr, $m)) {
                $status = (int)$m[1];
            }
        }
    }
    $decoded = is_string($raw) ? json_decode($raw, true) : null;
    return array('status' => $status, 'raw' => (string)$raw, 'json' => is_array($decoded) ? $decoded : array());
}

$createdUserIds = array();
$createdMediaPaths = array();
$createdGiftId = null;
$createdPaymentIds = array();
$serverProc = null;

try {
    $port = random_int(19000, 19899);
    $baseUrl = "http://127.0.0.1:{$port}/api";
    $cmd = sprintf('php -S 127.0.0.1:%d -t %s', $port, escapeshellarg($root . DIRECTORY_SEPARATOR . 'admin_panel'));
    $serverProc = proc_open($cmd, array(0 => array('pipe', 'r'), 1 => array('pipe', 'w'), 2 => array('pipe', 'w')), $pipes);
    p0_assert(is_resource($serverProc), 'Started ephemeral local PHP server for P0 E2E');

    $ready = false;
    for ($i = 0; $i < 30; $i++) {
        $fp = @fsockopen('127.0.0.1', $port, $errno, $errstr, 0.2);
        if ($fp) {
            fclose($fp);
            $ready = true;
            break;
        }
        usleep(100000);
    }
    p0_assert($ready, "Ephemeral PHP server listening on 127.0.0.1:{$port}");

    // Seed 3 synthetic users: A (sender/caller), B (target), C (uninvolved 3rd party)
    $rand = (string)random_int(100000, 999999);
    $seedUser = function ($label, $mobile, $coins) use ($db, &$createdUserIds, $rand) {
        $code = (int)lc_generate_unique_referral_code($db);
        $hash = lc_hash_user_password('TestPass#2027');
        $email = "p0_{$label}_{$rand}@example.test";
        $st = lc_statement(
            $db,
            "INSERT INTO tbl_user (name, email, mobile, rdate, password, ccode, wallet, coin, code, gender, lats, longs, birth_date, search_preference, radius_search, relation_goal, interest, language, religion, other_pic, profile_pic, profile_bio, status)
             VALUES (?, ?, ?, NOW(), ?, '+91', 0, ?, ?, 'MALE', '', '', '1996-06-01', 'BOTH', '50', 1, '1', '1', 1, '', '', '', 1)",
            'ssssii',
            array("User {$label}", $email, $mobile, $hash, $coins, $code)
        );
        $uid = (int)$st->insert_id;
        $st->close();
        $createdUserIds[] = $uid;
        return $uid;
    };

    $mobA = '9811' . $rand;
    $mobB = '9822' . $rand;
    $mobC = '9833' . $rand;
    $uidA = $seedUser('A', $mobA, 100);
    $uidB = $seedUser('B', $mobB, 10);
    $uidC = $seedUser('C', $mobC, 50);

    $tokA = lc_issue_session_token($db, $uidA)['token'];
    $tokB = lc_issue_session_token($db, $uidB)['token'];
    $tokC = lc_issue_session_token($db, $uidC)['token'];

    // --- P0-03: forget_password.php fails closed without OTP ---
    $fpNoOtp = p0_http('POST', "{$baseUrl}/forget_password.php", array(
        'mobile' => $mobA,
        'ccode' => '+91',
        'password' => 'AttackerPass123!',
    ));
    p0_assert($fpNoOtp['status'] === 401 && ($fpNoOtp['json']['code'] ?? '') === 'OTP_REQUIRED', 'P0-03: forget_password.php rejects missing otp_token with 401 OTP_REQUIRED');

    $fpBadOtp = p0_http('POST', "{$baseUrl}/forget_password.php", array(
        'mobile' => $mobA,
        'ccode' => '+91',
        'password' => 'AttackerPass123!',
        'otp_token' => str_repeat('a', 64),
    ));
    p0_assert($fpBadOtp['status'] === 401 && ($fpBadOtp['json']['code'] ?? '') === 'OTP_REQUIRED', 'P0-03: forget_password.php rejects forged otp_token with 401 OTP_REQUIRED');

    $fpUnknownMob = p0_http('POST', "{$baseUrl}/forget_password.php", array(
        'mobile' => '9999999999',
        'ccode' => '+91',
        'password' => 'AttackerPass123!',
    ));
    p0_assert($fpUnknownMob['status'] === 401 && ($fpUnknownMob['json']['code'] ?? '') === 'OTP_REQUIRED', 'P0-03: forget_password.php returns 401 OTP_REQUIRED for unregistered mobile (no user enumeration)');

    // --- P0-04: giftbuy.php rejects unknown gifts & ignores client coin=0 ---
    $testGiftImg = "images/gift/p0_test_rose_{$rand}.png";
    $gSt = lc_statement($db, 'INSERT INTO tbl_gift (img, price, status) VALUES (?, 25, 1)', 's', array($testGiftImg));
    $createdGiftId = (int)$gSt->insert_id;
    $gSt->close();

    // Exploit attempt: real paid gift + bogus image + coin=0
    $giftExploit = p0_http('POST', "{$baseUrl}/giftbuy.php", array(
        'sender_id' => $uidA,
        'receiver_id' => $uidB,
        'gift_img' => $testGiftImg . ',images/gift/nonexistent_bogus.png',
        'coin' => 0,
    ), $tokA);
    p0_assert($giftExploit['status'] === 422 && ($giftExploit['json']['code'] ?? '') === 'INVALID_GIFT', 'P0-04: giftbuy.php rejects mixed valid+unknown gift_img with 422 INVALID_GIFT');
    $coinsAAfterExploit = (int)(lc_row($db, 'SELECT coin FROM tbl_user WHERE id = ?', 'i', array($uidA))['coin'] ?? -1);
    p0_assert($coinsAAfterExploit === 100, 'P0-04: sender coins untouched after rejected gift exploit');

    // Legitimate gift where client lies coin=0 -> server MUST charge authoritative 25 coins
    $giftTamperPrice = p0_http('POST', "{$baseUrl}/giftbuy.php", array(
        'sender_id' => $uidA,
        'receiver_id' => $uidB,
        'gift_img' => $testGiftImg,
        'coin' => 0,
    ), $tokA);
    p0_assert($giftTamperPrice['status'] === 200 && ($giftTamperPrice['json']['Result'] ?? '') === 'true', 'P0-04: valid catalog gift succeeds');
    $coinsAAfterBuy = (int)(lc_row($db, 'SELECT coin FROM tbl_user WHERE id = ?', 'i', array($uidA))['coin'] ?? -1);
    $coinsBAfterBuy = (int)(lc_row($db, 'SELECT coin FROM tbl_user WHERE id = ?', 'i', array($uidB))['coin'] ?? -1);
    p0_assert($coinsAAfterBuy === 75 && $coinsBAfterBuy === 35, 'P0-04: server charged authoritative 25 coins despite client sending coin=0');

    // --- P0-05: paymentgateway.php strips secrets from attributes ---
    $pRzp = lc_statement(
        $db,
        "INSERT INTO tbl_payment_list (title, img, attributes, status, subtitle, p_show) VALUES ('Razorpay Test P0', 'img.png', 'rzp_test_AbCdEf123456,SUPER_SECRET_RZP_KEY', 1, 'Card/UPI', 1)",
        '',
        array()
    );
    $createdPaymentIds[] = (int)$pRzp->insert_id;
    $pRzp->close();

    $pOther = lc_statement(
        $db,
        "INSERT INTO tbl_payment_list (title, img, attributes, status, subtitle, p_show) VALUES ('Stripe Test P0', 'img.png', 'pk_test_123,sk_live_NEVER_LEAK_ME', 1, 'Stripe', 1)",
        '',
        array()
    );
    $createdPaymentIds[] = (int)$pOther->insert_id;
    $pOther->close();

    $pgResp = p0_http('GET', "{$baseUrl}/paymentgateway.php");
    p0_assert($pgResp['status'] === 200 && ($pgResp['json']['Result'] ?? '') === 'true', 'P0-05: paymentgateway.php returns 200');
    p0_assert(strpos($pgResp['raw'], 'SUPER_SECRET_RZP_KEY') === false && strpos($pgResp['raw'], 'sk_live_NEVER_LEAK_ME') === false, 'P0-05: paymentgateway.php never leaks secret keys in attributes');
    $foundRzpPublicKey = false;
    $stripeAttrsEmpty = false;
    foreach ($pgResp['json']['paymentdata'] ?? array() as $gw) {
        if (($gw['title'] ?? '') === 'Razorpay Test P0' && ($gw['attributes'] ?? '') === 'rzp_test_AbCdEf123456') {
            $foundRzpPublicKey = true;
        }
        if (($gw['title'] ?? '') === 'Stripe Test P0' && ($gw['attributes'] ?? '') === '') {
            $stripeAttrsEmpty = true;
        }
    }
    p0_assert($foundRzpPublicKey, 'P0-05: Razorpay retains validated public key_id while stripping secret');
    p0_assert($stripeAttrsEmpty, 'P0-05: non-Razorpay gateway attributes stripped to empty string');

    // --- P0-06: chat_media_file.php strict auth + HMAC signed URL ---
    $roomId = lc_chat_room_id($uidA, $uidB);
    $samplePng = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');
    $mediaRelPath = lc_save_chat_media($roomId, $samplePng, 'png');
    $createdMediaPaths[] = $mediaRelPath;

    $mediaUnauth = p0_http('GET', "{$baseUrl}/chat_media_file.php?path=" . urlencode($mediaRelPath));
    p0_assert($mediaUnauth['status'] === 401 && ($mediaUnauth['json']['code'] ?? '') === 'AUTH_REQUIRED', 'P0-06: unauthenticated chat_media_file.php request rejected with 401 AUTH_REQUIRED');

    $mediaCrossRoom = p0_http('GET', "{$baseUrl}/chat_media_file.php?path=" . urlencode($mediaRelPath), null, $tokC);
    p0_assert($mediaCrossRoom['status'] === 403 && ($mediaCrossRoom['json']['code'] ?? '') === 'MEDIA_ACCESS_DENIED', 'P0-06: non-member (User C) rejected with 403 MEDIA_ACCESS_DENIED');

    $mediaMember = p0_http('GET', "{$baseUrl}/chat_media_file.php?path=" . urlencode($mediaRelPath), null, $tokA);
    p0_assert($mediaMember['status'] === 200 && $mediaMember['raw'] === $samplePng, 'P0-06: room member (User A) downloads media via Bearer token');

    $signResp = p0_http('GET', "{$baseUrl}/chat_media_file.php?sign=1&path=" . urlencode($mediaRelPath), null, $tokB);
    p0_assert($signResp['status'] === 200 && !empty($signResp['json']['signed_url']), 'P0-06: room member (User B) mints short-lived signed media URL');

    $signedFetch = p0_http('GET', "{$baseUrl}/" . (string)($signResp['json']['signed_url'] ?? ''));
    p0_assert($signedFetch['status'] === 200 && $signedFetch['raw'] === $samplePng, 'P0-06: valid HMAC signed URL serves media without Bearer header');

    $tamperedUrl = str_replace('sig=', 'sig=deadbeef', (string)($signResp['json']['signed_url'] ?? ''));
    $tamperedFetch = p0_http('GET', "{$baseUrl}/" . $tamperedUrl);
    p0_assert($tamperedFetch['status'] === 403 && ($tamperedFetch['json']['code'] ?? '') === 'MEDIA_ACCESS_DENIED', 'P0-06: tampered HMAC signature rejected with 403');

    $expiredFetch = p0_http('GET', "{$baseUrl}/chat_media_file.php?path=" . urlencode($mediaRelPath) . "&u={$uidA}&exp=1000&sig=deadbeef");
    p0_assert($expiredFetch['status'] === 403 && ($expiredFetch['json']['code'] ?? '') === 'MEDIA_ACCESS_DENIED', 'P0-06: expired signed URL rejected with 403');

    // --- P0-07: notify_call_whatsapp.php closes phone PII leak ---
    $waGet = p0_http('GET', "{$baseUrl}/notify_call_whatsapp.php?target_uid={$uidB}", null, $tokA);
    p0_assert($waGet['status'] === 405, 'P0-07: notify_call_whatsapp.php rejects GET with 405');

    $waNoMatch = p0_http('POST', "{$baseUrl}/notify_call_whatsapp.php", array(
        'caller_uid' => $uidA,
        'target_uid' => $uidB,
        'call_type' => 'video',
    ), $tokA);
    p0_assert($waNoMatch['status'] === 403 && ($waNoMatch['json']['code'] ?? '') === 'MATCH_REQUIRED', 'P0-07: non-matched caller rejected with 403 MATCH_REQUIRED');
    p0_assert(strpos($waNoMatch['raw'], $mobB) === false, 'P0-07: rejected response never leaks target phone number');

    // Create mutual LIKE between A and B
    $l1 = lc_statement($db, "INSERT INTO tbl_action (uid, profile_id, action) VALUES (?, ?, 'LIKE')", 'ii', array($uidA, $uidB));
    $l1->close();
    $l2 = lc_statement($db, "INSERT INTO tbl_action (uid, profile_id, action) VALUES (?, ?, 'LIKE')", 'ii', array($uidB, $uidA));
    $l2->close();

    $waMatched = p0_http('POST', "{$baseUrl}/notify_call_whatsapp.php", array(
        'caller_uid' => $uidA,
        'target_uid' => $uidB,
        'call_type' => 'audio',
    ), $tokA);
    p0_assert($waMatched['status'] === 200 && ($waMatched['json']['Result'] ?? '') === 'true', 'P0-07: mutually matched caller succeeds');
    $waLink = (string)($waMatched['json']['whatsapp_link'] ?? '');
    p0_assert(strpos($waLink, 'https://wa.me/?text=') === 0, 'P0-07: whatsapp_link uses privacy-safe phone-free share URL');
    p0_assert(strpos($waMatched['raw'], $mobB) === false, 'P0-07: matched response NEVER exposes target raw phone number');
} finally {
    if (is_resource($serverProc)) {
        @proc_terminate($serverProc);
        @proc_close($serverProc);
    }
    foreach ($createdUserIds as $cid) {
        @$db->query("DELETE FROM tbl_action WHERE uid = " . (int)$cid . " OR profile_id = " . (int)$cid);
        @$db->query("DELETE FROM gift_collect WHERE sender_id = " . (int)$cid . " OR receiver_id = " . (int)$cid);
        @$db->query("DELETE FROM coin_report WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_notification WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_user_sessions WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_user WHERE id = " . (int)$cid);
    }
    if ($createdGiftId !== null) {
        @$db->query("DELETE FROM tbl_gift WHERE id = " . (int)$createdGiftId);
    }
    foreach ($createdPaymentIds as $pid) {
        @$db->query("DELETE FROM tbl_payment_list WHERE id = " . (int)$pid);
    }
    foreach ($createdMediaPaths as $rel) {
        $abs = $root . DIRECTORY_SEPARATOR . 'admin_panel' . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $rel);
        if (is_file($abs)) {
            @unlink($abs);
        }
    }
    $db->close();
}

echo "\nSummary: {$passed} passed, {$failed} failed.\n";
exit($failed > 0 ? 1 : 0);
