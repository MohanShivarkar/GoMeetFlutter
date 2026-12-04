<?php
/**
 * Opaque Bearer Session Token Engine for LoveCloud User-Facing PHP REST APIs.
 *
 * Security model:
 * - Issues 256-bit cryptographically random tokens (64 hex chars) on login/signup.
 * - Stores ONLY SHA-256 hashes in `tbl_user_sessions` (plaintext tokens never hit MySQL).
 * - Enforces Bearer token verification + `uid` ownership match on all user-scoped APIs,
 *   completely closing client `uid` spoofing (returns 401 AUTH_REQUIRED or 403 Forbidden).
 * - Revokes sessions cleanly on logout, password reset, password change, and account deletion.
 * - Strips `password` from all `UserLogin` JSON payloads via `lc_sanitize_user_for_client`.
 */
require_once __DIR__ . '/UserSafety.php';

const LC_SESSION_TTL_SECONDS = 2592000; // 30 days

/** Ensures `tbl_user_sessions` exists (cached per request, idempotent). */
function lc_ensure_session_table($dating)
{
    static $initialized = false;
    if ($initialized) {
        return;
    }
    $sql = "CREATE TABLE IF NOT EXISTS `tbl_user_sessions` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `uid` INT NOT NULL,
        `token_hash` CHAR(64) NOT NULL,
        `device_info` VARCHAR(255) NOT NULL DEFAULT '',
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `last_used_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `expires_at` DATETIME NOT NULL,
        `revoked_at` DATETIME NULL DEFAULT NULL,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uniq_token_hash` (`token_hash`),
        KEY `idx_user_sessions_uid_active` (`uid`, `revoked_at`, `expires_at`),
        KEY `idx_user_sessions_expires` (`expires_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci";

    if (!$dating->query($sql)) {
        throw new RuntimeException('Unable to initialize user session storage.');
    }
    $initialized = true;
}

/**
 * Strips sensitive fields (such as `password`) from a `tbl_user` row before
 * sending `UserLogin` back to the client.
 */
function lc_sanitize_user_for_client($user)
{
    if (!is_array($user)) {
        return $user;
    }
    if (array_key_exists('password', $user)) {
        $user['has_password'] = trim((string)($user['password'] ?? '')) !== '';
        unset($user['password']);
    }
    return $user;
}

/** Extracts raw Bearer token from Authorization or X-Auth-Token headers. */
function lc_extract_bearer_token()
{
    $candidates = array();

    if (!empty($_SERVER['HTTP_AUTHORIZATION'])) {
        $candidates[] = (string)$_SERVER['HTTP_AUTHORIZATION'];
    }
    if (!empty($_SERVER['REDIRECT_HTTP_AUTHORIZATION'])) {
        $candidates[] = (string)$_SERVER['REDIRECT_HTTP_AUTHORIZATION'];
    }
    if (!empty($_SERVER['HTTP_X_AUTH_TOKEN'])) {
        $candidates[] = 'Bearer ' . trim((string)$_SERVER['HTTP_X_AUTH_TOKEN']);
    }

    if (function_exists('getallheaders')) {
        $headers = @getallheaders();
        if (is_array($headers)) {
            foreach ($headers as $k => $v) {
                $lk = strtolower((string)$k);
                if ($lk === 'authorization' && is_string($v) && trim($v) !== '') {
                    $candidates[] = $v;
                } elseif ($lk === 'x-auth-token' && is_string($v) && trim($v) !== '') {
                    $candidates[] = 'Bearer ' . trim($v);
                }
            }
        }
    }

    foreach ($candidates as $rawHeader) {
        if (preg_match('/^\s*Bearer\s+([A-Fa-f0-9]{64})\s*$/', $rawHeader, $matches)) {
            return strtolower($matches[1]);
        }
    }
    return null;
}

/** Computes the canonical SHA-256 digest stored in `tbl_user_sessions.token_hash`. */
function lc_hash_session_token($rawToken)
{
    return hash('sha256', (string)$rawToken);
}

/**
 * Issues a new 256-bit Bearer session token for `$uid` and persists its hash.
 * Returns `array('token' => string, 'expires_at' => string ISO-8601 UTC)`.
 */
function lc_issue_session_token($dating, $uid, $ttlSeconds = LC_SESSION_TTL_SECONDS)
{
    lc_ensure_session_table($dating);

    $uidInt = (int)$uid;
    if ($uidInt <= 0) {
        throw new InvalidArgumentException('Valid user ID required to issue session token.');
    }

    $rawToken = bin2hex(random_bytes(32));
    $tokenHash = lc_hash_session_token($rawToken);
    $nowTs = time();
    $expTs = $nowTs + max(300, (int)$ttlSeconds);
    $nowSql = gmdate('Y-m-d H:i:s', $nowTs);
    $expSql = gmdate('Y-m-d H:i:s', $expTs);
    $expIso = gmdate('Y-m-d\TH:i:s\Z', $expTs);

    $ua = isset($_SERVER['HTTP_USER_AGENT']) ? trim(strip_tags((string)$_SERVER['HTTP_USER_AGENT'])) : '';
    $deviceInfo = substr($ua, 0, 250);

    $stmt = lc_statement(
        $dating,
        'INSERT INTO tbl_user_sessions (uid, token_hash, device_info, created_at, last_used_at, expires_at)
         VALUES (?, ?, ?, ?, ?, ?)',
        'isssss',
        array($uidInt, $tokenHash, $deviceInfo, $nowSql, $nowSql, $expSql)
    );
    $stmt->close();

    // Opportunistically prune expired/old revoked sessions for this user.
    try {
        $prune = lc_statement(
            $dating,
            'DELETE FROM tbl_user_sessions WHERE uid = ? AND (expires_at < ? OR revoked_at IS NOT NULL)',
            'is',
            array($uidInt, $nowSql)
        );
        $prune->close();
    } catch (Throwable $e) {
        // Non-fatal cleanup
    }

    return array(
        'token' => $rawToken,
        'expires_at' => $expIso,
    );
}

/**
 * Validates a raw Bearer token against `tbl_user_sessions` + active `tbl_user`.
 * Returns session metadata + active user row, or `null` if invalid/expired/revoked.
 */
function lc_validate_session_token($dating, $rawToken)
{
    if (!is_string($rawToken) || !preg_match('/^[a-f0-9]{64}$/', $rawToken)) {
        return null;
    }
    lc_ensure_session_table($dating);

    $hash = lc_hash_session_token($rawToken);
    $nowSql = gmdate('Y-m-d H:i:s');

    $session = lc_row(
        $dating,
        'SELECT id, uid, last_used_at, expires_at
         FROM tbl_user_sessions
         WHERE token_hash = ? AND revoked_at IS NULL AND expires_at > ?
         LIMIT 1',
        'ss',
        array($hash, $nowSql)
    );
    if (!$session) {
        return null;
    }

    $user = lc_user($dating, (int)$session['uid']);
    if (!$user || (int)$user['status'] !== 1) {
        return null;
    }

    // Touch last_used_at at most every 5 minutes to avoid excessive writes.
    $lastUsed = strtotime((string)$session['last_used_at'] . ' UTC');
    if ($lastUsed === false || (time() - $lastUsed) > 300) {
        try {
            $touch = lc_statement(
                $dating,
                'UPDATE tbl_user_sessions SET last_used_at = ? WHERE id = ?',
                'si',
                array($nowSql, (int)$session['id'])
            );
            $touch->close();
        } catch (Throwable $e) {
            // Non-fatal timestamp touch
        }
    }

    $expTs = strtotime((string)$session['expires_at'] . ' UTC');
    return array(
        'session_id' => (int)$session['id'],
        'uid' => (int)$session['uid'],
        'expires_at' => $expTs !== false ? gmdate('Y-m-d\TH:i:s\Z', $expTs) : (string)$session['expires_at'],
        'user' => $user,
    );
}

/**
 * Authenticates the incoming request and returns the verified session record.
 * Fails closed with 401 AUTH_REQUIRED when missing/invalid/expired/revoked,
 * and 403 Forbidden if `$claimedUid` does not match the authenticated user.
 */
function lc_require_authenticated_session($dating, $claimedUid = null)
{
    $rawToken = lc_extract_bearer_token();
    $session = $rawToken !== null ? lc_validate_session_token($dating, $rawToken) : null;

    if ($session === null) {
        // Explicit opt-in legacy fallback ONLY when LOVECLOUD_ALLOW_LEGACY_UID=1 is set.
        if (getenv('LOVECLOUD_ALLOW_LEGACY_UID') === '1' && $claimedUid !== null) {
            $legacyUid = lc_parse_user_id($claimedUid);
            if ($legacyUid !== null) {
                $user = lc_user($dating, $legacyUid);
                if ($user && (int)$user['status'] === 1) {
                    return array(
                        'session_id' => 0,
                        'uid' => $legacyUid,
                        'expires_at' => null,
                        'user' => $user,
                    );
                }
            }
        }
        lc_json_response(
            401,
            false,
            'Session expired or unauthorized. Please sign in again.',
            array('code' => 'AUTH_REQUIRED')
        );
    }

    if ($claimedUid !== null && trim((string)$claimedUid) !== '') {
        $parsedClaim = lc_parse_user_id($claimedUid);
        if ($parsedClaim === null || $parsedClaim !== $session['uid']) {
            lc_json_response(
                403,
                false,
                'You are not authorized to act on behalf of another account.',
                array('code' => 'UID_MISMATCH')
            );
        }
    }

    return $session;
}

/** Convenience wrapper returning the verified authenticated user ID (int). */
function lc_require_authenticated_uid($dating, $claimedUid = null)
{
    $session = lc_require_authenticated_session($dating, $claimedUid);
    return (int)$session['uid'];
}

/** Revokes the current Bearer token (returns rows revoked: 0 or 1). */
function lc_revoke_current_session($dating, $rawToken = null)
{
    lc_ensure_session_table($dating);
    $token = $rawToken !== null ? $rawToken : lc_extract_bearer_token();
    if (!is_string($token) || !preg_match('/^[a-f0-9]{64}$/', $token)) {
        return 0;
    }
    $hash = lc_hash_session_token($token);
    $nowSql = gmdate('Y-m-d H:i:s');
    $stmt = lc_statement(
        $dating,
        'UPDATE tbl_user_sessions SET revoked_at = ? WHERE token_hash = ? AND revoked_at IS NULL',
        'ss',
        array($nowSql, $hash)
    );
    $affected = (int)$stmt->affected_rows;
    $stmt->close();
    return $affected;
}

/**
 * Revokes all active sessions for `$uid` (optionally keeping `$exceptSessionId`,
 * e.g. when the user updates their password while signed in).
 */
function lc_revoke_all_user_sessions($dating, $uid, $exceptSessionId = null)
{
    lc_ensure_session_table($dating);
    $uidInt = (int)$uid;
    if ($uidInt <= 0) {
        return 0;
    }
    $nowSql = gmdate('Y-m-d H:i:s');
    if ($exceptSessionId !== null && (int)$exceptSessionId > 0) {
        $stmt = lc_statement(
            $dating,
            'UPDATE tbl_user_sessions SET revoked_at = ? WHERE uid = ? AND revoked_at IS NULL AND id <> ?',
            'sii',
            array($nowSql, $uidInt, (int)$exceptSessionId)
        );
    } else {
        $stmt = lc_statement(
            $dating,
            'UPDATE tbl_user_sessions SET revoked_at = ? WHERE uid = ? AND revoked_at IS NULL',
            'si',
            array($nowSql, $uidInt)
        );
    }
    $affected = (int)$stmt->affected_rows;
    $stmt->close();
    return $affected;
}
