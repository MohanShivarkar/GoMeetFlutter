<?php
/**
 * Hardened Twilio OTP endpoint.
 * Generates & stores a hashed OTP server-side via OtpAuth (NEVER returns plaintext OTP).
 */
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/OtpAuth.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $data = lc_request_json();
    $purpose = lc_otp_normalize_purpose($data['purpose'] ?? 'register');
    if ($purpose === '') {
        $purpose = 'register';
    }

    $phone = lc_otp_normalize_phone($data['mobile'] ?? '', $data['ccode'] ?? '');
    if ($phone === null) {
        lc_json_response(422, false, 'Please enter a valid mobile number.');
    }

    $ip = lc_otp_client_ip();
    $rateLimit = lc_otp_check_rate_limit($dating, $phone['e164'], $purpose, $ip);
    if (!$rateLimit['allowed']) {
        lc_json_response(429, false, $rateLimit['message'], array(
            'code' => 'OTP_RATE_LIMITED',
            'retry_after' => $rateLimit['retry_after'],
        ));
    }

    $otp = (string)random_int(100000, 999999);
    lc_otp_send_twilio($set, $phone['e164'], $otp);
    lc_otp_store_challenge($dating, $phone['e164'], $purpose, 'Twilio', $otp, $ip);

    lc_json_response(200, true, 'OTP sent successfully.', array(
        'provider' => 'Twilio',
        'phone_e164' => $phone['e164'],
        'cooldown' => LC_OTP_RESEND_COOLDOWN_SECONDS,
        'expires_in' => LC_OTP_TTL_SECONDS,
    ));
} catch (RuntimeException $exception) {
    lc_json_response(502, false, $exception->getMessage());
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to send OTP right now.');
}
