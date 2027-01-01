<?php

function lc_statement($dating, $sql, $types = '', $params = array())
{
    $statement = $dating->prepare($sql);
    if (!$statement) {
        throw new RuntimeException('Unable to prepare database request.');
    }

    if ($types !== '') {
        $bindings = array();
        $bindings[] = &$types;
        foreach ($params as $index => $value) {
            $bindings[] = &$params[$index];
        }
        if (!call_user_func_array(array($statement, 'bind_param'), $bindings)) {
            $statement->close();
            throw new RuntimeException('Unable to bind database request.');
        }
    }

    if (!$statement->execute()) {
        $statement->close();
        throw new RuntimeException('Unable to execute database request.');
    }

    return $statement;
}

function lc_rows($dating, $sql, $types = '', $params = array())
{
    $statement = lc_statement($dating, $sql, $types, $params);
    $result = $statement->get_result();
    if (!$result) {
        $statement->close();
        throw new RuntimeException('Unable to read database results.');
    }
    $rows = $result->fetch_all(MYSQLI_ASSOC);
    $statement->close();
    return $rows;
}

function lc_row($dating, $sql, $types = '', $params = array())
{
    $rows = lc_rows($dating, $sql, $types, $params);
    return empty($rows) ? null : $rows[0];
}

function lc_parse_user_id($value)
{
    if (!is_string($value) && !is_int($value)) {
        return null;
    }
    $value = (string)$value;
    if ($value === '' || !ctype_digit($value)) {
        return null;
    }
    $id = (int)$value;
    return $id > 0 ? $id : null;
}

function lc_user($dating, $uid)
{
    return lc_row($dating, 'SELECT * FROM tbl_user WHERE id = ?', 'i', array($uid));
}

function lc_coordinates($lat, $long)
{
    if (!is_numeric($lat) || !is_numeric($long)) {
        return null;
    }
    $lat = (float)$lat;
    $long = (float)$long;
    if (!is_finite($lat) || !is_finite($long) ||
        $lat < -90 || $lat > 90 || $long < -180 || $long > 180) {
        return null;
    }
    return array($lat, $long);
}

function lc_resolve_coordinates($viewer, $lat, $long)
{
    $coordinates = lc_coordinates($lat, $long);
    if ($coordinates !== null) {
        return $coordinates;
    }
    return lc_coordinates($viewer['lats'] ?? null, $viewer['longs'] ?? null);
}

function lc_distance_km($lat1, $long1, $lat2, $long2)
{
    $origin = lc_coordinates($lat1, $long1);
    $destination = lc_coordinates($lat2, $long2);
    if ($origin === null || $destination === null) {
        return null;
    }

    $latitudeDelta = deg2rad($destination[0] - $origin[0]);
    $longitudeDelta = deg2rad($destination[1] - $origin[1]);
    $a = sin($latitudeDelta / 2) * sin($latitudeDelta / 2) +
        cos(deg2rad($origin[0])) * cos(deg2rad($destination[0])) *
        sin($longitudeDelta / 2) * sin($longitudeDelta / 2);
    $a = min(1, max(0, $a));
    return round(6371 * 2 * asin(sqrt($a)), 2);
}

function lc_match_ratio($viewer, $profile)
{
    $attributes = array('relation_goal', 'religion');
    $viewerValues = array();
    $profileValues = array();
    foreach ($attributes as $attribute) {
        $viewerValues[$attribute] = empty($viewer[$attribute]) ? array() : array((string)$viewer[$attribute]);
        $profileValues[$attribute] = empty($profile[$attribute]) ? array() : array((string)$profile[$attribute]);
    }

    foreach (array('interest', 'language') as $attribute) {
        $viewerValues[$attribute] = empty($viewer[$attribute])
            ? array()
            : array_filter(array_map('trim', explode(',', $viewer[$attribute])));
        $profileValues[$attribute] = empty($profile[$attribute])
            ? array()
            : array_filter(array_map('trim', explode(',', $profile[$attribute])));
    }

    $total = 0;
    $matching = 0;
    foreach ($viewerValues as $attribute => $values) {
        $total += count(array_unique(array_merge($values, $profileValues[$attribute])));
        $matching += count(array_intersect($values, $profileValues[$attribute]));
    }
    return $total === 0 ? 0 : round(min(100, ($matching / $total) * 100), 2);
}

