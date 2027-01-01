-- Migration 008 (DOWN): Revert indexes created by 008 (keeps tbl_api_rate_limits data safe if used)
SET @db = DATABASE();

SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_user' AND INDEX_NAME = 'idx_user_status_gender_id');
SET @sql = IF(@idx > 0, 'DROP INDEX `idx_user_status_gender_id` ON `tbl_user`', 'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- Restore duplicate index only if explicitly reverting 008
SET @idx = (SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_user_sessions' AND INDEX_NAME = 'idx_sessions_uid_revoked_exp');
SET @sql = IF(@idx = 0, 'CREATE INDEX `idx_sessions_uid_revoked_exp` ON `tbl_user_sessions` (`uid`, `revoked_at`, `expires_at`)', 'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
