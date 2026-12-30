-- Migration 007 (DOWN): Reverses Admin Panel Security Foundation tables cleanly.

DROP TABLE IF EXISTS `tbl_admin_login_attempts`;
DROP TABLE IF EXISTS `tbl_admin_audit_logs`;
