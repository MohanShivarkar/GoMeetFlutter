<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/UserAuth.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $data = lc_request_json();
    $email = isset($data['email']) ? trim(strip_tags((string)$data['email'])) : '';

    if ($email === '' || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
        lc_json_response(400, false, 'Please provide a valid email address.');
    }

    $user = lc_row(
        $dating,
        'SELECT * FROM tbl_user WHERE LOWER(email) = LOWER(?) LIMIT 1',
        's',
        array($email)
    );

    if (!$user) {
        lc_json_response(201, false, 'Account Not Found!!');
    }

    if ((int)$user['status'] !== 1) {
        lc_json_response(
            403,
            false,
            'Your profile has been blocked by the administrator, preventing you from using our app as a regular user.'
        );
    }

    $session = lc_issue_session_token($dating, (int)$user['id']);
    lc_json_response(200, true, 'Login successfully!', array(
        'UserLogin' => lc_sanitize_user_for_client($user),
        'auth_token' => $session['token'],
        'token_expires_at' => $session['expires_at'],
    ));
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to sign in right now. Please try again.');
}
