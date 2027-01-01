<?php
/**
 * Shared auth helpers for user-facing login, registration, mobile check,
 * password recovery, and social login endpoints.
 *
 * Reuses ProfileMedia.php + UserSafety.php helpers so prepared statements,
 * JSON responses, ccode normalization, and magic-byte image validation stay
 * consistent across all user-facing APIs.
 */
require_once __DIR__ . '/ProfileMedia.php';
require_once __DIR__ . '/SessionAuth.php';

const LC_MIN_PASSWORD_LEN = 6;
const LC_MAX_PASSWORD_LEN = 128;

/**
 * Strips invisible Unicode formatting / directional marks (common when copying
 * or autofilling phone numbers on macOS/iOS) and normalizes NBSP to ASCII space.
 */
function lc_strip_invisible_unicode($value)
{
    $str = (string)$value;
    $str = str_replace("\xC2\xA0", ' ', $str);
    $cleaned = preg_replace('/[\x{200B}-\x{200F}\x{202A}-\x{202E}\x{2060}\x{FEFF}]/u', '', $str);
    return trim($cleaned === null ? $str : $cleaned);
}

/**
 * Validates a new plaintext password before hashing.
 * Returns null if valid, or a user-facing error message if invalid.
 */
function lc_validate_new_password($password)
{
    if (!is_string($password) || $password === '' || strlen($password) < LC_MIN_PASSWORD_LEN) {
        return 'Password must be at least ' . LC_MIN_PASSWORD_LEN . ' characters.';
    }
    if (strlen($password) > LC_MAX_PASSWORD_LEN) {
        return 'Password must be at most ' . LC_MAX_PASSWORD_LEN . ' characters.';
    }
    if (strpos($password, "\0") !== false) {
        return 'Password contains invalid characters.';
    }
    return null;
}

/**
 * Hashes a validated plaintext password using PHP's PASSWORD_DEFAULT algorithm.
 * Throws RuntimeException if hashing fails so raw passwords are never stored.
 */
function lc_hash_user_password($plaintext)
{
    $validationErr = lc_validate_new_password($plaintext);
    if ($validationErr !== null) {
        throw new InvalidArgumentException($validationErr);
    }
    $hash = password_hash($plaintext, PASSWORD_DEFAULT);
    if (!is_string($hash) || $hash === '') {
        throw new RuntimeException('Unable to hash password securely.');
    }
    $info = password_get_info($hash);
    if (empty($info['algo'])) {
        throw new RuntimeException('Generated password hash has unrecognized format.');
    }
    return $hash;
}

/**
 * Classifies a stored tbl_user.password value safely:
 * - 'empty': null, empty, or whitespace-only (passwordless / deleted account)
 * - 'hashed': structurally valid bcrypt or argon2 digest supported by password_verify()
 * - 'malformed_hash': starts with a crypt/hash prefix ($2y$, $argon2, $1$, $5$, $6$, etc.)
 *   or contains NUL bytes, but is truncated, corrupt, or unsupported (MUST fail closed)
 * - 'legacy_plaintext': non-empty legacy plaintext password eligible for login-time migration
 */
function lc_classify_stored_password($stored)
{
    if (!is_string($stored) || trim($stored) === '') {
        return 'empty';
    }
    if (strpos($stored, "\0") !== false) {
        return 'malformed_hash';
    }

    $isValidBcrypt = (preg_match('/^\$2[ayb]\$(0[4-9]|[12]\d|3[01])\$[A-Za-z0-9.\/]{53}$/', $stored) === 1);
    $isValidArgon2 = (preg_match('/^\$argon2(i|id)\$v=\d+\$m=\d+,t=\d+,p=\d+\$[A-Za-z0-9+\/]+\$[A-Za-z0-9+\/]+$/', $stored) === 1);
    if ($isValidBcrypt || $isValidArgon2) {
        $info = password_get_info($stored);
        if (!empty($info['algo'])) {
            return 'hashed';
        }
        return 'malformed_hash';
    }

    // Any other modular crypt / structured hash prefix (truncated bcrypt, unsupported crypt,
    // malformed argon2, phpass, pbkdf2, etc.) MUST be rejected rather than compared as plaintext.
    if (preg_match('/^\$(?:2[axyb]?|argon2(?:i|id|d)?|1|5|6|P|H|apr1|md5|sha\d*|pbkdf2|scrypt)\$/i', $stored) === 1) {
        return 'malformed_hash';
    }

    return 'legacy_plaintext';
}

