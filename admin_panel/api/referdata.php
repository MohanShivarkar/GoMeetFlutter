<?php 
require dirname( dirname(__FILE__) ).'/inc/Connection.php';
require_once dirname( dirname(__FILE__) ).'/inc/SessionAuth.php';
header('Content-Type: application/json; charset=utf-8');
$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data)) { $data = array(); }
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$data['uid'] = (string)$uid;
if($uid == '')
{
	$returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Something Went wrong  try again !");
}
else 
{ 
$count = $dating->query("select * from tbl_user where id=".$uid."")->num_rows;
if($count != 0)
{
$wallet = $dating->query("select * from tbl_user where id=".$uid."")->fetch_assoc();
$curr = $dating->query("select scredit,rcredit from tbl_setting")->fetch_assoc();
$returnArr = array("ResponseCode"=>"200","Result"=>"true","ResponseMsg"=>"Wallet Balance Get Successfully!","code"=>$wallet['code'],"signupcredit"=>$curr['scredit'],"refercredit"=>$curr['rcredit']);
}
else 
{
	$returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Not Exist User!");
}
}
echo json_encode($returnArr);

