-- Migration 003: Server-side Phone/SMS OTP Verification & Rate Limiting
-- Supports Firebase Phone Auth (server-verified ID token), MSG91, and Twilio.
-- Plaintext OTPs and verification tokens are NEVER stored; only SHA-256 hashes.

CREATE TABLE IF NOT EXISTS `tbl_otp_verifications` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `phone_e164` VARCHAR(24) NOT NULL,
  `purpose` ENUM('register','forgot_password','change_mobile') NOT NULL,
  `provider` VARCHAR(20) NOT NULL,
  `otp_hash` CHAR(64) DEFAULT NULL,
  `verification_token_hash` CHAR(64) DEFAULT NULL,
  `attempts` TINYINT UNSIGNED NOT NULL DEFAULT 0,
  `expires_at` DATETIME NOT NULL,
  `verified_at` DATETIME DEFAULT NULL,
  `consumed_at` DATETIME DEFAULT NULL,
  `ip_address` VARCHAR(64) NOT NULL DEFAULT '',
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_otp_token_hash` (`verification_token_hash`),
  KEY `idx_otp_phone_purpose` (`phone_e164`, `purpose`, `created_at`),
  KEY `idx_otp_ip_created` (`ip_address`, `created_at`),
  KEY `idx_otp_expires` (`expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
