-- 005_razorpay_orders.sql
-- Adds server-side Razorpay secret columns on tbl_setting and creates
-- tbl_razorpay_orders for idempotent order tracking across Plans, Wallet, and Coins.

ALTER TABLE `tbl_setting`
  ADD COLUMN IF NOT EXISTS `razorpay_key_secret` VARCHAR(128) DEFAULT NULL,
  ADD COLUMN IF NOT EXISTS `razorpay_webhook_secret` VARCHAR(128) DEFAULT NULL;

CREATE TABLE IF NOT EXISTS `tbl_razorpay_orders` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `order_id` VARCHAR(64) NOT NULL,
  `uid` INT NOT NULL,
  `purpose` VARCHAR(20) NOT NULL,
  `reference_id` INT NOT NULL DEFAULT 0,
  `amount_paise` INT NOT NULL,
  `amount_display` DECIMAL(12,2) NOT NULL,
  `wallet_used` DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  `currency` VARCHAR(8) NOT NULL DEFAULT 'INR',
  `status` VARCHAR(20) NOT NULL DEFAULT 'created',
  `payment_id` VARCHAR(64) DEFAULT NULL,
  `signature` VARCHAR(128) DEFAULT NULL,
  `created_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `paid_at` DATETIME DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uniq_rzp_order_id` (`order_id`),
  KEY `idx_rzp_uid_status` (`uid`, `status`),
  KEY `idx_rzp_payment_id` (`payment_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