function lc_profile_images($profile)
{
    $images = array();
    if (!empty($profile['other_pic'])) {
        $images = array_filter(array_map('trim', explode('$;', $profile['other_pic'])));
    }
    if (empty($images) && !empty($profile['profile_pic'])) {
        $images = array(trim($profile['profile_pic']));
    }
    return array_values($images);
}

function lc_profile_payload($viewer, $profile, $coordinates, $includeLocation = false)
{
    $age = null;
    if (!empty($profile['birth_date'])) {
        try {
            $birthDate = new DateTimeImmutable($profile['birth_date']);
            $age = $birthDate->diff(new DateTimeImmutable('today'))->y;
        } catch (Exception $exception) {
            $age = null;
        }
    }

    $distance = $coordinates === null
        ? null
        : lc_distance_km($coordinates[0], $coordinates[1], $profile['lats'], $profile['longs']);
    $payload = array(
        'profile_id' => (string)$profile['id'],
        'profile_name' => $profile['name'],
        'profile_bio' => $profile['profile_bio'] ?? '',
        'is_subscribe' => (string)($profile['is_subscribe'] ?? '0'),
        'is_verify' => (string)($profile['is_verify'] ?? '0'),
        'profile_age' => $age,
        'profile_distance' => $distance === null ? 'Distance unavailable' : $distance . ' KM',
        'profile_images' => lc_profile_images($profile),
        'match_ratio' => lc_match_ratio($viewer, $profile),
    );

    if ($includeLocation) {
        $latVal = is_numeric($profile['lats'] ?? null) ? round((float)$profile['lats'], 2) : null;
        $longVal = is_numeric($profile['longs'] ?? null) ? round((float)$profile['longs'], 2) : null;
        $payload['profile_lat'] = $latVal === null ? '' : number_format($latVal, 2, '.', '');
        $payload['profile_longs'] = $longVal === null ? '' : number_format($longVal, 2, '.', '');
    }
    return $payload;
}

function lc_filter_values($value)
{
    if (!is_string($value) && !is_numeric($value)) {
        return array();
    }
    $values = array_filter(array_map('trim', explode(',', (string)$value)));
    return array_slice(array_values(array_unique($values)), 0, 5);
}

