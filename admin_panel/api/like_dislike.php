<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/PushNotifier.php';
header('Content-Type: application/json');

function lc_action_response($code, $success, $message, $isMatch = false, $matchCreated = false)
{
    http_response_code($code);
    echo json_encode(array(
        'ResponseCode' => (string)$code,
        'Result' => $success ? 'true' : 'false',
        'ResponseMsg' => $message,
        'is_match' => $isMatch,
        'match_created' => $matchCreated,
    ));
}

$data = json_decode(file_get_contents('php://input'), true);
$uid = lc_require_authenticated_uid($dating, is_array($data) ? ($data['uid'] ?? null) : null);
$profileId = lc_parse_user_id(is_array($data) ? ($data['profile_id'] ?? null) : null);
$action = strtoupper(trim((string)(is_array($data) ? ($data['action'] ?? '') : '')));

if ($profileId === null || !in_array($action, array('LIKE', 'UNLIKE'), true)) {
    lc_action_response(400, false, 'A valid user, profile, and action are required.');
    exit();
}
if ($uid === $profileId) {
    lc_action_response(422, false, 'You cannot like or pass your own profile.');
    exit();
}

try {
    $result = lc_save_profile_action($dating, $uid, $profileId, $action);

    if ($result['match_created']) {
        $sender = lc_user($dating, $uid);
        $target = lc_user($dating, $profileId);
        $senderName = $sender['name'] ?? 'Someone';
        $targetName = $target['name'] ?? 'Someone';
        $senderPic = !empty($sender['profile_pic']) ? (string)$sender['profile_pic'] : explode('$;', (string)($sender['other_pic'] ?? ''))[0];
        $targetPic = !empty($target['profile_pic']) ? (string)$target['profile_pic'] : explode('$;', (string)($target['other_pic'] ?? ''))[0];

        lc_send_fcm_push(
            $dating,
            $profileId,
            "It's a Match!",
            "You and {$senderName} liked each other. Say hello!",
            array(
                'type' => 'match',
                'id' => (string)$uid,
                'name' => (string)$senderName,
                'propic' => trim((string)$senderPic),
            ),
            true
        );
        lc_send_fcm_push(
            $dating,
            $uid,
            "It's a Match!",
            "You and {$targetName} liked each other. Say hello!",
            array(
                'type' => 'match',
                'id' => (string)$profileId,
                'name' => (string)$targetName,
                'propic' => trim((string)$targetPic),
            ),
            true
        );
    } elseif ($result['new_like']) {
        $sender = lc_user($dating, $uid);
        $senderName = $sender['name'] ?? 'Someone';
        $senderPic = !empty($sender['profile_pic']) ? (string)$sender['profile_pic'] : explode('$;', (string)($sender['other_pic'] ?? ''))[0];
        lc_send_fcm_push(
            $dating,
            $profileId,
            'New Like!',
            "{$senderName} liked your profile.",
            array(
                'type' => 'like',
                'id' => (string)$uid,
                'name' => (string)$senderName,
                'propic' => trim((string)$senderPic),
            ),
            true
        );
    }

    if ($result['new_like'] && !empty($set['one_key']) &&
        !empty($set['one_hash']) && function_exists('curl_init')) {
        $sender = lc_user($dating, $uid);
        $notification = array(
            'app_id' => $set['one_key'],
            'included_segments' => array('Active Users'),
            'filters' => array(array(
                'field' => 'tag',
                'key' => 'user_id',
                'relation' => '=',
                'value' => $profileId,
            )),
            'contents' => array('en' => ($sender['name'] ?? 'Someone') . ', Someone Liked You.'),
            'headings' => array('en' => 'Like Profile!!'),
        );
        $request = curl_init('https://onesignal.com/api/v1/notifications');
        curl_setopt($request, CURLOPT_HTTPHEADER, array(
            'Content-Type: application/json; charset=utf-8',
            'Authorization: Basic ' . $set['one_hash'],
        ));
        curl_setopt($request, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($request, CURLOPT_POST, true);
        curl_setopt($request, CURLOPT_POSTFIELDS, json_encode($notification));
        curl_setopt($request, CURLOPT_CONNECTTIMEOUT, 5);
        curl_setopt($request, CURLOPT_TIMEOUT, 10);
        $notificationResponse = curl_exec($request);
        $notificationStatus = curl_getinfo($request, CURLINFO_HTTP_CODE);
        if ($notificationResponse === false || $notificationStatus >= 400) {
            error_log('Like notification request failed: ' . curl_error($request));
        }
        curl_close($request);
    }

    lc_action_response(
        200,
        true,
        $action === 'LIKE' ? 'Like saved.' : 'Pass saved.',
        $result['is_match'],
        $result['match_created']
    );
} catch (InvalidArgumentException $exception) {
    lc_action_response(404, false, 'This profile is no longer available.');
} catch (Throwable $exception) {
    error_log('Profile action failed: ' . $exception->getMessage());
    lc_action_response(500, false, 'Unable to save your profile action. Please try again.');
}
