<?php
/**
 * Unified Server-Side Phone / SMS OTP Engine for LoveCloud.
 *
 * Supports all 3 configured providers (`Firebase`, `Msg91`, `Twilio`) with:
 * - Server-side OTP generation & SHA-256-only storage (plaintext OTPs NEVER returned to client).
 * - Server-side Firebase Phone Auth ID-token RS256 verification against Google x509 certs.
 * - Single-use 256-bit `otp_token` issued after verification, bound to `(phone_e164, purpose)`.
 * - Built-in rate limiting (30s resend cooldown, 5 sends/hour/phone, 15 sends/hour/IP) and
 *   brute-force protection (max 5 failed attempts per challenge, 5-minute OTP TTL).
 */
require_once __DIR__ . '/UserAuth.php';

const LC_OTP_TTL_SECONDS = 300;            // 5 minutes to enter OTP
const LC_OTP_TOKEN_TTL_SECONDS = 900;      // 15 minutes to complete register / reset / edit
const LC_OTP_RESEND_COOLDOWN_SECONDS = 30; // 30s resend cooldown per phone + purpose
const LC_OTP_MAX_ATTEMPTS = 5;             // max wrong guesses per OTP challenge
const LC_OTP_MAX_SENDS_PHONE_HOUR = 5;
const LC_OTP_MAX_SENDS_IP_HOUR = 15;
const LC_FIREBASE_PROJECT_ID = 'lovecloud-bc2f8';

function lc_ensure_otp_table($dating)
{
    static $initialized = false;
    if ($initialized) {
        return;
    }

    $sql = "CREATE TABLE IF NOT EXISTS `tbl_otp_verifications` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `phone_e164` VARCHAR(24) NOT NULL,
        `purpose` ENUM('register','forgot_password','change_mobile') NOT NULL,
        `provider` VARCHAR(20) NOT NULL,
        `otp_hash` CHAR(64) DEFAULT NULL,
        `verification_token_hash` CHAR(64) DEFAULT NULL,
        `attempts` TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `expires_at` DATETIME NOT NULL,
        `verified_at` DATETIME DEFAULT NULL,
        `consumed_at` DATETIME DEFAULT NULL,
        `ip_address` VARCHAR(64) NOT NULL DEFAULT '',
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uniq_otp_token_hash` (`verification_token_hash`),
        KEY `idx_otp_phone_purpose` (`phone_e164`, `purpose`, `created_at`),
        KEY `idx_otp_ip_created` (`ip_address`, `created_at`),
        KEY `idx_otp_expires` (`expires_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci";

    if (!$dating->query($sql)) {
        throw new RuntimeException('Unable to initialize OTP verification storage.');
    }
    $initialized = true;
}

function lc_otp_client_ip()
{
    if (getenv('LOVECLOUD_TRUST_PROXY') === '1' && !empty($_SERVER['HTTP_X_FORWARDED_FOR'])) {
        $parts = explode(',', (string)$_SERVER['HTTP_X_FORWARDED_FOR']);
        $candidate = trim($parts[0]);
        if ($candidate !== '' && filter_var($candidate, FILTER_VALIDATE_IP) !== false) {
            return substr($candidate, 0, 64);
        }
    }
    return substr((string)($_SERVER['REMOTE_ADDR'] ?? '127.0.0.1'), 0, 64);
}

function lc_otp_is_required($set)
{
    if (!is_array($set)) {
        return false;
    }
    return strtolower(trim((string)($set['otp_auth'] ?? ''))) === 'yes';
}

function lc_otp_active_provider($set)
{
    $raw = strtolower(trim((string)($set['sms_type'] ?? '')));
    if ($raw === 'msg91') {
        return 'Msg91';
    }
    if ($raw === 'twilio') {
        return 'Twilio';
    }
    if ($raw === 'firebase') {
        return 'Firebase';
    }
    return '';
}

function lc_otp_normalize_purpose($raw)
{
    $purpose = strtolower(trim((string)$raw));
    $allowed = array('register', 'forgot_password', 'change_mobile');
    return in_array($purpose, $allowed, true) ? $purpose : '';
}

/**
 * Normalizes `(mobile, ccode)` into digits-only `mobile`, `+`-prefixed `ccode`, and `e164`.
 * Also handles legacy callers that pass a combined `+919876543210` string in `mobile` with empty `ccode`.
 */
