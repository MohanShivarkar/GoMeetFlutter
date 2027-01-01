<?php
/**
 * User-facing safety and account-control helpers: blocked list, unblock,
 * reporting and account deletion. Reuses the prepared-statement helpers and
 * profile payload from DiscoveryMatch.php so responses stay compatible with
 * the discovery/match endpoints.
 *
 * Data compatibility notes:
 * - Blocks are directional `tbl_action` rows with action = 'BLOCK'.
 * - `report.uid` is the reporting user and `report.reporter_id` is the
 *   reported profile. This is the semantics the Flutter client has always
 *   written; it is preserved here.
 */
require_once __DIR__ . '/DiscoveryMatch.php';

const LC_REPORT_COMMENT_MAX = 1000;
const LC_REPORT_COOLDOWN_HOURS = 24;

function lc_json_response($httpCode, $result, $message, $extra = array())
{
    http_response_code($httpCode);
    echo json_encode(array_merge(array(
        'ResponseCode' => (string)$httpCode,
        'Result' => $result ? 'true' : 'false',
        'ResponseMsg' => $message,
    ), $extra));
    exit();
}

function lc_request_json()
{
    $data = json_decode(file_get_contents('php://input'), true);
    return is_array($data) ? $data : array();
}

function lc_require_active_user($dating, $uid)
{
    $viewer = lc_user($dating, $uid);
    if (!$viewer || (int)$viewer['status'] !== 1) {
        throw new InvalidArgumentException('User is unavailable.');
    }
    return $viewer;
}

/** Profiles the user has blocked, newest block first. */
function lc_blocked_profiles($dating, $uid, $lat = null, $long = null)
{
    $viewer = lc_require_active_user($dating, $uid);
    $profiles = lc_rows(
        $dating,
        "SELECT u.*, MAX(a.id) AS block_action_id FROM tbl_action a
         JOIN tbl_user u ON u.id = a.profile_id
         WHERE a.uid = ? AND a.action = 'BLOCK' AND u.status = 1
         GROUP BY u.id ORDER BY block_action_id DESC",
        'i',
        array($uid)
    );
    $coordinates = lc_resolve_coordinates($viewer, $lat, $long);
    $result = array();
    foreach ($profiles as $profile) {
        $result[] = lc_profile_payload($viewer, $profile, $coordinates);
    }
    return $result;
}

/** IDs blocked by the user and IDs that blocked the user. */
function lc_block_ids($dating, $uid)
{
    $byMe = array();
    foreach (lc_rows($dating, "SELECT DISTINCT profile_id FROM tbl_action WHERE uid = ? AND action = 'BLOCK'", 'i', array($uid)) as $row) {
        $byMe[] = (string)$row['profile_id'];
    }
    $byOther = array();
    foreach (lc_rows($dating, "SELECT DISTINCT uid FROM tbl_action WHERE profile_id = ? AND action = 'BLOCK'", 'i', array($uid)) as $row) {
        $byOther[] = (string)$row['uid'];
    }
    return array($byMe, $byOther);
}

/** Returns true if either user has blocked the other. */
function lc_is_blocked_between($dating, $uidA, $uidB)
{
    $a = (int)$uidA;
    $b = (int)$uidB;
    if ($a <= 0 || $b <= 0 || $a === $b) {
        return false;
    }
    $row = lc_row(
        $dating,
        "SELECT id FROM tbl_action
         WHERE action = 'BLOCK'
           AND ((uid = ? AND profile_id = ?) OR (uid = ? AND profile_id = ?))
         LIMIT 1",
        'iiii',
        array($a, $b, $b, $a)
    );
    return $row !== null;
}

/** Removes the user's own block on a profile. Returns number of rows removed. */
function lc_unblock_profile($dating, $uid, $profileId)
{
    if ($uid === $profileId) {
        throw new InvalidArgumentException('You cannot unblock your own profile.');
    }
    lc_require_active_user($dating, $uid);
    $statement = lc_statement(
        $dating,
        "DELETE FROM tbl_action WHERE uid = ? AND profile_id = ? AND action = 'BLOCK'",
        'ii',
        array($uid, $profileId)
    );
    $removed = $statement->affected_rows;
    $statement->close();
    return $removed;
}

function lc_normalize_report_comment($comment)
{
    if (!is_string($comment)) {
        return '';
    }
    $comment = trim(preg_replace('/\s+/u', ' ', strip_tags($comment)));
    if (function_exists('mb_substr')) {
        return mb_substr($comment, 0, LC_REPORT_COMMENT_MAX, 'UTF-8');
    }
    return substr($comment, 0, LC_REPORT_COMMENT_MAX);
}

