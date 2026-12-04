<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/SessionAuth.php';
require_once dirname(__DIR__) . '/inc/PushNotifier.php';

header('Content-Type: application/json; charset=utf-8');

if (!isset($dating) || !($dating instanceof mysqli) || $dating->connect_errno) {
    lc_json_response(500, false, 'Database connection unavailable.');
}

try {
    $data = lc_request_json();
    $uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
    $action = strtolower(trim((string)($data['action'] ?? 'register')));
    $token = trim((string)($data['token'] ?? ''));
    $platform = (string)($data['platform'] ?? 'web');
    $allDevices = !empty($data['all_devices']) && ($data['all_devices'] === true || $data['all_devices'] === 'true' || $data['all_devices'] === 1);

    if ($action === 'remove' || $action === 'delete' || $action === 'unregister') {
        $removed = lc_remove_fcm_token($dating, $uid, $token !== '' ? $token : null, $allDevices);
        lc_json_response(200, true, 'Push token removed.', array('removed' => $removed));
    }

    if ($token === '') {
        lc_json_response(422, false, 'A non-empty FCM token is required.');
    }

    lc_register_fcm_token($dating, $uid, $token, $platform);
    lc_json_response(200, true, 'Push token registered.', array(
        'platform' => lc_normalize_push_platform($platform),
    ));
} catch (InvalidArgumentException $e) {
    lc_json_response(422, false, $e->getMessage());
} catch (Throwable $e) {
    error_log('fcm_token.php error: ' . $e->getMessage());
    lc_json_response(500, false, 'Unable to update push token right now.');
}
