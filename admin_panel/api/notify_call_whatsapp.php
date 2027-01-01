<?php
/**
 * Privacy-Safe Offline Call Alert Endpoint (`POST /api/notify_call_whatsapp.php`)
 *
 * Security hardening:
 * - POST-only (rejects GET / $_REQUEST parameter leakage).
 * - Requires authenticated Bearer session and enforces mutual match + block checks.
 * - Uses server-authoritative caller name from tbl_user (prevents spoofing).
 * - NEVER exposes target user's private phone number (`wa.me/<phone>` removed);
 *   dispatches an authenticated FCM call push and returns a phone-free share link.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserSafety.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/PushNotifier.php';
header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

if (PHP_SAPI !== 'cli' && strtoupper((string)($_SERVER['REQUEST_METHOD'] ?? 'POST')) !== 'POST') {
    lc_json_response(405, false, 'Method not allowed.');
}

$data = lc_request_json();
if (empty($data) && !empty($_POST)) {
    $data = $_POST;
}

$callerUid = lc_require_authenticated_uid($dating, $data['caller_uid'] ?? null);
$targetUid = lc_parse_user_id($data['target_uid'] ?? null);
$rawCallType = strtolower(trim((string)($data['call_type'] ?? 'video')));
$callType = in_array($rawCallType, array('audio', 'video'), true) ? $rawCallType : 'video';

if ($targetUid === null) {
    lc_json_response(400, false, 'A valid target user is required.');
}

if ($callerUid === $targetUid) {
    lc_json_response(422, false, 'You cannot call your own profile.');
}

try {
    $caller = lc_require_active_user($dating, $callerUid);
    if (lc_is_blocked_between($dating, $callerUid, $targetUid)) {
        lc_json_response(403, false, 'This user is unavailable for calls.');
    }

    // Require mutual match before preparing an offline call alert for another user
    $mutual = lc_row(
        $dating,
        "SELECT COUNT(DISTINCT uid) AS cnt
         FROM tbl_action
         WHERE action = 'LIKE'
           AND ((uid = ? AND profile_id = ?) OR (uid = ? AND profile_id = ?))",
        'iiii',
        array($callerUid, $targetUid, $targetUid, $callerUid)
    );
    if (!$mutual || (int)$mutual['cnt'] < 2) {
        lc_json_response(403, false, 'Offline call alerts are only available for mutual matches.', array(
            'code' => 'MATCH_REQUIRED',
        ));
    }

    $target = lc_require_active_user($dating, $targetUid);
    $callerName = trim(strip_tags((string)($caller['name'] ?? 'A LoveCloud user')));
    if ($callerName === '') {
        $callerName = 'A LoveCloud user';
    }
    $targetName = trim(strip_tags((string)($target['name'] ?? 'there')));

    // Privacy-safe call alert: NEVER embed target phone numbers, user IDs, or room IDs.
    $appCallUrl = 'https://lovecloud24.com/app/#/call?type=' . urlencode($callType);
    $shareMessage = 'Hi ' . $targetName . '! ' . $callerName . ' is calling you (' . strtoupper($callType) . " CALL) on LoveCloud.\n\nOpen app to answer:\n" . $appCallUrl;
    $waShareLink = 'https://wa.me/?text=' . urlencode($shareMessage);

    // Notify target via authenticated server-side FCM push (no phone PII disclosed)
    try {
        lc_send_fcm_push(
            $dating,
            $targetUid,
            'Incoming ' . ucfirst($callType) . ' Call',
            $callerName . ' is trying to reach you on LoveCloud.',
            array(
                'type' => $callType === 'audio' ? 'audio_call' : 'video_call',
                'id' => (string)$callerUid,
                'name' => $callerName,
            ),
            true
        );
    } catch (Throwable $ignore) {}

    lc_json_response(200, true, 'Alert prepared successfully', array(
        'user_id' => (string)$target['id'],
        'user_name' => $targetName,
        'whatsapp_link' => $waShareLink,
        'message' => $shareMessage,
    ));
} catch (InvalidArgumentException $exception) {
    lc_json_response(404, false, 'User not found.');
} catch (Throwable $exception) {
    error_log('Offline call notify failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to prepare call alert. Please try again.');
}