function lc_otp_normalize_phone($mobile, $ccode = '')
{
    $rawMobile = trim(strip_tags((string)$mobile));
    $rawCcode = trim(strip_tags((string)$ccode));

    if ($rawCcode === '' && strpos($rawMobile, '+') === 0) {
        $digits = preg_replace('/[^0-9]/', '', $rawMobile);
        if (strlen($digits) < 8 || strlen($digits) > 15) {
            return null;
        }
        return array(
            'mobile' => $digits,
            'ccode' => '',
            'e164' => '+' . $digits,
        );
    }

    $normalizedCode = lc_normalize_ccode($rawCcode);
    $codeDigits = preg_replace('/[^0-9]/', '', $normalizedCode);
    $mobileDigits = preg_replace('/[^0-9]/', '', $rawMobile);

    // Avoid duplicating country code if caller already prefixed it onto mobile.
    if ($codeDigits !== '' && strlen($mobileDigits) > 10 && strpos($mobileDigits, $codeDigits) === 0) {
        $mobileDigits = substr($mobileDigits, strlen($codeDigits));
    }

    if ($codeDigits === '' || strlen($mobileDigits) < 6 || strlen($mobileDigits) > 15) {
        return null;
    }

    $e164 = '+' . $codeDigits . $mobileDigits;
    if (strlen($codeDigits . $mobileDigits) > 15) {
        return null;
    }

    return array(
        'mobile' => $mobileDigits,
        'ccode' => '+' . $codeDigits,
        'e164' => $e164,
    );
}

function lc_otp_hash_code($otp, $phoneE164, $purpose)
{
    return hash('sha256', $otp . '|' . $phoneE164 . '|' . $purpose);
}

function lc_otp_hash_token($rawToken)
{
    return hash('sha256', (string)$rawToken);
}

function lc_otp_check_rate_limit($dating, $phoneE164, $purpose, $ip)
{
    lc_ensure_otp_table($dating);

    $recent = lc_row(
        $dating,
        'SELECT TIMESTAMPDIFF(SECOND, created_at, NOW()) AS age_sec
         FROM tbl_otp_verifications
         WHERE phone_e164 = ? AND purpose = ?
         ORDER BY id DESC LIMIT 1',
        'ss',
        array($phoneE164, $purpose)
    );
    if ($recent !== null) {
        $age = (int)$recent['age_sec'];
        if ($age >= 0 && $age < LC_OTP_RESEND_COOLDOWN_SECONDS) {
            $retryAfter = LC_OTP_RESEND_COOLDOWN_SECONDS - $age;
            return array(
                'allowed' => false,
                'retry_after' => $retryAfter,
                'message' => 'Please wait ' . $retryAfter . ' seconds before requesting another OTP.',
            );
        }
    }

    $phoneHour = lc_row(
        $dating,
        'SELECT COUNT(*) AS cnt FROM tbl_otp_verifications
         WHERE phone_e164 = ? AND created_at >= DATE_SUB(NOW(), INTERVAL 1 HOUR)',
        's',
        array($phoneE164)
    );
    if ($phoneHour !== null && (int)$phoneHour['cnt'] >= LC_OTP_MAX_SENDS_PHONE_HOUR) {
        return array(
            'allowed' => false,
            'retry_after' => 300,
            'message' => 'Too many OTP requests for this number. Please try again later.',
        );
    }

    if ($ip !== '') {
        $ipHour = lc_row(
            $dating,
            'SELECT COUNT(*) AS cnt FROM tbl_otp_verifications
             WHERE ip_address = ? AND created_at >= DATE_SUB(NOW(), INTERVAL 1 HOUR)',
            's',
            array($ip)
        );
        if ($ipHour !== null && (int)$ipHour['cnt'] >= LC_OTP_MAX_SENDS_IP_HOUR) {
            return array(
                'allowed' => false,
                'retry_after' => 300,
                'message' => 'Too many OTP requests from your network. Please try again later.',
            );
        }
    }

    return array('allowed' => true, 'retry_after' => 0, 'message' => '');
}

/**
 * Validates whether the phone number is eligible for the requested purpose.
 * Returns `null` if valid, or `['status' => int, 'message' => string]` on rejection.
 */