/**
 * Stores a report. Returns array('created' => bool, 'blocked' => bool).
 * A duplicate report of the same profile within the cooldown window is not
 * stored again (idempotent retries), but an optional block is still applied.
 */
function lc_save_report($dating, $uid, $profileId, $comment, $alsoBlock = false)
{
    if ($uid === $profileId) {
        throw new InvalidArgumentException('You cannot report your own profile.');
    }
    lc_require_active_user($dating, $uid);
    $target = lc_user($dating, $profileId);
    if (!$target) {
        throw new InvalidArgumentException('This profile is no longer available.');
    }

    $recent = lc_row(
        $dating,
        'SELECT id FROM report WHERE uid = ? AND reporter_id = ? AND report_date >= DATE_SUB(CURDATE(), INTERVAL ? HOUR) LIMIT 1',
        'iii',
        array($uid, $profileId, LC_REPORT_COOLDOWN_HOURS)
    );
    $created = false;
    if ($recent === null) {
        $statement = lc_statement(
            $dating,
            'INSERT INTO report (uid, reporter_id, comment, report_date) VALUES (?, ?, ?, ?)',
            'iiss',
            array($uid, $profileId, $comment, date('Y-m-d H:i:s'))
        );
        $statement->close();
        $created = true;
    }

    $blocked = false;
    if ($alsoBlock) {
        lc_save_block_action($dating, $uid, $profileId);
        $blocked = true;
    }
    return array('created' => $created, 'blocked' => $blocked);
}

/**
 * Verifies an account's stored password (delegates to UserAuth.php when available,
 * rejecting malformed/unsupported hash formats and supporting PASSWORD_DEFAULT hashes
 * plus legacy plaintext values via constant-time hash_equals).
 */
function lc_safety_verify_password($stored, $candidate)
{
    if (function_exists('lc_verify_user_password')) {
        return lc_verify_user_password($stored, $candidate);
    }
    if (!is_string($stored) || !is_string($candidate) || trim($stored) === '' || $candidate === '') {
        return false;
    }
    if (strpos($stored, "\0") !== false || strpos($candidate, "\0") !== false) {
        return false;
    }
    $isValidBcrypt = (preg_match('/^\$2[ayb]\$(0[4-9]|[12]\d|3[01])\$[A-Za-z0-9.\/]{53}$/', $stored) === 1);
    $isValidArgon2 = (preg_match('/^\$argon2(i|id)\$v=\d+\$m=\d+,t=\d+,p=\d+\$[A-Za-z0-9+\/]+\$[A-Za-z0-9+\/]+$/', $stored) === 1);
    $isHashPrefix = (preg_match('/^\$(?:2[axyb]?|argon2(?:i|id|d)?|1|5|6|P|H|apr1|md5|sha\d*|pbkdf2|scrypt)\$/i', $stored) === 1);
    if ($isHashPrefix && !$isValidBcrypt && !$isValidArgon2) {
        return false;
    }

    $candidates = array($candidate);
    $clean = strip_tags($candidate);
    if ($clean !== '' && $clean !== $candidate) {
        $candidates[] = $clean;
    }

    if ($isValidBcrypt || $isValidArgon2) {
        foreach ($candidates as $attempt) {
            if (password_verify($attempt, $stored)) {
                return true;
            }
        }
        return false;
    }
    foreach ($candidates as $attempt) {
        if (hash_equals($stored, $attempt)) {
            return true;
        }
    }
    return false;
}

/**
 * Verifies that a supplied confirmation identifier matches the authenticated
 * user's registered email or mobile number (for passwordless OTP/social accounts).
 */
function lc_matches_account_identifier($user, $candidate)
{
    $raw = trim(strip_tags((string)$candidate));
    if ($raw === '') {
        return false;
    }
    $storedEmail = strtolower(trim((string)($user['email'] ?? '')));
    if ($storedEmail !== '' && hash_equals($storedEmail, strtolower($raw))) {
        return true;
    }
    $candidateDigits = preg_replace('/[^0-9]/', '', $raw);
    $mobileDigits = preg_replace('/[^0-9]/', '', (string)($user['mobile'] ?? ''));
    $ccodeDigits = preg_replace('/[^0-9]/', '', (string)($user['ccode'] ?? ''));
    if ($candidateDigits !== '' && $mobileDigits !== '') {
        if (hash_equals($mobileDigits, $candidateDigits)) {
            return true;
        }
        if ($ccodeDigits !== '' && hash_equals($ccodeDigits . $mobileDigits, $candidateDigits)) {
            return true;
        }
    }
    return false;
}

