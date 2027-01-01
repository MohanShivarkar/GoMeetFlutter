<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/ProfileMedia.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/UserAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/OtpAuth.php';
header('Content-Type: application/json');

$authSession = lc_require_authenticated_session($dating, $_POST['uid'] ?? null);
$uid = $authSession['uid'];
$name = trim(strip_tags((string)($_POST['name'] ?? '')));
$email = trim(strip_tags((string)($_POST['email'] ?? '')));
$mobile = trim(strip_tags((string)($_POST['mobile'] ?? '')));
$submittedPassword = (string)($_POST['password'] ?? '');
$ccode = lc_normalize_ccode($_POST['ccode'] ?? '');

if ($name === '' || $email === '' || $mobile === '' || $ccode === '') {
    lc_json_response(422, false, 'Name, email, mobile number, and country code are required.');
}
if ($submittedPassword !== '') {
    $passwordErr = lc_validate_new_password($submittedPassword);
    if ($passwordErr !== null) {
        lc_json_response(422, false, $passwordErr);
    }
}
if (!filter_var($email, FILTER_VALIDATE_EMAIL)) {
    lc_json_response(422, false, 'Please enter a valid email address.');
}

$newlySavedFiles = array();

try {
    $existing = lc_require_active_user($dating, $uid);

    $dupMobile = lc_row($dating, 'SELECT id FROM tbl_user WHERE mobile = ? AND id <> ? LIMIT 1', 'si', array($mobile, $uid));
    if ($dupMobile !== null) {
        lc_json_response(409, false, 'Mobile Number Already Used!');
    }
    $dupEmail = lc_row($dating, 'SELECT id FROM tbl_user WHERE email = ? AND id <> ? LIMIT 1', 'si', array($email, $uid));
    if ($dupEmail !== null) {
        lc_json_response(409, false, 'Email Address Already Used!');
    }

    $existingCcode = lc_normalize_ccode((string)($existing['ccode'] ?? ''));
    $mobileChanged = ($mobile !== trim((string)($existing['mobile'] ?? '')) || $ccode !== $existingCcode);
    if ($mobileChanged && lc_otp_is_required($set)) {
        $otpToken = isset($_POST['otp_token']) ? trim((string)$_POST['otp_token']) : '';
        $phone = lc_otp_normalize_phone($mobile, $ccode);
        if ($phone === null || !lc_otp_consume_token($dating, $phone['e164'], 'change_mobile', $otpToken)) {
            lc_json_response(401, false, 'Please verify your new mobile number with OTP before saving.', array(
                'code' => 'OTP_REQUIRED',
            ));
        }
    }

    $previousImages = lc_profile_images($existing);
    if (!empty($existing['profile_pic'])) {
        $previousImages[] = trim((string)$existing['profile_pic']);
    }
    $previousImages = array_values(array_unique(array_filter($previousImages)));

    $keptImages = lc_sanitize_kept_images($_POST['imlist'] ?? '', $existing);
    $uploadCount = isset($_POST['size']) && is_numeric($_POST['size']) ? max(0, (int)$_POST['size']) : 0;
    if (count($keptImages) + $uploadCount > LC_MAX_PROFILE_PHOTOS) {
        lc_json_response(422, false, 'You can have at most ' . LC_MAX_PROFILE_PHOTOS . ' profile photos.');
    }

    $newlySavedFiles = lc_save_uploaded_other_pics($_FILES, $uploadCount, LC_MAX_PROFILE_PHOTOS - count($keptImages));
    $finalImages = array_values(array_unique(array_merge($keptImages, $newlySavedFiles)));
    if (empty($finalImages)) {
        lc_json_response(422, false, 'Please keep or upload at least one profile photo.');
    }

    $otherPicStr = implode('$;', $finalImages);
    $existingProfilePic = trim((string)($existing['profile_pic'] ?? ''));
    $profilePic = ($existingProfilePic !== '' && in_array($existingProfilePic, $finalImages, true))
        ? $existingProfilePic
        : $finalImages[0];

    $rawGender = strtoupper(trim((string)($_POST['gender'] ?? '')));
    $gender = in_array($rawGender, array('MALE', 'FEMALE', 'OTHER'), true)
        ? $rawGender
        : (string)$existing['gender'];

    $rawSearchPref = strtoupper(trim((string)($_POST['search_preference'] ?? '')));
    $searchPreference = in_array($rawSearchPref, array('MALE', 'FEMALE', 'BOTH', 'OTHER'), true)
        ? $rawSearchPref
        : (string)$existing['search_preference'];

    $birthDate = lc_normalize_birth_date($_POST['birth_date'] ?? '', $existing['birth_date']);
    $radiusSearch = isset($_POST['radius_search']) && is_numeric($_POST['radius_search'])
        ? (string)max(0, min(500, (float)$_POST['radius_search']))
        : (string)$existing['radius_search'];

    $relationGoal = isset($_POST['relation_goal']) && is_numeric($_POST['relation_goal']) && (int)$_POST['relation_goal'] > 0
        ? (int)$_POST['relation_goal']
        : (int)$existing['relation_goal'];
    $religion = isset($_POST['religion']) && is_numeric($_POST['religion']) && (int)$_POST['religion'] > 0
        ? (int)$_POST['religion']
        : (int)$existing['religion'];

    $profileBio = trim(strip_tags((string)($_POST['profile_bio'] ?? '')));
    $height = trim(strip_tags((string)($_POST['height'] ?? '')));
    $interest = trim(strip_tags((string)($_POST['interest'] ?? '')));
    $language = trim(strip_tags((string)($_POST['language'] ?? '')));

    $coords = lc_coordinates($_POST['lats'] ?? null, $_POST['longs'] ?? null);
    $lats = $coords !== null ? (string)$coords[0] : (string)($existing['lats'] ?? '');
    $longs = $coords !== null ? (string)$coords[1] : (string)($existing['longs'] ?? '');

    $existingHash = (string)($existing['password'] ?? '');
    $passwordCheck = ($submittedPassword !== '')
        ? lc_verify_user_password_detailed($existingHash, $submittedPassword)
        : array('verified' => false, 'needs_upgrade' => false, 'matched_plaintext' => null);
    $isSamePassword = !empty($passwordCheck['verified']);
    $passwordChanged = ($submittedPassword !== '' && !$isSamePassword);

    if ($passwordChanged) {
        $password = password_hash($submittedPassword, PASSWORD_DEFAULT);
        if (!is_string($password) || $password === '') {
            throw new RuntimeException('Unable to hash password securely.');
        }
    } elseif ($isSamePassword && !empty($passwordCheck['needs_upgrade']) && is_string($passwordCheck['matched_plaintext'])) {
        $password = password_hash($passwordCheck['matched_plaintext'], PASSWORD_DEFAULT);
        if (!is_string($password) || $password === '') {
            $password = $existingHash;
        }
    } else {
        $password = $existingHash;
    }

    $stmt = lc_statement(
        $dating,
        'UPDATE tbl_user SET name = ?, password = ?, email = ?, mobile = ?, ccode = ?, gender = ?,
            lats = ?, longs = ?, birth_date = ?, search_preference = ?, radius_search = ?,
            relation_goal = ?, interest = ?, language = ?, religion = ?, other_pic = ?,
            profile_pic = ?, profile_bio = ?, height = ?
         WHERE id = ? AND status = 1',
        'sssssssssssississssi',
        array(
            $name, $password, $email, $mobile, $ccode, $gender,
            $lats, $longs, $birthDate, $searchPreference, $radiusSearch,
            $relationGoal, $interest, $language, $religion, $otherPicStr,
            $profilePic, $profileBio, $height, $uid,
        )
    );
    $stmt->close();

    if ($passwordChanged) {
        lc_revoke_all_user_sessions($dating, $uid, $authSession['session_id']);
    }

    // Clean up photos removed by the user (only if unreferenced by any user).
    $removedImages = array_values(array_diff($previousImages, $finalImages));
    if (!empty($removedImages)) {
        try {
            lc_remove_uploaded_media($dating, $removedImages);
        } catch (Throwable $cleanupErr) {
            error_log('Profile media cleanup failed: ' . $cleanupErr->getMessage());
        }
    }

    $updatedUser = lc_user($dating, $uid);
    lc_json_response(200, true, 'Profile Update Successfully!', array('UserLogin' => lc_sanitize_user_for_client($updatedUser)));
} catch (InvalidArgumentException $exception) {
    foreach ($newlySavedFiles as $rel) {
        $abs = dirname(__DIR__) . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $rel);
        if (is_file($abs)) {
            @unlink($abs);
        }
    }
    $code = $exception->getMessage() === 'User is unavailable.' ? 404 : 422;
    lc_json_response($code, false, $exception->getMessage());
} catch (Throwable $exception) {
    foreach ($newlySavedFiles as $rel) {
        $abs = dirname(__DIR__) . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $rel);
        if (is_file($abs)) {
            @unlink($abs);
        }
    }
    error_log('Edit profile failed: ' . $exception->getMessage());
    lc_json_response(500, false, 'Unable to update your profile. Please try again.');
}
