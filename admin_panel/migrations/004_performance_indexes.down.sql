-- Migration 004 (DOWN): Conditionally drop performance indexes added by 004
SET @db = DATABASE();

DROP PROCEDURE IF EXISTS lc_drop_idx_if_exists;
DELIMITER //
CREATE PROCEDURE lc_drop_idx_if_exists(IN tbl VARCHAR(64), IN idx VARCHAR(64))
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.STATISTICS
    WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = tbl AND INDEX_NAME = idx
  ) THEN
    SET @stmt_sql = CONCAT('DROP INDEX `', idx, '` ON `', tbl, '`');
    PREPARE s FROM @stmt_sql;
    EXECUTE s;
    DEALLOCATE PREPARE s;
  END IF;
END //
DELIMITER ;

CALL lc_drop_idx_if_exists('tbl_user', 'idx_user_discovery');
CALL lc_drop_idx_if_exists('tbl_user', 'idx_user_mobile_ccode');
CALL lc_drop_idx_if_exists('tbl_user', 'idx_user_email');
CALL lc_drop_idx_if_exists('tbl_user', 'idx_user_code');
CALL lc_drop_idx_if_exists('tbl_action', 'idx_action_uid_action_profile');
CALL lc_drop_idx_if_exists('tbl_action', 'idx_action_profile_action_uid');
CALL lc_drop_idx_if_exists('tbl_action', 'idx_action_type_pair');
CALL lc_drop_idx_if_exists('tbl_notification', 'idx_notification_uid_id');
CALL lc_drop_idx_if_exists('wallet_report', 'idx_wallet_report_uid_id');
CALL lc_drop_idx_if_exists('coin_report', 'idx_coin_report_uid_id');
CALL lc_drop_idx_if_exists('gift_collect', 'idx_gift_collect_receiver_id');
CALL lc_drop_idx_if_exists('plan_purchase_history', 'idx_plan_history_uid_id');

DROP PROCEDURE IF EXISTS lc_drop_idx_if_exists;
