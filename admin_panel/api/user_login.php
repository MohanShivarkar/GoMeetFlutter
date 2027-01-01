<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/UserAuth.php';
require_once dirname(__DIR__) . '/inc/TotpMfa.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

try {
    $data = lc_request_json();
    $identifier = isset($data['mobile']) ? trim((string)$data['mobile']) : '';
    $password = isset($data['password']) ? (string)$data['password'] : '';
    $ccode = isset($data['ccode']) ? trim((string)$data['ccode']) : '';

    if ($identifier === '' || $password === '' || $ccode === '') {
        lc_json_response(400, false, 'Please enter your email or mobile number and password.');
    }

    $rlKey = lc_api_client_ip() . '|' . strtolower(lc_strip_invisible_unicode($identifier));
    if (!lc_rate_limit_allowed($dating, 'user_login_fail', $rlKey, 10, 900)) {
        lc_json_response(429, false, 'Too many failed login attempts. Please try again in 15 minutes.', array(
            'code' => 'RATE_LIMITED',
        ));
    }

    $user = lc_find_user_by_identifier($dating, $identifier, $ccode);
    $storedPassword = $user ? (string)($user['password'] ?? '') : '';
    $passwordCheck = $user
        ? lc_verify_user_password_detailed($storedPassword, $password)
        : array('verified' => false, 'needs_upgrade' => false, 'matched_plaintext' => null);

    if (!$user || empty($passwordCheck['verified'])) {
        lc_rate_limit_record($dating, 'user_login_fail', $rlKey);
        lc_json_response(401, false, 'Invalid Email/Mobile No or Password!!!');
    }

    lc_rate_limit_clear($dating, 'user_login_fail', $rlKey);

    if ((int)$user['status'] !== 1) {
        lc_json_response(
            403,
            false,
            'Your profile has been blocked by the administrator, preventing you from using our app as a regular user.'
        );
    }

    $uid = (int)$user['id'];

    // Opportunistically upgrade verified legacy plaintext or outdated hashes using a
    // conditional DB update (WHERE BINARY password = previous) to avoid clobbering concurrent changes.
    if (!empty($passwordCheck['needs_upgrade']) && is_string($passwordCheck['matched_plaintext'])) {
        lc_upgrade_user_password_if_needed($dating, $uid, $storedPassword, $passwordCheck['matched_plaintext']);
    }

    // If user has opted into TOTP 2FA, issue a short-lived challenge instead of full session token.
    if (lc_mfa_is_enabled($dating, $uid)) {
        $challenge = lc_mfa_create_challenge($dating, $uid);
        lc_json_response(200, true, 'Two-factor authentication required.', array(
            'mfa_required' => true,
            'challenge_id' => $challenge['challenge_id'],
            'challenge_expires_at' => $challenge['expires_at'],
        ));
    }

    $session = lc_issue_session_token($dating, $uid);
    lc_json_response(200, true, 'Login successfully!', array(
        'UserLogin' => lc_sanitize_user_for_client($user),
        'auth_token' => $session['token'],
        'token_expires_at' => $session['expires_at'],
    ));
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to sign in right now. Please try again.');
}
