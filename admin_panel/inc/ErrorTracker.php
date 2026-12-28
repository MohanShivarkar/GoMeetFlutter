<?php
/**
 * Structured Error Tracking, Request Correlation ID, and Secret Redaction Helper.
 *
 * - Attaches a unique `X-Request-Id` header to every API request for tracing.
 * - Scrubs passwords, tokens, OTPs, secrets, and payment signatures before logging.
 * - Separates dev vs production logging (`LOVECLOUD_ENV=production|development`).
 * - Never leaks raw stack traces or internal DB details to production clients.
 */

if (!function_exists('lc_request_id')) {
    function lc_request_id(): string
    {
        static $reqId = null;
        if ($reqId !== null) {
            return $reqId;
        }
        $incoming = trim((string)($_SERVER['HTTP_X_REQUEST_ID'] ?? ''));
        if ($incoming !== '' && preg_match('/^[A-Za-z0-9._-]{8,64}$/', $incoming)) {
            $reqId = $incoming;
        } else {
            try {
                $reqId = 'lc_' . bin2hex(random_bytes(8));
            } catch (Throwable $e) {
                $reqId = 'lc_' . uniqid('', true);
            }
        }
        if (!headers_sent()) {
            header('X-Request-Id: ' . $reqId);
        }
        return $reqId;
    }
}

if (!function_exists('lc_scrub_sensitive')) {
    function lc_scrub_sensitive($value, int $depth = 0)
    {
        if ($depth > 5) {
            return '[TRUNCATED]';
        }
        $sensitiveKeys = array(
            'password', 'pass', 'token', 'auth_token', 'fcm_token', 'otp', 'otp_token',
            'secret', 'key_secret', 'razorpay_key_secret', 'razorpay_signature',
            'authorization', 'x-auth-token', 'private_key', 'recovery_code',
            'manual_secret', 'secret_enc', 'acc_number', 'upi_id', 'card', 'cvv',
        );
        if (is_array($value)) {
            $clean = array();
            foreach ($value as $k => $v) {
                $lk = strtolower((string)$k);
                $isSensitive = false;
                foreach ($sensitiveKeys as $sk) {
                    if ($lk === $sk || strpos($lk, $sk) !== false) {
                        $isSensitive = true;
                        break;
                    }
                }
                $clean[$k] = $isSensitive ? '[REDACTED]' : lc_scrub_sensitive($v, $depth + 1);
            }
            return $clean;
        }
        if (is_string($value) && strlen($value) > 512) {
            return substr($value, 0, 512) . '...[TRUNCATED]';
        }
        return $value;
    }
}

if (!function_exists('lc_log_event')) {
    function lc_log_event(string $level, string $event, array $context = array()): void
    {
        $env = strtolower(trim((string)(getenv('LOVECLOUD_ENV') ?: 'production')));
        $entry = array(
            'ts' => gmdate('Y-m-d\TH:i:s\Z'),
            'level' => strtoupper($level),
            'env' => $env,
            'request_id' => lc_request_id(),
            'event' => $event,
            'method' => (string)($_SERVER['REQUEST_METHOD'] ?? 'CLI'),
            'uri' => (string)strtok((string)($_SERVER['REQUEST_URI'] ?? ''), '?'),
            'context' => lc_scrub_sensitive($context),
        );
        error_log('[LoveCloud] ' . json_encode($entry, JSON_UNESCAPED_SLASHES));
    }
}

if (!function_exists('lc_register_error_handlers')) {
    function lc_register_error_handlers(): void
    {
        static $registered = false;
        if ($registered || PHP_SAPI === 'cli') {
            return;
        }
        $registered = true;
        lc_request_id();

        set_exception_handler(function (Throwable $e) {
            lc_log_event('ERROR', 'unhandled_exception', array(
                'type' => get_class($e),
                'message' => $e->getMessage(),
                'file' => basename($e->getFile()),
                'line' => $e->getLine(),
            ));
            if (!headers_sent()) {
                http_response_code(500);
                header('Content-Type: application/json; charset=utf-8');
            }
            echo json_encode(array(
                'ResponseCode' => '500',
                'Result' => 'false',
                'ResponseMsg' => 'An unexpected server error occurred. Please try again.',
                'request_id' => lc_request_id(),
            ));
            exit;
        });
    }
}
