<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserSafety.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
if (empty($data) && !empty($_POST)) {
    $data = $_POST;
}

$targetUid = lc_parse_user_id($data['target_uid'] ?? ($_REQUEST['target_uid'] ?? null));
$callerUid = lc_require_authenticated_uid($dating, $data['caller_uid'] ?? ($_REQUEST['caller_uid'] ?? null));
$callerName = trim(strip_tags((string)($data['caller_name'] ?? ($_REQUEST['caller_name'] ?? 'A LoveCloud user'))));
if ($callerName === '') {
    $callerName = 'A LoveCloud user';
}
$rawCallType = strtolower(trim((string)($data['call_type'] ?? ($_REQUEST['call_type'] ?? 'video'))));
$callType = in_array($rawCallType, array('audio', 'video'), true) ? $rawCallType : 'video';
$channelId = preg_replace('/[^a-zA-Z0-9_\-]/', '', (string)($data['channel_id'] ?? ($_REQUEST['channel_id'] ?? '')));

if ($targetUid === null) {
    lc_json_response(400, false, 'A valid target user is required.');
}

try {
    if ($callerUid !== null) {
        if ($callerUid === $targetUid) {
            lc_json_response(422, false, 'You cannot call your own profile.');
        }
        lc_require_active_user($dating, $callerUid);
        $blocked = lc_row(
            $dating,
            "SELECT id FROM tbl_action WHERE action = 'BLOCK' AND ((uid = ? AND profile_id = ?) OR (uid = ? AND profile_id = ?)) LIMIT 1",
            'iiii',
            array($callerUid, $targetUid, $targetUid, $callerUid)
        );
        if ($blocked !== null) {
            lc_json_response(403, false, 'This user is unavailable for calls.');
        }
    }

    $user = lc_require_active_user($dating, $targetUid);

    $cleanCcode = preg_replace('/[^0-9]/', '', (string)($user['ccode'] ?: '91'));
    $cleanMobile = preg_replace('/[^0-9]/', '', (string)($user['mobile'] ?? ''));
    if ($cleanMobile === '') {
        lc_json_response(422, false, 'No contact number is available for this user.');
    }
    $fullPhone = $cleanCcode . $cleanMobile;

    // Do not embed user IDs, room IDs, or phone numbers in the public WhatsApp URL.
    // The authenticated recipient's app resolves the active ringing call from Firestore `user_calls/{myUid}`.
    $appCallUrl = 'https://lovecloud24.com/app/#/call?type=' . urlencode($callType);
    $waMessage = 'Hi ' . $user['name'] . '! ' . $callerName . ' is calling you (' . strtoupper($callType) . " CALL) on LoveCloud.\n\nOpen app to answer:\n" . $appCallUrl;
    $waDirectLink = 'https://wa.me/' . $fullPhone . '?text=' . urlencode($waMessage);

    lc_json_response(200, true, 'Alert prepared successfully', array(
        'user_id' => (string)$user['id'],
        'user_name' => $user['name'],
        'whatsapp_link' => $waDirectLink,
        'message' => $waMessage,
    ));
} catch (InvalidArgumentException $exception) {
    lc_json_response(404, false, 'User not found.');
} catch (Throwable $exception) {
    error_log('WhatsApp call notify failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to prepare call alert. Please try again.');
}
