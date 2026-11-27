<?php 
require dirname( dirname(__FILE__) ).'/inc/Connection.php';
header('Content-type: application/json');

$rawInput = file_get_contents('php://input');
$data = json_decode($rawInput, true);

if (!$data) {
    echo json_encode(array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Invalid JSON request."));
    exit();
}

$uid = isset($data['uid']) ? $dating->real_escape_string($data['uid']) : '';
$lats = isset($data['lats']) ? $dating->real_escape_string($data['lats']) : '';
$longs = isset($data['longs']) ? $dating->real_escape_string($data['longs']) : '';

if (empty($uid)) {	
    echo json_encode(array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"User ID required."));
    exit();
}

function calculateDistance($originLat, $originLng, $destLat, $destLng, $apiKey = '') {
    if (empty($originLat) || empty($originLng) || empty($destLat) || empty($destLng)) {
        return 0;
    }
    $theta = (float)$originLng - (float)$destLng;
    $dist = sin(deg2rad((float)$originLat)) * sin(deg2rad((float)$destLat)) + cos(deg2rad((float)$originLat)) * cos(deg2rad((float)$destLat)) * cos(deg2rad((float)$theta));
    $dist = acos(min(max($dist, -1.0), 1.0));
    $dist = rad2deg($dist);
    $miles = $dist * 60 * 1.1515;
    $distanceInKilometers = $miles * 1.609344;
    return round($distanceInKilometers, 2);
}

function calculateMatchRatio($userProfile, $otherProfile) {
    if (!$userProfile || !$otherProfile) {
        return 0;
    }
    $userGoal = !empty($userProfile['relation_goal']) ? [$userProfile['relation_goal']] : [];
    $otherGoal = !empty($otherProfile['relation_goal']) ? [$otherProfile['relation_goal']] : [];
    
    $userInterest = !empty($userProfile['interest']) ? array_filter(explode(',', $userProfile['interest'])) : [];
    $otherInterest = !empty($otherProfile['interest']) ? array_filter(explode(',', $otherProfile['interest'])) : [];
    
    $userLang = !empty($userProfile['language']) ? array_filter(explode(',', $userProfile['language'])) : [];
    $otherLang = !empty($otherProfile['language']) ? array_filter(explode(',', $otherProfile['language'])) : [];
    
    $userRel = !empty($userProfile['religion']) ? [$userProfile['religion']] : [];
    $otherRel = !empty($otherProfile['religion']) ? [$otherProfile['religion']] : [];

    $userAttributes = array(
        'relation_goal' => $userGoal,
        'interest' => $userInterest,
        'language' => $userLang,
        'religion' => $userRel
    );

    $otherAttributes = array(
        'relation_goal' => $otherGoal,
        'interest' => $otherInterest,
        'language' => $otherLang,
        'religion' => $otherRel
    );

    $totalAttributes = 0;
    $matchingAttributes = 0;

    foreach ($userAttributes as $key => $value) {
        $totalAttributes += count(array_unique(array_merge($value, $otherAttributes[$key])));
        $matchingAttributes += count(array_intersect($value, $otherAttributes[$key]));
    }

    if ($totalAttributes == 0) {
        return 0;
    }

    $matchRatio = ($matchingAttributes / $totalAttributes) * 100;
    return round(min($matchRatio, 100), 2);
}

// 1. Current user details
$getdata = $dating->query("SELECT * FROM tbl_user WHERE id = " . intval($uid))->fetch_assoc();
if (!$getdata) {
    echo json_encode(array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"User not found."));
    exit();
}

// If coordinates not sent in payload, fallback to user's saved coordinates
if (empty($lats)) $lats = $getdata['lats'];
if (empty($longs)) $longs = $getdata['longs'];

// 2. Exclude self and acted-upon users
$getprofileid = $dating->query("SELECT GROUP_CONCAT(DISTINCT profile_id) AS pro_id FROM tbl_action WHERE uid = " . intval($uid))->fetch_assoc();
if (empty($getprofileid['pro_id'])) {
    $excludeIds = intval($uid);	
} else {
    $excludeIds = intval($uid) . ',' . $getprofileid['pro_id'];
}

