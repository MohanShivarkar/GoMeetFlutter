<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/SessionAuth.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $session = lc_require_authenticated_session($dating);
    lc_json_response(200, true, 'Session is active.', array(
        'UserLogin' => lc_sanitize_user_for_client($session['user']),
        'token_expires_at' => $session['expires_at'],
    ));
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to verify session right now.');
}
