<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/SessionAuth.php';
require_once dirname(__DIR__) . '/inc/PushNotifier.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $data = lc_request_json();
    $allDevices = !empty($data['all_devices']) && ($data['all_devices'] === true || $data['all_devices'] === 'true' || $data['all_devices'] === 1 || $data['all_devices'] === '1');
    $fcmToken = isset($data['fcm_token']) ? trim((string)$data['fcm_token']) : '';
    $rawToken = lc_extract_bearer_token();

    if ($rawToken === null) {
        // Idempotent logout if client already has no token
        lc_json_response(200, true, 'Logged out successfully.');
    }

    $session = lc_validate_session_token($dating, $rawToken);
    if ($session !== null) {
        try {
            if ($allDevices) {
                lc_remove_fcm_token($dating, $session['uid'], null, true);
            } elseif ($fcmToken !== '') {
                lc_remove_fcm_token($dating, $session['uid'], $fcmToken, false);
            }
        } catch (Throwable $e) {
            error_log('logout.php FCM cleanup error: ' . $e->getMessage());
        }
    }

    if ($allDevices) {
        if ($session !== null) {
            lc_revoke_all_user_sessions($dating, $session['uid']);
        } else {
            lc_revoke_current_session($dating, $rawToken);
        }
    } else {
        lc_revoke_current_session($dating, $rawToken);
    }

    lc_json_response(200, true, 'Logged out successfully.');
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to log out right now.');
}
