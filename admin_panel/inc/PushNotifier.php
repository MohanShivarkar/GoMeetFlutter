<?php
/**
 * Server-side Push Notification & FCM Token Registry Helper.
 *
 * Keeps privileged Firebase Admin / Service Account credentials strictly
 * server-side (never exposed to Flutter Web or mobile bundles).
 *
 * Configuration (optional in local dev, required for live FCM dispatch):
 * - Set env `FIREBASE_SERVICE_ACCOUNT_JSON` to either a file path or JSON string, OR
 * - Place a gitignored service account JSON at `admin_panel/inc/firebase_service_account.json`.
 */
require_once __DIR__ . '/UserSafety.php';

function lc_ensure_fcm_token_table($dating)
{
    static $initialized = false;
    if ($initialized) {
        return;
    }
    $sql = "CREATE TABLE IF NOT EXISTS `tbl_user_fcm_tokens` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `uid` INT NOT NULL,
        `token` VARCHAR(512) NOT NULL,
        `token_hash` CHAR(64) NOT NULL,
        `platform` VARCHAR(20) NOT NULL DEFAULT 'web',
        `device_info` VARCHAR(255) NOT NULL DEFAULT '',
        `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uniq_fcm_token_hash` (`token_hash`),
        KEY `idx_fcm_tokens_uid` (`uid`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci";

    if (!$dating->query($sql)) {
        throw new RuntimeException('Unable to initialize FCM token storage.');
    }
    $initialized = true;
}

function lc_normalize_push_platform($platform)
{
    $p = strtolower(trim((string)$platform));
    if (in_array($p, array('web', 'android', 'ios'), true)) {
        return $p;
    }
    return 'web';
}

function lc_register_fcm_token($dating, $uid, $token, $platform = 'web')
{
    lc_ensure_fcm_token_table($dating);
    $uidInt = (int)$uid;
    $cleanToken = trim((string)$token);
    if ($uidInt <= 0 || $cleanToken === '' || strlen($cleanToken) > 512) {
        throw new InvalidArgumentException('A valid user ID and FCM token are required.');
    }
    $hash = hash('sha256', $cleanToken);
    $plat = lc_normalize_push_platform($platform);
    $ua = isset($_SERVER['HTTP_USER_AGENT']) ? substr(trim(strip_tags((string)$_SERVER['HTTP_USER_AGENT'])), 0, 250) : '';
    $nowSql = gmdate('Y-m-d H:i:s');

    $stmt = lc_statement(
        $dating,
        'INSERT INTO tbl_user_fcm_tokens (uid, token, token_hash, platform, device_info, created_at, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE
           uid = VALUES(uid),
           token = VALUES(token),
           platform = VALUES(platform),
           device_info = VALUES(device_info),
           updated_at = VALUES(updated_at)',
        'issssss',
        array($uidInt, $cleanToken, $hash, $plat, $ua, $nowSql, $nowSql)
    );
    $stmt->close();
    return true;
}

function lc_remove_fcm_token($dating, $uid, $token = null, $allDevices = false)
{
    lc_ensure_fcm_token_table($dating);
    $uidInt = (int)$uid;
    if ($uidInt <= 0) {
        return 0;
    }
    if ($allDevices || $token === null || trim((string)$token) === '') {
        $stmt = lc_statement(
            $dating,
            'DELETE FROM tbl_user_fcm_tokens WHERE uid = ?',
            'i',
            array($uidInt)
        );
        $affected = (int)$stmt->affected_rows;
        $stmt->close();
        return $affected;
    }

    $hash = hash('sha256', trim((string)$token));
    $stmt = lc_statement(
        $dating,
        'DELETE FROM tbl_user_fcm_tokens WHERE uid = ? AND token_hash = ?',
        'is',
        array($uidInt, $hash)
    );
    $affected = (int)$stmt->affected_rows;
    $stmt->close();
    return $affected;
}

function lc_get_user_fcm_tokens($dating, $uid)
{
    lc_ensure_fcm_token_table($dating);
    return lc_rows(
        $dating,
        'SELECT id, token, platform FROM tbl_user_fcm_tokens WHERE uid = ? ORDER BY updated_at DESC LIMIT 20',
        'i',
        array((int)$uid)
    );
}

function lc_record_notification($dating, $uid, $title, $description)
{
    try {
        $nowSql = gmdate('Y-m-d H:i:s');
        $stmt = lc_statement(
            $dating,
            'INSERT INTO tbl_notification (uid, datetime, title, description) VALUES (?, ?, ?, ?)',
            'isss',
            array((int)$uid, $nowSql, (string)$title, (string)$description)
        );
        $stmt->close();
        return true;
    } catch (Throwable $e) {
        error_log('lc_record_notification error: ' . $e->getMessage());
        return false;
    }
}

function lc_load_firebase_service_account()
{
    $envVal = getenv('FIREBASE_SERVICE_ACCOUNT_JSON');
    $raw = null;
    if (is_string($envVal) && trim($envVal) !== '') {
        $trimmed = trim($envVal);
        if ($trimmed[0] === '{') {
            $raw = $trimmed;
        } elseif (is_file($trimmed)) {
            $raw = @file_get_contents($trimmed);
        }
    }
    if ($raw === null) {
        $defaultPath = __DIR__ . '/firebase_service_account.json';
        if (is_file($defaultPath)) {
            $raw = @file_get_contents($defaultPath);
        }
    }
    if (!is_string($raw) || $raw === '') {
        return null;
    }
    $decoded = json_decode($raw, true);
    if (!is_array($decoded) || empty($decoded['client_email']) || empty($decoded['private_key']) || empty($decoded['project_id'])) {
        return null;
    }
    return $decoded;
}

function lc_base64url_encode($data)
{
    return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
}

function lc_mint_fcm_access_token($serviceAccount)
{
    if (!function_exists('openssl_sign') || !function_exists('curl_init')) {
        return null;
    }
    $now = time();
    $header = lc_base64url_encode(json_encode(array('alg' => 'RS256', 'typ' => 'JWT')));
    $claims = lc_base64url_encode(json_encode(array(
        'iss' => $serviceAccount['client_email'],
        'scope' => 'https://www.googleapis.com/auth/firebase.messaging',
        'aud' => 'https://oauth2.googleapis.com/token',
        'iat' => $now,
        'exp' => $now + 3600,
    )));
    $unsigned = $header . '.' . $claims;
    $signature = '';
    if (!@openssl_sign($unsigned, $signature, $serviceAccount['private_key'], OPENSSL_ALGO_SHA256)) {
        return null;
    }
    $jwt = $unsigned . '.' . lc_base64url_encode($signature);

    $ch = curl_init('https://oauth2.googleapis.com/token');
    curl_setopt($ch, CURLOPT_POST, true);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_CONNECTTIMEOUT, 5);
    curl_setopt($ch, CURLOPT_TIMEOUT, 10);
    curl_setopt($ch, CURLOPT_POSTFIELDS, http_build_query(array(
        'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        'assertion' => $jwt,
    )));
    $resp = curl_exec($ch);
    $status = curl_getinfo($ch, CURLINFO_HTTP_CODE);
    curl_close($ch);
    if ($resp === false || $status !== 200) {
        return null;
    }
    $json = json_decode($resp, true);
    return is_array($json) && !empty($json['access_token']) ? (string)$json['access_token'] : null;
}

