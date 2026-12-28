<?php
/**
 * Service Health & Readiness Endpoint (`GET /api/health.php`)
 *
 * Distinguishes `healthy`, `degraded`, and `unhealthy` dependencies without
 * leaking credentials, hostnames, or internal stack traces.
 *
 * HTTP status codes:
 * - 200 OK: `healthy` or `degraded` (API and MySQL are serving traffic)
 * - 503 Service Unavailable: `unhealthy` (critical dependency such as MySQL down)
 */
define('LC_ALLOW_DB_FAILURE', true);
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/PushNotifier.php';
require_once dirname(dirname(__FILE__)) . '/inc/RazorpayHelper.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store, no-cache, must-revalidate');

$checks = array();
$overall = 'healthy';

// 1. PHP Runtime & required extensions
$requiredExt = array('mysqli', 'openssl', 'curl', 'json');
$missingExt = array();
foreach ($requiredExt as $ext) {
    if (!extension_loaded($ext)) {
        $missingExt[] = $ext;
    }
}
$checks['php_runtime'] = array(
    'status' => empty($missingExt) ? 'healthy' : 'unhealthy',
    'missing_extensions' => $missingExt,
);
if (!empty($missingExt)) {
    $overall = 'unhealthy';
}

// 2. Database connectivity + latency
$dbStatus = 'unhealthy';
$dbLatencyMs = null;
if ($dating instanceof mysqli && !$dating->connect_errno) {
    $t0 = microtime(true);
    try {
        $res = $dating->query('SELECT 1');
        if ($res) {
            $dbStatus = 'healthy';
            $dbLatencyMs = (int)round((microtime(true) - $t0) * 1000);
        }
    } catch (Throwable $e) {
        $dbStatus = 'unhealthy';
    }
}
$checks['database'] = array(
    'status' => $dbStatus,
    'latency_ms' => $dbLatencyMs,
);
if ($dbStatus !== 'healthy') {
    $overall = 'unhealthy';
}

// 3. Local Media Storage writability
$mediaDirs = array(
    dirname(dirname(__FILE__)) . '/images/chat_media',
    dirname(dirname(__FILE__)) . '/images/other_pic',
);
$writableCount = 0;
foreach ($mediaDirs as $dir) {
    if (is_dir($dir) && is_writable($dir)) {
        $writableCount++;
    }
}
$storageStatus = ($writableCount === count($mediaDirs)) ? 'healthy' : 'degraded';
$checks['storage'] = array('status' => $storageStatus);
if ($storageStatus === 'degraded' && $overall === 'healthy') {
    $overall = 'degraded';
}

// 4. Push Notifications configuration (no secret details exposed)
$sa = lc_load_firebase_service_account();
$pushStatus = ($sa !== null) ? 'healthy' : 'degraded';
$checks['push_notifications'] = array('status' => $pushStatus);
if ($pushStatus === 'degraded' && $overall === 'healthy') {
    $overall = 'degraded';
}

// 5. Payment Gateway configuration (no keys/secrets exposed)
$payStatus = 'degraded';
$payMode = 'unconfigured';
if ($dating instanceof mysqli && !$dating->connect_errno) {
    try {
        $creds = lc_razorpay_credentials($dating);
        if ($creds['key_id'] !== '' && $creds['key_secret'] !== '') {
            $payStatus = 'healthy';
            $payMode = $creds['mode'];
        }
    } catch (Throwable $e) {
        $payStatus = 'degraded';
    }
}
$checks['payments'] = array(
    'status' => $payStatus,
    'mode' => $payMode,
);
if ($payStatus === 'degraded' && $overall === 'healthy') {
    $overall = 'degraded';
}

$httpCode = ($overall === 'unhealthy') ? 503 : 200;
http_response_code($httpCode);
echo json_encode(array(
    'status' => $overall,
    'timestamp' => gmdate('Y-m-d\TH:i:s\Z'),
    'request_id' => lc_request_id(),
    'checks' => $checks,
));
