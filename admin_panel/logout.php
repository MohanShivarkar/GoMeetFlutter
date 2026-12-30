<?php
require_once __DIR__ . '/inc/Connection.php';
require_once __DIR__ . '/inc/AdminAuth.php';

lc_admin_start_session();
if (!empty($_SESSION['datingname'])) {
    lc_admin_audit_log($dating, 'admin_logout', 'admin_auth', (string)$_SESSION['datingname']);
}

$_SESSION = array();
if (ini_get('session.use_cookies')) {
    $params = session_get_cookie_params();
    setcookie(
        session_name(),
        '',
        time() - 42000,
        $params['path'],
        $params['domain'],
        $params['secure'],
        $params['httponly']
    );
}
if (session_status() === PHP_SESSION_ACTIVE) {
    session_destroy();
}

header('Location: index.php');
exit();
