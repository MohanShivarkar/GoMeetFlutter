<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/SessionAuth.php';
require_once dirname(__DIR__) . '/inc/UserAuth.php';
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

    $pushRlKey = 'sender_' . $senderUid;
    if (!lc_rate_limit_allowed($dating, 'send_push', $pushRlKey, 30, 60)) {
        lc_json_response(429, false, 'You are sending notifications too quickly. Please wait a moment.', array(
            'code' => 'RATE_LIMITED',
        ));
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

    // Use server-authoritative sender name and avatar (never trust client-spoofed sender metadata)
    $sender = lc_user($dating, $senderUid);
    $senderName = trim((string)($sender['name'] ?? 'Someone'));
    if ($senderName === '') {
        $senderName = 'Someone';
    }
    $senderPic = trim((string)($sender['profile_pic'] ?? ''));
    if ($senderPic === '' && !empty($sender['other_pic'])) {
        $parts = explode('$;', (string)$sender['other_pic']);
        $senderPic = trim((string)$parts[0]);
    }

    $title = trim(strip_tags((string)($data['title'] ?? $senderName)));
    if ($title === '' || strlen($title) > 120) {
        $title = $senderName;
    }
    if (in_array($type, array('audio_call', 'video_call'), true)) {
        $title = $senderName;
    }
    $body = trim(strip_tags((string)($data['body'] ?? 'You have a new notification.')));
    if ($body === '') {
        $body = 'You have a new notification.';
    }
    $body = substr($body, 0, 240);
    $channelId = preg_replace('/[^A-Za-z0-9_\-]/', '', (string)($data['channel_id'] ?? ''));

    lc_rate_limit_record($dating, 'send_push', $pushRlKey);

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
