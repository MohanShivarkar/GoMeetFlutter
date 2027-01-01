<?php
require dirname(__DIR__) . '/inc/Connection.php';
require_once dirname(__DIR__) . '/inc/UserAuth.php';
require_once dirname(__DIR__) . '/inc/OtpAuth.php';

header('Content-Type: application/json; charset=utf-8');

$uploadedPaths = array();
$transactionStarted = false;

try {
    $fname = isset($_POST['name']) ? trim(strip_tags((string)$_POST['name'])) : '';
    $email = isset($_POST['email']) ? trim(strip_tags((string)$_POST['email'])) : '';
    $mobile = isset($_POST['mobile']) ? trim(strip_tags((string)$_POST['mobile'])) : '';
    $ccode = lc_normalize_ccode(isset($_POST['ccode']) ? (string)$_POST['ccode'] : '');
    $password = isset($_POST['password']) ? (string)$_POST['password'] : '';

    if ($fname === '') {
        lc_json_response(422, false, 'Empty Name!');
    }
    if ($email === '' || !filter_var($email, FILTER_VALIDATE_EMAIL)) {
        lc_json_response(422, false, 'Please enter a valid email address.');
    }
    if ($mobile === '' || !preg_match('/^[0-9]{6,15}$/', $mobile)) {
        lc_json_response(422, false, 'Please enter a valid mobile number.');
    }
    $passwordErr = lc_validate_new_password($password);
    if ($passwordErr !== null) {
        lc_json_response(422, false, $passwordErr);
    }
    if ($ccode === '') {
        lc_json_response(422, false, 'Empty Ccode!');
    }

    $birthDate = lc_normalize_birth_date(
        isset($_POST['birth_date']) ? $_POST['birth_date'] : '',
        date('Y-m-d', strtotime('-20 years'))
    );
    $searchPreference = isset($_POST['search_preference']) ? trim(strip_tags((string)$_POST['search_preference'])) : 'BOTH';
    $radiusSearch = isset($_POST['radius_search']) && is_numeric($_POST['radius_search'])
        ? (int)$_POST['radius_search']
        : 50;
    if ($radiusSearch < 1) {
        $radiusSearch = 1;
    }
    $relationGoal = (isset($_POST['relation_goal']) && is_numeric($_POST['relation_goal']))
        ? (int)$_POST['relation_goal']
        : 0;
    $profileBio = isset($_POST['profile_bio']) ? trim(strip_tags((string)$_POST['profile_bio'])) : '';
    $interest = isset($_POST['interest']) ? trim(strip_tags((string)$_POST['interest'])) : '';
    $language = isset($_POST['language']) ? trim(strip_tags((string)$_POST['language'])) : '';
    $refercode = isset($_POST['refercode']) ? trim(strip_tags((string)$_POST['refercode'])) : '';
    $rawGender = strtoupper(isset($_POST['gender']) ? trim(strip_tags((string)$_POST['gender'])) : 'OTHER');
    $gender = in_array($rawGender, array('MALE', 'FEMALE', 'OTHER'), true) ? $rawGender : 'OTHER';
    $lats = lc_sanitize_optional_coord(isset($_POST['lats']) ? $_POST['lats'] : '', -90, 90);
    $longs = lc_sanitize_optional_coord(isset($_POST['longs']) ? $_POST['longs'] : '', -180, 180);
    $religion = (isset($_POST['religion']) && is_numeric($_POST['religion']))
        ? (int)$_POST['religion']
        : 0;
    $size = isset($_POST['size']) ? (int)$_POST['size'] : 0;

    if ($size < 0 || $size > LC_MAX_PROFILE_PHOTOS) {
        lc_json_response(422, false, 'You can upload up to ' . LC_MAX_PROFILE_PHOTOS . ' photos.');
    }

    $existingMobile = lc_row($dating, 'SELECT id FROM tbl_user WHERE mobile = ? LIMIT 1', 's', array($mobile));
    if ($existingMobile !== null) {
        lc_json_response(409, false, 'Mobile Number Already Used!');
    }

    $existingEmail = lc_row($dating, 'SELECT id FROM tbl_user WHERE LOWER(email) = LOWER(?) LIMIT 1', 's', array($email));
    if ($existingEmail !== null) {
        lc_json_response(409, false, 'Email Address Already Used!');
    }

    if (lc_otp_is_required($set)) {
        $otpToken = isset($_POST['otp_token']) ? trim((string)$_POST['otp_token']) : '';
        $phone = lc_otp_normalize_phone($mobile, $ccode);
        if ($phone === null || !lc_otp_consume_token($dating, $phone['e164'], 'register', $otpToken)) {
            lc_json_response(401, false, 'Please verify your mobile number with OTP before registering.', array(
                'code' => 'OTP_REQUIRED',
            ));
        }
    }

    $refercodeInt = null;
    if ($refercode !== '') {
        if (!ctype_digit($refercode)) {
            lc_json_response(404, false, 'Refer Code Not Found Please Try Again!!');
        }
        $refercodeInt = (int)$refercode;
        $refOwner = lc_row($dating, 'SELECT id FROM tbl_user WHERE code = ? AND status = 1 LIMIT 1', 'i', array($refercodeInt));
        if ($refOwner === null) {
            lc_json_response(404, false, 'Refer Code Not Found Please Try Again!!');
        }
    }

    // Require a valid live camera selfie before creating any new user account.
    if (!isset($_FILES['live_selfie']) || !is_array($_FILES['live_selfie'])) {
        lc_json_response(422, false, 'Please open your camera and click a live selfie before creating your account.', array(
            'code' => 'SELFIE_REQUIRED',
        ));
    }
    $selfieFile = $_FILES['live_selfie'];
    $selfieErr = isset($selfieFile['error']) ? (int)$selfieFile['error'] : UPLOAD_ERR_NO_FILE;
    if ($selfieErr !== UPLOAD_ERR_OK || empty($selfieFile['tmp_name'])) {
        lc_json_response(422, false, 'Please capture a valid live selfie using your camera before creating your account.', array(
            'code' => 'SELFIE_REQUIRED',
        ));
    }
    $selfieRawBytes = @file_get_contents($selfieFile['tmp_name']);
    $selfieExt = lc_detect_image_extension($selfieRawBytes);
    list($selfieRelDir, $selfieAbsDir) = lc_ensure_upload_dir('images/profile');
    $selfieName = 'selfie_' . lc_unique_image_filename($selfieExt);
    $selfieRelPath = $selfieRelDir . '/' . $selfieName;
    $selfieAbsPath = $selfieAbsDir . DIRECTORY_SEPARATOR . $selfieName;
    if (@file_put_contents($selfieAbsPath, $selfieRawBytes) === false) {
        throw new RuntimeException('Unable to save live selfie image.');
    }
    $uploadedPaths[] = $selfieRelPath;

    // Validate and store uploaded photos atomically with magic-byte & size checks
    $galleryPaths = lc_save_uploaded_other_pics($_FILES, $size);
    $uploadedPaths = array_merge($uploadedPaths, $galleryPaths);

    $multifile = !empty($galleryPaths) ? implode('$;', $galleryPaths) : $selfieRelPath;
    $profilePic = !empty($galleryPaths) ? $galleryPaths[0] : $selfieRelPath;

    $timestamp = date('Y-m-d H:i:s');
    $parentCode = (int)lc_generate_unique_referral_code($dating);
    $settings = lc_row($dating, 'SELECT scredit, currency FROM tbl_setting LIMIT 1');
    $signupCredit = ($refercodeInt !== null && $settings && isset($settings['scredit']) && is_numeric($settings['scredit']))
        ? (float)$settings['scredit']
        : 0.0;
    $currency = ($settings && !empty($settings['currency'])) ? (string)$settings['currency'] : '$';

    $passwordHash = lc_hash_user_password($password);

    if (!$dating->begin_transaction()) {
        throw new RuntimeException('Unable to begin user registration.');
    }
    $transactionStarted = true;

    $stmt = lc_statement(
        $dating,
        'INSERT INTO tbl_user (
            name, email, mobile, rdate, password, ccode, refercode, wallet, code,
            gender, lats, longs, birth_date, search_preference, radius_search,
            relation_goal, interest, language, religion, other_pic, profile_pic, identity_picture, is_verify, profile_bio
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        'ssssssidissssssississsis',
        array(
            $fname,
            $email,
            $mobile,
            $timestamp,
            $passwordHash,
            $ccode,
            $refercodeInt,
            $signupCredit,
            $parentCode,
            $gender,
            $lats,
            $longs,
            $birthDate,
            $searchPreference,
            (string)$radiusSearch,
            $relationGoal,
            $interest,
            $language,
            $religion,
            $multifile,
            $profilePic,
            $selfieRelPath,
            1,
            $profileBio,
        )
    );
    $newUserId = (int)$stmt->insert_id;
    $stmt->close();

    if ($refercodeInt !== null && $signupCredit > 0) {
        $walletStmt = lc_statement(
            $dating,
            'INSERT INTO wallet_report (uid, message, status, amt, tdate) VALUES (?, ?, ?, ?, ?)',
            'issds',
            array($newUserId, 'Sign up Credit Added!!', 'Credit', $signupCredit, date('Y-m-d'))
        );
        $walletStmt->close();
    }

    if (!$dating->commit()) {
        throw new RuntimeException('Unable to complete registration.');
    }
    $transactionStarted = false;

    $createdUser = lc_user($dating, $newUserId);
    $session = lc_issue_session_token($dating, $newUserId);
    lc_json_response(200, true, 'Sign Up Done Successfully!', array(
        'UserLogin' => lc_sanitize_user_for_client($createdUser),
        'currency' => $currency,
        'auth_token' => $session['token'],
        'token_expires_at' => $session['expires_at'],
    ));
} catch (InvalidArgumentException $exception) {
    if ($transactionStarted) {
        $dating->rollback();
    }
    if (!empty($uploadedPaths)) {
        lc_remove_uploaded_media($dating, $uploadedPaths);
    }
    lc_json_response(422, false, $exception->getMessage());
} catch (Throwable $exception) {
    if ($transactionStarted) {
        $dating->rollback();
    }
    if (!empty($uploadedPaths)) {
        lc_remove_uploaded_media($dating, $uploadedPaths);
    }
    lc_json_response(500, false, 'Unable to complete registration right now. Please try again.');
}
