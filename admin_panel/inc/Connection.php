<?php
/**
 * Central MySQL Connection & HTTP Security Header Bootstrap.
 *
 * Hardening improvements:
 * - Explicit connect/read timeouts (`MYSQLI_OPT_CONNECT_TIMEOUT=5`, `MYSQLI_OPT_READ_TIMEOUT=15`).
 * - Graceful 503 JSON response on DB failure (never fatal `query() on null` crash).
 * - Automatic connection cleanup via `register_shutdown_function` to prevent leaks.
 * - Avoids `session_start()` lock contention on stateless `/api/` Bearer-token requests.
 * - Registers structured error tracking & `X-Request-Id` correlation headers.
 */
ini_set('display_errors', 0);
ini_set('log_errors', 1);
error_reporting(0);

require_once __DIR__ . '/ErrorTracker.php';
lc_register_error_handlers();

$isStatelessApi = (
    isset($_SERVER['SCRIPT_NAME']) &&
    (strpos((string)$_SERVER['SCRIPT_NAME'], '/api/') !== false ||
     strpos((string)$_SERVER['SCRIPT_NAME'], '\\api\\') !== false)
);

// Only start PHP file-backed sessions for non-API pages (admin panel).
// Stateless REST APIs authenticate via Bearer tokens in tbl_user_sessions,
// so skipping session_start() eliminates session file-lock serialization under load.
if (!$isStatelessApi && PHP_SAPI !== 'cli' && session_status() === PHP_SESSION_NONE) {
    require_once __DIR__ . '/AdminAuth.php';
    lc_admin_start_session();
}

if (!$isStatelessApi && isset($_SESSION['sel_lan'])) {
    $currentLang = preg_replace('/[^A-Za-z0-9_-]/', '', (string)$_SESSION['sel_lan']);
    if ($currentLang !== '' && file_exists(__DIR__ . "/languages/{$currentLang}.php")) {
        include_once __DIR__ . "/languages/{$currentLang}.php";
    } elseif ($currentLang !== '' && file_exists(__DIR__ . "/../languages/{$currentLang}.php")) {
        include_once __DIR__ . "/../languages/{$currentLang}.php";
    }
}

if (PHP_SAPI !== 'cli') {
    $allowedOriginsEnv = trim((string)(getenv('LOVECLOUD_ALLOWED_ORIGINS') ?: ''));
    $origin = trim((string)($_SERVER['HTTP_ORIGIN'] ?? ''));
    if ($allowedOriginsEnv !== '') {
        if ($origin !== '') {
            $allowedList = array_map('trim', explode(',', $allowedOriginsEnv));
            if (in_array($origin, $allowedList, true)) {
                header('Access-Control-Allow-Origin: ' . $origin);
                header('Vary: Origin');
            }
        }
    } else {
        header('Access-Control-Allow-Origin: *');
    }
    header('Access-Control-Allow-Methods: GET, POST, OPTIONS');
    header('Access-Control-Allow-Headers: Content-Type, Authorization, X-Auth-Token, X-Requested-With, X-Request-Id');
    header('Access-Control-Expose-Headers: X-Request-Id');
    if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
        http_response_code(200);
        exit();
    }
    header('X-Content-Type-Options: nosniff');
    header('X-Frame-Options: SAMEORIGIN');
    header('Referrer-Policy: strict-origin-when-cross-origin');
    if ($isStatelessApi) {
        header('Cache-Control: private, no-store');
    }
}

$dating = null;
$prints = array();
$set = array();
$apiKey = '';
$interest_per = array();