// 3. Extract and sanitize filters
$search_preference = isset($data['search_preference']) ? strtoupper(trim($data['search_preference'])) : '';
$radius_search = isset($data['radius_search']) ? floatval($data['radius_search']) : 0;
$minage = (isset($data['minage']) && intval($data['minage']) > 0) ? intval($data['minage']) : 16;
$maxage = (isset($data['maxage']) && intval($data['maxage']) > 0) ? intval($data['maxage']) : 80;
$interest = isset($data['interest']) ? trim($data['interest']) : '';
$language = isset($data['language']) ? trim($data['language']) : '';
$relation_goal = isset($data['relation_goal']) ? trim($data['relation_goal']) : '0';
$is_verify = isset($data['is_verify']) ? trim($data['is_verify']) : '0';
$religion = isset($data['religion']) ? trim($data['religion']) : '0';

// 4. Build query
$query = "SELECT tbl_user.* FROM tbl_user WHERE tbl_user.id NOT IN (" . $excludeIds . ") AND tbl_user.status = 1";

// Gender preference filter:
// If 'MALE', only show MALE users.
// If 'FEMALE', only show FEMALE users.
// If 'BOTH' or empty, show ALL genders (no gender WHERE clause).
if ($search_preference === 'MALE') {
    $query .= " AND tbl_user.gender = 'MALE'";
} elseif ($search_preference === 'FEMALE') {
    $query .= " AND tbl_user.gender = 'FEMALE'";
}

// Relation goal filter: 0 or -1 means any / not selected
if (!empty($relation_goal) && $relation_goal !== '0' && $relation_goal !== '-1') {
    $query .= " AND tbl_user.relation_goal = " . intval($relation_goal);
}

// Religion filter: 0 or -1 means any / not selected
if (!empty($religion) && $religion !== '0' && $religion !== '-1') {
    $query .= " AND tbl_user.religion = " . intval($religion);
}

// Verification filter: 0 or -1 means any / not selected
if (!empty($is_verify) && $is_verify !== '0' && $is_verify !== '-1') {
    $query .= " AND tbl_user.is_verify = " . intval($is_verify);
}

// Interest filter
if (!empty($interest) && $interest !== '0') {
    $interestValues = array_filter(array_map('trim', explode(',', $interest)));
    if (!empty($interestValues)) {
        $conditions = [];
        foreach ($interestValues as $val) {
            if ($val !== '') {
                $cleanVal = $dating->real_escape_string($val);
                $conditions[] = "FIND_IN_SET('$cleanVal', tbl_user.interest) > 0";
            }
        }
        if (!empty($conditions)) {
            $query .= " AND (" . implode(' OR ', $conditions) . ")";
        }
    }
}

// Language filter
if (!empty($language) && $language !== '0') {
    $languageValues = array_filter(array_map('trim', explode(',', $language)));
    if (!empty($languageValues)) {
        $lconditions = [];
        foreach ($languageValues as $val) {
            if ($val !== '') {
                $cleanVal = $dating->real_escape_string($val);
                $lconditions[] = "FIND_IN_SET('$cleanVal', tbl_user.language) > 0";
            }
        }
        if (!empty($lconditions)) {
            $query .= " AND (" . implode(' OR ', $lconditions) . ")";
        }
    }
}

// Age range filter
$query .= " AND birth_date BETWEEN DATE_SUB(CURDATE(), INTERVAL " . $maxage . " YEAR) AND DATE_SUB(CURDATE(), INTERVAL " . $minage . " YEAR)";

// Distance filter (only apply if positive radius is selected and coordinates are valid)
if ($radius_search > 0 && !empty($lats) && !empty($longs) && is_numeric($lats) && is_numeric($longs)) {
    $query .= " AND (((acos(sin((" . $lats . "*pi()/180)) * sin((`lats`*pi()/180)) +
        cos((" . $lats . "*pi()/180)) * cos((`lats`*pi()/180)) *
        cos(((" . $longs . "-`longs`)*pi()/180))))*180/pi())*60*1.1515*1.609344) <= " . $radius_search;
}

$query .= " ORDER BY tbl_user.id DESC LIMIT 50";

$otherprofile = $dating->query($query);

