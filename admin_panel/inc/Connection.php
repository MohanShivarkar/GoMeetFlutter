<?php
ini_set('display_errors', 0);
ini_set('log_errors', 1);
error_reporting(0);
if (session_status() == PHP_SESSION_NONE) {
    session_start();
}
if(isset($_SESSION["sel_lan"]))
{
    $currentLang = $_SESSION["sel_lan"];
    if (file_exists(__DIR__ . "/languages/{$currentLang}.php")) {
        include_once __DIR__ . "/languages/{$currentLang}.php";
    } elseif (file_exists(__DIR__ . "/../languages/{$currentLang}.php")) {
        include_once __DIR__ . "/../languages/{$currentLang}.php";
    }
}
header("Access-Control-Allow-Origin: *");
header("Access-Control-Allow-Methods: GET, POST, OPTIONS");
header("Access-Control-Allow-Headers: Content-Type, Authorization, X-Auth-Token, X-Requested-With");
if (isset($_SERVER['REQUEST_METHOD']) && $_SERVER['REQUEST_METHOD'] === 'OPTIONS') {
    http_response_code(200);
    exit();
}
header("X-Content-Type-Options: nosniff");
header("X-Frame-Options: SAMEORIGIN");
header("Referrer-Policy: strict-origin-when-cross-origin");
try {
  $dbHost = getenv('DB_HOST') ?: '127.0.0.1';
//   $dbUser = getenv('DB_USER') ?: 'lovecloud_user';
  $dbUser = getenv('DB_USER') ?: 'root';
  $dbPass = getenv('DB_PASS') ?: 'Sabc@123';
  $dbName = getenv('DB_NAME') ?: 'gomeet_dev';
  $dbPort = (int)(getenv('DB_PORT') ?: 3308);
  $dating = new mysqli($dbHost, $dbUser, $dbPass, $dbName, $dbPort);
  $dating->set_charset("utf8mb4"); 
} catch(Exception $e) {
  error_log($e->getMessage());
}
$prints = $dating->query("select * from tbl_meet")->fetch_assoc();	
$set = $dating->query("SELECT * FROM `tbl_setting`")->fetch_assoc();
	$apiKey = $set['map_key'] ?? '';
	
	if(isset($_SESSION["stype"]) && $_SESSION["stype"] == 'Staff')
	{
	$sdata = $dating->query("SELECT * FROM `tbl_manager` where email='".$_SESSION['datingname']."'")->fetch_assoc();
	           $interest_per = explode(',',$sdata['interest']);
	}
	else 
	{
	    $interest_per = array();
	}
	
	if (!function_exists('resizeImage')) {
	    function resizeImage($resourceType,$image_width,$image_height,$resizeWidth,$resizeHeight) {
	        $targetImage=imagecreatetruecolor($resizeWidth,$resizeHeight);
	        imagecopyresampled($targetImage,$resourceType,0,0,0,0,$resizeWidth,$resizeHeight,$image_width,$image_height);
	        return $targetImage;
	    }
	}
?>
