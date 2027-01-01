<?php
/**
 * LoveCloud P1 Broken Core Features & Abuse-Control Regression Suite
 *
 * Tests against local dev MySQL (`gomeet_dev` on 127.0.0.1:3308) and an
 * ephemeral local `php -S` HTTP server — NEVER touches production.
 *
 * Verifies:
 * - P1-01: mfa_setup.php accepts `begin`, mfa_verify.php accepts recovery code in `code`,
 *          mfa_disable.php accepts recovery code.
 * - P1-07: reg_user.php sets is_verify = 1 for new live-selfie signups.
 * - P1-09: edit_profile.php preserves existing lats/longs when omitted;
 *          DiscoveryMatch.php enforces minimum age 18.
 * - P1-08: PushNotifier.php lc_build_webpush_link preserves deep-link query params;
 *          agora_web_helper.js uses ServiceWorkerRegistration.showNotification().
 * - P1-10: OtpAuth lc_otp_client_ip() ignores spoofed X-Forwarded-For by default;
 *          user_login.php rate-limits repeated failed logins with 429;
 *          send_push.php uses server-authoritative sender metadata & rate-limits bursts with 429;
 *          like_dislike.php removes legacy OneSignal cURL block.
 *
 * Run: php test/security/php_p1_fixes_test.php
 */

$root = dirname(__DIR__, 2);
require_once $root . '/admin_panel/inc/UserAuth.php';
require_once $root . '/admin_panel/inc/SessionAuth.php';
require_once $root . '/admin_panel/inc/OtpAuth.php';
require_once $root . '/admin_panel/inc/TotpMfa.php';
require_once $root . '/admin_panel/inc/PushNotifier.php';

$passed = 0;
$failed = 0;

function p1_assert($cond, $label)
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

echo "=== 1. Unit & Static Invariants (P1-08, P1-09, P1-10) ===\n";

$link = lc_build_webpush_link(array(
    'type' => 'video_call',
    'id' => '42',
    'name' => 'Asha',
    'channel_id' => '42_99',
));
p1_assert(
    strpos($link, 'https://lovecloud24.com/app/?') === 0 &&
    strpos($link, 'push_type=video_call') !== false &&
    strpos($link, 'push_uid=42') !== false &&
    strpos($link, 'push_channel=42_99') !== false,
    'P1-08: lc_build_webpush_link appends deep-link query params'
);

$agoraJs = file_get_contents($root . '/web/agora_web_helper.js');
p1_assert(strpos($agoraJs, 'reg.showNotification') !== false, 'P1-08: agora_web_helper.js prefers ServiceWorkerRegistration.showNotification()');

$discSrc = file_get_contents($root . '/admin_panel/inc/DiscoveryMatch.php');
p1_assert(strpos($discSrc, 'max(18, min(120') !== false && strpos($discSrc, 'max(16,') === false, 'P1-09: DiscoveryMatch.php enforces minimum age 18');

$likeSrc = file_get_contents($root . '/admin_panel/api/like_dislike.php');
p1_assert(strpos($likeSrc, 'onesignal.com') === false, 'P1-10: like_dislike.php removed legacy OneSignal cURL block');

$prevProxy = getenv('LOVECLOUD_TRUST_PROXY');
$prevXff = $_SERVER['HTTP_X_FORWARDED_FOR'] ?? null;
$prevRemote = $_SERVER['REMOTE_ADDR'] ?? null;
putenv('LOVECLOUD_TRUST_PROXY=0');
$_SERVER['HTTP_X_FORWARDED_FOR'] = '203.0.113.99';
$_SERVER['REMOTE_ADDR'] = '198.51.100.7';
p1_assert(lc_otp_client_ip() === '198.51.100.7', 'P1-10: lc_otp_client_ip() ignores spoofed X-Forwarded-For by default');
p1_assert(lc_api_client_ip() === '198.51.100.7', 'P1-10: lc_api_client_ip() ignores spoofed X-Forwarded-For by default');
putenv($prevProxy === false ? 'LOVECLOUD_TRUST_PROXY' : 'LOVECLOUD_TRUST_PROXY=' . $prevProxy);
if ($prevXff === null) { unset($_SERVER['HTTP_X_FORWARDED_FOR']); } else { $_SERVER['HTTP_X_FORWARDED_FOR'] = $prevXff; }
if ($prevRemote === null) { unset($_SERVER['REMOTE_ADDR']); } else { $_SERVER['REMOTE_ADDR'] = $prevRemote; }

