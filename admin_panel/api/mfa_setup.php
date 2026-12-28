<?php
/**
 * TOTP MFA Setup & Status Endpoint (`POST /api/mfa_setup.php`)
 *
 * Actions (authenticated via Bearer session):
 * - `status`: returns whether 2FA is enabled + remaining recovery codes count.
 * - `begin`: generates a new pending TOTP secret + `otpauth_uri` for QR scanning.
 * - `confirm`: verifies a 6-digit authenticator code, activates MFA, and returns
 *   8 single-use recovery backup codes (shown once).
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/TotpMfa.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$session = lc_require_authenticated_session($dating, $data['uid'] ?? null);
$uid = (int)$session['uid'];
$user = $session['user'];
$action = strtolower(trim((string)($data['action'] ?? 'status')));

lc_mfa_ensure_tables($dating);

if ($action === 'status') {
    $row = lc_row($dating, 'SELECT enabled, enabled_at, recovery_codes_json FROM tbl_user_mfa WHERE uid = ? LIMIT 1', 'i', array($uid));
    $hashes = ($row && !empty($row['recovery_codes_json'])) ? json_decode((string)$row['recovery_codes_json'], true) : array();
    lc_json_response(200, true, 'MFA status loaded.', array(
        'mfa_enabled' => $row !== null && (int)$row['enabled'] === 1,
        'enabled_at' => $row['enabled_at'] ?? null,
        'recovery_codes_remaining' => is_array($hashes) ? count($hashes) : 0,
    ));
}

if ($action === 'begin') {
    $secret = lc_totp_generate_secret();
    $enc = lc_mfa_encrypt_secret($secret);
    $stmt = lc_statement(
        $dating,
        'INSERT INTO tbl_user_mfa (uid, secret_enc, enabled, last_used_step) VALUES (?, ?, 0, 0)
         ON DUPLICATE KEY UPDATE secret_enc = IF(enabled = 1, secret_enc, VALUES(secret_enc))',
        'is',
        array($uid, $enc)
    );
    $stmt->close();

    // If already enabled, do not overwrite active secret
    if (lc_mfa_is_enabled($dating, $uid)) {
        lc_json_response(409, false, 'Two-factor authentication is already enabled on this account.');
    }

    $label = trim((string)($user['email'] ?? $user['mobile'] ?? ('user_' . $uid)));
    lc_json_response(200, true, 'Scan this secret in your authenticator app and confirm with a 6-digit code.', array(
        'manual_secret' => $secret,
        'otpauth_uri' => lc_totp_otpauth_uri($label, $secret),
    ));
}

if ($action === 'confirm') {
    $code = trim((string)($data['code'] ?? ''));
    $row = lc_row($dating, 'SELECT secret_enc, enabled, last_used_step FROM tbl_user_mfa WHERE uid = ? LIMIT 1', 'i', array($uid));
    if (!$row) {
        lc_json_response(400, false, 'Please start 2FA setup first.');
    }
    if ((int)$row['enabled'] === 1) {
        lc_json_response(409, false, 'Two-factor authentication is already enabled.');
    }

    $secret = lc_mfa_decrypt_secret((string)$row['secret_enc']);
    $matchedStep = lc_totp_verify_code($secret, $code, (int)$row['last_used_step']);
    if ($matchedStep === null) {
        lc_json_response(401, false, 'Invalid or expired 6-digit authenticator code.');
    }

    $recovery = lc_mfa_generate_recovery_codes(8);
    $hashesJson = json_encode($recovery['hashes']);
    $nowSql = gmdate('Y-m-d H:i:s');

    $upd = lc_statement(
        $dating,
        'UPDATE tbl_user_mfa SET enabled = 1, recovery_codes_json = ?, last_used_step = ?, enabled_at = ? WHERE uid = ?',
        'sisi',
        array($hashesJson, $matchedStep, $nowSql, $uid)
    );
    $upd->close();

    lc_json_response(200, true, 'Two-factor authentication enabled! Save these recovery codes safely.', array(
        'mfa_enabled' => true,
        'recovery_codes' => $recovery['plain'],
    ));
}

lc_json_response(400, false, 'Invalid action. Expected status, begin, or confirm.');