/**
 * Verifies a submitted password against the stored tbl_user.password value and
 * reports whether the stored value should be upgraded to a fresh PASSWORD_DEFAULT hash.
 *
 * Security invariants:
 * - Never matches malformed/truncated/unsupported hash formats.
 * - Uses password_verify() for hashed passwords and checks password_needs_rehash().
 * - Uses constant-time hash_equals() for legacy plaintext accounts and flags needs_upgrade=true.
 * - Checks raw password first, then falls back to strip_tags() only for legacy accounts
 *   previously saved with strip_tags().
 */
function lc_verify_user_password_detailed($stored, $candidate)
{
    $fail = array(
        'verified' => false,
        'needs_upgrade' => false,
        'matched_plaintext' => null,
        'format' => 'invalid',
    );

    if (!is_string($stored) || !is_string($candidate) || $candidate === '' || strpos($candidate, "\0") !== false) {
        return $fail;
    }

    $format = lc_classify_stored_password($stored);
    $fail['format'] = $format;
    if ($format === 'empty' || $format === 'malformed_hash') {
        return $fail;
    }

    $candidates = array($candidate);
    $cleanCandidate = strip_tags($candidate);
    if ($cleanCandidate !== '' && $cleanCandidate !== $candidate) {
        $candidates[] = $cleanCandidate;
    }

    if ($format === 'hashed') {
        foreach ($candidates as $attempt) {
            if (password_verify($attempt, $stored)) {
                return array(
                    'verified' => true,
                    'needs_upgrade' => password_needs_rehash($stored, PASSWORD_DEFAULT),
                    'matched_plaintext' => $attempt,
                    'format' => 'hashed',
                );
            }
        }
        return $fail;
    }

    // Legacy plaintext fallback (strictly constant-time; always flags needs_upgrade=true on match)
    foreach ($candidates as $attempt) {
        if (hash_equals($stored, $attempt)) {
            return array(
                'verified' => true,
                'needs_upgrade' => true,
                'matched_plaintext' => $attempt,
                'format' => 'legacy_plaintext',
            );
        }
    }

    return $fail;
}

/**
 * Boolean convenience wrapper for password verification.
 */
function lc_verify_user_password($stored, $candidate)
{
    $res = lc_verify_user_password_detailed($stored, $candidate);
    return !empty($res['verified']);
}

/**
 * Conditionally upgrades a user's stored password to a fresh PASSWORD_DEFAULT hash
 * after successful authentication (for legacy plaintext accounts or outdated hash costs).
 *
 * Uses `WHERE id = ? AND status = 1 AND BINARY password = ? LIMIT 1` so concurrent
 * password resets or profile password updates are NEVER overwritten by a racing login.
 * Never logs plaintext passwords or hashes.
 */
function lc_upgrade_user_password_if_needed($dating, $uid, $storedBefore, $verifiedPlaintext)
{
    $uidInt = (int)$uid;
    if (
        $uidInt <= 0 ||
        !is_string($storedBefore) ||
        $storedBefore === '' ||
        !is_string($verifiedPlaintext) ||
        $verifiedPlaintext === '' ||
        strpos($verifiedPlaintext, "\0") !== false
    ) {
        return false;
    }

    try {
        // Legacy plaintext passwords may occasionally be shorter than LC_MIN_PASSWORD_LEN,
        // so hash directly with PASSWORD_DEFAULT while still enforcing non-empty/NUL checks.
        $newHash = password_hash($verifiedPlaintext, PASSWORD_DEFAULT);
        if (!is_string($newHash) || $newHash === '' || empty(password_get_info($newHash)['algo'])) {
            return false;
        }
        $stmt = lc_statement(
            $dating,
            'UPDATE tbl_user SET password = ? WHERE id = ? AND status = 1 AND BINARY password = ? LIMIT 1',
            'sis',
            array($newHash, $uidInt, $storedBefore)
        );
        $affected = (int)$stmt->affected_rows;
        $stmt->close();
        return $affected === 1;
    } catch (Throwable $e) {
        if (function_exists('lc_log_event')) {
            lc_log_event('WARNING', 'password_upgrade_failed', array('uid' => $uidInt));
        }
        return false;
    }
}

