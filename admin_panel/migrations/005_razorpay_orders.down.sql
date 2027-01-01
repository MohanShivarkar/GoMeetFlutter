-- Migration 005 (DOWN): Drop Razorpay order table and secret columns
DROP TABLE IF EXISTS `tbl_razorpay_orders`;

SET @db = DATABASE();
SET @col_exists = (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_setting' AND COLUMN_NAME = 'razorpay_key_secret'
);
SET @sql = IF(@col_exists > 0,
  'ALTER TABLE `tbl_setting` DROP COLUMN `razorpay_key_secret`',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @col_exists = (
  SELECT COUNT(*) FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = @db AND TABLE_NAME = 'tbl_setting' AND COLUMN_NAME = 'razorpay_webhook_secret'
);
SET @sql = IF(@col_exists > 0,
  'ALTER TABLE `tbl_setting` DROP COLUMN `razorpay_webhook_secret`',
  'SELECT 1');
PREPARE stmt FROM @sql;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