/**
 * Permanently removes a user's personal data while keeping the row id for
 * financial/moderation history (payments, wallet, reports). Relationship rows
 * (likes, passes, views, blocks) in both directions are deleted so the user
 * disappears from every discovery/match/likes list immediately.
 *
 * Caller must already be authenticated via Bearer session (`lc_require_authenticated_uid`).
 * - Password-based accounts require current password confirmation.
 * - Passwordless (OTP/social) accounts require explicit confirmation phrase
 *   (`DELETE`) plus matching account email or mobile number (when present).
 * Returns the list of uploaded media paths that were detached.
 */
function lc_delete_account($dating, $uid, $password = '', $confirmPhrase = '', $confirmIdentifier = '')
{
    $transactionStarted = false;
    try {
        if (!$dating->begin_transaction()) {
            throw new RuntimeException('Unable to begin account deletion.');
        }
        $transactionStarted = true;

        $user = lc_row($dating, 'SELECT * FROM tbl_user WHERE id = ? FOR UPDATE', 'i', array($uid));
        if (!$user || (int)$user['status'] !== 1) {
            throw new InvalidArgumentException('This account is unavailable.');
        }
        $stored = trim((string)($user['password'] ?? ''));
        if ($stored !== '') {
            $candidate = is_string($password) ? $password : '';
            if ($candidate === '') {
                throw new DomainException('Please enter your password to delete your account.', 422);
            }
            if (!lc_safety_verify_password($stored, $candidate)) {
                throw new DomainException('The password you entered is incorrect.', 403);
            }
        } else {
            $phrase = strtoupper(trim((string)$confirmPhrase));
            if ($phrase !== 'DELETE') {
                throw new DomainException('Type DELETE to confirm permanent account deletion.', 422);
            }
            $hasContact = trim((string)($user['email'] ?? '')) !== '' ||
                preg_replace('/[^0-9]/', '', (string)($user['mobile'] ?? '')) !== '';
            if ($hasContact && !lc_matches_account_identifier($user, $confirmIdentifier)) {
                throw new DomainException('Please confirm with your registered email or mobile number.', 403);
            }
        }

        $media = lc_profile_images($user);
        if (!empty($user['profile_pic'])) {
            $media[] = trim($user['profile_pic']);
        }
        if (!empty($user['identity_picture'])) {
            $media[] = trim($user['identity_picture']);
        }

        $statement = lc_statement($dating, 'DELETE FROM tbl_action WHERE uid = ? OR profile_id = ?', 'ii', array($uid, $uid));
        $statement->close();
        $statement = lc_statement($dating, 'DELETE FROM tbl_notification WHERE uid = ?', 'i', array($uid));
        $statement->close();

        // Revoke any active Bearer session tokens for this deleted account.
        if (function_exists('lc_revoke_all_user_sessions')) {
            lc_revoke_all_user_sessions($dating, $uid);
        }

        $placeholder = 'deleted_' . $uid;
        $statement = lc_statement(
            $dating,
            "UPDATE tbl_user SET status = 0, name = 'Deleted User', mobile = ?, email = ?, password = '',
                profile_bio = '', profile_pic = '', other_pic = '', identity_picture = NULL,
                lats = '', longs = '', interest = '', language = '', height = NULL,
                is_subscribe = 0, is_verify = 0
             WHERE id = ?",
            'ssi',
            array($placeholder, $placeholder . '@deleted.invalid', $uid)
        );
        $statement->close();

        if (!$dating->commit()) {
            throw new RuntimeException('Unable to delete account.');
        }
        $transactionStarted = false;
        return array_values(array_unique(array_filter($media)));
    } catch (Throwable $exception) {
        if ($transactionStarted) {
            $dating->rollback();
        }
        throw $exception;
    }
}

/**
 * Deletes detached upload files, restricted to the admin_panel/images tree so
 * a stored value can never cause deletion outside the upload directory.
 * Shared/bundled placeholder images (referenced by another user) are kept.
 */
function lc_remove_uploaded_media($dating, $paths)
{
    $root = realpath(dirname(__DIR__) . '/images');
    if ($root === false) {
        return 0;
    }
    $removed = 0;
    foreach ($paths as $path) {
        $file = realpath(dirname(__DIR__) . '/' . ltrim(str_replace('\\', '/', $path), '/'));
        if ($file === false || strpos($file, $root . DIRECTORY_SEPARATOR) !== 0 || !is_file($file)) {
            continue;
        }
        $like = '%' . $path . '%';
        $shared = lc_row(
            $dating,
            'SELECT id FROM tbl_user WHERE profile_pic = ? OR other_pic LIKE ? OR identity_picture = ? LIMIT 1',
            'sss',
            array($path, $like, $path)
        );
        if ($shared !== null) {
            continue;
        }
        if (@unlink($file)) {
            $removed++;
        }
    }
    return $removed;
}