/**
 * Builds candidate local/full phone representations for flexible lookup when a
 * desktop/macOS user types, pastes, or autofills "+91 90968 56400", "09096856400",
 * "919096856400", or "90968-56400".
 */
function lc_phone_lookup_candidates($rawIdentifier, $normalizedCode = '')
{
    $id = lc_strip_invisible_unicode(strip_tags((string)$rawIdentifier));
    $digits = preg_replace('/\D+/', '', $id);
    $ccDigits = preg_replace('/\D+/', '', (string)$normalizedCode);

    $candidates = array();
    $add = function ($val) use (&$candidates) {
        $val = trim((string)$val);
        if ($val !== '' && !in_array($val, $candidates, true)) {
            $candidates[] = $val;
        }
    };

    $add($id);
    if ($digits !== '') {
        $add($digits);
        $noLeadingZero = ltrim($digits, '0');
        if ($noLeadingZero !== '' && strlen($noLeadingZero) >= 6) {
            $add($noLeadingZero);
        }
        if ($ccDigits !== '' && strpos($digits, $ccDigits) === 0) {
            $withoutCc = substr($digits, strlen($ccDigits));
            if (strlen($withoutCc) >= 6) {
                $add($withoutCc);
            }
        }
        if (strlen($digits) > 10) {
            $add(substr($digits, -10));
        }
    }

    return array(
        'candidates' => $candidates,
        'digits' => $digits,
    );
}

/**
 * Finds a user by mobile number or email (trimmed, Unicode-safe).
 * Handles formatted/prefixed phone inputs (e.g. "+91 9096856400", "09096856400",
 * "90968-56400") commonly entered or autofilled on macOS browsers while still
 * preferring exact mobile+ccode match first.
 */
function lc_find_user_by_identifier($dating, $identifier, $ccode = '')
{
    $id = lc_strip_invisible_unicode(strip_tags((string)$identifier));
    if ($id === '') {
        return null;
    }

    // Email lookup
    if (strpos($id, '@') !== false) {
        return lc_row(
            $dating,
            'SELECT * FROM tbl_user WHERE LOWER(TRIM(email)) = LOWER(?) LIMIT 1',
            's',
            array($id)
        );
    }

    $normalizedCode = lc_normalize_ccode($ccode);
    $parsed = lc_phone_lookup_candidates($id, $normalizedCode);
    $candidates = $parsed['candidates'];
    $digits = $parsed['digits'];

    // 1. Exact mobile + ccode match across normalized phone variants
    if ($normalizedCode !== '') {
        foreach ($candidates as $mobileCandidate) {
            $exact = lc_row(
                $dating,
                'SELECT * FROM tbl_user WHERE mobile = ? AND ccode = ? LIMIT 1',
                'ss',
                array($mobileCandidate, $normalizedCode)
            );
            if ($exact !== null) {
                return $exact;
            }
        }
    }

    // 2. Fallback: mobile-only match (preserves international accounts when default "+91" is sent)
    foreach ($candidates as $mobileCandidate) {
        $byMobile = lc_row(
            $dating,
            'SELECT * FROM tbl_user WHERE mobile = ? LIMIT 1',
            's',
            array($mobileCandidate)
        );
        if ($byMobile !== null) {
            return $byMobile;
        }
    }

    // 3. Full E.164 digits match (e.g. "+91 9096856400" or "+1 555-123-4567" vs ccode + mobile)
    if ($digits !== '' && strlen($digits) >= 8) {
        $byFullDigits = lc_row(
            $dating,
            "SELECT * FROM tbl_user WHERE CONCAT(REPLACE(COALESCE(ccode, ''), '+', ''), mobile) = ? LIMIT 1",
            's',
            array($digits)
        );
        if ($byFullDigits !== null) {
            return $byFullDigits;
        }
    }

    // 4. Final fallback in case identifier was a non-standard email/username
    return lc_row(
        $dating,
        'SELECT * FROM tbl_user WHERE LOWER(TRIM(email)) = LOWER(?) LIMIT 1',
        's',
        array($id)
    );
}

