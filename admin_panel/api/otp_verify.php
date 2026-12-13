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

    $firebaseIdToken = isset($data['firebase_id_token']) ? trim((string)$data['firebase_id_token']) : '';
    $otpCode = isset($data['otp']) ? trim((string)$data['otp']) : '';

    if ($firebaseIdToken !== '') {
        $result = lc_otp_verify_firebase(
            $dating,
            $phone['e164'],
            $purpose,
            $firebaseIdToken,
            lc_otp_client_ip()
        );
    } elseif ($otpCode !== '') {
        $result = lc_otp_verify_code($dating, $phone['e164'], $purpose, $otpCode);
    } else {
        lc_json_response(422, false, 'Please enter the 6-digit OTP code.');
    }

    if (!$result['ok']) {
        lc_json_response($result['status'], false, $result['message']);
    }

    lc_json_response(200, true, 'OTP verified successfully.', array(
        'otp_token' => $result['otp_token'],
        'expires_in' => $result['expires_in'],
        'phone_e164' => $phone['e164'],
    ));
} catch (RuntimeException $exception) {
    lc_json_response(502, false, $exception->getMessage());
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to verify OTP right now. Please try again.');
}
