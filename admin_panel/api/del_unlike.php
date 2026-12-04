<?php 
require dirname( dirname(__FILE__) ).'/inc/Connection.php';
require dirname( dirname(__FILE__) ).'/inc/Gomeet.php';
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
 $uid = $data['uid'];  
   $table = "tbl_action";


            $where = "where uid=" . $uid . " and action='UNLIKE'";

            $h = new Gomeet($dating);
           
            $check = $h->datingDeleteData_Api($where,$table);
 $returnArr = array("ResponseCode"=>"200","Result"=>"true","ResponseMsg"=>"Recover Successfully!!");

}
echo  json_encode($returnArr);
?>