function lc_discovery_profiles($dating, $uid, $lat = null, $long = null, $filters = array(), $includeLocation = false, $viewerOverride = null)
{
    $viewer = is_array($viewerOverride) ? $viewerOverride : lc_user($dating, $uid);
    if (!$viewer || (int)$viewer['status'] !== 1) {
        throw new InvalidArgumentException('User is unavailable.');
    }

    $coordinates = lc_resolve_coordinates($viewer, $lat, $long);
    $conditions = array(
        'u.id <> ?',
        'u.status = 1',
        "u.user_type = 'REAL_USER'",
        "(NULLIF(TRIM(u.other_pic), '') IS NOT NULL OR NULLIF(TRIM(u.profile_pic), '') IS NOT NULL)",
        'u.birth_date BETWEEN DATE_SUB(CURDATE(), INTERVAL ? YEAR) AND DATE_SUB(CURDATE(), INTERVAL ? YEAR)',
        "NOT EXISTS (SELECT 1 FROM tbl_action own_action WHERE own_action.uid = ? AND own_action.profile_id = u.id AND own_action.action IN ('LIKE', 'UNLIKE'))",
        "NOT EXISTS (SELECT 1 FROM tbl_action blocked WHERE blocked.action = 'BLOCK' AND ((blocked.uid = ? AND blocked.profile_id = u.id) OR (blocked.uid = u.id AND blocked.profile_id = ?)))",
    );
    $types = 'iiiiii';
    $params = array($uid, 80, 18, $uid, $uid, $uid);

    $minAge = isset($filters['minage']) && is_numeric($filters['minage'])
        ? max(18, min(120, (int)$filters['minage']))
        : 18;
    $maxAge = isset($filters['maxage']) && is_numeric($filters['maxage'])
        ? max(18, min(120, (int)$filters['maxage']))
        : 80;
    if ($minAge > $maxAge) {
        $ageSwap = $minAge;
        $minAge = $maxAge;
        $maxAge = $ageSwap;
    }
    $params[1] = $maxAge;
    $params[2] = $minAge;

    $preference = trim((string)($filters['search_preference'] ?? ''));
    if ($preference === '') {
        $preference = (string)($viewer['search_preference'] ?? '');
    }
    $preference = strtoupper(trim($preference));
    if (in_array($preference, array('MALE', 'FEMALE', 'OTHER'), true)) {
        $conditions[] = 'u.gender = ?';
        $types .= 's';
        $params[] = $preference;
    }

    foreach (array('relation_goal' => 'relation_goal', 'religion' => 'religion', 'is_verify' => 'is_verify') as $filterKey => $column) {
        $value = $filters[$filterKey] ?? '';
        if (is_numeric($value) && (int)$value > 0) {
            $conditions[] = 'u.' . $column . ' = ?';
            $types .= 'i';
            $params[] = (int)$value;
        }
    }

    foreach (array('interest' => 'interest', 'language' => 'language') as $filterKey => $column) {
        $values = lc_filter_values($filters[$filterKey] ?? '');
        if (!empty($values)) {
            $conditions[] = '(' . implode(' OR ', array_fill(0, count($values), 'FIND_IN_SET(?, u.' . $column . ') > 0')) . ')';
            $types .= str_repeat('s', count($values));
            foreach ($values as $value) {
                $params[] = $value;
            }
        }
    }

    $radiusValue = array_key_exists('radius_search', $filters)
        ? $filters['radius_search']
        : ($viewer['radius_search'] ?? 0);
    $radius = is_numeric($radiusValue) ? (float)$radiusValue : 0;
    if ($radius > 0 && $coordinates !== null) {
        $distanceExpression = "(6371 * ACOS(LEAST(1, GREATEST(-1, SIN(RADIANS(?)) * SIN(RADIANS(CAST(NULLIF(u.lats, '') AS DECIMAL(10,6)))) + COS(RADIANS(?)) * COS(RADIANS(CAST(NULLIF(u.lats, '') AS DECIMAL(10,6)))) * COS(RADIANS(CAST(NULLIF(u.longs, '') AS DECIMAL(10,6)) - ?))))))";
        $conditions[] = "NULLIF(TRIM(u.lats), '') IS NOT NULL AND NULLIF(TRIM(u.longs), '') IS NOT NULL AND $distanceExpression <= ?";
        $types .= 'dddd';
        $params[] = $coordinates[0];
        $params[] = $coordinates[0];
        $params[] = $coordinates[1];
        $params[] = $radius;
    }

    $sql = 'SELECT u.* FROM tbl_user u WHERE ' . implode(' AND ', $conditions) . ' ORDER BY u.id DESC LIMIT 100';
    $profiles = lc_rows($dating, $sql, $types, $params);
    $result = array();
    foreach ($profiles as $profile) {
        $result[] = lc_profile_payload($viewer, $profile, $coordinates, $includeLocation);
    }
    return $result;
}

