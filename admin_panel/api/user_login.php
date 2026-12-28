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

    $user = lc_find_user_by_identifier($dating, $identifier, $ccode);
    if (!$user || !lc_verify_user_password((string)$user['password'], $password)) {
        lc_json_response(401, false, 'Invalid Email/Mobile No or Password!!!');
    }

    if ((int)$user['status'] !== 1) {
        lc_json_response(
            403,
            false,
            'Your profile has been blocked by the administrator, preventing you from using our app as a regular user.'
        );
    }

    $uid = (int)$user['id'];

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
