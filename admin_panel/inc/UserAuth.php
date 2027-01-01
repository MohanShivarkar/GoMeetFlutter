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
 * Verifies a submitted password against the stored tbl_user.password value.
 * Supports modern password_hash() digests as well as legacy plaintext/md5
 * passwords already stored in existing UAT/prod databases via hash_equals.
 * Checks raw password first, then falls back to strip_tags() for legacy hashes.
 */
function lc_verify_user_password($stored, $candidate)
{
    if (!is_string($stored) || !is_string($candidate) || $stored === '' || $candidate === '') {
        return false;
    }
    $info = password_get_info($stored);
    $isHashed = !empty($info['algo']);

    $candidates = array($candidate);
    $cleanCandidate = strip_tags($candidate);
    if ($cleanCandidate !== '' && $cleanCandidate !== $candidate) {
        $candidates[] = $cleanCandidate;
    }

    foreach ($candidates as $attempt) {
        if ($isHashed) {
            if (password_verify($attempt, $stored)) {
                return true;
            }
        } elseif (hash_equals($stored, $attempt)) {
            return true;
        }
    }
    return false;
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