function lc_relationship_profiles($dating, $uid, $lat = null, $long = null, $relationship = 'mutual', $viewerOverride = null)
{
    $viewer = is_array($viewerOverride) ? $viewerOverride : lc_user($dating, $uid);
    if (!$viewer || (int)$viewer['status'] !== 1) {
        throw new InvalidArgumentException('User is unavailable.');
    }

    $conditions = array(
        'u.id <> ?',
        'u.status = 1',
        "u.user_type = 'REAL_USER'",
        "(NULLIF(TRIM(u.other_pic), '') IS NOT NULL OR NULLIF(TRIM(u.profile_pic), '') IS NOT NULL)",
        "NOT EXISTS (SELECT 1 FROM tbl_action blocked WHERE blocked.action = 'BLOCK' AND ((blocked.uid = ? AND blocked.profile_id = u.id) OR (blocked.uid = u.id AND blocked.profile_id = ?)))",
    );
    $types = 'iii';
    $params = array($uid, $uid, $uid);

    if ($relationship === 'mutual') {
        $conditions[] = "EXISTS (SELECT 1 FROM tbl_action outgoing WHERE outgoing.uid = ? AND outgoing.profile_id = u.id AND outgoing.action = 'LIKE')";
        $conditions[] = "EXISTS (SELECT 1 FROM tbl_action incoming WHERE incoming.uid = u.id AND incoming.profile_id = ? AND incoming.action = 'LIKE')";
        $types .= 'ii';
        $params[] = $uid;
        $params[] = $uid;
    } elseif ($relationship === 'incoming') {
        $conditions[] = "EXISTS (SELECT 1 FROM tbl_action incoming WHERE incoming.uid = u.id AND incoming.profile_id = ? AND incoming.action = 'LIKE')";
        $conditions[] = "NOT EXISTS (SELECT 1 FROM tbl_action own_action WHERE own_action.uid = ? AND own_action.profile_id = u.id AND own_action.action IN ('LIKE', 'UNLIKE'))";
        $types .= 'ii';
        $params[] = $uid;
        $params[] = $uid;
    } elseif ($relationship === 'passed') {
        $conditions[] = "EXISTS (SELECT 1 FROM tbl_action own_action WHERE own_action.uid = ? AND own_action.profile_id = u.id AND own_action.action = 'UNLIKE')";
        $types .= 'i';
        $params[] = $uid;
    } else {
        throw new InvalidArgumentException('Unsupported profile relationship.');
    }

    $sql = 'SELECT DISTINCT u.* FROM tbl_user u WHERE ' . implode(' AND ', $conditions) . ' ORDER BY u.id DESC LIMIT 100';
    $profiles = lc_rows($dating, $sql, $types, $params);
    $coordinates = lc_resolve_coordinates($viewer, $lat, $long);
    $result = array();
    foreach ($profiles as $profile) {
        $result[] = lc_profile_payload($viewer, $profile, $coordinates);
    }
    return $result;
}

function lc_save_profile_action($dating, $uid, $profileId, $action)
{
    if ($uid === $profileId) {
        throw new InvalidArgumentException('You cannot act on your own profile.');
    }

    $transactionStarted = false;
    try {
        if (!$dating->begin_transaction()) {
            throw new RuntimeException('Unable to begin profile action transaction.');
        }
        $transactionStarted = true;

        $participants = lc_rows(
            $dating,
            'SELECT id, status, user_type FROM tbl_user WHERE id IN (?, ?) ORDER BY id FOR UPDATE',
            'ii',
            array($uid, $profileId)
        );
        if (count($participants) !== 2) {
            throw new InvalidArgumentException('This profile is no longer available.');
        }
        foreach ($participants as $participant) {
            if ((int)$participant['status'] !== 1 || $participant['user_type'] !== 'REAL_USER') {
                throw new InvalidArgumentException('This profile is no longer available.');
            }
        }

        $blocked = lc_row(
            $dating,
            "SELECT id FROM tbl_action WHERE action = 'BLOCK' AND ((uid = ? AND profile_id = ?) OR (uid = ? AND profile_id = ?)) LIMIT 1 FOR UPDATE",
            'iiii',
            array($uid, $profileId, $profileId, $uid)
        );
        if ($blocked !== null) {
            throw new InvalidArgumentException('This profile is no longer available.');
        }

        $existingActions = lc_rows(
            $dating,
            'SELECT id, action FROM tbl_action WHERE uid = ? AND profile_id = ? ORDER BY id FOR UPDATE',
            'ii',
            array($uid, $profileId)
        );
        $previousAction = empty($existingActions) ? null : $existingActions[0]['action'];
        $wasLiked = false;
        foreach ($existingActions as $existingAction) {
            if ($existingAction['action'] === 'LIKE') {
                $wasLiked = true;
                break;
            }
        }
        $wasMatched = $wasLiked &&
            lc_row(
                $dating,
                "SELECT id FROM tbl_action WHERE uid = ? AND profile_id = ? AND action = 'LIKE' LIMIT 1",
                'ii',
                array($profileId, $uid)
            ) !== null;

        if (empty($existingActions)) {
            $statement = lc_statement(
                $dating,
                'INSERT INTO tbl_action (uid, profile_id, action) VALUES (?, ?, ?)',
                'iis',
                array($uid, $profileId, $action)
            );
            $statement->close();
        } else {
            $statement = lc_statement(
                $dating,
                'UPDATE tbl_action SET action = ? WHERE id = ?',
                'si',
                array($action, (int)$existingActions[0]['id'])
            );
            $statement->close();
            foreach (array_slice($existingActions, 1) as $duplicate) {
                $statement = lc_statement(
                    $dating,
                    'DELETE FROM tbl_action WHERE id = ?',
                    'i',
                    array((int)$duplicate['id'])
                );
                $statement->close();
            }
        }

        $isMatch = $action === 'LIKE' &&
            lc_row(
                $dating,
                "SELECT id FROM tbl_action WHERE uid = ? AND profile_id = ? AND action = 'LIKE' LIMIT 1",
                'ii',
                array($profileId, $uid)
            ) !== null;
        if (!$dating->commit()) {
            throw new RuntimeException('Unable to save profile action.');
        }
        $transactionStarted = false;

        return array(
            'is_match' => $isMatch,
            'match_created' => $isMatch && !$wasMatched,
            'new_like' => $action === 'LIKE' && !$wasLiked,
            'previous_action' => $previousAction,
        );
    } catch (Throwable $exception) {
        if ($transactionStarted) {
            $dating->rollback();
        }
        throw $exception;
    }
}

