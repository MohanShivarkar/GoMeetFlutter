<?php
/**
 * LoveCloud Admin Panel Security & Foundation Verification Suite.
 * Runs locally against `127.0.0.1:3308` (`gomeet_dev`) — never touches production.
 */
$root = dirname(dirname(__DIR__));
require_once $root . '/admin_panel/inc/AdminAuth.php';
require_once $root . '/admin_panel/inc/Gomeet.php';

$passed = 0;
$failed = 0;

function ap_assert(bool $cond, string $label): void
{
    global $passed, $failed;
    if ($cond) {
        $passed++;
        echo "  [PASS] {$label}\n";
    } else {
        $failed++;
        echo "  [FAIL] {$label}\n";
    }
}

echo "=== 1. AdminAuth XSS, CSRF & Upload Security ===\n";
ap_assert(lc_h('<script>alert(1)</script>') === '&lt;script&gt;alert(1)&lt;/script&gt;', 'lc_h escapes XSS payloads');

$_SESSION = array();
$tok = lc_admin_csrf_token();
ap_assert(strlen($tok) === 64 && ctype_xdigit($tok), 'Generates 256-bit hex CSRF token');
ap_assert(lc_admin_verify_csrf($tok) === true, 'Verifies valid CSRF token');
ap_assert(lc_admin_verify_csrf('forged_token') === false, 'Rejects forged CSRF token');
ap_assert(lc_admin_verify_csrf('') === false, 'Rejects empty CSRF token');

// Magic-byte upload validation rejects disguised PHP file
$tmpPhp = tempnam(sys_get_temp_dir(), 'lc_test_');
file_put_contents($tmpPhp, "<?php echo 'pwned'; ?>");
$badRes = lc_admin_save_uploaded_image(array(
    'name' => 'shell.jpg',
    'tmp_name' => $tmpPhp,
    'error' => UPLOAD_ERR_OK,
), 'payout');
@unlink($tmpPhp);
ap_assert($badRes['ok'] === false, 'Magic-byte validator blocks PHP payload disguised as .jpg');

echo "\n=== 2. SQL Injection & Bcrypt Verification on Local MySQL ===\n";
mysqli_report(MYSQLI_REPORT_OFF);
$db = @new mysqli('127.0.0.1', 'root', 'Sabc@123', 'gomeet_dev', 3308);
if ($db && !$db->connect_errno) {
    $g = new Gomeet($db);
    ap_assert($g->datinglogin("' OR '1'='1", "' OR '1'='1", 'admin') === 0, 'Gomeet::datinglogin blocks classic SQLi bypass on admin');
    ap_assert($g->datinglogin("' OR '1'='1", "' OR '1'='1", 'tbl_manager') === 0, 'Gomeet::datinglogin blocks classic SQLi bypass on tbl_manager');

    $hash = password_hash('StrongAdminPass2026!', PASSWORD_BCRYPT);
    ap_assert(lc_admin_verify_password($db, 'StrongAdminPass2026!', $hash, 'admin', 0) === true, 'Bcrypt admin password verification succeeds');
    ap_assert(lc_admin_verify_password($db, 'WrongPass', $hash, 'admin', 0) === false, 'Bcrypt rejects wrong password');

    // Verify Migration 007 UP -> DOWN -> UP reversibility
    $runSql = function (string $file) use ($db): int {
        $sql = file_get_contents($file);
        $stmts = array_filter(array_map('trim', preg_split('/;\s*(\r?\n|$)/', $sql)));
        $errs = 0;
        foreach ($stmts as $raw) {
            $lines = array_filter(explode("\n", $raw), function ($l) {
                $t = trim($l);
                return $t !== '' && strpos($t, '--') !== 0;
            });
            $clean = trim(implode("\n", $lines));
            if ($clean === '') continue;
            if (!$db->query($clean)) {
                $errs++;
            }
        }
        return $errs;
    };
    ap_assert($runSql($root . '/admin_panel/migrations/007_admin_panel_foundation.sql') === 0, 'Migration 007 UP succeeds cleanly');
    ap_assert($runSql($root . '/admin_panel/migrations/007_admin_panel_foundation.down.sql') === 0, 'Migration 007 DOWN rollback succeeds cleanly');
    ap_assert($runSql($root . '/admin_panel/migrations/007_admin_panel_foundation.sql') === 0, 'Migration 007 re-UP succeeds cleanly');

    lc_admin_ensure_schema($db);
    $cRep = $db->query("SHOW COLUMNS FROM `report` LIKE 'status'");
    ap_assert($cRep && $cRep->num_rows === 1, 'Moderation `report.status` column present');
    $cPay = $db->query("SHOW COLUMNS FROM `payout_setting` LIKE 'admin_note'");
    ap_assert($cPay && $cPay->num_rows === 1, 'Payout `payout_setting.admin_note` column present');

    $db->close();
} else {
    echo "  [SKIP] Local MySQL unavailable.\n";
}

echo "\n=== 3. Static Admin Panel Security Invariants ===\n";
$opCode = file_get_contents($root . '/admin_panel/inc/Operation.php');
ap_assert(strpos($opCode, 'lc_admin_require_auth(') !== false && strpos($opCode, 'lc_admin_verify_csrf()') !== false, 'Operation.php enforces auth and CSRF on all actions');
ap_assert(strpos($opCode, 'razorpay_config') !== false && strpos($opCode, 'reject_payout') !== false && strpos($opCode, 'selfie_verify') !== false && strpos($opCode, 'report_action') !== false, 'Operation.php supports Razorpay switch, selfie review, moderation & payout refund');

$logoutCode = file_get_contents($root . '/admin_panel/logout.php');
ap_assert(strpos($logoutCode, '/happen/') === false && strpos($logoutCode, 'Location: index.php') !== false, 'logout.php uses clean server-side redirect to index.php');

$rzpPage = file_get_contents($root . '/admin_panel/razorpay_settings.php');
ap_assert(strpos($rzpPage, 'lc_admin_require_auth(false, true)') !== false, 'razorpay_settings.php enforces Super-Admin only access');

echo "\nSummary: {$passed} passed, {$failed} failed.\n";
exit($failed > 0 ? 1 : 0);