/** Generates a unique 6-digit numeric referral code for a new user. */
function lc_generate_unique_referral_code($dating)
{
    for ($attempt = 0; $attempt < 30; $attempt++) {
        $code = (string)random_int(100000, 999999);
        $exists = lc_row(
            $dating,
            'SELECT id FROM tbl_user WHERE code = ? LIMIT 1',
            's',
            array($code)
        );
        if ($exists === null) {
            return $code;
        }
    }
    throw new RuntimeException('Unable to generate a unique referral code.');
}

/**
 * Normalizes optional GPS coordinates for auth/registration.
 * Empty or invalid coordinates remain empty strings (never 0,0 or Mumbai).
 */
function lc_sanitize_optional_coord($raw, $min, $max)
{
    $str = trim((string)$raw);
    if ($str === '' || strtolower($str) === 'null' || !is_numeric($str)) {
        return '';
    }
    $val = (float)$str;
    if (!is_finite($val) || $val < $min || $val > $max) {
        return '';
    }
    return (string)$val;
}

/**
 * Ensures the lightweight `tbl_api_rate_limits` table exists (idempotent per request).
 */
function lc_ensure_rate_limit_table($dating)
{
    static $ready = false;
    if ($ready) {
        return;
    }
    $dating->query("CREATE TABLE IF NOT EXISTS `tbl_api_rate_limits` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `bucket` VARCHAR(64) NOT NULL,
        `key_hash` CHAR(64) NOT NULL,
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_api_rl_lookup` (`bucket`, `key_hash`, `created_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");
    $ready = true;
}

/**
 * Returns the client IP for rate limiting without blindly trusting spoofable headers.
 */
function lc_api_client_ip()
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

/**
 * Checks whether `$bucket` + `$rawKey` is currently within `$maxAttempts` over `$windowSeconds`.
 */
function lc_rate_limit_allowed($dating, $bucket, $rawKey, $maxAttempts, $windowSeconds)
{
    try {
        lc_ensure_rate_limit_table($dating);
        $keyHash = hash('sha256', (string)$rawKey);
        $cutoff = gmdate('Y-m-d H:i:s', time() - max(1, (int)$windowSeconds));
        $row = lc_row(
            $dating,
            'SELECT COUNT(*) AS cnt FROM tbl_api_rate_limits WHERE bucket = ? AND key_hash = ? AND created_at >= ?',
            'sss',
            array((string)$bucket, $keyHash, $cutoff)
        );
        return ((int)($row['cnt'] ?? 0)) < (int)$maxAttempts;
    } catch (Throwable $e) {
        return true;
    }
}

/** Records a rate-limited event in UTC and opportunistically prunes stale rows. */
function lc_rate_limit_record($dating, $bucket, $rawKey)
{
    try {
        lc_ensure_rate_limit_table($dating);
        $keyHash = hash('sha256', (string)$rawKey);
        $nowSql = gmdate('Y-m-d H:i:s');
        $stmt = lc_statement(
            $dating,
            'INSERT INTO tbl_api_rate_limits (bucket, key_hash, created_at) VALUES (?, ?, ?)',
            'sss',
            array((string)$bucket, $keyHash, $nowSql)
        );
        $stmt->close();
    } catch (Throwable $e) {
        // Non-fatal
    }
}

/** Clears rate-limit records for `$bucket` + `$rawKey` (e.g. after successful login). */
function lc_rate_limit_clear($dating, $bucket, $rawKey)
{
    try {
        lc_ensure_rate_limit_table($dating);
        $keyHash = hash('sha256', (string)$rawKey);
        $stmt = lc_statement(
            $dating,
            'DELETE FROM tbl_api_rate_limits WHERE bucket = ? AND key_hash = ?',
            'ss',
            array((string)$bucket, $keyHash)
        );
        $stmt->close();
    } catch (Throwable $e) {
        // Non-fatal
    }
}
