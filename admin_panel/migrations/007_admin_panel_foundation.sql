-- Migration 007 (UP): Admin Panel Security Foundation, Audit Logs, Moderation & Payout Notes
-- Reversible via 007_admin_panel_foundation.down.sql.

CREATE TABLE IF NOT EXISTS `tbl_admin_audit_logs` (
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
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `tbl_admin_login_attempts` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `ip_address` VARCHAR(64) NOT NULL,
  `username` VARCHAR(191) NOT NULL DEFAULT '',
  `attempted_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `succeeded` TINYINT(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_admin_login_ip_time` (`ip_address`, `attempted_at`),
  KEY `idx_admin_login_user_time` (`username`, `attempted_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
