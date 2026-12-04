<?php
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require dirname(dirname(__FILE__)) . '/inc/Gomeet.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
$data = json_decode(file_get_contents('php://input'), true);
if (!is_array($data)) { $data = array(); }
header('Content-Type: application/json; charset=utf-8');
$uid = lc_require_authenticated_uid($dating, $data['uid'] ?? null);
$data['uid'] = (string)$uid;
$profile_id = lc_parse_user_id($data['profile_id'] ?? null) ?? '';
if($uid == '' || $profile_id == '')
{
	$returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Something Went wrong  try again !");
}
else 
{
 

     $check = $dating->query("select * from tbl_action where uid=".$uid." and profile_id=".$profile_id." and action='VIEW'")->num_rows;
	 if($check != 0)
	 {
		 $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Profile View Already!");
	 }
	 else 
	 {
	 $table="tbl_action";
  $field_values=array("uid","profile_id","action");
  $data_values=array("$uid","$profile_id","VIEW");
  $h = new Gomeet($dating);
  $check = $h->datinginsertdata_Api($field_values,$data_values,$table);
   $returnArr = array("ResponseCode"=>"200","Result"=>"true","ResponseMsg"=>"Profile View Successfully!!!");
	 }
}
echo json_encode($returnArr);
?>