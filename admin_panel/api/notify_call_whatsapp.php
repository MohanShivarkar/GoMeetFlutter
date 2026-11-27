<?php
require dirname( dirname(__FILE__) ).'/inc/Connection.php';
header('Content-type: application/json; charset=utf-8');

$raw = file_get_contents('php://input');
$data = json_decode($raw, true);
if (!$data && !empty($_POST)) {
    $data = $_POST;
}

$target_uid = isset($data['target_uid']) ? intval($data['target_uid']) : (isset($_REQUEST['target_uid']) ? intval($_REQUEST['target_uid']) : 0);
$caller_name = isset($data['caller_name']) ? trim($data['caller_name']) : (isset($_REQUEST['caller_name']) ? trim($_REQUEST['caller_name']) : 'A LoveCloud user');
$call_type = isset($data['call_type']) ? trim($data['call_type']) : (isset($_REQUEST['call_type']) ? trim($_REQUEST['call_type']) : 'video');
$channel_id = isset($data['channel_id']) ? trim($data['channel_id']) : (isset($_REQUEST['channel_id']) ? trim($_REQUEST['channel_id']) : '');

if (!$target_uid) {
    echo json_encode(["ResponseCode" => "401", "Result" => "false", "ResponseMsg" => "Missing target_uid", "debug_raw" => $raw]);
    exit();
}

$stmt = $dating->prepare("SELECT id, name, mobile, ccode FROM tbl_user WHERE id = ? LIMIT 1");
$stmt->bind_param("i", $target_uid);
$stmt->execute();
$res = $stmt->get_result();
$user = $res->fetch_assoc();

if (!$user) {
    echo json_encode(["ResponseCode" => "404", "Result" => "false", "ResponseMsg" => "User not found"]);
    exit();
}

$clean_ccode = preg_replace('/[^0-9]/', '', $user['ccode'] ?: '91');
$clean_mobile = preg_replace('/[^0-9]/', '', $user['mobile']);
$full_phone = $clean_ccode . $clean_mobile;

$app_call_url = "https://lovecloud24.com/app/#/call?room=" . urlencode($channel_id);
$wa_message = "Hi " . $user['name'] . "! " . $caller_name . " is calling you (" . strtoupper($call_type) . " CALL) on LoveCloud.\n\nOpen app to answer:\n" . $app_call_url;

$wa_direct_link = "https://wa.me/" . $full_phone . "?text=" . urlencode($wa_message);

echo json_encode([
    "ResponseCode" => "200",
    "Result" => "true",
    "ResponseMsg" => "Alert prepared successfully",
    "user_id" => $user['id'],
    "user_name" => $user['name'],
    "phone" => $full_phone,
    "whatsapp_link" => $wa_direct_link,
    "message" => $wa_message
]);
?>
