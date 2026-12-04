-- Migration 001: Opaque Bearer Session Tokens for LoveCloud PHP REST API
-- Stores only SHA-256 hashes of 256-bit random tokens so DB read leaks cannot hijack sessions.

CREATE TABLE IF NOT EXISTS `tbl_user_sessions` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `uid` INT NOT NULL,
  `token_hash` CHAR(64) NOT NULL,
  `device_info` VARCHAR(255) NOT NULL DEFAULT '',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `last_used_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `expires_at` DATETIME NOT NULL,
  `revoked_at` DATETIME NULL DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_token_hash` (`token_hash`),
  KEY `idx_user_sessions_uid_active` (`uid`, `revoked_at`, `expires_at`),
  KEY `idx_user_sessions_expires` (`expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
