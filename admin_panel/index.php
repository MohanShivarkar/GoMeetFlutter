<?php 
if (session_status() == PHP_SESSION_NONE) {
    session_start();
}
if (isset($_POST['type']) && $_POST['type'] === 'login') {
    require_once __DIR__ . '/inc/Connection.php';
    require_once __DIR__ . '/inc/Gomeet.php';
    $username = $_POST['username'] ?? '';
    $password = $_POST['password'] ?? '';
    $sel_lan = $_POST['sel_lan'] ?? 'en';
    $stype = $_POST['stype'] ?? 'Admin';
    $h = new Gomeet($dating);
    $table = ($stype === 'Admin') ? 'admin' : 'tbl_manager';
    $count = $h->datinglogin($username, $password, $table);
    if ($count > 0) {
        $_SESSION['datingname'] = $username;
        $_SESSION['sel_lan'] = $sel_lan;
        $_SESSION['stype'] = $stype;
        header("Location: dashboard.php");
        exit();
    } else {
        $login_error = "Invalid username or password!";
    }
}
if(isset($_SESSION['datingname']))
{
    header("Location: dashboard.php");
    exit();
}
require 'inc/Header.php';
?>
    <!-- Loader ends-->
    <!-- login page start-->
    <div class="container-fluid p-0">
      <div class="row m-0">
        <div class="col-12 p-0">    
          <div class="login-card">
            <div>
              <div><a class="logo" href="#"><img class="img-fluid for-light" src="<?php echo $set['weblogo'];?>" alt="looginpage"></a></div>
              <div class="login-main"> 
                <form class="theme-form" method="post">
                  <h4 class="text-center">Sign in to account</h4>
                  <p class="text-center">Enter your email & password to login</p>
                  <div class="form-group">
                    <label class="col-form-label">Email Address</label>
                    <input class="form-control" name="username" type="text" required="" id="username" placeholder="AXZ">
					<input type="hidden" name="type" value="login"/>
                  </div>
                  <div class="form-group">
                    <label class="col-form-label">Password</label>
                    <div class="form-input position-relative">
                      <input class="form-control" type="password" name="password" required="" id="password-field" placeholder="*********">
                     
                    </div>
                  </div>
				  
				  <div class="form-group">
                    <label class="col-form-label">Select User Type</label>
                   <select class="form-control" name="stype" id="stype" required>
					<option value="">Select A Type</option>
					<option value="Admin">Admin</option>
					<option value="Staff">Staff</option>
					</select>
                  </div>
				  
				   <div class="form-group">
                    <label class="col-form-label">Select Dahboard Language</label>
                   <select class="form-control" name="sel_lan" required>
					<option value="">Select A Language</option>
					<option value="en">English</option>
					<option value="ar">Arabic</option>
					<option value="gu">Gujarati</option>
					<option value="ch">Chinease</option>
					<option value="fr">French</option>
					<option value="pr">Portuguese</option>
					<option value="sp">Spanish</option>
					<option value="ru">Russian</option>
					<option value="hi">Hindi</option>
					<option value="ja">Japanese</option>
					<option value="tu">Turkish</option>
					</select>
                  </div>
				  
                  <div class="form-group mb-0">
                    
                    <div class="text-end mt-3">
                      <button class="btn btn-primary btn-block w-100" type="submit">Sign in                 </button>
                    </div>
                  </div>
                 
                </form>
              </div>
            </div>
          </div>
        </div>
      </div>
      <?php 
	  require 'inc/Footer.php';
	  ?>
      
    </div>
    <script src="assets/js/jquery-3.6.0.min.js"></script>
    <script src="assets/js/bootstrap/bootstrap.bundle.min.js"></script>
    <script src="assets/js/script.js"></script>
  </body>
</html>