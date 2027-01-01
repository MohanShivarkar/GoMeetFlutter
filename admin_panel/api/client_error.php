<?php
/**
 * Client Error Reporting Sink (`POST /api/client_error.php`)
 *
 * Receives privacy-scrubbed Flutter Web crash reports, rate-limits per IP,
 * enforces a strict 8 KB payload cap, and appends structured JSON lines to
 * `admin_panel/logs/client_errors.log` (never exposed via HTTP).
 */
require_once dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserAuth.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');

if (strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET') !== 'POST') {
    http_response_code(405);
    echo json_encode(['ok' => false, 'code' => 'METHOD_NOT_ALLOWED']);
    exit();
}

$rawBody = (string)file_get_contents('php://input');
if (strlen($rawBody) === 0 || strlen($rawBody) > 8192) {
    http_response_code(413);
    echo json_encode(['ok' => false, 'code' => 'INVALID_PAYLOAD_SIZE']);
    exit();
}

$ip = lc_api_client_ip();
if (!lc_rate_limit_allowed($dating, 'client_error', $ip, 30, 60)) {
    http_response_code(429);
    echo json_encode(['ok' => false, 'code' => 'RATE_LIMITED']);
    exit();
}
lc_rate_limit_record($dating, 'client_error', $ip);

$decoded = json_decode($rawBody, true);
if (!is_array($decoded)) {
    http_response_code(400);
    echo json_encode(['ok' => false, 'code' => 'INVALID_JSON']);
    exit();
}

function lc_scrub_client_text(string $text, int $maxLen): string
{
    $text = preg_replace('/Bearer\s+[A-Za-z0-9\-._~+\/=]+/i', 'Bearer [REDACTED]', $text);
    $text = preg_replace('/\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\b/', '[REDACTED_JWT]', $text);
    $text = preg_replace('/(password|token|secret|otp|signature|authorization)\s*[:=]\s*([^\s,&"]+)/i', '$1=[REDACTED]', $text);
    $text = preg_replace('/[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]/', '', $text);
    return function_exists('mb_substr')
        ? mb_substr(trim($text), 0, $maxLen)
        : substr(trim($text), 0, $maxLen);
}

$record = [
    'received_at' => gmdate('c'),
    'source' => lc_scrub_client_text((string)($decoded['source'] ?? 'unknown'), 64),
    'correlation_id' => lc_scrub_client_text((string)($decoded['correlation_id'] ?? ''), 64),
    'environment' => lc_scrub_client_text((string)($decoded['environment'] ?? 'unknown'), 24),
    'release' => lc_scrub_client_text((string)($decoded['release'] ?? ''), 32),
    'message' => lc_scrub_client_text((string)($decoded['message'] ?? ''), 600),
    'stack_trace' => isset($decoded['stack_trace']) && is_string($decoded['stack_trace'])
        ? lc_scrub_client_text($decoded['stack_trace'], 2000)
        : null,
];

$line = json_encode($record, JSON_UNESCAPED_SLASHES) . PHP_EOL;
$logDir = dirname(dirname(__FILE__)) . '/logs';
$written = false;
if ((is_dir($logDir) || @mkdir($logDir, 0750, true)) && is_writable($logDir)) {
    $written = @file_put_contents($logDir . '/client_errors.log', $line, FILE_APPEND | LOCK_EX) !== false;
}
if (!$written) {
    error_log('LC_CLIENT_ERROR ' . trim($line));
}

http_response_code(202);
echo json_encode(['ok' => true]);
