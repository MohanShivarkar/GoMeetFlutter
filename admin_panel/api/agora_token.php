<?php
/**
 * Authenticated Agora RTC Token Issuer for LoveCloud Audio & Video Calls.
 *
 * - Enforces Bearer session auth (`lc_require_authenticated_session`).
 * - Verifies caller is a valid participant of `<uidA>_<uidB>` channel.
 * - Enforces bidirectional block checks (`403` if blocked).
 * - Production Mode (when `AGORA_APP_CERTIFICATE` env var or `tbl_setting.agora_app_certificate`
 *   is configured): returns a signed Agora AccessToken2 (`007...`) bound to caller's UID.
 * - Testing Mode (when no App Certificate is configured yet): returns `token: ""` and
 *   `mode: "testing"` so calls continue working seamlessly until App Certificate is enabled.
 */
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/SessionAuth.php';
require_once dirname(__DIR__) . '/inc/DiscoveryMatch.php';
require_once dirname(__DIR__) . '/inc/AgoraRtcToken.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $data = lc_request_json();
    $authSession = lc_require_authenticated_session($dating, $data['uid'] ?? null);
    $uid = (int)$authSession['uid'];

    $viewer = lc_user($dating, $uid);
    if (!$viewer || (int)$viewer['status'] !== 1) {
        lc_json_response(404, false, 'User account not found.');
    }
    $planState = lc_effective_plan_state($dating, $viewer, is_array($set) ? $set : array());
    if (!$planState['audio_video']) {
        lc_json_response(
            403,
            false,
            'Upgrade to a premium plan to place audio or video calls.',
            array('code' => 'PLAN_REQUIRED', 'feature' => 'audio_video')
        );
    }

    $channel = isset($data['channel']) ? trim((string)$data['channel']) : '';
    if ($channel === '' || strlen($channel) > 64) {
        lc_json_response(422, false, 'A valid call channel is required.');
    }

    $participants = lc_agora_parse_channel_participants($channel);
    if ($participants === null) {
        lc_json_response(422, false, 'Invalid call channel format.');
    }

    if ($uid !== $participants[0] && $uid !== $participants[1]) {
        lc_json_response(403, false, 'You are not authorized to join this call channel.');
    }

    $otherUid = ($uid === $participants[0]) ? $participants[1] : $participants[0];
    if ($otherUid === $uid) {
        lc_json_response(422, false, 'Cannot start a call with yourself.');
    }

    if (lc_is_blocked_between($dating, $uid, $otherUid)) {
        lc_json_response(403, false, 'Call is unavailable because one of the users is blocked.');
    }

    $appId = trim((string)(getenv('AGORA_APP_ID') ?: ($set['agora_app_id'] ?? '')));
    if ($appId === '') {
        lc_json_response(503, false, 'Agora calling is not configured on the server.');
    }

    $appCertificate = trim((string)(getenv('AGORA_APP_CERTIFICATE') ?: ($set['agora_app_certificate'] ?? '')));
    $expiresIn = 3600;

    if ($appCertificate !== '') {
        $token = lc_agora_build_rtc_token(
            $appId,
            $appCertificate,
            $channel,
            $uid,
            LC_AGORA_ROLE_PUBLISHER,
            $expiresIn
        );
        $mode = 'production';
    } else {
        $token = '';
        $mode = 'testing';
    }

    lc_json_response(200, true, 'Agora RTC token issued.', array(
        'app_id' => $appId,
        'token' => $token,
        'uid' => $uid,
        'channel' => $channel,
        'expires_in' => $expiresIn,
        'mode' => $mode,
    ));
} catch (InvalidArgumentException $exception) {
    lc_json_response(422, false, $exception->getMessage());
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to prepare call session right now.');
}
