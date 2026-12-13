<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/OtpAuth.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $data = lc_request_json();
    $purpose = lc_otp_normalize_purpose($data['purpose'] ?? '');
    if ($purpose === '') {
        lc_json_response(422, false, 'Invalid OTP purpose.');
    }

    $phone = lc_otp_normalize_phone($data['mobile'] ?? '', $data['ccode'] ?? '');
    if ($phone === null || $phone['ccode'] === '') {
        lc_json_response(422, false, 'Please enter a valid mobile number and country code.');
    }

    // For change_mobile, require authenticated session so we exclude the caller's own UID.
    $excludeUid = 0;
    if ($purpose === 'change_mobile') {
        $authSession = lc_require_authenticated_session($dating);
        $excludeUid = (int)$authSession['uid'];
    }

    $accountErr = lc_otp_validate_purpose_account(
        $dating,
        $phone['mobile'],
        $phone['ccode'],
        $purpose,
        $excludeUid
    );
    if ($accountErr !== null) {
        lc_json_response($accountErr['status'], false, $accountErr['message']);
    }

    if (!lc_otp_is_required($set)) {
        lc_json_response(200, true, 'OTP verification is not required.', array(
            'otp_required' => false,
            'provider' => lc_otp_active_provider($set),
            'phone_e164' => $phone['e164'],
        ));
    }

    $provider = lc_otp_active_provider($set);
    if ($provider === '') {
        lc_json_response(503, false, 'SMS/OTP provider is not configured on the server.');
    }

    $ip = lc_otp_client_ip();
    $rateLimit = lc_otp_check_rate_limit($dating, $phone['e164'], $purpose, $ip);
    if (!$rateLimit['allowed']) {
        lc_json_response(429, false, $rateLimit['message'], array(
            'code' => 'OTP_RATE_LIMITED',
            'retry_after' => $rateLimit['retry_after'],
        ));
    }

    if ($provider === 'Firebase') {
        lc_json_response(200, true, 'Proceed with Firebase phone verification.', array(
            'otp_required' => true,
            'provider' => 'Firebase',
            'phone_e164' => $phone['e164'],
            'cooldown' => LC_OTP_RESEND_COOLDOWN_SECONDS,
            'expires_in' => LC_OTP_TTL_SECONDS,
        ));
    }

    $otp = (string)random_int(100000, 999999);
    if ($provider === 'Msg91') {
        lc_otp_send_msg91($set, $phone['e164'], $otp);
    } elseif ($provider === 'Twilio') {
        lc_otp_send_twilio($set, $phone['e164'], $otp);
    }

    lc_otp_store_challenge($dating, $phone['e164'], $purpose, $provider, $otp, $ip);

    lc_json_response(200, true, 'OTP sent successfully.', array(
        'otp_required' => true,
        'provider' => $provider,
        'phone_e164' => $phone['e164'],
        'cooldown' => LC_OTP_RESEND_COOLDOWN_SECONDS,
        'expires_in' => LC_OTP_TTL_SECONDS,
    ));
} catch (RuntimeException $exception) {
    lc_json_response(502, false, $exception->getMessage());
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to send OTP right now. Please try again.');
}
