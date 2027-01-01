<?php
/**
 * LoveCloud Password Hashing, Legacy Migration & Auth Security Regression Suite
 *
 * Covers:
 * 1. Pure unit tests for UserAuth & UserSafety password validation, hashing,
 *    classification, malformed/unsupported hash rejection, and rehash detection.
 * 2. Local MySQL DB tests for conditional upgrade concurrency guard (`WHERE BINARY password = ?`)
 *    and failed-auth non-mutation.
 * 3. Live local HTTP E2E tests (against ephemeral `php -S` + local `gomeet_dev` DB) for:
 *    - reg_user.php (hashes password with PASSWORD_DEFAULT, never exposes password/hash)
 *    - user_login.php (hashed login, wrong password rejection, legacy plaintext auto-upgrade,
 *      outdated-cost rehash upgrade, blocked-user non-mutation, no password/hash leakage)
 *    - session_check.php & logout.php (session lifecycle remains intact)
 *    - forget_password.php (hashes reset password, revokes prior sessions, old password rejected)
 *
 * Run: php test/security/php_password_auth_test.php
 * NOTE: Targets ONLY local dev DB (`gomeet_dev` on 127.0.0.1:3308). Never touches production.
 */

$root = dirname(__DIR__, 2);
require_once $root . '/admin_panel/inc/UserAuth.php';
require_once $root . '/admin_panel/inc/UserSafety.php';
require_once $root . '/admin_panel/inc/SessionAuth.php';
require_once $root . '/admin_panel/inc/OtpAuth.php';

$passed = 0;
$failed = 0;

function pw_assert($cond, $label)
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

echo "=== 1. Password Validation, Hashing & Format Classification (Unit) ===\n";

pw_assert(lc_validate_new_password('') !== null, 'Rejects empty password');
pw_assert(lc_validate_new_password('12345') !== null, 'Rejects password shorter than 6 chars');
pw_assert(lc_validate_new_password(str_repeat('a', 129)) !== null, 'Rejects password longer than 128 chars');
pw_assert(lc_validate_new_password("abc\0def") !== null, 'Rejects password containing NUL byte');
pw_assert(lc_validate_new_password('S3cur3<Pass>!') === null, 'Accepts strong password with special chars (<, >)');

$freshHash = lc_hash_user_password('S3cur3<Pass>!');
pw_assert(is_string($freshHash) && $freshHash !== 'S3cur3<Pass>!', 'lc_hash_user_password never returns plaintext');
pw_assert(!empty(password_get_info($freshHash)['algo']), 'lc_hash_user_password produces valid password_hash() digest');
pw_assert(lc_classify_stored_password($freshHash) === 'hashed', 'Classifies valid PASSWORD_DEFAULT hash as hashed');

$okHashed = lc_verify_user_password_detailed($freshHash, 'S3cur3<Pass>!');
pw_assert($okHashed['verified'] === true && $okHashed['needs_upgrade'] === false && $okHashed['format'] === 'hashed', 'Valid hashed password verifies cleanly without unnecessary rehash');

$badHashed = lc_verify_user_password_detailed($freshHash, 'WrongPassword!');
pw_assert($badHashed['verified'] === false && $badHashed['needs_upgrade'] === false, 'Wrong password against hash is rejected');

// Low-cost bcrypt triggers password_needs_rehash()
$lowCostHash = password_hash('OldCostPass99', PASSWORD_BCRYPT, array('cost' => 4));
$rehashCheck = lc_verify_user_password_detailed($lowCostHash, 'OldCostPass99');
pw_assert($rehashCheck['verified'] === true && $rehashCheck['needs_upgrade'] === true, 'Valid low-cost bcrypt flags needs_upgrade=true via password_needs_rehash()');

// Legacy plaintext verification flags needs_upgrade=true
$legacyOk = lc_verify_user_password_detailed('LegacyPass123', 'LegacyPass123');
pw_assert($legacyOk['verified'] === true && $legacyOk['needs_upgrade'] === true && $legacyOk['format'] === 'legacy_plaintext', 'Legacy plaintext password verifies and flags needs_upgrade=true');

$legacyBad = lc_verify_user_password_detailed('LegacyPass123', 'WrongLegacy');
pw_assert($legacyBad['verified'] === false && $legacyBad['needs_upgrade'] === false, 'Wrong password against legacy plaintext is rejected');

