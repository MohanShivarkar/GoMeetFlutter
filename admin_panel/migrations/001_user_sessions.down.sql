-- Migration 001 (DOWN): Drop opaque session token table
DROP TABLE IF EXISTS `tbl_user_sessions`;
