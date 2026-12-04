-- Migration 002: Per-user FCM device token registry for web & mobile push notifications
CREATE TABLE IF NOT EXISTS `tbl_user_fcm_tokens` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `uid` INT NOT NULL,
  `token` VARCHAR(512) NOT NULL,
  `token_hash` CHAR(64) NOT NULL,
  `platform` VARCHAR(20) NOT NULL DEFAULT 'web',
  `device_info` VARCHAR(255) NOT NULL DEFAULT '',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_fcm_token_hash` (`token_hash`),
  KEY `idx_fcm_tokens_uid` (`uid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