try {
    $isProdEnv = (strtolower(trim((string)(getenv('LOVECLOUD_ENV') ?: ''))) === 'production');
    $dbHost = getenv('DB_HOST') ?: '127.0.0.1';
    $dbUser = getenv('DB_USER') ?: ($isProdEnv ? '' : 'root');
    $dbPass = getenv('DB_PASS');
    if ($dbPass === false) {
        if ($isProdEnv || !in_array($dbHost, array('127.0.0.1', 'localhost'), true)) {
            throw new RuntimeException('Database credentials are not configured.');
        }
        $localCredFile = __DIR__ . '/.db_local.php';
        $dbPass = is_file($localCredFile) ? (string)(include $localCredFile) : '';
    }
    $dbName = getenv('DB_NAME') ?: ($isProdEnv ? '' : 'gomeet_dev');
    $dbPort = (int)(getenv('DB_PORT') ?: 3308);
    if ($dbUser === '' || $dbName === '') {
        throw new RuntimeException('Database configuration is incomplete.');
    }
    $connectTimeout = max(1, (int)(getenv('DB_CONNECT_TIMEOUT') ?: 5));
    $readTimeout = max(2, (int)(getenv('DB_READ_TIMEOUT') ?: 15));

    mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);
    $conn = mysqli_init();
    if ($conn === false) {
        throw new RuntimeException('mysqli_init failed.');
    }
    $conn->options(MYSQLI_OPT_CONNECT_TIMEOUT, $connectTimeout);
    if (defined('MYSQLI_OPT_READ_TIMEOUT')) {
        $conn->options(MYSQLI_OPT_READ_TIMEOUT, $readTimeout);
    }
    // Optional persistent connection only when explicitly opted-in via env for PHP-FPM tuning
    $effectiveHost = (getenv('DB_PERSISTENT') === '1' && strpos($dbHost, 'p:') !== 0)
        ? ('p:' . $dbHost)
        : $dbHost;

    $conn->real_connect($effectiveHost, $dbUser, $dbPass, $dbName, $dbPort);
    $conn->set_charset('utf8mb4');
    $dating = $conn;

    // Ensure non-persistent connections are always released cleanly at shutdown
    if (getenv('DB_PERSISTENT') !== '1') {
        register_shutdown_function(function () use ($conn) {
            try {
                if ($conn instanceof mysqli && @$conn->thread_id) {
                    @$conn->close();
                }
            } catch (Throwable $ignore) {}
        });
    }
} catch (Throwable $e) {
    lc_log_event('CRITICAL', 'db_connection_failed', array(
        'host' => getenv('DB_HOST') ?: '127.0.0.1',
        'error' => $e->getMessage(),
    ));
    if (PHP_SAPI !== 'cli' && $isStatelessApi && !defined('LC_ALLOW_DB_FAILURE')) {
        http_response_code(503);
        header('Content-Type: application/json; charset=utf-8');
        echo json_encode(array(
            'ResponseCode' => '503',
            'Result' => 'false',
            'ResponseMsg' => 'Service temporarily unavailable. Please try again shortly.',
            'request_id' => lc_request_id(),
        ));
        exit();
    }
}

if ($dating instanceof mysqli && !$dating->connect_errno) {
    try {
        $pRes = $dating->query('SELECT * FROM tbl_meet LIMIT 1');
        $prints = ($pRes && ($row = $pRes->fetch_assoc())) ? $row : array();

        $sRes = $dating->query('SELECT * FROM `tbl_setting` LIMIT 1');
        $set = ($sRes && ($row = $sRes->fetch_assoc())) ? $row : array();
        $apiKey = (string)($set['map_key'] ?? '');

        if (!$isStatelessApi && isset($_SESSION['stype']) && $_SESSION['stype'] === 'Staff' && !empty($_SESSION['datingname'])) {
            $mStmt = $dating->prepare('SELECT interest FROM `tbl_manager` WHERE email = ? LIMIT 1');
            $staffEmail = (string)$_SESSION['datingname'];
            $mStmt->bind_param('s', $staffEmail);
            $mStmt->execute();
            $sdata = $mStmt->get_result()->fetch_assoc();
            $mStmt->close();
            if ($sdata && isset($sdata['interest'])) {
                $interest_per = explode(',', (string)$sdata['interest']);
            }
        }
    } catch (Throwable $e) {
        lc_log_event('ERROR', 'db_bootstrap_query_failed', array('error' => $e->getMessage()));
    }
}

if (!function_exists('resizeImage')) {
    function resizeImage($resourceType, $image_width, $image_height, $resizeWidth, $resizeHeight)
    {
        $targetImage = imagecreatetruecolor($resizeWidth, $resizeHeight);
        imagecopyresampled($targetImage, $resourceType, 0, 0, 0, 0, $resizeWidth, $resizeHeight, $image_width, $image_height);
        return $targetImage;
    }
}
