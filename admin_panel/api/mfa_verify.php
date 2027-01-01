<?php
/**
 * TOTP MFA Login Challenge Verification Endpoint (`POST /api/mfa_verify.php`)
 *
 * Exchanges a valid single-use `challenge_id` + 6-digit TOTP `code` (or one-time
 * `recovery_code`) for a full Bearer session token.
 * Enforces 5-minute expiry, 5-attempt lockout, and single-use replay protection.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/TotpMfa.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$challengeId = trim((string)($data['challenge_id'] ?? ''));
$code = trim((string)($data['code'] ?? ''));
$recoveryCode = trim((string)($data['recovery_code'] ?? ''));

// Compatibility guard: if a cached client sends a non-6-digit recovery code in `code`,
// route it cleanly to `recovery_code`.
if ($code !== '' && $recoveryCode === '') {
    $strippedCode = preg_replace('/\s+/', '', $code);
    if (!preg_match('/^\d{6}$/', (string)$strippedCode)) {
        $recoveryCode = $code;
        $code = '';
    } else {
        $code = (string)$strippedCode;
    }
}

if ($challengeId === '' || ($code === '' && $recoveryCode === '')) {
    lc_json_response(400, false, 'challenge_id and either a 6-digit code or recovery_code are required.');
}

lc_mfa_ensure_tables($dating);
$challengeHash = hash('sha256', $challengeId);
$nowSql = gmdate('Y-m-d H:i:s');

$challenge = lc_row(
    $dating,
    'SELECT id, uid, attempts, expires_at, used_at FROM tbl_mfa_challenges WHERE challenge_hash = ? LIMIT 1',
    's',
    array($challengeHash)
);

if (!$challenge || $challenge['used_at'] !== null) {
    lc_json_response(401, false, 'Invalid or already-used verification challenge.', array('code' => 'MFA_CHALLENGE_INVALID'));
}

if (strtotime((string)$challenge['expires_at'] . ' UTC') < time()) {
    lc_json_response(401, false, 'Verification challenge expired. Please sign in again.', array('code' => 'MFA_CHALLENGE_EXPIRED'));
}

if ((int)$challenge['attempts'] >= LC_MFA_MAX_ATTEMPTS) {
    lc_json_response(429, false, 'Too many invalid attempts. Please sign in again.', array('code' => 'MFA_LOCKED'));
}

$uid = (int)$challenge['uid'];
$mfa = lc_row($dating, 'SELECT secret_enc, enabled, recovery_codes_json, last_used_step FROM tbl_user_mfa WHERE uid = ? LIMIT 1', 'i', array($uid));
if (!$mfa || (int)$mfa['enabled'] !== 1) {
    lc_json_response(400, false, 'MFA is not active for this account.');
}

$verified = false;
$matchedStep = null;
$remainingRecoveryHashes = null;

if ($code !== '') {
    $secret = lc_mfa_decrypt_secret((string)$mfa['secret_enc']);
    $matchedStep = lc_totp_verify_code($secret, $code, (int)$mfa['last_used_step']);
    if ($matchedStep !== null) {
        $verified = true;
    }
} elseif ($recoveryCode !== '') {
    $normRec = strtoupper(preg_replace('/[^A-Za-z0-9]/', '', $recoveryCode));
    $recHash = hash('sha256', $normRec);
    $storedHashes = json_decode((string)($mfa['recovery_codes_json'] ?? '[]'), true);
    if (is_array($storedHashes)) {
        foreach ($storedHashes as $idx => $h) {
            if (is_string($h) && hash_equals($h, $recHash)) {
                $verified = true;
                unset($storedHashes[$idx]);
                $remainingRecoveryHashes = array_values($storedHashes);
                break;
            }
        }
    }
}

if (!$verified) {
    $bump = lc_statement($dating, 'UPDATE tbl_mfa_challenges SET attempts = attempts + 1 WHERE id = ?', 'i', array((int)$challenge['id']));
    $bump->close();
    $left = max(0, LC_MFA_MAX_ATTEMPTS - ((int)$challenge['attempts'] + 1));
    lc_json_response(401, false, 'Invalid verification code. ' . $left . ' attempts remaining.', array(
        'code' => 'MFA_INVALID_CODE',
        'attempts_remaining' => $left,
    ));
}

// Atomically consume challenge so it cannot be replayed
$consume = lc_statement(
    $dating,
    'UPDATE tbl_mfa_challenges SET used_at = ? WHERE id = ? AND used_at IS NULL',
    'si',
    array($nowSql, (int)$challenge['id'])
);
$consumedRows = (int)$consume->affected_rows;
$consume->close();

if ($consumedRows !== 1) {
    lc_json_response(401, false, 'Verification challenge was already consumed.', array('code' => 'MFA_REPLAY_DETECTED'));
}

if ($matchedStep !== null) {
    $stepUpd = lc_statement($dating, 'UPDATE tbl_user_mfa SET last_used_step = ? WHERE uid = ?', 'ii', array($matchedStep, $uid));
    $stepUpd->close();
}
if ($remainingRecoveryHashes !== null) {
    $recJson = json_encode($remainingRecoveryHashes);
    $recUpd = lc_statement($dating, 'UPDATE tbl_user_mfa SET recovery_codes_json = ? WHERE uid = ?', 'si', array($recJson, $uid));
    $recUpd->close();
}

$user = lc_user($dating, $uid);
if (!$user || (int)$user['status'] !== 1) {
    lc_json_response(403, false, 'Account is inactive.');
}

$session = lc_issue_session_token($dating, $uid);
lc_json_response(200, true, 'Login successfully!', array(
    'UserLogin' => lc_sanitize_user_for_client($user),
    'auth_token' => $session['token'],
    'token_expires_at' => $session['expires_at'],
));