function lc_save_block_action($dating, $uid, $profileId)
{
    if ($uid === $profileId) {
        throw new InvalidArgumentException('You cannot block your own profile.');
    }

    $transactionStarted = false;
    try {
        if (!$dating->begin_transaction()) {
            throw new RuntimeException('Unable to begin profile block transaction.');
        }
        $transactionStarted = true;

        $participants = lc_rows(
            $dating,
            'SELECT id FROM tbl_user WHERE id IN (?, ?) ORDER BY id FOR UPDATE',
            'ii',
            array($uid, $profileId)
        );
        if (count($participants) !== 2) {
            throw new InvalidArgumentException('This profile is no longer available.');
        }

        $existingBlock = lc_row(
            $dating,
            "SELECT id FROM tbl_action WHERE uid = ? AND profile_id = ? AND action = 'BLOCK' LIMIT 1 FOR UPDATE",
            'ii',
            array($uid, $profileId)
        );
        if ($existingBlock !== null) {
            if (!$dating->commit()) {
                throw new RuntimeException('Unable to save profile block.');
            }
            $transactionStarted = false;
            return false;
        }

        $statement = lc_statement(
            $dating,
            "INSERT INTO tbl_action (uid, profile_id, action) VALUES (?, ?, 'BLOCK')",
            'ii',
            array($uid, $profileId)
        );
        $statement->close();

        if (!$dating->commit()) {
            throw new RuntimeException('Unable to save profile block.');
        }
        $transactionStarted = false;
        return true;
    } catch (Throwable $exception) {
        if ($transactionStarted) {
            $dating->rollback();
        }
        throw $exception;
    }
}