function lc_otp_validate_purpose_account($dating, $mobile, $ccode, $purpose, $excludeUid = 0)
{
    if ($purpose === 'register') {
        $existing = lc_row(
            $dating,
            'SELECT id FROM tbl_user WHERE mobile = ? AND ccode = ? LIMIT 1',
            'ss',
            array($mobile, $ccode)
        );
        if ($existing !== null) {
            return array('status' => 409, 'message' => 'Already Exist Mobile Number!');
        }
        return null;
    }

    if ($purpose === 'change_mobile') {
        $existing = lc_row(
            $dating,
            'SELECT id FROM tbl_user WHERE mobile = ? AND ccode = ? AND id <> ? LIMIT 1',
            'ssi',
            array($mobile, $ccode, (int)$excludeUid)
        );
        if ($existing !== null) {
            return array('status' => 409, 'message' => 'Already Exist Mobile Number!');
        }
        return null;
    }

    if ($purpose === 'forgot_password') {
        $user = lc_row(
            $dating,
            'SELECT id, status FROM tbl_user WHERE mobile = ? AND ccode = ? LIMIT 1',
            'ss',
            array($mobile, $ccode)
        );
        if ($user === null) {
            return array('status' => 404, 'message' => 'Number Not Exist');
        }
        if ((int)$user['status'] !== 1) {
            return array('status' => 403, 'message' => 'This account is unavailable.');
        }
        return null;
    }

    return array('status' => 422, 'message' => 'Invalid OTP purpose.');
}

function lc_otp_send_msg91($set, $phoneE164, $otp)
{
    $templateId = trim((string)($set['otp_id'] ?? ''));
    $authKey = trim((string)($set['auth_key'] ?? ''));
    if ($templateId === '' || $authKey === '') {
        throw new RuntimeException('MSG91 SMS credentials are not configured.');
    }

    $mobileDigits = ltrim($phoneE164, '+');
    $url = 'https://control.msg91.com/api/v5/otp?template_id=' . rawurlencode($templateId)
        . '&mobile=' . rawurlencode($mobileDigits)
        . '&authkey=' . rawurlencode($authKey);

    $ch = curl_init();
    curl_setopt($ch, CURLOPT_URL, $url);
    curl_setopt($ch, CURLOPT_POST, true);
    curl_setopt($ch, CURLOPT_HTTPHEADER, array('Content-Type: application/json'));
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 15);
    curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode(array('otp' => $otp)));

    $response = curl_exec($ch);
    $curlErr = curl_error($ch);
    $httpCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    if ($response === false || $curlErr !== '') {
        throw new RuntimeException('Unable to reach MSG91 SMS gateway.');
    }

    $decoded = json_decode((string)$response, true);
    if ($httpCode < 200 || $httpCode >= 300 || (is_array($decoded) && strtolower((string)($decoded['type'] ?? '')) === 'error')) {
        $errMsg = is_array($decoded) && !empty($decoded['message'])
            ? (string)$decoded['message']
            : 'MSG91 failed to deliver OTP.';
        throw new RuntimeException($errMsg);
    }
}

function lc_otp_send_twilio($set, $phoneE164, $otp)
{
    $sid = trim((string)($set['acc_id'] ?? ''));
    $token = trim((string)($set['auth_token'] ?? ''));
    $from = trim((string)($set['twilio_number'] ?? ''));
    if ($sid === '' || $token === '' || $from === '') {
        throw new RuntimeException('Twilio SMS credentials are not configured.');
    }

    $bodyText = 'Your LoveCloud verification code is ' . $otp . '. It expires in 5 minutes.';
    $autoload = dirname(__DIR__) . '/api/src/Twilio/autoload.php';
    if (file_exists($autoload)) {
        require_once $autoload;
        $client = new \Twilio\Rest\Client($sid, $token);
        $client->messages->create($phoneE164, array(
            'from' => $from,
            'body' => $bodyText,
        ));
        return;
    }

    // Lightweight cURL fallback if Twilio SDK directory is absent.
    $url = 'https://api.twilio.com/2010-04-01/Accounts/' . rawurlencode($sid) . '/Messages.json';
    $ch = curl_init($url);
    curl_setopt($ch, CURLOPT_POST, true);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT, 15);
    curl_setopt($ch, CURLOPT_USERPWD, $sid . ':' . $token);
    curl_setopt($ch, CURLOPT_POSTFIELDS, http_build_query(array(
        'From' => $from,
        'To' => $phoneE164,
        'Body' => $bodyText,
    )));
    $response = curl_exec($ch);
    $httpCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);

    if ($response === false || $httpCode < 200 || $httpCode >= 300) {
        $decoded = json_decode((string)$response, true);
        $errMsg = is_array($decoded) && !empty($decoded['message'])
            ? (string)$decoded['message']
            : 'Twilio failed to deliver OTP.';
        throw new RuntimeException($errMsg);
    }
}

