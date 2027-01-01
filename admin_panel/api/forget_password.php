<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/UserAuth.php';
require_once dirname(__DIR__) . '/inc/OtpAuth.php';

header('Content-Type: application/json; charset=utf-8');

try {
    $data = lc_request_json();
    $mobile = isset($data['mobile']) ? lc_strip_invisible_unicode(strip_tags((string)$data['mobile'])) : '';
    $password = isset($data['password']) ? (string)$data['password'] : '';
    $ccode = lc_normalize_ccode(isset($data['ccode']) ? (string)$data['ccode'] : '');
    $otpToken = isset($data['otp_token']) ? trim((string)$data['otp_token']) : '';

    if ($mobile === '' || $password === '' || $ccode === '') {
        lc_json_response(400, false, 'Something Went wrong  try again !');
    }

    $passwordErr = lc_validate_new_password($password);
    if ($passwordErr !== null) {
        lc_json_response(422, false, $passwordErr);
    }

    // Always require a verified single-use server-issued OTP token BEFORE looking up
    // the account so callers without valid OTP cannot enumerate registered numbers.
    // Never fail open even if tbl_setting.otp_auth is toggled off.
    $phone = lc_otp_normalize_phone($mobile, $ccode);
    if ($phone === null || !lc_otp_consume_token($dating, $phone['e164'], 'forgot_password', $otpToken)) {
        lc_json_response(401, false, 'Please verify your mobile number with OTP before resetting password.', array(
            'code' => 'OTP_REQUIRED',
        ));
    }

    $user = lc_row(
        $dating,
        'SELECT id, status FROM tbl_user WHERE mobile = ? AND ccode = ? LIMIT 1',
        'ss',
        array($mobile, $ccode)
    );

    if (!$user) {
        lc_json_response(404, false, 'mobile Not Matched!!!!');
    }

    if ((int)$user['status'] !== 1) {
        lc_json_response(403, false, 'This account is unavailable.');
    }

    $hashedPassword = lc_hash_user_password($password);
    $stmt = lc_statement(
        $dating,
        'UPDATE tbl_user SET password = ? WHERE id = ? AND status = 1',
        'si',
        array($hashedPassword, (int)$user['id'])
    );
    $stmt->close();

    // Revoke all existing sessions so stolen tokens cannot survive a password reset.
    lc_revoke_all_user_sessions($dating, (int)$user['id']);

    lc_json_response(200, true, 'Password Changed Successfully!!!!!');
} catch (Throwable $exception) {
    lc_json_response(500, false, 'Unable to update password right now. Please try again.');
}