function lc_effective_plan_state($dating, $viewer, $settings)
{
    $freeMode = (($settings['fmode'] ?? '') === 'Yes');
    $rawPlanId = (int)($viewer['plan_id'] ?? 0);
    $rawSubscribed = (int)($viewer['is_subscribe'] ?? 0) === 1;
    $historyId = (int)($viewer['history_id'] ?? 0);
    $history = $historyId > 0
        ? lc_row($dating, 'SELECT * FROM plan_purchase_history WHERE id = ? LIMIT 1', 'i', array($historyId))
        : null;

    $today = date('Y-m-d');
    $userEndDate = !empty($viewer['plan_end_date']) ? substr((string)$viewer['plan_end_date'], 0, 10) : '';
    $histEndDate = !empty($history['expire_date']) ? substr((string)$history['expire_date'], 0, 10) : '';
    $effectiveEndDate = $userEndDate !== '' ? $userEndDate : $histEndDate;
    if ($userEndDate !== '' && $histEndDate !== '' && $histEndDate > $userEndDate) {
        $effectiveEndDate = $histEndDate;
    }

    $expired = false;
    $isActiveSub = false;
    if ($rawSubscribed && $rawPlanId > 0) {
        if ($effectiveEndDate !== '' && $effectiveEndDate < $today) {
            $expired = true;
            $isActiveSub = false;
        } else {
            $isActiveSub = true;
        }
    }

    $planId = $isActiveSub ? $rawPlanId : 0;
    $planInfo = $planId > 0
        ? lc_row($dating, 'SELECT * FROM tbl_plan WHERE id = ? LIMIT 1', 'i', array($planId))
        : null;
    if ($planId > 0 && !$planInfo) {
        $planId = 0;
        $isActiveSub = false;
    }

    if ($freeMode) {
        $directChat = true;
        $likeMenu = true;
        $chat = true;
        $audioVideo = true;
        $filterInclude = true;
    } elseif ($isActiveSub && $planInfo) {
        $directChat = !empty($planInfo['direct_chat']);
        $likeMenu = !empty($planInfo['Like_menu']);
        $chat = !empty($planInfo['chat']);
        $audioVideo = !empty($planInfo['audio_video']);
        $filterInclude = !empty($planInfo['filter_include']);
    } else {
        $directChat = false;
        $likeMenu = false;
        $chat = false;
        $audioVideo = false;
        $filterInclude = false;
    }

    return array(
        'is_subscribe' => $isActiveSub ? 1 : 0,
        'plan_id' => $planId,
        'free_mode' => $freeMode,
        'expired' => $expired,
        'direct_chat' => $directChat,
        'like_menu' => $likeMenu,
        'chat' => $chat,
        'audio_video' => $audioVideo,
        'filter_include' => $filterInclude,
        'plan_title' => ($isActiveSub && !empty($planInfo['title'])) ? (string)$planInfo['title'] : 'FREE',
        'plan_description' => ($isActiveSub && !empty($planInfo['description'])) ? (string)$planInfo['description'] : '',
        'expire_date' => $isActiveSub ? $effectiveEndDate : '',
        'history' => $isActiveSub ? $history : null,
        'plan_info' => $isActiveSub ? $planInfo : null,
    );
}

function lc_home_metadata($dating, $viewer, $settings)
{
    $planState = lc_effective_plan_state($dating, $viewer, $settings);
    $planId = (int)$planState['plan_id'];
    $history = $planState['history'];

    $directChat = $planState['direct_chat'] ? '1' : '0';
    $likeMenu = $planState['like_menu'] ? '1' : '0';
    $chat = $planState['chat'] ? '1' : '0';
    $audioVideo = $planState['audio_video'] ? '1' : '0';
    $filterInclude = $planState['filter_include'] ? '1' : '0';

    if ($planId === 0 || empty($history['plan_title'])) {
        $plan = array(
            'plan_title' => '',
            'plan_start_date' => '',
            'plan_end_date' => '',
            'trans_id' => '',
            'p_name' => '',
            'amount' => '',
            'plan_description' => '',
        );
    } else {
        $plan = array(
            'plan_title' => $history['plan_title'],
            'plan_start_date' => $history['start_date'],
            'plan_end_date' => $history['expire_date'],
            'trans_id' => $history['trans_id'],
            'p_name' => $history['p_name'],
            'amount' => $history['amount'],
            'plan_description' => $history['plan_description'],
        );
    }

    return array(
        'currency' => $settings['currency'] ?? '$',
        'direct_chat' => $directChat,
        'Like_menu' => $likeMenu,
        'audio_video' => $audioVideo,
        'filter_include' => $filterInclude,
        'plan_name' => $planState['plan_title'],
        'plan_id' => (string)$planId,
        'plan_description' => $planState['plan_description'],
        'is_subscribe' => (string)$planState['is_subscribe'],
        'plan_expired' => $planState['expired'] ? '1' : '0',
        'plandata' => $plan,
        'chat' => $chat,
        'is_verify' => (string)($viewer['is_verify'] ?? '0'),
        'coin' => (string)($viewer['coin'] ?? '0'),
    );
}
