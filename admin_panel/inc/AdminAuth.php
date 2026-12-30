<?php
/**
 * LoveCloud Admin Panel Security Foundation.
 *
 * Provides:
 * - Hardened PHP session cookie flags (HttpOnly, SameSite=Lax, Secure on HTTPS)
 *   + idle timeout (30 min) and absolute lifetime (12 hours).
 * - Constant-time CSRF token generation & verification (`lc_admin_csrf_token`, `lc_admin_verify_csrf`).
 * - Server-side authentication & RBAC enforcement (`lc_admin_require_auth`).
 * - Brute-force login rate limiting (5 failures / 15 min per IP or username).
 * - Bcrypt password verification with automatic transparent upgrade from legacy plaintext passwords.
 * - Magic-byte image upload validation (prevents arbitrary file/PHP upload).
 * - Immutable admin audit logging (`tbl_admin_audit_logs`).
 * - Schema helper ensuring moderation & payout columns exist safely.
 */

const LC_ADMIN_IDLE_TIMEOUT = 1800;       // 30 minutes
const LC_ADMIN_MAX_SESSION_AGE = 43200;   // 12 hours
const LC_ADMIN_MAX_LOGIN_FAILS = 5;
const LC_ADMIN_LOCKOUT_SECONDS = 900;     // 15 minutes

