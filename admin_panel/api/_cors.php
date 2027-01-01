<?php
// CORS and security headers helper for stateless API endpoints (e.g. chat_media_file.php)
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

    header('X-Content-Type-Options: nosniff');
    header('X-Frame-Options: SAMEORIGIN');
    header('Referrer-Policy: strict-origin-when-cross-origin');

    if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
        http_response_code(200);
        exit();
    }
}