/**
 * Builds a deep-link URL for background Web Push clicks so clicking a
 * notification opens the matching chat/call/match inside `/app/`.
 */
function lc_build_webpush_link($dataPayload)
{
    $base = 'https://lovecloud24.com/app/';
    if (!is_array($dataPayload)) {
        return $base;
    }
    $params = array();
    $type = trim((string)($dataPayload['type'] ?? ''));
    if ($type !== '') {
        $params['push_type'] = $type;
    }
    $senderId = trim((string)($dataPayload['id'] ?? ''));
    if ($senderId !== '') {
        $params['push_uid'] = $senderId;
    }
    $senderName = trim((string)($dataPayload['name'] ?? ''));
    if ($senderName !== '') {
        $params['push_name'] = substr($senderName, 0, 80);
    }
    $channel = trim((string)($dataPayload['channel_id'] ?? ($dataPayload['vcId'] ?? ($dataPayload['Audio'] ?? ''))));
    if ($channel !== '') {
        $params['push_channel'] = $channel;
    }
    return empty($params) ? $base : ($base . '?' . http_build_query($params));
}

/**
 * Records a notification in `tbl_notification` and dispatches FCM HTTP v1 push
 * notifications to all registered devices for `$receiverUid` when server-side
 * Firebase service account credentials are configured.
 */
