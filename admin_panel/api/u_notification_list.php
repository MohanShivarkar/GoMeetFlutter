<?php 
require dirname( dirname(__FILE__) ).'/inc/Connection.php';
require_once dirname( dirname(__FILE__) ).'/inc/SessionAuth.php';
header('Content-Type: application/json; charset=utf-8');
$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data)) { $data = array(); }
$data['uid'] = (string)lc_require_authenticated_uid($dating, $data['uid'] ?? null);
if($data['uid'] == '')
{
    $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Something Went Wrong!");
}
else
{
    $uid = strip_tags(mysqli_real_escape_string($dating,$data['uid']));
    
    
$check = $dating->query("select * from tbl_notification where uid=".$uid." ORDER BY id DESC LIMIT 100");
$op = array();
while($row = $check->fetch_assoc())
{
		$op[] = $row;
}

if(empty($op))
{
	$returnArr = array("NotificationData"=>[],"ResponseCode"=>"200","Result"=>"false","ResponseMsg"=>"Notification Not Found!!");
}
else 
{
$returnArr = array("NotificationData"=>$op,"ResponseCode"=>"200","Result"=>"true","ResponseMsg"=>"Notification List Get Successfully!!");
}

}
echo json_encode($returnArr);