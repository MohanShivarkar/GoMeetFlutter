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

// Single JOIN query (eliminates N+1 per-gift tbl_user lookups)
$rows = lc_rows(
    $dating,
    'SELECT g.gift_img, COALESCE(u.name, \'\') AS sender_name, u.other_pic, u.profile_pic
     FROM gift_collect g
     LEFT JOIN tbl_user u ON u.id = g.sender_id
     WHERE g.receiver_id = ?
     ORDER BY g.id DESC',
    'i',
    array($uid)
);

$gifts = array();
foreach ($rows as $row) {
    $img = '';
    if (!empty($row['other_pic'])) {
        $parts = explode('$;', (string)$row['other_pic']);
        $img = trim((string)($parts[0] ?? ''));
    }
    if ($img === '' && !empty($row['profile_pic'])) {
        $img = trim((string)$row['profile_pic']);
    }
    $gifts[] = array(
        'gift_img' => (string)($row['gift_img'] ?? ''),
        'name' => (string)($row['sender_name'] ?? ''),
        'img' => $img,
    );
}

echo json_encode(array(
    'giflist' => $gifts,
    'ResponseCode' => '200',
    'Result' => empty($gifts) ? 'false' : 'true',
    'ResponseMsg' => empty($gifts) ? 'My Gift Not Founded!' : 'My Gift List Founded!',
));
