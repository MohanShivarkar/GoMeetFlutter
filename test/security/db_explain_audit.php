<?php
/**
 * Local MySQL 8.0 EXPLAIN & Migration Reversibility Audit Script.
 * Strictly connects to local 127.0.0.1:3308 (`gomeet_dev`) only.
 */
mysqli_report(MYSQLI_REPORT_OFF);
$root = dirname(dirname(__DIR__));
$db = new mysqli('127.0.0.1', 'root', 'Sabc@123', 'gomeet_dev', 3308);
if ($db->connect_errno) {
    fwrite(STDERR, "DB_ERR: {$db->connect_error}\n");
    exit(1);
}

echo "Connected to local MySQL {$db->server_info} (gomeet_dev)\n";

$queries = [
    'discovery_users' => "SELECT id, name, lats, longs FROM tbl_user WHERE status = 1 AND gender = 'Female' AND id != 1 LIMIT 50",
    'user_login_mobile' => "SELECT id, password FROM tbl_user WHERE mobile = '9999999999' AND ccode = '+91' LIMIT 1",
    'session_lookup' => "SELECT uid, expires_at FROM tbl_user_sessions WHERE token_hash = 'abc' AND revoked_at IS NULL LIMIT 1",
    'notifications_feed' => "SELECT id, title, datetime FROM tbl_notification WHERE uid = 1 ORDER BY id DESC LIMIT 20",
    'wallet_history' => "SELECT id, amt, status FROM wallet_report WHERE uid = 1 ORDER BY id DESC LIMIT 20",
    'coin_history' => "SELECT id, amt, status FROM coin_report WHERE uid = 1 ORDER BY id DESC LIMIT 20",
    'block_lookup' => "SELECT profile_id FROM tbl_action WHERE uid = 1 AND action = 'BLOCK'",
    'razorpay_orders_user' => "SELECT order_id, status FROM tbl_razorpay_orders WHERE uid = 1 AND status = 'paid' ORDER BY id DESC LIMIT 5",
    'payout_user' => "SELECT id, amt, status FROM payout_setting WHERE uid = 1 ORDER BY id DESC LIMIT 10",
    'report_lookup' => "SELECT id, uid, comment FROM report WHERE reporter_id = 1 ORDER BY id DESC LIMIT 10",
];

function run_explains(mysqli $db, array $queries, string $label): void
{
    echo "\n--- EXPLAIN ({$label}) ---\n";
    foreach ($queries as $name => $sql) {
        $res = @$db->query('EXPLAIN ' . $sql);
        if (!$res) {
            echo sprintf("  %-22s SKIP (%s)\n", $name, $db->error);
            continue;
        }
        $row = $res->fetch_assoc();
        echo sprintf(
            "  %-22s type=%-8s key=%-32s rows=%-4s extra=%s\n",
            $name,
            (string)($row['type'] ?? 'NULL'),
            (string)($row['key'] ?? 'NONE'),
            (string)($row['rows'] ?? '?'),
            (string)($row['Extra'] ?? '')
        );
    }
}

function run_sql_file(mysqli $db, string $path): array
{
    $sql = file_get_contents($path);
    $stmts = array_filter(array_map('trim', preg_split('/;\s*(\r?\n|$)/', $sql)));
    $ok = 0;
    $skipped = 0;
    $errors = [];
    foreach ($stmts as $raw) {
        $lines = array_filter(explode("\n", $raw), function ($l) {
            $t = trim($l);
            return $t !== '' && strpos($t, '--') !== 0;
        });
        $clean = trim(implode("\n", $lines));
        if ($clean === '') continue;
        if ($db->query($clean)) {
            $ok++;
        } else {
            // 1061 Duplicate key name, 1091 Can't DROP non-existent key
            if (in_array($db->errno, [1061, 1091], true)) {
                $skipped++;
            } else {
                $errors[] = "({$db->errno}) {$db->error} | SQL: " . substr($clean, 0, 80);
            }
        }
    }
    return ['ok' => $ok, 'skipped' => $skipped, 'errors' => $errors];
}

// Check current tables/indexes
run_explains($db, $queries, 'BEFORE 006_security_and_ops.sql');

// Ensure 004_performance_indexes.sql + 006_security_and_ops.sql applied cleanly
$res004 = run_sql_file($db, $root . '/admin_panel/migrations/004_performance_indexes.sql');
echo "\nApplied 004_performance_indexes.sql: ok={$res004['ok']}, skipped={$res004['skipped']}, errors=" . count($res004['errors']) . "\n";
foreach ($res004['errors'] as $e) echo "  ERR: $e\n";

$res006 = run_sql_file($db, $root . '/admin_panel/migrations/006_security_and_ops.sql');
echo "Applied 006_security_and_ops.sql: ok={$res006['ok']}, skipped={$res006['skipped']}, errors=" . count($res006['errors']) . "\n";
foreach ($res006['errors'] as $e) echo "  ERR: $e\n";

run_explains($db, $queries, 'AFTER 004 + 006 migrations');

// Test reversibility of 006_security_and_ops.down.sql and re-apply 006
$resDown = run_sql_file($db, $root . '/admin_panel/migrations/006_security_and_ops.down.sql');
echo "\nTested rollback 006_security_and_ops.down.sql: ok={$resDown['ok']}, skipped={$resDown['skipped']}, errors=" . count($resDown['errors']) . "\n";
foreach ($resDown['errors'] as $e) echo "  ERR: $e\n";

$resReUp = run_sql_file($db, $root . '/admin_panel/migrations/006_security_and_ops.sql');
echo "Re-applied 006_security_and_ops.sql: ok={$resReUp['ok']}, skipped={$resReUp['skipped']}, errors=" . count($resReUp['errors']) . "\n";
foreach ($resReUp['errors'] as $e) echo "  ERR: $e\n";

// Also test health.php & feature_flags.php directly against local DB
require_once $root . '/admin_panel/inc/FeatureFlags.php';
$flags = lc_get_feature_flags($db);
echo "\nFeatureFlags live local DB test: source={$flags['source']} env={$flags['environment']} count=" . count($flags['flags']) . "\n";

$db->close();
