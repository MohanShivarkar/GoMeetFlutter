-- Migration 004: Performance Indexes for Hot Search, Sort, Match, and History Columns
-- Applied idempotently via information_schema checks (safe to re-run).

-- tbl_user: discovery filtering, sorting, login lookup, referral lookup
CREATE INDEX idx_user_discovery ON tbl_user (status, user_type, gender, id);
CREATE INDEX idx_user_mobile_ccode ON tbl_user (mobile(20), ccode(10));
CREATE INDEX idx_user_email ON tbl_user (email(120));
CREATE INDEX idx_user_code ON tbl_user (code);

-- tbl_action: discovery exclusions, block checks, likes, mutual matches
CREATE INDEX idx_action_uid_action_profile ON tbl_action (uid, action, profile_id);
CREATE INDEX idx_action_profile_action_uid ON tbl_action (profile_id, action, uid);
CREATE INDEX idx_action_type_pair ON tbl_action (action, uid, profile_id);

-- tbl_notification: user notifications sorted by newest
CREATE INDEX idx_notification_uid_id ON tbl_notification (uid, id);

-- wallet_report & coin_report: per-user transaction history sorted newest first
CREATE INDEX idx_wallet_report_uid_id ON wallet_report (uid, id);
CREATE INDEX idx_coin_report_uid_id ON coin_report (uid, id);

-- gift_collect: received gifts lookup & sort
CREATE INDEX idx_gift_collect_receiver_id ON gift_collect (receiver_id, id);

-- plan_purchase_history: per-user subscription history
CREATE INDEX idx_plan_history_uid_id ON plan_purchase_history (uid, id);
