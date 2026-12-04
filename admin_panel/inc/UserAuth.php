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
 * Verifies a submitted password against the stored tbl_user.password value.
 * Supports modern password_hash() digests as well as legacy plaintext/md5
 * passwords already stored in existing UAT/prod databases via hash_equals.
 */
function lc_verify_user_password($stored, $candidate)
{
    if (!is_string($stored) || !is_string($candidate) || $stored === '' || $candidate === '') {
        return false;
    }
    $cleanCandidate = strip_tags($candidate);
    if ($cleanCandidate === '') {
        return false;
    }
    $info = password_get_info($stored);
    if (!empty($info['algo'])) {
        return password_verify($cleanCandidate, $stored);
    }
    return hash_equals($stored, $cleanCandidate);
}

/**
 * Finds a user by mobile number or email (trimmed).
 * When mobile lookup is used and $ccode is provided, prefers exact mobile+ccode
 * match first, falling back to mobile-only match to preserve compatibility with
 * legacy login requests that send default "+91" for international/US accounts.
 */
function lc_find_user_by_identifier($dating, $identifier, $ccode = '')
{
    $id = trim(strip_tags((string)$identifier));
    if ($id === '') {
        return null;
    }
    $normalizedCode = lc_normalize_ccode($ccode);
    if ($normalizedCode !== '' && strpos($id, '@') === false) {
        $exact = lc_row(
            $dating,
            'SELECT * FROM tbl_user WHERE mobile = ? AND ccode = ? LIMIT 1',
            'ss',
            array($id, $normalizedCode)
        );
        if ($exact !== null) {
            return $exact;
        }
    }
    return lc_row(
        $dating,
        'SELECT * FROM tbl_user WHERE mobile = ? OR LOWER(email) = LOWER(?) LIMIT 1',
        'ss',
        array($id, $id)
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