// Malformed / truncated / unsupported hash formats MUST fail closed (never match literal string)
$malformedCases = array(
    '$2y$10$truncatedbcryptstring',
    '$2y$99$abcdefghijklmnopqrstuvABCDEFGHIJKLMNOPQRSTUVWXYZ01234',
    '$1$legacyMd5$1234567890abcdef',
    '$5$rounds=5000$salt$hashvalue',
    '$6$rounds=5000$salt$hashvalue',
    '$P$B1234567890abcdefghijklmnop',
    '$argon2id$broken',
    "bad\0stored",
    '',
    '   ',
);
foreach ($malformedCases as $idx => $badStored) {
    $res = lc_verify_user_password_detailed($badStored, $badStored === '' ? 'anything' : $badStored);
    pw_assert($res['verified'] === false && $res['needs_upgrade'] === false, "Malformed/unsupported stored format #{$idx} rejected safely (no plaintext fallback)");
    pw_assert(lc_safety_verify_password($badStored, $badStored === '' ? 'anything' : $badStored) === false, "UserSafety rejects malformed stored format #{$idx}");
}

// Client payload sanitization never leaks password or hash
$sanitized = lc_sanitize_user_for_client(array('id' => 999, 'name' => 'Test', 'password' => $freshHash));
pw_assert(!array_key_exists('password', $sanitized) && $sanitized['has_password'] === true, 'lc_sanitize_user_for_client strips password hash and sets has_password=true');

echo "\n=== 2. Local DB & HTTP E2E Password Auth + Legacy Migration Tests ===\n";

$dbHost = getenv('DB_HOST') ?: '127.0.0.1';
$dbUser = getenv('DB_USER') ?: 'root';
$dbPass = getenv('DB_PASS');
if ($dbPass === false) {
    $dbPass = 'Sabc@123';
}
$dbName = getenv('DB_NAME') ?: 'gomeet_dev';
$dbPort = (int)(getenv('DB_PORT') ?: 3308);

// Safety guard: refuse to run against anything other than local dev database
if (!in_array($dbHost, array('127.0.0.1', 'localhost'), true) || $dbName !== 'gomeet_dev') {
    fwrite(STDERR, "Refusing to run DB tests against non-dev host/db ({$dbHost}/{$dbName}).\n");
    exit(1);
}

$db = @new mysqli($dbHost, $dbUser, $dbPass, $dbName, $dbPort);
if ($db->connect_errno) {
    echo "  [FAIL] Local dev MySQL ({$dbHost}:{$dbPort}/{$dbName}) unavailable: {$db->connect_error}\n";
    $failed++;
    echo "\nSummary: {$passed} passed, {$failed} failed.\n";
    exit(1);
}
$db->set_charset('utf8mb4');

// Pass local dev DB credentials explicitly to the ephemeral child PHP server
putenv('DB_HOST=' . $dbHost);
putenv('DB_USER=' . $dbUser);
putenv('DB_PASS=' . $dbPass);
putenv('DB_NAME=' . $dbName);
putenv('DB_PORT=' . $dbPort);

$createdUserIds = array();
$createdMediaFiles = array();
$serverProc = null;

/**
 * Helper to issue JSON HTTP POST requests to the ephemeral local PHP server.
 */
function pw_http_json($url, $payload, $bearerToken = null)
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

/**
 * Helper to issue multipart/form-data HTTP POST for reg_user.php with a valid 1x1 PNG live_selfie.
 */
