<?php
/**
 * TOTP MFA Disable Endpoint (`POST /api/mfa_disable.php`)
 *
 * Requires valid Bearer session AND either current 6-digit TOTP code or account
 * password before disabling 2FA. Revokes other active sessions upon change.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/TotpMfa.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$session = lc_require_authenticated_session($dating, $data['uid'] ?? null);
$uid = (int)$session['uid'];
$user = $session['user'];

$code = trim((string)($data['code'] ?? ''));
$recoveryCode = trim((string)($data['recovery_code'] ?? ''));
$password = (string)($data['password'] ?? '');

if ($code === '' && $recoveryCode === '' && $password === '') {
    lc_json_response(400, false, 'Please provide your 6-digit authenticator code, recovery code, or account password to disable 2FA.');
}

lc_mfa_ensure_tables($dating);
$mfa = lc_row($dating, 'SELECT secret_enc, enabled, recovery_codes_json, last_used_step FROM tbl_user_mfa WHERE uid = ? LIMIT 1', 'i', array($uid));
if (!$mfa || (int)$mfa['enabled'] !== 1) {
    lc_json_response(200, true, 'Two-factor authentication is already disabled.', array('mfa_enabled' => false));
}

$authorized = false;
if ($code !== '') {
    $stripped = preg_replace('/\s+/', '', $code);
    if (preg_match('/^\d{6}$/', (string)$stripped)) {
        $secret = lc_mfa_decrypt_secret((string)$mfa['secret_enc']);
        if (lc_totp_verify_code($secret, (string)$stripped, (int)$mfa['last_used_step']) !== null) {
            $authorized = true;
        }
    } elseif ($recoveryCode === '') {
        $recoveryCode = $code;
    }
}
if (!$authorized && $recoveryCode !== '') {
    $normRec = strtoupper(preg_replace('/[^A-Za-z0-9]/', '', $recoveryCode));
    if ($normRec !== '') {
        $recHash = hash('sha256', $normRec);
        $storedHashes = json_decode((string)($mfa['recovery_codes_json'] ?? '[]'), true);
        if (is_array($storedHashes)) {
            foreach ($storedHashes as $h) {
                if (is_string($h) && hash_equals($h, $recHash)) {
                    $authorized = true;
                    break;
                }
            }
        }
    }
}
if (!$authorized && $password !== '') {
    $storedPassword = (string)($user['password'] ?? '');
    $pwCheck = lc_verify_user_password_detailed($storedPassword, $password);
    if (!empty($pwCheck['verified'])) {
        $authorized = true;
        if (!empty($pwCheck['needs_upgrade']) && is_string($pwCheck['matched_plaintext'])) {
            lc_upgrade_user_password_if_needed($dating, $uid, $storedPassword, $pwCheck['matched_plaintext']);
        }
    }
}

if (!$authorized) {
    lc_json_response(401, false, 'Invalid verification code or password.');
}

$del = lc_statement($dating, 'DELETE FROM tbl_user_mfa WHERE uid = ?', 'i', array($uid));
$del->close();

// Revoke other active sessions while keeping the current session alive
$nowSql = gmdate('Y-m-d H:i:s');
$rev = lc_statement(
    $dating,
    'UPDATE tbl_user_sessions SET revoked_at = ? WHERE uid = ? AND id <> ? AND revoked_at IS NULL',
    'sii',
    array($nowSql, $uid, (int)$session['session_id'])
);
$rev->close();

lc_json_response(200, true, 'Two-factor authentication has been disabled.', array('mfa_enabled' => false));
