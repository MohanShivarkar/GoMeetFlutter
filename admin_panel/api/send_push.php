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
    $senderUid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
    $receiverUid = lc_parse_user_id($data['receiver_id'] ?? null);
    if ($receiverUid === null || $receiverUid === $senderUid) {
        lc_json_response(422, false, 'A valid receiver_id is required.');
    }

    $receiver = lc_user($dating, $receiverUid);
    if (!$receiver || (int)$receiver['status'] !== 1) {
        lc_json_response(404, false, 'Recipient account not found.');
    }

    if (lc_is_blocked_between($dating, $senderUid, $receiverUid)) {
        lc_json_response(403, false, 'Notifications to this user are blocked.');
    }

    $type = strtolower(trim((string)($data['type'] ?? 'message')));
    if (!in_array($type, array('message', 'match', 'audio_call', 'video_call'), true)) {
        lc_json_response(422, false, 'Invalid notification type.');
    }

    $sender = lc_user($dating, $senderUid);
    $senderName = trim((string)($data['sender_name'] ?? ($sender['name'] ?? 'Someone')));
    $senderPic = trim((string)($data['sender_pic'] ?? ($sender['profile_pic'] ?? '')));
    if ($senderPic === '' && !empty($sender['other_pic'])) {
        $parts = explode('$;', (string)$sender['other_pic']);
        $senderPic = trim((string)$parts[0]);
    }

    $title = trim((string)($data['title'] ?? $senderName));
    $body = trim((string)($data['body'] ?? 'You have a new notification.'));
    $channelId = trim((string)($data['channel_id'] ?? ''));

    $pushData = array(
        'type' => $type,
        'id' => (string)$senderUid,
        'name' => $senderName,
        'propic' => $senderPic,
        'vcId' => $type === 'video_call' ? $channelId : '',
        'Audio' => $type === 'audio_call' ? $channelId : '',
        'channel_id' => $channelId,
    );

    $result = lc_send_fcm_push($dating, $receiverUid, $title, $body, $pushData, true);
    lc_json_response(200, true, 'Notification processed.', array(
        'push' => $result,
    ));
} catch (Throwable $e) {
    error_log('send_push.php error: ' . $e->getMessage());
    lc_json_response(500, false, 'Unable to dispatch notification right now.');
}