/**
 * Generates and stores a server-side 6-digit OTP challenge for Msg91/Twilio.
 * Exposed separately so local tests can exercise the flow without external SMS calls.
 */
function lc_otp_store_challenge($dating, $phoneE164, $purpose, $provider, $otp, $ip)
{
    lc_ensure_otp_table($dating);

    // Expire any previous unverified challenges for the same phone + purpose.
    $expireOld = lc_statement(
        $dating,
        'UPDATE tbl_otp_verifications
         SET expires_at = NOW()
         WHERE phone_e164 = ? AND purpose = ? AND verified_at IS NULL AND expires_at > NOW()',
        'ss',
        array($phoneE164, $purpose)
    );
    $expireOld->close();

    $otpHash = lc_otp_hash_code($otp, $phoneE164, $purpose);
    $ttl = LC_OTP_TTL_SECONDS;

    $stmt = lc_statement(
        $dating,
        'INSERT INTO tbl_otp_verifications (phone_e164, purpose, provider, otp_hash, expires_at, ip_address)
         VALUES (?, ?, ?, ?, DATE_ADD(NOW(), INTERVAL ? SECOND), ?)',
        'ssssis',
        array($phoneE164, $purpose, strtolower($provider), $otpHash, $ttl, $ip)
    );
    $id = (int)$dating->insert_id;
    $stmt->close();

    return $id;
}

/**
 * Verifies a 6-digit SMS OTP code (for Msg91 / Twilio) and issues a single-use `otp_token`.
 */
function lc_otp_verify_code($dating, $phoneE164, $purpose, $otpCode)
{
    lc_ensure_otp_table($dating);

    $cleanedOtp = preg_replace('/[^0-9]/', '', (string)$otpCode);
    if (strlen($cleanedOtp) !== 6) {
        return array('ok' => false, 'status' => 422, 'message' => 'Please enter a valid 6-digit OTP.');
    }

    $row = lc_row(
        $dating,
        'SELECT id, otp_hash, attempts, (expires_at <= NOW()) AS is_expired
         FROM tbl_otp_verifications
         WHERE phone_e164 = ? AND purpose = ? AND verified_at IS NULL AND consumed_at IS NULL
         ORDER BY id DESC LIMIT 1',
        'ss',
        array($phoneE164, $purpose)
    );

    if ($row === null) {
        return array('ok' => false, 'status' => 400, 'message' => 'OTP expired or not requested. Please request a new OTP.');
    }

    if ((int)$row['is_expired'] === 1) {
        return array('ok' => false, 'status' => 400, 'message' => 'OTP has expired. Please request a new OTP.');
    }

    $attempts = (int)$row['attempts'];
    if ($attempts >= LC_OTP_MAX_ATTEMPTS) {
        return array('ok' => false, 'status' => 429, 'message' => 'Too many incorrect attempts. Please request a new OTP.');
    }

    $expectedHash = (string)($row['otp_hash'] ?? '');
    $candidateHash = lc_otp_hash_code($cleanedOtp, $phoneE164, $purpose);
    if ($expectedHash === '' || !hash_equals($expectedHash, $candidateHash)) {
        $inc = lc_statement(
            $dating,
            'UPDATE tbl_otp_verifications SET attempts = attempts + 1 WHERE id = ?',
            'i',
            array((int)$row['id'])
        );
        $inc->close();
        $remaining = max(0, LC_OTP_MAX_ATTEMPTS - ($attempts + 1));
        return array(
            'ok' => false,
            'status' => 401,
            'message' => $remaining > 0
                ? 'Invalid OTP. ' . $remaining . ' attempt(s) remaining.'
                : 'Too many incorrect attempts. Please request a new OTP.',
        );
    }

    $rawToken = bin2hex(random_bytes(32));
    $tokenHash = lc_otp_hash_token($rawToken);
    $tokenTtl = LC_OTP_TOKEN_TTL_SECONDS;

    $upd = lc_statement(
        $dating,
        'UPDATE tbl_otp_verifications
         SET verified_at = NOW(), verification_token_hash = ?, expires_at = DATE_ADD(NOW(), INTERVAL ? SECOND)
         WHERE id = ?',
        'sii',
        array($tokenHash, $tokenTtl, (int)$row['id'])
    );
    $upd->close();

    return array(
        'ok' => true,
        'status' => 200,
        'otp_token' => $rawToken,
        'expires_in' => LC_OTP_TOKEN_TTL_SECONDS,
    );
}

