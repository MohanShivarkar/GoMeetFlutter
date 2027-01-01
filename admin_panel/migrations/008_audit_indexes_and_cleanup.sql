-- Migration 008 (UP): Audit Index Cleanup, Missing Indexes & API Rate Limits Table
-- Safe and idempotent on MySQL 8.0 (checks information_schema before every DDL change).
-- Zero row deletions or schema data loss.

SET @db = DATABASE();

-- 1. Drop duplicate index on tbl_user_sessions (keeps idx_user_sessions_uid_active)
SET @dup_exists = (
  SELECT COUNT(*) FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_user_sessions' AND INDEX_NAME = 'idx_sessions_uid_revoked_exp'
);
SET @keep_exists = (
  SELECT COUNT(*) FROM information_schema.STATISTICS
  WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_user_sessions' AND INDEX_NAME = 'idx_user_sessions_uid_active'
);
SET @sql = IF(@dup_exists > 0 AND @keep_exists > 0,
  'DROP INDEX `idx_sessions_uid_revoked_exp` ON `tbl_user_sessions`',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- 2. Ensure tbl_api_rate_limits exists (used by login, push, and client_error rate limiters)
CREATE TABLE IF NOT EXISTS `tbl_api_rate_limits` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `bucket` VARCHAR(64) NOT NULL,
  `key_hash` CHAR(64) NOT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_api_rl_lookup` (`bucket`, `key_hash`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 3. Ensure non-duplicate high-value composite indexes exist
-- tbl_user: discovery scan (status, gender, id)
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_user' AND INDEX_NAME = 'idx_user_discovery');
SET @idx2 = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_user' AND INDEX_NAME = 'idx_user_status_gender_id');
SET @sql = IF(@idx = 0 AND @idx2 = 0,
  'CREATE INDEX `idx_user_status_gender_id` ON `tbl_user` (`status`, `gender`, `id`)',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- tbl_action: reverse likes-me lookup (profile_id, action, uid)
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_action' AND INDEX_NAME = 'idx_action_profile_action_uid');
SET @sql = IF(@idx = 0,
  'CREATE INDEX `idx_action_profile_action_uid` ON `tbl_action` (`profile_id`, `action`, `uid`)',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- tbl_notification: user feed ordered by newest
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_notification' AND INDEX_NAME = 'idx_notification_uid_id');
SET @sql = IF(@idx = 0,
  'CREATE INDEX `idx_notification_uid_id` ON `tbl_notification` (`uid`, `id`)',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- plan_purchase_history: per-user subscription history & expiry check
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'plan_purchase_history' AND INDEX_NAME = 'idx_plan_history_uid_id');
SET @sql = IF(@idx = 0,
  'CREATE INDEX `idx_plan_history_uid_id` ON `plan_purchase_history` (`uid`, `id`)',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- wallet_report: per-user transaction history
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'wallet_report' AND INDEX_NAME = 'idx_wallet_report_uid_id');
SET @sql = IF(@idx = 0,
  'CREATE INDEX `idx_wallet_report_uid_id` ON `wallet_report` (`uid`, `id`)',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- coin_report: per-user transaction history
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'coin_report' AND INDEX_NAME = 'idx_coin_report_uid_id');
SET @sql = IF(@idx = 0,
  'CREATE INDEX `idx_coin_report_uid_id` ON `coin_report` (`uid`, `id`)',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- tbl_razorpay_orders: webhook refund lookup by payment_id
SET @tbl = (SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_razorpay_orders');
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_razorpay_orders' AND INDEX_NAME = 'idx_rzp_payment_id');
SET @sql = IF(@tbl > 0 AND @idx = 0,
  'CREATE INDEX `idx_rzp_payment_id` ON `tbl_razorpay_orders` (`payment_id`)',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
