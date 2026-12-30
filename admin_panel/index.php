<?php
require_once __DIR__ . '/inc/Connection.php';
require_once __DIR__ . '/inc/AdminAuth.php';
require_once __DIR__ . '/inc/Gomeet.php';

lc_admin_start_session();

$login_error = '';
if (isset($_GET['expired']) && $_GET['expired'] === '1') {
    $login_error = 'Your session has expired. Please sign in again.';
}

if ($_SERVER['REQUEST_METHOD'] === 'POST' && isset($_POST['type']) && $_POST['type'] === 'login') {
    $username = trim((string)($_POST['username'] ?? ''));
    $password = (string)($_POST['password'] ?? '');
    $sel_lan = preg_replace('/[^a-z]/', '', strtolower((string)($_POST['sel_lan'] ?? 'en'))) ?: 'en';
    $stype = ($_POST['stype'] ?? 'Admin') === 'Staff' ? 'Staff' : 'Admin';
    $ip = lc_admin_client_ip();

    if (!lc_admin_verify_csrf()) {
        $login_error = 'Security token mismatch. Please refresh the page and try again.';
    } elseif ($username === '' || $password === '') {
        $login_error = 'Please enter both username/email and password.';
    } elseif (lc_admin_is_rate_limited($dating, $ip, $username)) {
        $login_error = 'Too many failed sign-in attempts. Please wait 15 minutes before trying again.';
        lc_admin_audit_log($dating, 'login_rate_limited', 'admin_auth', $username, array('ip' => $ip, 'role' => $stype));
    } else {
        $h = new Gomeet($dating);
        $table = ($stype === 'Admin') ? 'admin' : 'tbl_manager';
        $count = $h->datinglogin($username, $password, $table);
        if ($count > 0) {
            lc_admin_record_login_attempt($dating, $ip, $username, true);
            session_regenerate_id(true);
            $_SESSION['datingname'] = $username;
            $_SESSION['sel_lan'] = $sel_lan;
            $_SESSION['stype'] = $stype;
            $_SESSION['lc_login_at'] = time();
            $_SESSION['lc_last_active'] = time();
            $_SESSION['lc_admin_csrf'] = bin2hex(random_bytes(32));
            lc_admin_audit_log($dating, 'admin_login', 'admin_auth', $username, array('role' => $stype));
            header('Location: dashboard.php');
            exit();
        } else {
            lc_admin_record_login_attempt($dating, $ip, $username, false);
            lc_admin_audit_log($dating, 'admin_login_failed', 'admin_auth', $username, array('role' => $stype));
            $login_error = 'Invalid username/email or password.';
        }
    }
}

if (lc_admin_validate_session_freshness()) {
    header('Location: dashboard.php');
    exit();
}

$csrfToken = lc_admin_csrf_token();
define('LC_PUBLIC_ADMIN_PAGE', true);
require 'inc/Header.php';
?>
    <!-- login page start-->
    <div class="container-fluid p-0">
      <div class="row m-0">
        <div class="col-12 p-0">
          <div class="login-card">
            <div>
              <div><a class="logo" href="index.php"><img class="img-fluid for-light" src="<?php echo lc_h($set['weblogo'] ?? ''); ?>" alt="LoveCloud Admin"></a></div>
              <div class="login-main">
                <form class="theme-form" method="post" action="index.php" data-native-submit="1">
                  <h4 class="text-center">Sign in to LoveCloud Admin</h4>
                  <p class="text-center">Enter your admin credentials to continue</p>
                  <?php if ($login_error !== ''): ?>
                  <div class="alert alert-danger py-2 px-3" role="alert">
                    <?php echo lc_h($login_error); ?>
                  </div>
                  <?php endif; ?>
                  <input type="hidden" name="_csrf" value="<?php echo lc_h($csrfToken); ?>"/>
                  <input type="hidden" name="type" value="login"/>
                  <div class="form-group">
                    <label class="col-form-label">Username or Email</label>
                    <input class="form-control" name="username" type="text" required id="username" autocomplete="username" value="<?php echo lc_h($_POST['username'] ?? ''); ?>" placeholder="admin">
                  </div>
                  <div class="form-group">
                    <label class="col-form-label">Password</label>
                    <div class="form-input position-relative">
                      <input class="form-control" type="password" name="password" required id="password-field" autocomplete="current-password" placeholder="*********">
                    </div>
                  </div>
                  <div class="form-group">
                    <label class="col-form-label">Select User Type</label>
                    <select class="form-control" name="stype" id="stype" required>
                      <option value="Admin" <?php echo (($_POST['stype'] ?? 'Admin') === 'Admin') ? 'selected' : ''; ?>>Admin</option>
                      <option value="Staff" <?php echo (($_POST['stype'] ?? '') === 'Staff') ? 'selected' : ''; ?>>Staff</option>
                    </select>
                  </div>
                  <div class="form-group">
                    <label class="col-form-label">Dashboard Language</label>
                    <select class="form-control" name="sel_lan" required>
                      <option value="en" selected>English</option>
                      <option value="hi">Hindi</option>
                      <option value="ar">Arabic</option>
                      <option value="gu">Gujarati</option>
                      <option value="fr">French</option>
                      <option value="sp">Spanish</option>
                    </select>
                  </div>
                  <div class="form-group mb-0">
                    <div class="text-end mt-3">
                      <button class="btn btn-primary btn-block w-100" type="submit">Sign in</button>
                    </div>
                  </div>
                </form>
              </div>
            </div>
          </div>
        </div>
      </div>
      <?php require 'inc/Footer.php'; ?>
    </div>
  </body>
</html>