function lc_base64url_decode($input)
{
    $remainder = strlen($input) % 4;
    if ($remainder > 0) {
        $input .= str_repeat('=', 4 - $remainder);
    }
    return base64_decode(strtr($input, '-_', '+/'), true);
}

function lc_otp_http_get($url, $timeout = 10)
{
    if (function_exists('curl_init')) {
        $ch = curl_init($url);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_TIMEOUT, $timeout);
        $body = curl_exec($ch);
        $httpCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);
        return array($httpCode, $body);
    }

    $ctx = stream_context_create(array(
        'http' => array(
            'method' => 'GET',
            'timeout' => $timeout,
            'ignore_errors' => true,
        ),
        'ssl' => array(
            'verify_peer' => true,
            'verify_peer_name' => true,
        ),
    ));
    $body = @file_get_contents($url, false, $ctx);
    $httpCode = 0;
    if (isset($http_response_header) && is_array($http_response_header) && !empty($http_response_header[0])) {
        if (preg_match('/HTTP\/\S+\s+(\d{3})/', $http_response_header[0], $m)) {
            $httpCode = (int)$m[1];
        }
    }
    return array($httpCode, $body);
}

/**
 * Fetches & caches Google's Firebase ID-token signing x509 certificates.
 */
function lc_fetch_firebase_public_certs()
{
    $cachePath = rtrim(sys_get_temp_dir(), '/\\') . DIRECTORY_SEPARATOR . 'lc_firebase_certs.json';
    if (file_exists($cachePath) && (time() - filemtime($cachePath)) < 3600) {
        $cached = json_decode((string)@file_get_contents($cachePath), true);
        if (is_array($cached) && !empty($cached)) {
            return $cached;
        }
    }

    $url = 'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com';
    list($httpCode, $body) = lc_otp_http_get($url, 10);

    if ($body === false || $httpCode !== 200) {
        throw new RuntimeException('Unable to fetch Firebase public certificates.');
    }

    $certs = json_decode((string)$body, true);
    if (!is_array($certs) || empty($certs)) {
        throw new RuntimeException('Invalid Firebase public certificates response.');
    }

    @file_put_contents($cachePath, json_encode($certs));
    return $certs;
}

/**
 * Verifies a Firebase Phone Auth ID token (RS256 JWT) server-side and confirms
 * the token's `phone_number` claim matches `$expectedPhoneE164`.
 */