if (!function_exists('lc_h')) {
    function lc_h($value): string
    {
        return htmlspecialchars((string)($value ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
    }
}

if (!function_exists('lc_admin_client_ip')) {
    function lc_admin_client_ip(): string
    {
        $raw = (string)($_SERVER['REMOTE_ADDR'] ?? '0.0.0.0');
        return substr(preg_replace('/[^0-9a-fA-F:.,]/', '', $raw), 0, 64) ?: '0.0.0.0';
    }
}

if (!function_exists('lc_admin_is_https')) {
    function lc_admin_is_https(): bool
    {
        if (!empty($_SERVER['HTTPS']) && strtolower((string)$_SERVER['HTTPS']) !== 'off') {
            return true;
        }
        if (isset($_SERVER['HTTP_X_FORWARDED_PROTO']) && strtolower((string)$_SERVER['HTTP_X_FORWARDED_PROTO']) === 'https') {
            return true;
        }
        return isset($_SERVER['SERVER_PORT']) && (int)$_SERVER['SERVER_PORT'] === 443;
    }
}

if (!function_exists('lc_admin_start_session')) {
    function lc_admin_start_session(): void
    {
        if (PHP_SAPI === 'cli') {
            return;
        }
        if (session_status() === PHP_SESSION_NONE) {
            $secure = lc_admin_is_https();
            session_set_cookie_params(array(
                'lifetime' => 0,
                'path' => '/',
                'secure' => $secure,
                'httponly' => true,
                'samesite' => 'Lax',
            ));
            ini_set('session.use_strict_mode', '1');
            ini_set('session.cookie_httponly', '1');
            session_start();
        }
    }
}

if (!function_exists('lc_admin_csrf_token')) {
    function lc_admin_csrf_token(): string
    {
        lc_admin_start_session();
        if (empty($_SESSION['lc_admin_csrf']) || !is_string($_SESSION['lc_admin_csrf'])) {
            $_SESSION['lc_admin_csrf'] = bin2hex(random_bytes(32));
        }
        return $_SESSION['lc_admin_csrf'];
    }
}

if (!function_exists('lc_admin_verify_csrf')) {
    function lc_admin_verify_csrf(?string $provided = null): bool
    {
        lc_admin_start_session();
        $expected = (string)($_SESSION['lc_admin_csrf'] ?? '');
        if ($expected === '') {
            return false;
        }
        $candidate = $provided;
        if ($candidate === null) {
            $candidate = (string)($_POST['_csrf'] ?? $_SERVER['HTTP_X_CSRF_TOKEN'] ?? '');
        }
        if ($candidate === '') {
            return false;
        }
        return hash_equals($expected, $candidate);
    }
}

if (!function_exists('lc_admin_ensure_schema')) {
    function lc_admin_ensure_schema(?mysqli $dating): void
    {
        static $ensured = false;
        if ($ensured || !($dating instanceof mysqli) || $dating->connect_errno) {
            return;
        }
        $ensured = true;
        try {
            $dating->query("CREATE TABLE IF NOT EXISTS `tbl_admin_audit_logs` (
                `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                `admin_user` VARCHAR(191) NOT NULL,
                `admin_role` VARCHAR(32) NOT NULL DEFAULT 'Admin',
                `action` VARCHAR(64) NOT NULL,
                `target_type` VARCHAR(64) NOT NULL DEFAULT '',
                `target_id` VARCHAR(64) NOT NULL DEFAULT '',
                `details` TEXT DEFAULT NULL,
                `ip_address` VARCHAR(64) NOT NULL DEFAULT '',
                `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
                PRIMARY KEY (`id`),
                KEY `idx_audit_action_created` (`action`, `created_at`),
                KEY `idx_audit_admin_created` (`admin_user`, `created_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

            $dating->query("CREATE TABLE IF NOT EXISTS `tbl_admin_login_attempts` (
                `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                `ip_address` VARCHAR(64) NOT NULL,
                `username` VARCHAR(191) NOT NULL DEFAULT '',
                `attempted_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `succeeded` TINYINT(1) NOT NULL DEFAULT 0,
                PRIMARY KEY (`id`),
                KEY `idx_admin_login_ip_time` (`ip_address`, `attempted_at`),
                KEY `idx_admin_login_user_time` (`username`, `attempted_at`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

            // Ensure moderation status columns exist on `report`
            $cRep = $dating->query("SHOW COLUMNS FROM `report` LIKE 'status'");
            if ($cRep && $cRep->num_rows === 0) {
                $dating->query("ALTER TABLE `report` ADD COLUMN `status` VARCHAR(20) NOT NULL DEFAULT 'pending', ADD COLUMN `admin_note` TEXT DEFAULT NULL, ADD COLUMN `resolved_at` DATETIME DEFAULT NULL");
            }
            // Ensure admin_note column exists on `payout_setting`
            $cPay = $dating->query("SHOW COLUMNS FROM `payout_setting` LIKE 'admin_note'");
            if ($cPay && $cPay->num_rows === 0) {
                $dating->query("ALTER TABLE `payout_setting` ADD COLUMN `admin_note` TEXT DEFAULT NULL");
            }
            // Ensure Razorpay secret columns exist on `tbl_setting`
            $cRzp = $dating->query("SHOW COLUMNS FROM `tbl_setting` LIKE 'razorpay_key_secret'");
            if ($cRzp && $cRzp->num_rows === 0) {
                $dating->query("ALTER TABLE `tbl_setting` ADD COLUMN `razorpay_key_secret` VARCHAR(255) DEFAULT NULL");
            }
            $cWh = $dating->query("SHOW COLUMNS FROM `tbl_setting` LIKE 'razorpay_webhook_secret'");
            if ($cWh && $cWh->num_rows === 0) {
                $dating->query("ALTER TABLE `tbl_setting` ADD COLUMN `razorpay_webhook_secret` VARCHAR(255) DEFAULT NULL");
            }
        } catch (Throwable $e) {
            error_log('AdminAuth schema ensure warning: ' . $e->getMessage());
        }
    }
}

if (!function_exists('lc_admin_is_rate_limited')) {
    function lc_admin_is_rate_limited(mysqli $dating, string $ip, string $username): bool
    {
        lc_admin_ensure_schema($dating);
        $cutoff = gmdate('Y-m-d H:i:s', time() - LC_ADMIN_LOCKOUT_SECONDS);
        $stmt = $dating->prepare(
            'SELECT COUNT(*) AS cnt FROM tbl_admin_login_attempts WHERE succeeded = 0 AND attempted_at >= ? AND (ip_address = ? OR (username != "" AND username = ?))'
        );
        $cleanUser = strtolower(trim($username));
        $stmt->bind_param('sss', $cutoff, $ip, $cleanUser);
        $stmt->execute();
        $row = $stmt->get_result()->fetch_assoc();
        $stmt->close();
        return ((int)($row['cnt'] ?? 0)) >= LC_ADMIN_MAX_LOGIN_FAILS;
    }
}

if (!function_exists('lc_admin_record_login_attempt')) {
    function lc_admin_record_login_attempt(mysqli $dating, string $ip, string $username, bool $succeeded): void
    {
        lc_admin_ensure_schema($dating);
        $cleanUser = substr(strtolower(trim($username)), 0, 191);
        $ok = $succeeded ? 1 : 0;
        $nowSql = gmdate('Y-m-d H:i:s');
        $stmt = $dating->prepare(
            'INSERT INTO tbl_admin_login_attempts (ip_address, username, attempted_at, succeeded) VALUES (?, ?, ?, ?)'
        );
        $stmt->bind_param('sssi', $ip, $cleanUser, $nowSql, $ok);
        $stmt->execute();
        $stmt->close();
    }
}

if (!function_exists('lc_admin_verify_password')) {
    /**
     * Verifies password against bcrypt/argon2 hash OR legacy plaintext password,
     * transparently upgrading legacy plaintext records to bcrypt on valid login.
     */
    function lc_admin_verify_password(mysqli $dating, string $plain, string $stored, string $table, int $rowId): bool
    {
        if ($plain === '' || $stored === '') {
            return false;
        }
        $info = password_get_info($stored);
        if (!empty($info['algo'])) {
            return password_verify($plain, $stored);
        }
        // Legacy plaintext fallback — constant-time compare + immediate bcrypt upgrade
        if (!hash_equals($stored, $plain)) {
            return false;
        }
        if (in_array($table, array('admin', 'tbl_manager'), true) && $rowId > 0) {
            try {
                $newHash = password_hash($plain, PASSWORD_BCRYPT);
                if ($newHash !== false) {
                    $upd = $dating->prepare("UPDATE `{$table}` SET `password` = ? WHERE `id` = ? LIMIT 1");
                    $upd->bind_param('si', $newHash, $rowId);
                    $upd->execute();
                    $upd->close();
                }
            } catch (Throwable $ignore) {}
        }
        return true;
    }
}

if (!function_exists('lc_admin_audit_log')) {
    function lc_admin_audit_log(
        ?mysqli $dating,
        string $action,
        string $targetType = '',
        string $targetId = '',
        $details = null
    ): void {
        if (!($dating instanceof mysqli) || $dating->connect_errno) {
            return;
        }
        try {
            lc_admin_ensure_schema($dating);
            $user = (string)($_SESSION['datingname'] ?? 'system');
            $role = (string)($_SESSION['stype'] ?? 'Admin');
            $ip = lc_admin_client_ip();
            if (is_array($details)) {
                $detailsStr = json_encode($details, JSON_UNESCAPED_SLASHES);
            } else {
                $detailsStr = $details !== null ? (string)$details : null;
            }
            $stmt = $dating->prepare(
                'INSERT INTO tbl_admin_audit_logs (admin_user, admin_role, action, target_type, target_id, details, ip_address) VALUES (?, ?, ?, ?, ?, ?, ?)'
            );
            $stmt->bind_param('sssssss', $user, $role, $action, $targetType, $targetId, $detailsStr, $ip);
            $stmt->execute();
            $stmt->close();
        } catch (Throwable $e) {
            error_log('Admin audit log error: ' . $e->getMessage());
        }
    }
}

if (!function_exists('lc_admin_validate_session_freshness')) {
    function lc_admin_validate_session_freshness(): bool
    {
        lc_admin_start_session();
        if (empty($_SESSION['datingname'])) {
            return false;
        }
        $now = time();
        $lastActive = (int)($_SESSION['lc_last_active'] ?? $now);
        $loginAt = (int)($_SESSION['lc_login_at'] ?? $now);
        if (($now - $lastActive) > LC_ADMIN_IDLE_TIMEOUT || ($now - $loginAt) > LC_ADMIN_MAX_SESSION_AGE) {
            $_SESSION = array();
            if (session_status() === PHP_SESSION_ACTIVE) {
                session_destroy();
            }
            return false;
        }
        $_SESSION['lc_last_active'] = $now;
        if (!isset($_SESSION['lc_login_at'])) {
            $_SESSION['lc_login_at'] = $now;
        }
        return true;
    }
}

if (!function_exists('lc_admin_require_auth')) {
    function lc_admin_require_auth(bool $asJson = false, bool $adminOnly = false): void
    {
        if (!lc_admin_validate_session_freshness()) {
            if ($asJson) {
                http_response_code(401);
                header('Content-Type: application/json; charset=utf-8');
                echo json_encode(array(
                    'ResponseCode' => '401',
                    'Result' => 'false',
                    'title' => 'Session Expired',
                    'message' => 'Please sign in again to continue.',
                    'action' => 'index.php',
                ));
                exit();
            }
            header('Location: index.php?expired=1');
            exit();
        }
        if ($adminOnly && ($_SESSION['stype'] ?? '') !== 'Admin') {
            if ($asJson) {
                http_response_code(403);
                header('Content-Type: application/json; charset=utf-8');
                echo json_encode(array(
                    'ResponseCode' => '403',
                    'Result' => 'false',
                    'title' => 'Admin Access Required',
                    'message' => 'Only super-administrators can perform this action.',
                    'action' => 'dashboard.php',
                ));
                exit();
            }
            http_response_code(403);
            require dirname(__DIR__) . '/auth.php';
            exit();
        }
    }
}

if (!function_exists('lc_admin_load_staff_permissions')) {
    function lc_admin_load_staff_permissions(?mysqli $dating): array
    {
        $keys = array(
            'interest', 'language', 'religion', 'gift', 'rgoal', 'faq',
            'plan', 'package', 'plist', 'fakeuser', 'report', 'page',
            'ulist', 'notification', 'payout', 'wallet', 'coin',
        );
        $perms = array();
        foreach ($keys as $k) {
            $perms[$k] = array();
        }
        if (!($dating instanceof mysqli) || $dating->connect_errno) {
            return $perms;
        }
        if (($_SESSION['stype'] ?? '') !== 'Staff' || empty($_SESSION['datingname'])) {
            return $perms;
        }
        try {
            $stmt = $dating->prepare('SELECT * FROM `tbl_manager` WHERE `email` = ? AND `status` = 1 LIMIT 1');
            $email = (string)$_SESSION['datingname'];
            $stmt->bind_param('s', $email);
            $stmt->execute();
            $row = $stmt->get_result()->fetch_assoc();
            $stmt->close();
            if ($row) {
                foreach ($keys as $k) {
                    $raw = trim((string)($row[$k] ?? ''));
                    $perms[$k] = $raw === '' ? array() : array_map('trim', explode(',', $raw));
                }
            }
        } catch (Throwable $ignore) {}
        return $perms;
    }
}

if (!function_exists('lc_admin_save_uploaded_image')) {
    /**
     * Validates an uploaded image using magic bytes (JPEG, PNG, WebP, GIF),
     * enforces max file size (default 5 MB), and stores with a random filename.
     *
     * Returns ['ok' => true, 'relative_path' => ...] or ['ok' => false, 'error' => ...].
     */
    function lc_admin_save_uploaded_image(array $file, string $subDir, int $maxBytes = 5242880): array
    {
        $err = (int)($file['error'] ?? UPLOAD_ERR_NO_FILE);
        if ($err !== UPLOAD_ERR_OK) {
            return array('ok' => false, 'error' => 'Image upload failed (error code ' . $err . ').');
        }
        $tmp = (string)($file['tmp_name'] ?? '');
        if ($tmp === '' || !is_file($tmp)) {
            return array('ok' => false, 'error' => 'Uploaded file could not be read.');
        }
        $size = (int)@filesize($tmp);
        if ($size <= 0 || $size > $maxBytes) {
            return array('ok' => false, 'error' => 'Image must be between 1 byte and 5 MB.');
        }
        $head = @file_get_contents($tmp, false, null, 0, 16);
        if ($head === false || strlen($head) < 8) {
            return array('ok' => false, 'error' => 'Invalid image header.');
        }
        $ext = null;
        if (substr($head, 0, 3) === "\xFF\xD8\xFF") {
            $ext = 'jpg';
        } elseif (substr($head, 0, 8) === "\x89PNG\r\n\x1A\n") {
            $ext = 'png';
        } elseif (strlen($head) >= 12 && substr($head, 0, 4) === 'RIFF' && substr($head, 8, 4) === 'WEBP') {
            $ext = 'webp';
        } elseif (substr($head, 0, 6) === 'GIF87a' || substr($head, 0, 6) === 'GIF89a') {
            $ext = 'gif';
        }
        if ($ext === null) {
            return array('ok' => false, 'error' => 'Only JPEG, PNG, WebP, or GIF images are allowed.');
        }

        $safeSub = trim(preg_replace('/[^a-zA-Z0-9_-]/', '', $subDir), '/');
        if ($safeSub === '') {
            $safeSub = 'uploads';
        }
        $dir = dirname(__DIR__) . '/images/' . $safeSub;
        if (!is_dir($dir)) {
            @mkdir($dir, 0755, true);
        }
        $filename = $safeSub . '_' . time() . '_' . bin2hex(random_bytes(6)) . '.' . $ext;
        $fullPath = $dir . '/' . $filename;
        $moved = is_uploaded_file($tmp) ? @move_uploaded_file($tmp, $fullPath) : @rename($tmp, $fullPath);
        if (!$moved) {
            return array('ok' => false, 'error' => 'Failed to store uploaded image.');
        }
        return array('ok' => true, 'relative_path' => 'images/' . $safeSub . '/' . $filename);
    }
}
