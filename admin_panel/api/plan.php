<?php 
require dirname( dirname(__FILE__) ).'/inc/Connection.php';
header('Content-type: text/json');
$data = json_decode(file_get_contents('php://input'), true);
$uid = isset($data['uid']) ? strip_tags(mysqli_real_escape_string($dating, (string)$data['uid'])) : '0';
$check = $dating->query("select * from tbl_plan where status=1");
$op = array();
while($row = $check->fetch_assoc())
{
		$op[] = $row;
}
$returnArr = array("PlanData"=>$op,"ResponseCode"=>"200","Result"=>"true","ResponseMsg"=>"Plan List Get Successfully!!");
echo json_encode($returnArr);