function lc_send_fcm_push($dating, $receiverUid, $title, $body, $dataPayload = array(), $recordInHistory = true)
{
    $uidInt = (int)$receiverUid;
    $recorded = $recordInHistory ? lc_record_notification($dating, $uidInt, $title, $body) : false;
    $tokens = lc_get_user_fcm_tokens($dating, $uidInt);

    if (empty($tokens)) {
        return array(
            'status' => 'no_tokens',
            'recorded' => $recorded,
            'tokens_found' => 0,
            'sent' => 0,
            'failed' => 0,
        );
    }

    $serviceAccount = lc_load_firebase_service_account();
    if ($serviceAccount === null) {
        return array(
            'status' => 'skipped_no_credentials',
            'recorded' => $recorded,
            'tokens_found' => count($tokens),
            'sent' => 0,
            'failed' => 0,
        );
    }

    $accessToken = lc_mint_fcm_access_token($serviceAccount);
    if ($accessToken === null) {
        return array(
            'status' => 'auth_error',
            'recorded' => $recorded,
            'tokens_found' => count($tokens),
            'sent' => 0,
            'failed' => count($tokens),
        );
    }

    $stringData = array();
    foreach ($dataPayload as $k => $v) {
        if ($v !== null) {
            $stringData[(string)$k] = (string)$v;
        }
    }
    $stringData['click_action'] = 'FLUTTER_NOTIFICATION_CLICK';

    $endpoint = 'https://fcm.googleapis.com/v1/projects/' . rawurlencode($serviceAccount['project_id']) . '/messages:send';
    $sent = 0;
    $failed = 0;

    $webDeepLink = lc_build_webpush_link($stringData);

    foreach ($tokens as $row) {
        $payload = array(
            'message' => array(
                'token' => $row['token'],
                'notification' => array(
                    'title' => (string)$title,
                    'body' => (string)$body,
                ),
                'data' => $stringData,
                'android' => array(
                    'priority' => 'HIGH',
                    'notification' => array(
                        'channel_id' => 'high_importance_channel',
                        'sound' => 'default',
                    ),
                ),
                'apns' => array(
                    'headers' => array('apns-priority' => '10'),
                    'payload' => array(
                        'aps' => array(
                            'sound' => 'default',
                            'badge' => 1,
                        ),
                    ),
                ),
                'webpush' => array(
                    'headers' => array(
                        'Urgency' => 'high',
                        'TTL' => '86400',
                    ),
                    'notification' => array(
                        'title' => (string)$title,
                        'body' => (string)$body,
                        'icon' => 'https://lovecloud24.com/app/icons/Icon-192.png',
                        'badge' => 'https://lovecloud24.com/app/icons/Icon-192.png',
                    ),
                    'fcm_options' => array(
                        'link' => $webDeepLink,
                    ),
                ),
            ),
        );

        $ch = curl_init($endpoint);
        curl_setopt($ch, CURLOPT_POST, true);
        curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
        curl_setopt($ch, CURLOPT_CONNECTTIMEOUT, 5);
        curl_setopt($ch, CURLOPT_TIMEOUT, 10);
        curl_setopt($ch, CURLOPT_HTTPHEADER, array(
            'Content-Type: application/json; charset=utf-8',
            'Authorization: Bearer ' . $accessToken,
        ));
        curl_setopt($ch, CURLOPT_POSTFIELDS, json_encode($payload));
        $resp = curl_exec($ch);
        $httpCode = curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($resp !== false && $httpCode >= 200 && $httpCode < 300) {
            $sent++;
        } else {
            $failed++;
            $respStr = is_string($resp) ? $resp : '';
            if (
                $httpCode === 404 ||
                strpos($respStr, 'UNREGISTERED') !== false ||
                strpos($respStr, 'THIRD_PARTY_PERMISSION_DENIED') !== false
            ) {
                lc_remove_fcm_token($dating, $uidInt, $row['token']);
            }
        }
    }

    return array(
        'status' => $sent > 0 ? 'sent' : 'failed',
        'recorded' => $recorded,
        'tokens_found' => count($tokens),
        'sent' => $sent,
        'failed' => $failed,
    );
}