function pw_http_multipart($url, $fields, $pngBytes)
{
    $boundary = '----LcPwTestBoundary' . bin2hex(random_bytes(8));
    $body = '';
    foreach ($fields as $k => $v) {
        $body .= "--{$boundary}\r\n";
        $body .= "Content-Disposition: form-data; name=\"{$k}\"\r\n\r\n";
        $body .= "{$v}\r\n";
    }
    $body .= "--{$boundary}\r\n";
    $body .= "Content-Disposition: form-data; name=\"live_selfie\"; filename=\"selfie.png\"\r\n";
    $body .= "Content-Type: image/png\r\n\r\n";
    $body .= $pngBytes . "\r\n";
    $body .= "--{$boundary}--\r\n";

    $ctx = stream_context_create(array(
        'http' => array(
            'method' => 'POST',
            'header' => "Content-Type: multipart/form-data; boundary={$boundary}\r\n",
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

/** Creates an already-verified OTP token in local dev DB when otp_auth = Yes. */
function pw_seed_verified_otp_token($db, $e164, $purpose, &$createdOtpIds)
{
    lc_ensure_otp_table($db);
    $rawToken = bin2hex(random_bytes(32));
    $tokenHash = lc_otp_hash_token($rawToken);
    $stmt = lc_statement(
        $db,
        "INSERT INTO tbl_otp_verifications
         (phone_e164, purpose, provider, otp_hash, verification_token_hash, attempts, expires_at, verified_at, ip_address)
         VALUES (?, ?, 'firebase', NULL, ?, 0, DATE_ADD(NOW(), INTERVAL 600 SECOND), NOW(), '127.0.0.1')",
        'sss',
        array($e164, $purpose, $tokenHash)
    );
    $createdOtpIds[] = (int)$stmt->insert_id;
    $stmt->close();
    return $rawToken;
}

$createdOtpIds = array();

try {
    // 2A. Start ephemeral local PHP HTTP server pointing at admin_panel/
    $port = random_int(18100, 18999);
    $baseUrl = "http://127.0.0.1:{$port}/api";
    $cmd = sprintf('php -S 127.0.0.1:%d -t %s', $port, escapeshellarg($root . DIRECTORY_SEPARATOR . 'admin_panel'));
    $descriptors = array(
        0 => array('pipe', 'r'),
        1 => array('pipe', 'w'),
        2 => array('pipe', 'w'),
    );
    $serverProc = proc_open($cmd, $descriptors, $pipes);
    pw_assert(is_resource($serverProc), 'Started ephemeral local PHP API server');

    // Wait for server socket to listen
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
    pw_assert($ready, "Local PHP server listening on 127.0.0.1:{$port}");

    $setRow = lc_row($db, 'SELECT * FROM tbl_setting LIMIT 1') ?: array();
    $otpRequired = lc_otp_is_required($setRow);

    // 2B. Test reg_user.php stores secure PASSWORD_DEFAULT hash and NEVER returns password/hash
    $randSuffix = (string)random_int(1000000, 9999999);
    $regMobile = '991' . $randSuffix;
    $regEmail = "pw_reg_{$randSuffix}@example.test";
    $regPass = 'Reg<Secur3>Pass!';
    $png1x1 = base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=');

    $regFields = array(
        'name' => 'Password Audit User',
        'email' => $regEmail,
        'mobile' => $regMobile,
        'ccode' => '+91',
        'password' => $regPass,
        'birth_date' => '1998-05-15',
        'gender' => 'MALE',
        'search_preference' => 'BOTH',
        'radius_search' => '50',
        'relation_goal' => '1',
        'profile_bio' => 'Automated security test account',
        'interest' => '1',
        'language' => '1',
        'religion' => '1',
        'size' => '0',
    );
    if ($otpRequired) {
        $regFields['otp_token'] = pw_seed_verified_otp_token($db, '+91' . $regMobile, 'register', $createdOtpIds);
    }

    $regResp = pw_http_multipart("{$baseUrl}/reg_user.php", $regFields, $png1x1);
    pw_assert($regResp['status'] === 200 && ($regResp['json']['Result'] ?? '') === 'true', 'reg_user.php succeeds for new registration');
    $regUid = (int)($regResp['json']['UserLogin']['id'] ?? 0);
    if ($regUid > 0) {
        $createdUserIds[] = $regUid;
    }
    pw_assert($regUid > 0, 'reg_user.php returned newly created user id');
    pw_assert(!array_key_exists('password', $regResp['json']['UserLogin'] ?? array()), 'reg_user.php response omits password field');
    pw_assert(strpos($regResp['raw'], $regPass) === false && strpos($regResp['raw'], '$2y$') === false && strpos($regResp['raw'], '$argon2') === false, 'reg_user.php response never leaks plaintext password or hash');

    $dbRegRow = lc_row($db, 'SELECT password, identity_picture, profile_pic FROM tbl_user WHERE id = ?', 'i', array($regUid));
    if (!empty($dbRegRow['identity_picture'])) {
        $createdMediaFiles[] = $dbRegRow['identity_picture'];
    }
    $storedRegPw = (string)($dbRegRow['password'] ?? '');
    pw_assert($storedRegPw !== $regPass && !empty(password_get_info($storedRegPw)['algo']), 'reg_user.php stored a valid password_hash() digest in tbl_user.password (not plaintext)');
    pw_assert(password_verify($regPass, $storedRegPw), 'Stored reg_user.php hash verifies against submitted raw password');

    // 2C. Authenticate registered hashed account (valid + invalid)
    $loginOk = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $regMobile, 'password' => $regPass, 'ccode' => '+91'));
    pw_assert($loginOk['status'] === 200 && ($loginOk['json']['Result'] ?? '') === 'true' && !empty($loginOk['json']['auth_token']), 'user_login.php authenticates newly registered hashed account');
    pw_assert(!array_key_exists('password', $loginOk['json']['UserLogin'] ?? array()) && strpos($loginOk['raw'], '$2y$') === false, 'user_login.php response never exposes password or hash');

    $loginWrong = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $regMobile, 'password' => 'DefinitelyWrong!', 'ccode' => '+91'));
    pw_assert($loginWrong['status'] === 401 && ($loginWrong['json']['Result'] ?? '') === 'false', 'user_login.php rejects wrong password with 401');

    // Verify stored hash was NOT altered on failed auth
    $afterWrongRow = lc_row($db, 'SELECT password FROM tbl_user WHERE id = ?', 'i', array($regUid));
    pw_assert($afterWrongRow['password'] === $storedRegPw, 'Failed login never modifies stored hashed password');

    // 2D. Test legacy plaintext account: failed login does NOT upgrade, successful login DOES upgrade!
    $legacyMobile = '992' . $randSuffix;
    $legacyEmail = "pw_legacy_{$randSuffix}@example.test";
    $legacyPlain = 'OldPlainPass99';
    $legacyCode = (int)lc_generate_unique_referral_code($db);
    $insLegacy = lc_statement(
        $db,
        "INSERT INTO tbl_user (name, email, mobile, rdate, password, ccode, wallet, code, gender, lats, longs, birth_date, search_preference, radius_search, relation_goal, interest, language, religion, other_pic, profile_pic, profile_bio, status)
         VALUES ('Legacy User', ?, ?, NOW(), ?, '+91', 0, ?, 'MALE', '', '', '1997-01-01', 'BOTH', '50', 1, '1', '1', 1, '', '', '', 1)",
        'sssi',
        array($legacyEmail, $legacyMobile, $legacyPlain, $legacyCode)
    );
    $legacyUid = (int)$insLegacy->insert_id;
    $insLegacy->close();
    $createdUserIds[] = $legacyUid;

    // Failed login against legacy plaintext MUST fail and leave DB untouched
    $legacyFail = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $legacyMobile, 'password' => 'WrongAttempt', 'ccode' => '+91'));
    pw_assert($legacyFail['status'] === 401, 'Legacy plaintext account rejects incorrect password');
    $legacyAfterFail = lc_row($db, 'SELECT password FROM tbl_user WHERE id = ?', 'i', array($legacyUid));
    pw_assert($legacyAfterFail['password'] === $legacyPlain, 'Failed authentication never upgrades or modifies legacy plaintext password');

    // Successful login against legacy plaintext MUST authenticate AND upgrade DB to PASSWORD_DEFAULT hash
    $legacyLogin = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $legacyMobile, 'password' => $legacyPlain, 'ccode' => '+91'));
    pw_assert($legacyLogin['status'] === 200 && !empty($legacyLogin['json']['auth_token']), 'Legacy plaintext account authenticates with correct password');
    pw_assert(!array_key_exists('password', $legacyLogin['json']['UserLogin'] ?? array()) && strpos($legacyLogin['raw'], $legacyPlain) === false, 'Legacy login response never exposes plaintext or hash');

    $legacyAfterOk = lc_row($db, 'SELECT password FROM tbl_user WHERE id = ?', 'i', array($legacyUid));
    $upgradedHash = (string)($legacyAfterOk['password'] ?? '');
    pw_assert($upgradedHash !== $legacyPlain && !empty(password_get_info($upgradedHash)['algo']) && password_verify($legacyPlain, $upgradedHash), 'Legacy plaintext password automatically upgraded to secure hash after successful login');

    // Second login with upgraded hash continues to work cleanly
    $legacyLogin2 = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $legacyMobile, 'password' => $legacyPlain, 'ccode' => '+91'));
    pw_assert($legacyLogin2['status'] === 200 && !empty($legacyLogin2['json']['auth_token']), 'Subsequent login after automatic upgrade succeeds using password_verify()');

    // 2E. Test conditional update concurrency guard: never overwrites a newer password
    $newerHash = lc_hash_user_password('ConcurrentlyResetPass#1');
    $updNewer = lc_statement($db, 'UPDATE tbl_user SET password = ? WHERE id = ?', 'si', array($newerHash, $legacyUid));
    $updNewer->close();
    $overwrote = lc_upgrade_user_password_if_needed($db, $legacyUid, $legacyPlain, $legacyPlain);
    pw_assert($overwrote === false, 'Conditional upgrade refuses to overwrite password when stored value changed concurrently');
    $afterRace = lc_row($db, 'SELECT password FROM tbl_user WHERE id = ?', 'i', array($legacyUid));
    pw_assert($afterRace['password'] === $newerHash, 'Newer concurrent password preserved intact after stale upgrade attempt');

    // 2F. Test password_needs_rehash() automatic upgrade on low-cost bcrypt login
    $weakCostHash = password_hash('RehashMe123!', PASSWORD_BCRYPT, array('cost' => 4));
    $setWeak = lc_statement($db, 'UPDATE tbl_user SET password = ? WHERE id = ?', 'si', array($weakCostHash, $legacyUid));
    $setWeak->close();
    $rehashLogin = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $legacyMobile, 'password' => 'RehashMe123!', 'ccode' => '+91'));
    pw_assert($rehashLogin['status'] === 200, 'Low-cost bcrypt account authenticates cleanly');
    $afterRehash = lc_row($db, 'SELECT password FROM tbl_user WHERE id = ?', 'i', array($legacyUid));
    pw_assert($afterRehash['password'] !== $weakCostHash && !password_needs_rehash($afterRehash['password'], PASSWORD_DEFAULT) && password_verify('RehashMe123!', $afterRehash['password']), 'Low-cost bcrypt hash automatically rehashed to PASSWORD_DEFAULT on login');

    // 2G. Test session management & password reset (forget_password.php) end-to-end
    $activeToken = (string)$rehashLogin['json']['auth_token'];
    $sessCheck1 = pw_http_json("{$baseUrl}/session_check.php", array(), $activeToken);
    pw_assert($sessCheck1['status'] === 200 && ($sessCheck1['json']['Result'] ?? '') === 'true' && !array_key_exists('password', $sessCheck1['json']['UserLogin'] ?? array()), 'session_check.php accepts active Bearer token and strips password');

    $resetPass = 'ResetNew<Pass>2027!';
    $resetPayload = array(
        'mobile' => $legacyMobile,
        'ccode' => '+91',
        'password' => $resetPass,
        'otp_token' => pw_seed_verified_otp_token($db, '+91' . $legacyMobile, 'forgot_password', $createdOtpIds),
    );
    $resetResp = pw_http_json("{$baseUrl}/forget_password.php", $resetPayload);
    pw_assert($resetResp['status'] === 200 && ($resetResp['json']['Result'] ?? '') === 'true', 'forget_password.php succeeds and updates password');

    $afterResetRow = lc_row($db, 'SELECT password FROM tbl_user WHERE id = ?', 'i', array($legacyUid));
    pw_assert($afterResetRow['password'] !== $resetPass && !empty(password_get_info($afterResetRow['password'])['algo']) && password_verify($resetPass, $afterResetRow['password']), 'forget_password.php stores PASSWORD_DEFAULT hash');

    // Prior session token MUST be revoked after password reset
    $sessCheckAfterReset = pw_http_json("{$baseUrl}/session_check.php", array(), $activeToken);
    pw_assert($sessCheckAfterReset['status'] === 401, 'forget_password.php revokes all existing sessions');

    // Old password rejected, new password accepted, logout revokes new session
    $oldPwFail = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $legacyMobile, 'password' => 'RehashMe123!', 'ccode' => '+91'));
    pw_assert($oldPwFail['status'] === 401, 'Old password rejected after password reset');

    $newPwOk = pw_http_json("{$baseUrl}/user_login.php", array('mobile' => $legacyMobile, 'password' => $resetPass, 'ccode' => '+91'));
    pw_assert($newPwOk['status'] === 200 && !empty($newPwOk['json']['auth_token']), 'New reset password authenticates cleanly');

    $newToken = (string)$newPwOk['json']['auth_token'];
    $logoutResp = pw_http_json("{$baseUrl}/logout.php", array(), $newToken);
    pw_assert($logoutResp['status'] === 200, 'logout.php revokes active session');
    $sessAfterLogout = pw_http_json("{$baseUrl}/session_check.php", array(), $newToken);
    pw_assert($sessAfterLogout['status'] === 401, 'Session token rejected after logout');
} finally {
    if (is_resource($serverProc)) {
        @proc_terminate($serverProc);
        @proc_close($serverProc);
    }
    foreach ($createdOtpIds as $oid) {
        @$db->query("DELETE FROM tbl_otp_verifications WHERE id = " . (int)$oid);
    }
    foreach ($createdUserIds as $cid) {
        @$db->query("DELETE FROM tbl_user_sessions WHERE uid = " . (int)$cid);
        @$db->query("DELETE FROM tbl_user WHERE id = " . (int)$cid);
    }
    foreach ($createdMediaFiles as $relPath) {
        $abs = $root . DIRECTORY_SEPARATOR . 'admin_panel' . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $relPath);
        if (is_file($abs)) {
            @unlink($abs);
        }
    }
    $db->close();
}

echo "\nSummary: {$passed} passed, {$failed} failed.\n";
exit($failed > 0 ? 1 : 0);