$user = array();
if ($otherprofile) {
    while ($row = $otherprofile->fetch_assoc()) {
        $age = 22;
        if (!empty($row['birth_date'])) {
            try {
                $birthdateObj = new DateTime($row['birth_date']);
                $currentDateObj = new DateTime();
                $age = $birthdateObj->diff($currentDateObj)->y;
            } catch (Exception $e) {
                $age = 22;
            }
        }

        $matchRatio = calculateMatchRatio($getdata, $row);
        $distance = calculateDistance($lats, $longs, $row['lats'], $row['longs'], $apiKey);

        $n = array();
        $n['profile_id'] = $row['id'];
        $n['profile_name'] = $row['name'];
        $n['is_subscribe'] = $row['is_subscribe'];
        $n['profile_bio'] = $row['profile_bio'] ?? '';
        $n['is_verify'] = $row['is_verify'];
        $n['profile_age'] = $age;
        $n['profile_lat'] = $row['lats'] ?? '';
        $n['profile_longs'] = $row['longs'] ?? '';
        $n['profile_distance'] = $distance . ' KM';
        $n['profile_images'] = !empty($row['other_pic']) ? explode('$;', $row['other_pic']) : (!empty($row['profile_pic']) ? [$row['profile_pic']] : []);
        $n['match_ratio'] = $matchRatio;
        $user[] = $n;
    }
}

// User plan and feature flags (matching home_data.php)
$getplan = $dating->query("SELECT * FROM tbl_user WHERE id = " . intval($uid))->fetch_assoc();
$plan_id = $getplan['plan_id'] ?? 0;
$is_subscribe = $getplan['is_subscribe'] ?? 0;
$planinfo = $dating->query("SELECT * FROM tbl_plan WHERE id = " . intval($plan_id))->fetch_assoc();

if (isset($set['fmode']) && $set['fmode'] == 'Yes') {
    $direct_chat = "1";
    $Like_menu = "1";
    $chat = "1";
    $audio_video = "1";
    $filter_include = "1";
} else {
    $direct_chat = empty($planinfo['direct_chat']) ? "0" : $planinfo['direct_chat'];
    $Like_menu = empty($planinfo['Like_menu']) ? "0" : $planinfo['Like_menu'];
    $chat = empty($planinfo['chat']) ? "0" : $planinfo['chat'];
    $audio_video = empty($planinfo['audio_video']) ? "0" : $planinfo['audio_video'];
    $filter_include = empty($planinfo['filter_include']) ? "0" : $planinfo['filter_include'];
}

$plan_name = empty($planinfo['title']) ? "FREE" : $planinfo['title'];
$plan_description = empty($planinfo['description']) ? "" : $planinfo['description'];

$history = $dating->query("SELECT * FROM plan_purchase_history WHERE id = " . intval($getplan['history_id'] ?? 0))->fetch_assoc();
if ($plan_id == 0 || empty($history['plan_title'])) {
    $plan = [
        'plan_title' => "",
        'plan_start_date' => "",
        'plan_end_date' => "",
        'trans_id' => "",
        'p_name' => "",
        'amount' => "",
        'plan_description' => ""
    ];
} else {
    $plan = [
        'plan_title' => $history['plan_title'],
        'plan_start_date' => $history['start_date'],
        'plan_end_date' => $history['expire_date'],
        'trans_id' => $history['trans_id'],
        'p_name' => $history['p_name'],
        'amount' => $history['amount'],
        'plan_description' => $history['plan_description']
    ];
}

$returnArr = array(
    "ResponseCode" => "200",
    "Result" => "true",
    "ResponseMsg" => "Filter Data Get Successfully!!!",
    "profilelist" => $user,
    "currency" => $set['currency'] ?? '$',
    "totalliked" => [],
    "direct_chat" => $direct_chat,
    "Like_menu" => $Like_menu,
    "audio_video" => $audio_video,
    "filter_include" => $filter_include,
    "plan_name" => $plan_name,
    "plan_id" => $plan_id,
    "plan_description" => $plan_description,
    "is_subscribe" => $is_subscribe,
    "plandata" => $plan,
    "chat" => $chat,
    "is_verify" => $getplan['is_verify'] ?? 0,
    "coin" => $getdata['coin'] ?? 0
);

echo json_encode($returnArr);