function lc_otp_verify_firebase_id_token($idToken, $expectedPhoneE164, $projectId = LC_FIREBASE_PROJECT_ID)
{
    $parts = explode('.', trim((string)$idToken));
    if (count($parts) !== 3) {
        return array('ok' => false, 'status' => 401, 'message' => 'Invalid Firebase verification token.');
    }

    $headerRaw = lc_base64url_decode($parts[0]);
    $payloadRaw = lc_base64url_decode($parts[1]);
    $signature = lc_base64url_decode($parts[2]);
    if ($headerRaw === false || $payloadRaw === false || $signature === false) {
        return array('ok' => false, 'status' => 401, 'message' => 'Malformed Firebase verification token.');
    }

    $header = json_decode($headerRaw, true);
    $payload = json_decode($payloadRaw, true);
    if (!is_array($header) || !is_array($payload)) {
        return array('ok' => false, 'status' => 401, 'message' => 'Invalid Firebase token payload.');
    }

    if (($header['alg'] ?? '') !== 'RS256' || empty($header['kid'])) {
        return array('ok' => false, 'status' => 401, 'message' => 'Unsupported Firebase token algorithm.');
    }

    $certs = lc_fetch_firebase_public_certs();
    $kid = (string)$header['kid'];
    if (empty($certs[$kid])) {
        return array('ok' => false, 'status' => 401, 'message' => 'Unrecognized Firebase signing key.');
    }

    $pubKey = openssl_pkey_get_public($certs[$kid]);
    if ($pubKey === false) {
        return array('ok' => false, 'status' => 500, 'message' => 'Unable to load Firebase public key.');
    }

    $signedData = $parts[0] . '.' . $parts[1];
    $verified = openssl_verify($signedData, $signature, $pubKey, OPENSSL_ALGO_SHA256);
    if ($verified !== 1) {
        return array('ok' => false, 'status' => 401, 'message' => 'Invalid Firebase token signature.');
    }

    $now = time();
    $exp = isset($payload['exp']) ? (int)$payload['exp'] : 0;
    $iat = isset($payload['iat']) ? (int)$payload['iat'] : 0;
    $aud = (string)($payload['aud'] ?? '');
    $iss = (string)($payload['iss'] ?? '');
    $sub = (string)($payload['sub'] ?? '');
    $tokenPhone = trim((string)($payload['phone_number'] ?? ''));

    if ($exp <= $now || $iat > $now + 300) {
        return array('ok' => false, 'status' => 401, 'message' => 'Firebase verification token has expired.');
    }
    if ($aud !== $projectId || $iss !== 'https://securetoken.google.com/' . $projectId || $sub === '') {
        return array('ok' => false, 'status' => 401, 'message' => 'Firebase token project mismatch.');
    }
    if ($tokenPhone === '' || $tokenPhone !== $expectedPhoneE164) {
        return array('ok' => false, 'status' => 403, 'message' => 'Verified phone number does not match.');
    }

    return array('ok' => true, 'status' => 200, 'payload' => $payload);
}

/**
 * Verifies a Firebase Phone Auth ID token and issues a single-use server `otp_token`.
 */
function lc_otp_verify_firebase($dating, $phoneE164, $purpose, $firebaseIdToken, $ip)
{
    lc_ensure_otp_table($dating);

    $check = lc_otp_verify_firebase_id_token($firebaseIdToken, $phoneE164);
    if (!$check['ok']) {
        return $check;
    }

    $rawToken = bin2hex(random_bytes(32));
    $tokenHash = lc_otp_hash_token($rawToken);
    $tokenTtl = LC_OTP_TOKEN_TTL_SECONDS;

    $stmt = lc_statement(
        $dating,
        "INSERT INTO tbl_otp_verifications
         (phone_e164, purpose, provider, otp_hash, verification_token_hash, expires_at, verified_at, ip_address)
         VALUES (?, ?, 'firebase', NULL, ?, DATE_ADD(NOW(), INTERVAL ? SECOND), NOW(), ?)",
        'sssis',
        array($phoneE164, $purpose, $tokenHash, $tokenTtl, $ip)
    );
    $stmt->close();

    return array(
        'ok' => true,
        'status' => 200,
        'otp_token' => $rawToken,
        'expires_in' => LC_OTP_TOKEN_TTL_SECONDS,
    );
}

/**
 * Atomically validates and consumes a single-use `otp_token` bound to `($phoneE164, $purpose)`.
 */
function lc_otp_consume_token($dating, $phoneE164, $purpose, $otpToken)
{
    lc_ensure_otp_table($dating);

    $raw = trim((string)$otpToken);
    if ($raw === '' || strlen($raw) < 32) {
        return false;
    }

    $tokenHash = lc_otp_hash_token($raw);
    $stmt = lc_statement(
        $dating,
        'UPDATE tbl_otp_verifications
         SET consumed_at = NOW()
         WHERE verification_token_hash = ?
           AND phone_e164 = ?
           AND purpose = ?
           AND verified_at IS NOT NULL
           AND consumed_at IS NULL
           AND expires_at > NOW()',
        'sss',
        array($tokenHash, $phoneE164, $purpose)
    );
    $affected = $stmt->affected_rows;
    $stmt->close();

    return $affected === 1;
}
