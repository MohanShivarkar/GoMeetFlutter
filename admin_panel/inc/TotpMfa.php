<?php
/**
 * RFC 6238 TOTP Two-Factor Authentication (MFA) Engine for LoveCloud.
 *
 * Zero external SMS cost — works with Google Authenticator, Authy, 1Password,
 * Apple Passwords, and Microsoft Authenticator.
 *
 * Security controls:
 * - 160-bit cryptographically random Base32 TOTP secret.
 * - AES-256-GCM encryption of TOTP secrets at rest (using `LOVECLOUD_MFA_KEY`
 *   env var or server-derived fallback key).
 * - Single-use login challenge tokens with 5-minute TTL, max 5 attempts, and
 *   replay prevention (`used_at`).
 * - Time-step replay protection (`last_used_step` prevents reusing a 6-digit
 *   code within the same 30-second window).
 * - 8 single-use SHA-256 hashed recovery backup codes.
 * - Staged opt-in rollout: existing users without MFA enabled are never locked out.
 */

const LC_MFA_PERIOD = 30;
const LC_MFA_DIGITS = 6;
const LC_MFA_CHALLENGE_TTL = 300; // 5 minutes
const LC_MFA_MAX_ATTEMPTS = 5;

function lc_mfa_ensure_tables(mysqli $dating): void
{
    static $ready = false;
    if ($ready) {
        return;
    }
    $dating->query("CREATE TABLE IF NOT EXISTS `tbl_user_mfa` (
        `uid` INT NOT NULL,
        `secret_enc` TEXT NOT NULL,
        `enabled` TINYINT(1) NOT NULL DEFAULT 0,
        `recovery_codes_json` TEXT DEFAULT NULL,
        `last_used_step` BIGINT NOT NULL DEFAULT 0,
        `enabled_at` DATETIME DEFAULT NULL,
        `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`uid`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

    $dating->query("CREATE TABLE IF NOT EXISTS `tbl_mfa_challenges` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `challenge_hash` CHAR(64) NOT NULL,
        `uid` INT NOT NULL,
        `attempts` INT NOT NULL DEFAULT 0,
        `expires_at` DATETIME NOT NULL,
        `used_at` DATETIME DEFAULT NULL,
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uniq_mfa_challenge_hash` (`challenge_hash`),
        KEY `idx_mfa_challenges_uid_exp` (`uid`, `expires_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
    $ready = true;
}

function lc_mfa_encryption_key(): string
{
    $envKey = trim((string)(getenv('LOVECLOUD_MFA_KEY') ?: ''));
    if ($envKey !== '') {
        return hash('sha256', $envKey, true);
    }
    $env = strtolower(trim((string)(getenv('LOVECLOUD_ENV') ?: '')));
    if ($env === 'production') {
        throw new RuntimeException('LOVECLOUD_MFA_KEY must be configured in production.');
    }
    return hash('sha256', 'lc_mfa_local_dev|' . __DIR__, true);
}

function lc_mfa_encrypt_secret(string $plain): string
{
    $key = lc_mfa_encryption_key();
    if (function_exists('openssl_encrypt')) {
        $iv = random_bytes(12);
        $tag = '';
        $cipher = openssl_encrypt($plain, 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $iv, $tag);
        if ($cipher === false) {
            throw new RuntimeException('Unable to encrypt MFA secret.');
        }
        return 'gcm:' . base64_encode($iv . $tag . $cipher);
    }
    if (function_exists('sodium_crypto_secretbox')) {
        $nonce = random_bytes(SODIUM_CRYPTO_SECRETBOX_NONCEBYTES);
        $box = sodium_crypto_secretbox($plain, $nonce, $key);
        return 'sodium:' . base64_encode($nonce . $box);
    }
    // Authenticated Encrypt-then-MAC stream fallback (never stores plaintext)
    $nonce = random_bytes(16);
    $encKey = hash_hmac('sha256', 'enc', $key, true);
    $macKey = hash_hmac('sha256', 'mac', $key, true);
    $stream = '';
    $counter = 0;
    while (strlen($stream) < strlen($plain)) {
        $stream .= hash_hmac('sha256', $nonce . pack('N', $counter++), $encKey, true);
    }
    $cipher = $plain ^ substr($stream, 0, strlen($plain));
    $mac = hash_hmac('sha256', $nonce . $cipher, $macKey, true);
    return 'hmacctr:' . base64_encode($nonce . $mac . $cipher);
}

function lc_mfa_decrypt_secret(string $stored): string
{
    $key = lc_mfa_encryption_key();
    if (strpos($stored, 'gcm:') === 0 && function_exists('openssl_decrypt')) {
        $raw = base64_decode(substr($stored, 4), true);
        if ($raw === false || strlen($raw) < 29) {
            return '';
        }
        $iv = substr($raw, 0, 12);
        $tag = substr($raw, 12, 16);
        $cipher = substr($raw, 28);
        $plain = openssl_decrypt($cipher, 'aes-256-gcm', $key, OPENSSL_RAW_DATA, $iv, $tag);
        return is_string($plain) ? $plain : '';
    }
    if (strpos($stored, 'sodium:') === 0 && function_exists('sodium_crypto_secretbox_open')) {
        $raw = base64_decode(substr($stored, 7), true);
        $nLen = SODIUM_CRYPTO_SECRETBOX_NONCEBYTES;
        if ($raw === false || strlen($raw) <= $nLen) {
            return '';
        }
        $nonce = substr($raw, 0, $nLen);
        $box = substr($raw, $nLen);
        $plain = sodium_crypto_secretbox_open($box, $nonce, $key);
        return is_string($plain) ? $plain : '';
    }
    if (strpos($stored, 'hmacctr:') === 0) {
        $raw = base64_decode(substr($stored, 8), true);
        if ($raw === false || strlen($raw) <= 48) {
            return '';
        }
        $nonce = substr($raw, 0, 16);
        $mac = substr($raw, 16, 32);
        $cipher = substr($raw, 48);
        $encKey = hash_hmac('sha256', 'enc', $key, true);
        $macKey = hash_hmac('sha256', 'mac', $key, true);
        $expectedMac = hash_hmac('sha256', $nonce . $cipher, $macKey, true);
        if (!hash_equals($expectedMac, $mac)) {
            return '';
        }
        $stream = '';
        $counter = 0;
        while (strlen($stream) < strlen($cipher)) {
            $stream .= hash_hmac('sha256', $nonce . pack('N', $counter++), $encKey, true);
        }
        return $cipher ^ substr($stream, 0, strlen($cipher));
    }
    return '';
}

function lc_totp_base32_encode(string $bytes): string
{
    $alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    $bits = '';
    $len = strlen($bytes);
    for ($i = 0; $i < $len; $i++) {
        $bits .= str_pad(decbin(ord($bytes[$i])), 8, '0', STR_PAD_LEFT);
    }
    $out = '';
    for ($i = 0; $i < strlen($bits); $i += 5) {
        $chunk = str_pad(substr($bits, $i, 5), 5, '0', STR_PAD_RIGHT);
        $out .= $alphabet[bindec($chunk)];
    }
    return $out;
}

function lc_totp_base32_decode(string $base32): string
{
    $alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    $clean = strtoupper(preg_replace('/[^A-Z2-7]/i', '', $base32));
    $bits = '';
    $len = strlen($clean);
    for ($i = 0; $i < $len; $i++) {
        $idx = strpos($alphabet, $clean[$i]);
        if ($idx === false) {
            continue;
        }
        $bits .= str_pad(decbin($idx), 5, '0', STR_PAD_LEFT);
    }
    $out = '';
    for ($i = 0; $i + 8 <= strlen($bits); $i += 8) {
        $out .= chr(bindec(substr($bits, $i, 8)));
    }
    return $out;
}

function lc_totp_generate_secret(int $byteLength = 20): string
{
    return lc_totp_base32_encode(random_bytes($byteLength));
}

function lc_totp_code_for_step(string $base32Secret, int $step): string
{
    $key = lc_totp_base32_decode($base32Secret);
    $counter = pack('N*', 0) . pack('N*', $step);
    $hmac = hash_hmac('sha1', $counter, $key, true);
    $offset = ord($hmac[strlen($hmac) - 1]) & 0x0F;
    $binary = ((ord($hmac[$offset]) & 0x7F) << 24)
        | ((ord($hmac[$offset + 1]) & 0xFF) << 16)
        | ((ord($hmac[$offset + 2]) & 0xFF) << 8)
        | (ord($hmac[$offset + 3]) & 0xFF);
    $otp = $binary % (10 ** LC_MFA_DIGITS);
    return str_pad((string)$otp, LC_MFA_DIGITS, '0', STR_PAD_LEFT);
}

/**
 * Verifies a 6-digit TOTP code within ±1 window (30s drift) and returns the
 * matched time-step integer (> 0), or `null` if invalid or replayed.
 */
function lc_totp_verify_code(string $base32Secret, string $code, int $lastUsedStep = 0, ?int $nowTs = null): ?int
{
    $cleanCode = preg_replace('/\D/', '', $code);
    if (strlen($cleanCode) !== LC_MFA_DIGITS || $base32Secret === '') {
        return null;
    }
    $currentStep = (int)floor(($nowTs ?? time()) / LC_MFA_PERIOD);
    for ($drift = -1; $drift <= 1; $drift++) {
        $step = $currentStep + $drift;
        if ($step <= $lastUsedStep) {
            continue; // Replay protection
        }
        $expected = lc_totp_code_for_step($base32Secret, $step);
        if (hash_equals($expected, $cleanCode)) {
            return $step;
        }
    }
    return null;
}

function lc_totp_otpauth_uri(string $accountLabel, string $base32Secret, string $issuer = 'LoveCloud'): string
{
    return 'otpauth://totp/' . rawurlencode($issuer . ':' . $accountLabel)
        . '?secret=' . rawurlencode($base32Secret)
        . '&issuer=' . rawurlencode($issuer)
        . '&algorithm=SHA1&digits=' . LC_MFA_DIGITS . '&period=' . LC_MFA_PERIOD;
}

function lc_mfa_generate_recovery_codes(int $count = 8): array
{
    $plain = array();
    $hashes = array();
    for ($i = 0; $i < $count; $i++) {
        $raw = strtoupper(bin2hex(random_bytes(4)));
        $formatted = substr($raw, 0, 4) . '-' . substr($raw, 4, 4);
        $plain[] = $formatted;
        $hashes[] = hash('sha256', str_replace('-', '', $formatted));
    }
    return array('plain' => $plain, 'hashes' => $hashes);
}

function lc_mfa_is_enabled(mysqli $dating, int $uid): bool
{
    lc_mfa_ensure_tables($dating);
    $stmt = $dating->prepare('SELECT enabled FROM tbl_user_mfa WHERE uid = ? LIMIT 1');
    $stmt->bind_param('i', $uid);
    $stmt->execute();
    $row = $stmt->get_result()->fetch_assoc();
    $stmt->close();
    return $row !== null && (int)$row['enabled'] === 1;
}

function lc_mfa_create_challenge(mysqli $dating, int $uid): array
{
    lc_mfa_ensure_tables($dating);
    $rawChallenge = bin2hex(random_bytes(32));
    $hash = hash('sha256', $rawChallenge);
    $expTs = time() + LC_MFA_CHALLENGE_TTL;
    $expSql = gmdate('Y-m-d H:i:s', $expTs);
    $nowSql = gmdate('Y-m-d H:i:s');

    // Clean stale challenges for this user
    $del = $dating->prepare('DELETE FROM tbl_mfa_challenges WHERE uid = ? AND (expires_at < ? OR used_at IS NOT NULL)');
    $del->bind_param('is', $uid, $nowSql);
    $del->execute();
    $del->close();

    $ins = $dating->prepare('INSERT INTO tbl_mfa_challenges (challenge_hash, uid, attempts, expires_at) VALUES (?, ?, 0, ?)');
    $ins->bind_param('sis', $hash, $uid, $expSql);
    $ins->execute();
    $ins->close();

    return array(
        'challenge_id' => $rawChallenge,
        'expires_at' => gmdate('Y-m-d\TH:i:s\Z', $expTs),
    );
}
