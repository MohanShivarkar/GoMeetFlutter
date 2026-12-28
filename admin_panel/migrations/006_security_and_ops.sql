-- Migration 006 (UP): Security Hardening, MFA, Webhook Replay Guard, Feature Flags & Composite Indexes
-- Reversible via 006_security_and_ops.down.sql.
-- NOTE: Do NOT execute against production without explicit operator approval.

-- 1. Two-Factor Authentication (RFC 6238 TOTP) tables
CREATE TABLE IF NOT EXISTS `tbl_user_mfa` (
  `uid` INT NOT NULL,
  `secret_enc` TEXT NOT NULL,
  `enabled` TINYINT(1) NOT NULL DEFAULT 0,
  `recovery_codes_json` TEXT DEFAULT NULL,
  `last_used_step` BIGINT NOT NULL DEFAULT 0,
  `enabled_at` DATETIME DEFAULT NULL,
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`uid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `tbl_mfa_challenges` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `challenge_hash` CHAR(64) NOT NULL,
  `uid` INT NOT NULL,
  `attempts` INT NOT NULL DEFAULT 0,
  `expires_at` DATETIME NOT NULL,
  `used_at` DATETIME DEFAULT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_mfa_challenge_hash` (`challenge_hash`),
  KEY `idx_mfa_challenges_uid_exp` (`uid`, `expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 2. Razorpay Webhook Replay & Deduplication Log
CREATE TABLE IF NOT EXISTS `tbl_razorpay_webhook_events` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `event_id` VARCHAR(128) NOT NULL,
  `event_type` VARCHAR(64) NOT NULL,
  `order_id` VARCHAR(64) NOT NULL DEFAULT '',
  `payment_id` VARCHAR(64) NOT NULL DEFAULT '',
  `received_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_rzp_event_id` (`event_id`),
  KEY `idx_rzp_wh_order_id` (`order_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

-- 3. Server-Controlled Feature Flags
CREATE TABLE IF NOT EXISTS `tbl_feature_flags` (
  `flag_key` VARCHAR(64) NOT NULL,
  `enabled` TINYINT(1) NOT NULL DEFAULT 1,
  `environment` VARCHAR(20) NOT NULL DEFAULT 'production',
  `description` VARCHAR(255) NOT NULL DEFAULT '',
  `updated_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`flag_key`, `environment`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

INSERT IGNORE INTO `tbl_feature_flags` (`flag_key`, `enabled`, `environment`, `description`) VALUES
  ('discovery_v2', 1, 'production', 'Swipe deck discovery & optimistic matching'),
  ('web_push_notifications', 1, 'production', 'FCM Web Push notifications'),
  ('voice_notes', 1, 'production', 'In-chat voice note recording and playback'),
  ('video_calling', 1, 'production', 'Agora WebRTC audio and video calling'),
  ('premium_plans', 1, 'production', 'Premium subscriptions, wallet, and coin packages'),
  ('razorpay_checkout', 1, 'production', 'Server-verified Razorpay Checkout.js payment flow'),
  ('totp_mfa', 1, 'production', 'Optional TOTP authenticator app 2FA'),
  ('experimental_ui', 0, 'production', 'Opt-in experimental UI features');

-- 4. Additional Targeted Composite Indexes (non-duplicate with Migration 004)
-- payout_setting: user payout history ordered newest-first (`payout_list.php`)
CREATE INDEX idx_payout_setting_uid_id ON payout_setting (uid, id);

-- tbl_razorpay_orders: verified order lookup by user, purpose, reference, and status (`plan_purchase.php`)
CREATE INDEX idx_rzp_orders_uid_purpose_ref ON tbl_razorpay_orders (uid, purpose, reference_id, status);

-- tbl_user_sessions: active session lookup & cleanup
CREATE INDEX idx_sessions_uid_revoked_exp ON tbl_user_sessions (uid, revoked_at, expires_at);

-- report: moderation lookup by reported user
CREATE INDEX idx_report_reporter_id ON report (reporter_id, id);
