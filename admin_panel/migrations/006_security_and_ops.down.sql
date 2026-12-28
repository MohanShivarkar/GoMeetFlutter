-- Migration 006 (DOWN): Reverses Migration 006 cleanly without affecting user data.

DROP INDEX idx_report_reporter_id ON report;
DROP INDEX idx_sessions_uid_revoked_exp ON tbl_user_sessions;
DROP INDEX idx_rzp_orders_uid_purpose_ref ON tbl_razorpay_orders;
DROP INDEX idx_payout_setting_uid_id ON payout_setting;

DROP TABLE IF EXISTS `tbl_feature_flags`;
DROP TABLE IF EXISTS `tbl_razorpay_webhook_events`;
DROP TABLE IF EXISTS `tbl_mfa_challenges`;
DROP TABLE IF EXISTS `tbl_user_mfa`;
