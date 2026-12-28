<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/DiscoveryMatch.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
header('Content-Type: application/json; charset=utf-8');

$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data)) {
    $data = array();
}

$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$query = trim(strip_tags((string)($data['query'] ?? '')));

try {
    $viewer = lc_user($dating, $uid);
    if (!$viewer || (int)$viewer['status'] !== 1) {
        http_response_code(404);
        echo json_encode(array(
            'ResponseCode' => '404',
            'Result' => 'false',
            'ResponseMsg' => 'User is unavailable.',
            'profilelist' => array(),
        ));
        exit();
    }

    $conditions = array(
        'u.id <> ?',
        'u.status = 1',
        "u.user_type = 'REAL_USER'",
        "NOT EXISTS (SELECT 1 FROM tbl_action blocked WHERE blocked.action = 'BLOCK' AND ((blocked.uid = ? AND blocked.profile_id = u.id) OR (blocked.uid = u.id AND blocked.profile_id = ?)))",
    );
    $types = 'iii';
    $params = array($uid, $uid, $uid);

    if ($query !== '') {
        $like = '%' . $query . '%';
        $conditions[] = '(LOWER(u.name) LIKE LOWER(?) OR LOWER(u.profile_bio) LIKE LOWER(?))';
        $types .= 'ss';
        $params[] = $like;
        $params[] = $like;
    }

    $sql = 'SELECT u.* FROM tbl_user u WHERE ' . implode(' AND ', $conditions) . ' ORDER BY u.id DESC LIMIT 40';
    $rows = lc_rows($dating, $sql, $types, $params);
    $coordinates = lc_resolve_coordinates($viewer, $data['lats'] ?? null, $data['longs'] ?? null);

    $profiles = array();
    foreach ($rows as $row) {
        $profiles[] = lc_profile_payload($viewer, $row, $coordinates);
    }

    echo json_encode(array(
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => empty($profiles) ? 'No matching users found.' : 'Users found.',
        'profilelist' => $profiles,
    ));
} catch (Throwable $e) {
    error_log('search_users.php error: ' . $e->getMessage());
    http_response_code(500);
    echo json_encode(array(
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to search users right now.',
        'profilelist' => array(),
    ));
}
