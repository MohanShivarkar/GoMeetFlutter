<?php 
require dirname( dirname(__FILE__) ).'/inc/Connection.php';
require dirname( dirname(__FILE__) ).'/inc/Gomeet.php';
header('Content-type: text/json');
define('BASE_PATH', dirname(dirname(__FILE__)));
define('IMAGE_PATH', '/images/other_pic/');

function generate_random()
{
	global $dating;
	$six_digit_random_number = mt_rand(100000, 999999);
	$c_refer = $dating->query("select * from tbl_user where code=".$six_digit_random_number."")->num_rows;
	if($c_refer != 0)
	{
		return generate_random();
	}
	else 
	{
		return $six_digit_random_number;
	}
}

if ($_POST['name'] == '') {
    $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Empty Name!"); 
} elseif ($_POST['email'] == '') {
    $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Empty Email!"); 
} elseif ($_POST['mobile'] == '') {
     $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Empty Mobile!"); 
} elseif ($_POST['password'] == '') {
    $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Empty Password!"); 
} elseif ($_POST['ccode'] == '') {
     $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Empty Ccode!"); 
} 
else
{
    $fname = strip_tags(mysqli_real_escape_string($dating,$_POST['name']));
    $email = strip_tags(mysqli_real_escape_string($dating,$_POST['email']));
    $mobile = strip_tags(mysqli_real_escape_string($dating,$_POST['mobile']));
	$ccode = strip_tags(mysqli_real_escape_string($dating,$_POST['ccode']));
	$birth_date = strip_tags(mysqli_real_escape_string($dating,$_POST['birth_date']));
	$search_preference = strip_tags(mysqli_real_escape_string($dating,$_POST['search_preference']));
	$radius_search = strip_tags(mysqli_real_escape_string($dating,$_POST['radius_search']));
	$relation_goal = strip_tags(mysqli_real_escape_string($dating,$_POST['relation_goal']));
	$profile_bio = strip_tags(mysqli_real_escape_string($dating,$_POST['profile_bio']));
	$interest = $_POST['interest'];
	$language = $_POST['language'];
    $password = strip_tags(mysqli_real_escape_string($dating,$_POST['password']));
    $refercode = strip_tags(mysqli_real_escape_string($dating,$_POST['refercode']));
	$gender = strip_tags(mysqli_real_escape_string($dating,$_POST['gender']));
	$lats = $_POST['lats'];
	$longs = $_POST['longs'];
	$religion = $_POST['religion'];
	$size = isset($_POST['size']) ? (int) $_POST['size'] : 0;

    $checkmob = $dating->query("select * from tbl_user where mobile='".$mobile."'");
    $checkemail = $dating->query("select * from tbl_user where email='".$email."'");
   
    if($checkmob->num_rows != 0)
    {
        $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Mobile Number Already Used!");
    }
    else if($checkemail->num_rows != 0)
    {
        $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Email Address Already Used!");
    }
    else
    {
        // Process uploaded user photos
        $targetPath = BASE_PATH . '/images/other_pic/';
        $uploadedFiles = [];
        if ($size > 0) {
            for ($i = 0; $i < $size; $i++) {
                $fileKey = isset($_FILES['otherpic' . $i]) ? ('otherpic' . $i) : (isset($_FILES['other_pic' . $i]) ? ('other_pic' . $i) : '');
                if ($fileKey !== '' && !empty($_FILES[$fileKey]['tmp_name'])) {
                    $ext = pathinfo($_FILES[$fileKey]['name'], PATHINFO_EXTENSION);
                    if (!$ext) $ext = 'jpg';
                    $newName = uniqid() . date('YmdHis') . mt_rand(100, 999) . '.' . $ext;
                    if (move_uploaded_file($_FILES[$fileKey]['tmp_name'], $targetPath . $newName)) {
                        $uploadedFiles[] = 'images/other_pic/' . $newName;
                    }
                }
            }
        }

        if (!empty($uploadedFiles)) {
            $multifile = implode('$;', $uploadedFiles);
            $profile_pic = $uploadedFiles[0];
        } else {
            $multifile = 'images/other_pic/user1.png';
            $profile_pic = 'images/other_pic/user1.png';
        }

        $timestamp = date("Y-m-d H:i:s");
        $prentcode = generate_random();
        $wallet = $dating->query("select * from tbl_setting")->fetch_assoc();
        $fin = isset($wallet['scredit']) ? $wallet['scredit'] : 0;

        if($refercode != '')
	    {
		    $c_refer = $dating->query("select * from tbl_user where code=".$refercode."")->num_rows;
		    if($c_refer != 0)
		    {
                $table = "tbl_user";
                $field_values = array("name","email","mobile","rdate","password","ccode","refercode","wallet","code","gender","lats","longs","birth_date","search_preference","radius_search","relation_goal","interest","language","religion","other_pic","profile_pic","profile_bio");
                $_POST_values = array("$fname","$email","$mobile","$timestamp","$password","$ccode","$refercode","$fin","$prentcode","$gender","$lats","$longs","$birth_date","$search_preference","$radius_search","$relation_goal","$interest","$language","$religion","$multifile","$profile_pic","$profile_bio");
                
                $h = new Gomeet($dating);
                $check = $h->datinginsertdata_Api_Id($field_values,$_POST_values,$table);

                $timestamps = date("Y-m-d");
                $table_wallet = "wallet_report";
                $wallet_fields = array("uid","message","status","amt","tdate");
                $wallet_values = array("$check",'Sign up Credit Added!!','Credit',"$fin","$timestamps");
                $h->datinginsertdata_Api($wallet_fields,$wallet_values,$table_wallet);
                
                $c = $dating->query("select * from tbl_user where id=".$check."")->fetch_assoc();
                $returnArr = array("UserLogin"=>$c,"currency"=>isset($set['currency']) ? $set['currency'] : "$","ResponseCode"=>"200","Result"=>"true","ResponseMsg"=>"Sign Up Done Successfully!");
            }
            else 
            {
                $returnArr = array("ResponseCode"=>"401","Result"=>"false","ResponseMsg"=>"Refer Code Not Found Please Try Again!!");
            }
	    }
	    else 
	    {
		    $table = "tbl_user";
            $field_values = array("name","mobile","rdate","password","ccode","code","email","gender","lats","longs","birth_date","search_preference","radius_search","relation_goal","interest","language","religion","other_pic","profile_pic","profile_bio");
            $_POST_values = array("$fname","$mobile","$timestamp","$password","$ccode","$prentcode","$email","$gender","$lats","$longs","$birth_date","$search_preference","$radius_search","$relation_goal","$interest","$language","$religion","$multifile","$profile_pic","$profile_bio");
            
            $h = new Gomeet($dating);
            $check = $h->datinginsertdata_Api_Id($field_values,$_POST_values,$table);
            $c = $dating->query("select * from tbl_user where id=".$check."")->fetch_assoc();
            $returnArr = array("UserLogin"=>$c,"currency"=>isset($set['currency']) ? $set['currency'] : "$","ResponseCode"=>"200","Result"=>"true","ResponseMsg"=>"Sign Up Done Successfully!");
	    }
	}
}

echo json_encode($returnArr);