echo "\n=== 2. Local DB & HTTP E2E Tests (P1-01, P1-07, P1-09, P1-10) ===\n";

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

function p1_http_json($url, $payload, $bearerToken = null)
{
    $headers = array("Content-Type: application/json\r\n");
    if ($bearerToken !== null && $bearerToken !== '') {
        $headers[] = "Authorization: Bearer {$bearerToken}\r\n";
    }
    $ctx = stream_context_create(array(
        'http' => array(
            'method' => 'POST',
            'header' => implode('', $headers),
            'content' => json_encode($payload),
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

function p1_http_multipart($url, $fields, $bearerToken = null, $pngBytes = null)
{
    $boundary = '----LcP1TestBoundary' . bin2hex(random_bytes(8));
    $body = '';
    foreach ($fields as $k => $v) {
        $body .= "--{$boundary}\r\n";
        $body .= "Content-Disposition: form-data; name=\"{$k}\"\r\n\r\n";
        $body .= "{$v}\r\n";
    }
    if ($pngBytes !== null) {
        $body .= "--{$boundary}\r\n";
        $body .= "Content-Disposition: form-data; name=\"live_selfie\"; filename=\"selfie.png\"\r\n";
        $body .= "Content-Type: image/png\r\n\r\n";
        $body .= $pngBytes . "\r\n";
    }
    $body .= "--{$boundary}--\r\n";

    $headers = "Content-Type: multipart/form-data; boundary={$boundary}\r\n";
    if ($bearerToken !== null && $bearerToken !== '') {
        $headers .= "Authorization: Bearer {$bearerToken}\r\n";
    }
    $ctx = stream_context_create(array(
        'http' => array(
            'method' => 'POST',
            'header' => $headers,
            'content' => $body,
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
$createdOtpIds = array();
$createdMediaPaths = array();
$serverProc = null;
$rlCleanupKeys = array();

try {
    $port = random_int(19900, 20400);
    $baseUrl = "http://127.0.0.1:{$port}/api";
    $cmd = sprintf('php -S 127.0.0.1:%d -t %s', $port, escapeshellarg($root . DIRECTORY_SEPARATOR . 'admin_panel'));
    $serverProc = proc_open($cmd, array(0 => array('pipe', 'r'), 1 => array('pipe', 'w'), 2 => array('pipe', 'w')), $pipes);
    p1_assert(is_resource($serverProc), 'Started ephemeral local PHP server for P1 E2E');

    $ready = false;
    for ($i = 0; $i < 30; $i++) {
        $fp = @fsockopen('127.0.0.1', $port, $errno, $errstr, 0.2);
        if ($fp) { fclose($fp); $ready = true; break; }
        usleep(100000);
    }
    p1_assert($ready, "Ephemeral PHP server listening on 127.0.0.1:{$port}");

    $rand = (string)random_int(100000, 999999);
    $mobA = '9711' . $rand;
    $mobB = '9722' . $rand;
    $regMob = '9733' . $rand;
    $png1x1 = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');

    // --- P1-07: reg_user.php sets is_verify = 1 on live selfie signup ---
    lc_ensure_otp_table($db);
    $otpToken = bin2hex(random_bytes(32));
    $oSt = lc_statement(
        $db,
        "INSERT INTO tbl_otp_verifications (phone_e164, purpose, provider, otp_hash, verification_token_hash, attempts, expires_at, verified_at, ip_address)
         VALUES (?, 'register', 'firebase', NULL, ?, 0, DATE_ADD(NOW(), INTERVAL 600 SECOND), NOW(), '127.0.0.1')",
        'ss',
        array('+91' . $regMob, lc_otp_hash_token($otpToken))
    );
    $createdOtpIds[] = (int)$oSt->insert_id;
    $oSt->close();

    $regResp = p1_http_multipart("{$baseUrl}/reg_user.php", array(
        'name' => 'Selfie Queue User',
        'email' => "p1_reg_{$rand}@example.test",
        'mobile' => $regMob,
        'ccode' => '+91',
        'password' => 'StrongPass#2027',
        'birth_date' => '1997-04-12',
        'gender' => 'FEMALE',
        'search_preference' => 'BOTH',
        'radius_search' => '50',
        'relation_goal' => '1',
        'profile_bio' => 'Bio',
        'interest' => '1',
        'language' => '1',
        'religion' => '1',
        'lats' => '18.5204',
        'longs' => '73.8567',
        'size' => '0',
        'otp_token' => $otpToken,
    ), null, $png1x1);
    $regUid = (int)($regResp['json']['UserLogin']['id'] ?? 0);
    if ($regUid > 0) { $createdUserIds[] = $regUid; }
    $regRow = $regUid > 0 ? lc_row($db, 'SELECT is_verify, identity_picture, lats, longs FROM tbl_user WHERE id = ?', 'i', array($regUid)) : null;
    if (!empty($regRow['identity_picture'])) { $createdMediaPaths[] = $regRow['identity_picture']; }
    p1_assert($regResp['status'] === 200 && (int)($regRow['is_verify'] ?? 0) === 1, 'P1-07: reg_user.php sets is_verify = 1 (Pending Review) on live selfie signup');

    $regTok = (string)($regResp['json']['auth_token'] ?? '');

    // --- P1-09: edit_profile.php preserves existing lats/longs when omitted ---
    $editResp = p1_http_multipart("{$baseUrl}/edit_profile.php", array(
        'uid' => (string)$regUid,
        'name' => 'Selfie Queue User Updated',
        'email' => "p1_reg_{$rand}@example.test",
        'mobile' => $regMob,
        'ccode' => '+91',
        'imlist' => (string)($regRow['identity_picture'] ?? ''),
        'size' => '0',
        'lats' => '',
        'longs' => '',
    ), $regTok);
    $afterEdit = lc_row($db, 'SELECT lats, longs FROM tbl_user WHERE id = ?', 'i', array($regUid));
    p1_assert(
        $editResp['status'] === 200 &&
        ($afterEdit['lats'] ?? '') === '18.5204' &&
        ($afterEdit['longs'] ?? '') === '73.8567',
        'P1-09: edit_profile.php preserves existing DB lats/longs when request omits GPS'
    );

    // --- P1-01: mfa_setup begin + mfa_verify recovery code in `code` + mfa_disable recovery code ---
    $mfaBegin = p1_http_json("{$baseUrl}/mfa_setup.php", array('action' => 'begin'), $regTok);
    p1_assert($mfaBegin['status'] === 200 && !empty($mfaBegin['json']['manual_secret']), 'P1-01: mfa_setup.php accepts action=begin');
    $secret = (string)($mfaBegin['json']['manual_secret'] ?? '');
    $validTotp = lc_totp_code_for_step($secret, (int)floor(time() / LC_MFA_PERIOD));
    $mfaConfirm = p1_http_json("{$baseUrl}/mfa_setup.php", array('action' => 'confirm', 'code' => $validTotp), $regTok);
    $recCodes = $mfaConfirm['json']['recovery_codes'] ?? array();
    p1_assert($mfaConfirm['status'] === 200 && count($recCodes) >= 4, 'P1-01: mfa_setup.php confirms enrollment and returns recovery codes');

    // Login triggers MFA challenge; send recovery code inside `code` field (legacy/unified client format)
    $mfaChalResp = p1_http_json("{$baseUrl}/user_login.php", array('mobile' => $regMob, 'password' => 'StrongPass#2027', 'ccode' => '+91'));
    $challengeId = (string)($mfaChalResp['json']['challenge_id'] ?? '');
    p1_assert($mfaChalResp['status'] === 200 && ($mfaChalResp['json']['mfa_required'] ?? false) === true, 'P1-01: login issues MFA challenge');

    $mfaVerifyRec = p1_http_json("{$baseUrl}/mfa_verify.php", array('challenge_id' => $challengeId, 'code' => $recCodes[0]));
    p1_assert($mfaVerifyRec['status'] === 200 && !empty($mfaVerifyRec['json']['auth_token']), 'P1-01: mfa_verify.php accepts recovery code submitted in `code` field');

    $mfaTok = (string)($mfaVerifyRec['json']['auth_token'] ?? '');
    $mfaDisRec = p1_http_json("{$baseUrl}/mfa_disable.php", array('code' => $recCodes[1]), $mfaTok);
    p1_assert($mfaDisRec['status'] === 200 && ($mfaDisRec['json']['mfa_enabled'] ?? true) === false, 'P1-01: mfa_disable.php accepts recovery code to disable 2FA');

    // --- P1-10: user_login.php rate limit (429 after 10 failures) ---
    $rlMob = $mobA;
    $rlCleanupKeys[] = array('bucket' => 'user_login_fail', 'key' => '127.0.0.1|' . strtolower($rlMob));
    $got429 = false;
    for ($i = 0; $i < 11; $i++) {
        $resp = p1_http_json("{$baseUrl}/user_login.php", array('mobile' => $rlMob, 'password' => 'WrongPass!', 'ccode' => '+91'));
        if ($resp['status'] === 429 && ($resp['json']['code'] ?? '') === 'RATE_LIMITED') {
            $got429 = true;
            break;
        }
    }
    p1_assert($got429, 'P1-10: user_login.php returns 429 RATE_LIMITED after repeated failed logins');

    // --- P1-10: send_push.php ignores spoofed sender_name & rate-limits bursts ---
    $bCode = (int)lc_generate_unique_referral_code($db);
    $bHash = lc_hash_user_password('TestPass#2027');
    $bSt = lc_statement(
        $db,
        "INSERT INTO tbl_user (name, email, mobile, rdate, password, ccode, wallet, code, gender, lats, longs, birth_date, search_preference, radius_search, relation_goal, interest, language, religion, other_pic, profile_pic, profile_bio, status)
         VALUES ('Recipient B', ?, ?, NOW(), ?, '+91', 0, ?, 'MALE', '', '', '1995-01-01', 'BOTH', '50', 1, '1', '1', 1, '', '', '', 1)",
        'sssi',
        array("p1_b_{$rand}@example.test", $mobB, $bHash, $bCode)
    );
    $uidB = (int)$bSt->insert_id;
    $bSt->close();
    $createdUserIds[] = $uidB;

    $rlCleanupKeys[] = array('bucket' => 'send_push', 'key' => 'sender_' . $regUid);
    $pushSpoof = p1_http_json("{$baseUrl}/send_push.php", array(
        'uid' => $regUid,
        'receiver_id' => $uidB,
        'type' => 'video_call',
        'sender_name' => 'FAKE SPOOFED ADMIN',
        'title' => 'SPOOFED TITLE',
        'body' => 'Calling now',
    ), $mfaTok);
    p1_assert($pushSpoof['status'] === 200, 'P1-10: send_push.php processes valid call notification');
    $notifRow = lc_row($db, 'SELECT title FROM tbl_notification WHERE uid = ? ORDER BY id DESC LIMIT 1', 'i', array($uidB));
    p1_assert(($notifRow['title'] ?? '') === 'Selfie Queue User Updated', 'P1-10: send_push.php ignores spoofed title/sender_name and uses DB name');

    // Pre-seed 30 recent rate-limit hits so the next request triggers 429 deterministically
    // without issuing 30 slow outbound calls from local php -S.
    for ($i = 0; $i < 30; $i++) {
        lc_rate_limit_record($db, 'send_push', 'sender_' . $regUid);
    }
    $pr = p1_http_json("{$baseUrl}/send_push.php", array(
        'uid' => $regUid,
        'receiver_id' => $uidB,
        'type' => 'message',
        'body' => 'Burst check',
    ), $mfaTok);
    p1_assert($pr['status'] === 429 && ($pr['json']['code'] ?? '') === 'RATE_LIMITED', 'P1-10: send_push.php returns 429 RATE_LIMITED after 30 pushes/min');
} finally {
    if (is_resource($serverProc)) {
        @proc_terminate($serverProc);
        @proc_close($serverProc);
    }
    foreach ($rlCleanupKeys as $rk) {
        lc_rate_limit_clear($db, $rk['bucket'], $rk['key']);
    }
    foreach ($createdOtpIds as $oid) {
        @$db->query("DELETE FROM tbl_otp_verifications WHERE id = " . (int)$oid);
    }
    foreach ($createdUserIds as $cid) {
        @$db->query("DELETE FROM tbl_user_mfa WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_mfa_challenges WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_notification WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_user_sessions WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_user WHERE id = " . (int)$cid);
    }
    foreach ($createdMediaPaths as $rel) {
        $abs = $root . DIRECTORY_SEPARATOR . 'admin_panel' . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $rel);
        if (is_file($abs)) { @unlink($abs); }
    }
    $db->close();
}

echo "\nSummary: {$passed} passed, {$failed} failed.\n";
exit($failed > 0 ? 1 : 0);
