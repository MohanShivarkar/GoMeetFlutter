<?php
require_once __DIR__ . '/Connection.php';
require_once __DIR__ . '/AdminAuth.php';
require_once __DIR__ . '/Gomeet.php';

lc_admin_start_session();

// Enforce server-side authentication on all protected admin pages
if (!defined('LC_PUBLIC_ADMIN_PAGE') || !LC_PUBLIC_ADMIN_PAGE) {
    lc_admin_require_auth(false, false);
}
if (PHP_SAPI !== 'cli' && !headers_sent()) {
    header('Cache-Control: private, no-store, no-cache, must-revalidate');
    header('Pragma: no-cache');
    header('Expires: 0');
}

lc_admin_ensure_schema($dating);

// Ensure language strings are always loaded (fallback to English)
$currentLang = preg_replace('/[^a-zA-Z0-9_-]/', '', (string)($_SESSION['sel_lan'] ?? 'en')) ?: 'en';
if (empty($lang) || !is_array($lang)) {
    $langFile = dirname(__DIR__) . "/languages/{$currentLang}.php";
    if (!is_file($langFile)) {
        $langFile = dirname(__DIR__) . "/languages/en.php";
    }
    if (is_file($langFile)) {
        include_once $langFile;
    }
}

// Load all Staff RBAC permissions cleanly into expected `$*_per` variables
$__lcStaffPerms = lc_admin_load_staff_permissions($dating);
$interest_per = $__lcStaffPerms['interest'];
$language_per = $__lcStaffPerms['language'];
$religion_per = $__lcStaffPerms['religion'];
$gift_per = $__lcStaffPerms['gift'];
$rgoal_per = $__lcStaffPerms['rgoal'];
$faq_per = $__lcStaffPerms['faq'];
$plan_per = $__lcStaffPerms['plan'];
$package_per = $__lcStaffPerms['package'];
$plist_per = $__lcStaffPerms['plist'];
$fakeuser_per = $__lcStaffPerms['fakeuser'];
$report_per = $__lcStaffPerms['report'];
$page_per = $__lcStaffPerms['page'];
$ulist_per = $__lcStaffPerms['ulist'];
$notification_per = $__lcStaffPerms['notification'];
$payout_per = $__lcStaffPerms['payout'];
$wallet_per = $__lcStaffPerms['wallet'];
$coin_per = $__lcStaffPerms['coin'];

$__lcCsrfToken = lc_admin_csrf_token();
?>
<!DOCTYPE html>
<html lang="en" <?php if ($currentLang === 'ar') echo 'dir="rtl"'; ?>>
<head>
    <meta http-equiv="Content-Type" content="text/html; charset=UTF-8">
    <meta http-equiv="X-UA-Compatible" content="IE=edge">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="csrf-token" content="<?php echo lc_h($__lcCsrfToken); ?>">
    <link rel="icon" href="<?php echo lc_h($set['weblogo'] ?? ''); ?>" type="image/x-icon">
    <link rel="shortcut icon" href="<?php echo lc_h($set['weblogo'] ?? ''); ?>" type="image/x-icon">
    <title>Admin Panel -- <?php echo lc_h($set['webname'] ?? 'LoveCloud'); ?></title>
    <link rel="preconnect" href="https://fonts.googleapis.com/">
    <link rel="preconnect" href="https://fonts.gstatic.com/" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Montserrat:wght@300;400;500;600;700;800&display=swap" rel="stylesheet">
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.2.1/css/all.min.css" integrity="sha512-MV7K8+y+gLIBoVD59lQIYicR65iaqukzvf/nwasF0nqhPay5w/9lJmVM2hMDcnK1OnMGCdVK+iQrJ7lzPJQd1w==" crossorigin="anonymous" referrerpolicy="no-referrer" />
    <link rel="stylesheet" type="text/css" href="assets/css/vendors/scrollbar.css">
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/summernote/0.8.20/summernote.min.css" integrity="sha512-m52YCZLrqQpQ+k+84rmWjrrkXAUrpl3HK0IO4/naRwp58pyr7rf5PO1DbI2/aFYwyeIH/8teS9HbLxVyGqDv/A==" crossorigin="anonymous" referrerpolicy="no-referrer" />
    <link rel="stylesheet" type="text/css" href="assets/css/vendors/datatables.css">
    <link rel="stylesheet" type="text/css" href="assets/bootstrap-tagsinput/bootstrap-tagsinput.css">
    <link rel="stylesheet" type="text/css" href="assets/css/vendors/select2.css">
    <link rel="stylesheet" type="text/css" href="assets/css/vendors/bootstrap.css">
    <link rel="stylesheet" type="text/css" href="assets/css/style.css">
    <link id="color" rel="stylesheet" href="assets/css/color-1.css" media="screen">
    <link rel="stylesheet" type="text/css" href="assets/css/responsive.css">
    <link rel="stylesheet" type="text/css" href="assets/css/picker.css">
    <style>
      .lc-toast-container { position: fixed; top: 18px; right: 18px; z-index: 99999; max-width: 380px; }
      .drop { cursor: pointer; user-select: none; }
    </style>
  </head>
  <body class="<?php echo !empty($set['show_dark']) ? 'dark-only' : ''; ?>">
    <div id="lcToastContainer" class="lc-toast-container"></div>
    <!-- tap on top starts-->
    <div class="tap-top"><svg width="24" height="24" viewBox="0 0 24 24" fill="none" xmlns="http://www.w3.org/2000/svg">
<path d="M15.2929 9.70711C15.6834 10.0976 16.3166 10.0976 16.7071 9.70711C17.0976 9.31658 17.0976 8.68342 16.7071 8.29289L12.7071 4.29289C12.3166 3.90237 11.6834 3.90237 11.2929 4.29289L7.29289 8.29289C6.90237 8.68342 6.90237 9.31658 7.29289 9.70711C7.68342 10.0976 8.31658 10.0976 8.70711 9.70711L11 7.41421V19C11 19.5523 11.4477 20 12 20C12.5523 20 13 19.5523 13 19V7.41421L15.2929 9.70711Z" fill="#fff"/>
</svg>
</div>
    <!-- Loader starts-->
    <div class="loader-wrapper">
      <div class="dot"></div>
      <div class="dot"></div>
      <div class="dot"></div>
      <div class="dot"></div>
      <div class="dot"></div>
    </div>
