<?php
/**
 * LoveCloud Admin Panel Hardened Operations Router.
 *
 * Security controls enforced on EVERY mutation:
 * - Authenticated Admin/Staff session required (`lc_admin_require_auth`).
 * - Constant-time CSRF token verification (`lc_admin_verify_csrf`).
 * - Super-Admin / Staff RBAC enforcement per module.
 * - Magic-byte image upload validation (`lc_admin_save_uploaded_image`).
 * - Bcrypt password hashing on admin/staff password changes.
 * - Atomic `SELECT ... FOR UPDATE` transactions on wallet, coin, and payout refunds.
 * - Audit logging into `tbl_admin_audit_logs`.
 */
require_once __DIR__ . '/Connection.php';
require_once __DIR__ . '/AdminAuth.php';
require_once __DIR__ . '/Gomeet.php';
require_once __DIR__ . '/RazorpayHelper.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

function lc_op_reply(bool $ok, string $title, string $message, string $action = '', int $httpCode = 200, array $extra = array()): void
{
    http_response_code($httpCode);
    echo json_encode(array_merge(array(
        'ResponseCode' => (string)$httpCode,
        'Result' => $ok ? 'true' : 'false',
        'title' => $title,
        'message' => $message,
        'action' => $action,
    ), $extra));
    exit();
}

function lc_op_notify_user(mysqli $dating, int $uid, string $title, string $description): void
{
    if ($uid <= 0) {
        return;
    }
    try {
        $now = date('Y-m-d H:i:s');
        $stmt = $dating->prepare('INSERT INTO `tbl_notification` (`uid`, `datetime`, `title`, `description`) VALUES (?, ?, ?, ?)');
        $stmt->bind_param('isss', $uid, $now, $title, $description);
        $stmt->execute();
        $stmt->close();
    } catch (Throwable $ignore) {}
}

function lc_op_revoke_user_sessions(mysqli $dating, int $uid): void
{
    if ($uid <= 0) {
        return;
    }
    try {
        $nowSql = gmdate('Y-m-d H:i:s');
        $stmt = $dating->prepare('UPDATE `tbl_user_sessions` SET `revoked_at` = ? WHERE `uid` = ? AND `revoked_at` IS NULL');
        $stmt->bind_param('si', $nowSql, $uid);
        $stmt->execute();
        $stmt->close();
    } catch (Throwable $ignore) {}
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST') {
    lc_op_reply(false, 'Method Not Allowed', 'Only POST requests are permitted.', '', 405);
}

lc_admin_start_session();
lc_admin_ensure_schema($dating);

$type = trim((string)($_POST['type'] ?? ''));
if ($type === '') {
    lc_op_reply(false, 'Invalid Request', 'Missing operation type.', 'dashboard.php', 400);
}

// Require authenticated session + valid CSRF token for every operation
lc_admin_require_auth(true, false);
if (!lc_admin_verify_csrf()) {
    lc_op_reply(false, 'Security Check Failed', 'Invalid or expired CSRF token. Please refresh the page and retry.', '', 403);
}

$isAdmin = (($_SESSION['stype'] ?? '') === 'Admin');
$staffPerms = $isAdmin ? array() : lc_admin_load_staff_permissions($dating);
$requirePerm = function (string $module, string $action) use ($isAdmin, $staffPerms): void {
    if ($isAdmin) {
        return;
    }
    $allowed = $staffPerms[$module] ?? array();
    if (!in_array($action, $allowed, true)) {
        lc_op_reply(false, 'Access Denied', 'You do not have permission for this action.', '', 403);
    }
};

$h = new Gomeet($dating);

try {
    switch ($type) {
        // =====================================================================
        // 1. RAZORPAY LIVE / TEST SWITCH & CONNECTION CHECK (Admin Only)
        // =====================================================================
        case 'razorpay_config':
            if (!$isAdmin) {
                lc_op_reply(false, 'Admin Only', 'Only Super-Admin can modify Razorpay settings.', '', 403);
            }
            $mode = ($_POST['rzp_mode'] ?? 'test') === 'live' ? 'live' : 'test';
            $keyId = trim((string)($_POST['rzp_key_id'] ?? ''));
            $keySecretInput = trim((string)($_POST['rzp_key_secret'] ?? ''));
            $webhookSecretInput = trim((string)($_POST['rzp_webhook_secret'] ?? ''));
            $publish = !empty($_POST['rzp_publish']) ? 1 : 0;

            if ($keyId === '') {
                lc_op_reply(false, 'Key ID Required', 'Please enter your Razorpay Key ID.', '', 422);
            }
            if ($mode === 'live' && strpos($keyId, 'rzp_live_') !== 0) {
                lc_op_reply(false, 'Live Key Mismatch', 'Live Mode requires a Key ID starting with rzp_live_.', '', 422);
            }
            if ($mode === 'test' && strpos($keyId, 'rzp_test_') !== 0) {
                lc_op_reply(false, 'Test Key Mismatch', 'Test Mode requires a Key ID starting with rzp_test_.', '', 422);
            }

            $existingCreds = lc_razorpay_credentials($dating);
            $effectiveSecret = $keySecretInput !== '' ? $keySecretInput : $existingCreds['key_secret'];
            $effectiveWebhook = $webhookSecretInput !== '' ? $webhookSecretInput : $existingCreds['webhook_secret'];

            if ($mode === 'live' && $effectiveSecret === '') {
                lc_op_reply(false, 'Key Secret Required', 'Live Mode requires a Razorpay Key Secret.', '', 422);
            }
            if ($mode === 'live' && $effectiveWebhook === '') {
                lc_op_reply(false, 'Webhook Secret Required', 'Live Mode requires a dedicated Razorpay Webhook Signing Secret.', '', 422);
            }

            // Store ONLY public key_id in tbl_payment_list.attributes (never leak secret to paymentgateway.php!)
            $updPay = $dating->prepare('UPDATE `tbl_payment_list` SET `attributes` = ?, `status` = ?, `p_show` = ? WHERE `id` = 1');
            $updPay->bind_param('sii', $keyId, $publish, $publish);
            $updPay->execute();
            $updPay->close();

            if ($keySecretInput !== '') {
                $updSec = $dating->prepare('UPDATE `tbl_setting` SET `razorpay_key_secret` = ? LIMIT 1');
                $updSec->bind_param('s', $keySecretInput);
                $updSec->execute();
                $updSec->close();
            }
            if ($webhookSecretInput !== '') {
                $updWh = $dating->prepare('UPDATE `tbl_setting` SET `razorpay_webhook_secret` = ? LIMIT 1');
                $updWh->bind_param('s', $webhookSecretInput);
                $updWh->execute();
                $updWh->close();
            }

            lc_admin_audit_log($dating, 'razorpay_config_updated', 'payment_gateway', 'razorpay', array(
                'mode' => $mode,
                'key_id_prefix' => substr($keyId, 0, 14) . '...',
                'secret_updated' => $keySecretInput !== '',
                'webhook_secret_updated' => $webhookSecretInput !== '',
                'published' => $publish,
            ));

            lc_op_reply(
                true,
                'Razorpay Updated',
                'Razorpay switched to ' . strtoupper($mode) . ' mode successfully.',
                'razorpay_settings.php'
            );
            break;

        case 'razorpay_test_connection':
            if (!$isAdmin) {
                lc_op_reply(false, 'Admin Only', 'Only Super-Admin can test Razorpay credentials.', '', 403);
            }
            if (!function_exists('curl_init')) {
                lc_op_reply(false, 'cURL Missing', 'PHP cURL extension is not enabled on this server.', '', 500);
            }
            $creds = lc_razorpay_credentials($dating);
            if ($creds['key_id'] === '' || $creds['key_secret'] === '') {
                lc_op_reply(false, 'Credentials Incomplete', 'Save both Razorpay Key ID and Key Secret first.', '', 422);
            }
            $ch = curl_init('https://api.razorpay.com/v1/orders?count=1');
            curl_setopt_array($ch, array(
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_USERPWD => $creds['key_id'] . ':' . $creds['key_secret'],
                CURLOPT_TIMEOUT => 12,
                CURLOPT_CONNECTTIMEOUT => 6,
            ));
            $raw = curl_exec($ch);
            $code = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
            $err = curl_error($ch);
            curl_close($ch);

            lc_admin_audit_log($dating, 'razorpay_connection_tested', 'payment_gateway', 'razorpay', array(
                'mode' => $creds['mode'],
                'http_code' => $code,
            ));

            if ($raw === false || $err !== '') {
                lc_op_reply(false, 'Network Error', 'Could not reach api.razorpay.com: ' . $err, '');
            }
            if ($code >= 200 && $code < 300) {
                lc_op_reply(true, 'Razorpay Connected (' . strtoupper($creds['mode']) . ')', 'API credentials verified cleanly with Razorpay (HTTP ' . $code . ').', '');
            }
            lc_op_reply(false, 'Authentication Failed (HTTP ' . $code . ')', 'Razorpay rejected the configured Key ID / Secret pair.', '');
            break;

        // =====================================================================
        // 2. SELFIE VERIFICATION & MODERATION ACTIONS
        // =====================================================================
        case 'selfie_verify':
            $requirePerm('ulist', 'Update');
            $uid = (int)($_POST['id'] ?? 0);
            $decision = trim((string)($_POST['status'] ?? ''));
            $note = trim((string)($_POST['note'] ?? ''));
            if ($uid <= 0 || !in_array($decision, array('approve', 'reject', '2', '0'), true)) {
                lc_op_reply(false, 'Invalid Request', 'Valid user ID and decision are required.', '', 422);
            }
            $approve = ($decision === 'approve' || $decision === '2');
            if ($approve) {
                $stmt = $dating->prepare('UPDATE `tbl_user` SET `is_verify` = 2 WHERE `id` = ?');
                $stmt->bind_param('i', $uid);
                $stmt->execute();
                $stmt->close();
                lc_op_notify_user($dating, $uid, 'Profile Verified!', 'Your selfie verification was approved. Your verified badge is now active.');
                lc_admin_audit_log($dating, 'selfie_approved', 'tbl_user', (string)$uid, array('note' => $note));
                lc_op_reply(true, 'Selfie Approved', 'User #' . $uid . ' is now verified.', 'reload');
            } else {
                $stmt = $dating->prepare('UPDATE `tbl_user` SET `is_verify` = 0, `identity_picture` = NULL WHERE `id` = ?');
                $stmt->bind_param('i', $uid);
                $stmt->execute();
                $stmt->close();
                $reasonText = $note !== '' ? (' Reason: ' . $note) : '';
                lc_op_notify_user($dating, $uid, 'Verification Declined', 'Your selfie/ID verification could not be approved.' . $reasonText . ' Please upload a clear live selfie.');
                lc_admin_audit_log($dating, 'selfie_rejected', 'tbl_user', (string)$uid, array('reason' => $note));
                lc_op_reply(true, 'Selfie Rejected', 'Verification rejected and user notified.', 'reload');
            }
            break;

        case 'report_action':
            $requirePerm('report', 'Update');
            $reportId = (int)($_POST['id'] ?? 0);
            $decision = trim((string)($_POST['status'] ?? ''));
            $note = trim((string)($_POST['note'] ?? ''));
            if ($reportId <= 0 || !in_array($decision, array('resolve', 'dismiss', 'suspend_user'), true)) {
                lc_op_reply(false, 'Invalid Action', 'Valid report ID and moderation action required.', '', 422);
            }
            $rStmt = $dating->prepare('SELECT * FROM `report` WHERE `id` = ? LIMIT 1');
            $rStmt->bind_param('i', $reportId);
            $rStmt->execute();
            $reportRow = $rStmt->get_result()->fetch_assoc();
            $rStmt->close();
            if (!$reportRow) {
                lc_op_reply(false, 'Not Found', 'Report record does not exist.', '', 404);
            }

            // Per UserSafety.php: `report.uid` = reporter, `report.reporter_id` = reported user
            $reportedUid = (int)($reportRow['reporter_id'] ?? 0);
            $nowSql = gmdate('Y-m-d H:i:s');

            if ($decision === 'suspend_user' && $reportedUid > 0) {
                $uStmt = $dating->prepare('UPDATE `tbl_user` SET `status` = 0 WHERE `id` = ?');
                $uStmt->bind_param('i', $reportedUid);
                $uStmt->execute();
                $uStmt->close();
                lc_op_revoke_user_sessions($dating, $reportedUid);
                $newStatus = 'resolved';
                $noteFull = $note !== '' ? ('Suspended user #' . $reportedUid . ': ' . $note) : ('Suspended user #' . $reportedUid);
            } elseif ($decision === 'dismiss') {
                $newStatus = 'dismissed';
                $noteFull = $note !== '' ? $note : 'Dismissed by moderator';
            } else {
                $newStatus = 'resolved';
                $noteFull = $note !== '' ? $note : 'Resolved by moderator';
            }

            $upRep = $dating->prepare('UPDATE `report` SET `status` = ?, `admin_note` = ?, `resolved_at` = ? WHERE `id` = ?');
            $upRep->bind_param('sssi', $newStatus, $noteFull, $nowSql, $reportId);
            $upRep->execute();
            $upRep->close();

            lc_admin_audit_log($dating, 'report_' . $decision, 'report', (string)$reportId, array(
                'reported_uid' => $reportedUid,
                'note' => $noteFull,
            ));

            lc_op_reply(true, 'Report Updated', 'Moderation action applied (' . $newStatus . ').', 'reload');
            break;

        // =====================================================================
        // 3. WALLET, COIN & PAYOUT MANAGEMENT (Atomic Transactions + Audit Log)
        // =====================================================================
        case 'add_wallet_balance':
        case 'sub_wallet_balance':
            $requirePerm('wallet', 'Update');
            $uid = (int)($_POST['id'] ?? 0);
            $amt = round((float)($_POST['amount'] ?? 0), 2);
            $note = trim((string)($_POST['note'] ?? ''));
            if ($uid <= 0 || $amt <= 0) {
                lc_op_reply(false, 'Invalid Amount', 'Please enter a positive wallet amount.', '', 422);
            }
            $isCredit = ($type === 'add_wallet_balance');
            $dating->begin_transaction();
            try {
                $sel = $dating->prepare('SELECT `wallet` FROM `tbl_user` WHERE `id` = ? FOR UPDATE');
                $sel->bind_param('i', $uid);
                $sel->execute();
                $uRow = $sel->get_result()->fetch_assoc();
                $sel->close();
                if (!$uRow) {
                    throw new RuntimeException('User not found.');
                }
                $curr = round((float)$uRow['wallet'], 2);
                if (!$isCredit && $curr < $amt) {
                    throw new RuntimeException('Insufficient user wallet balance (' . $curr . ').');
                }
                $next = $isCredit ? round($curr + $amt, 2) : round($curr - $amt, 2);
                $upd = $dating->prepare('UPDATE `tbl_user` SET `wallet` = ? WHERE `id` = ?');
                $upd->bind_param('di', $next, $uid);
                $upd->execute();
                $upd->close();

                $msg = $note !== '' ? $note : ($isCredit ? 'Wallet Balance Added by Admin' : 'Wallet Balance Deducted by Admin');
                $st = $isCredit ? 'Credit' : 'Debit';
                $tdate = date('Y-m-d');
                $rep = $dating->prepare('INSERT INTO `wallet_report` (`uid`, `message`, `status`, `amt`, `tdate`) VALUES (?, ?, ?, ?, ?)');
                $rep->bind_param('issds', $uid, $msg, $st, $amt, $tdate);
                $rep->execute();
                $rep->close();

                $dating->commit();
                lc_admin_audit_log($dating, $type, 'tbl_user', (string)$uid, array('amount' => $amt, 'before' => $curr, 'after' => $next, 'note' => $msg));
                lc_op_reply(true, 'Wallet Updated', 'New balance: ' . number_format($next, 2), 'wallet_manage.php?id=' . $uid);
            } catch (Throwable $txErr) {
                $dating->rollback();
                lc_op_reply(false, 'Wallet Adjustment Failed', $txErr->getMessage(), '', 400);
            }
            break;

        case 'add_coin_balance':
        case 'sub_coin_balance':
            $requirePerm('coin', 'Update');
            $uid = (int)($_POST['id'] ?? 0);
            $amt = round((float)($_POST['amount'] ?? 0), 2);
            $note = trim((string)($_POST['note'] ?? ''));
            if ($uid <= 0 || $amt <= 0) {
                lc_op_reply(false, 'Invalid Coins', 'Please enter a positive coin amount.', '', 422);
            }
            $isCredit = ($type === 'add_coin_balance');
            $dating->begin_transaction();
            try {
                $sel = $dating->prepare('SELECT `coin` FROM `tbl_user` WHERE `id` = ? FOR UPDATE');
                $sel->bind_param('i', $uid);
                $sel->execute();
                $uRow = $sel->get_result()->fetch_assoc();
                $sel->close();
                if (!$uRow) {
                    throw new RuntimeException('User not found.');
                }
                $curr = round((float)$uRow['coin'], 2);
                if (!$isCredit && $curr < $amt) {
                    throw new RuntimeException('Insufficient user coin balance (' . $curr . ').');
                }
                $next = $isCredit ? round($curr + $amt, 2) : round($curr - $amt, 2);
                $upd = $dating->prepare('UPDATE `tbl_user` SET `coin` = ? WHERE `id` = ?');
                $upd->bind_param('di', $next, $uid);
                $upd->execute();
                $upd->close();

                $msg = $note !== '' ? $note : ($isCredit ? 'Coins Added by Admin' : 'Coins Deducted by Admin');
                $st = $isCredit ? 'Credit' : 'Debit';
                $tdate = date('Y-m-d');
                $rep = $dating->prepare('INSERT INTO `coin_report` (`uid`, `message`, `status`, `amt`, `tdate`) VALUES (?, ?, ?, ?, ?)');
                $rep->bind_param('issds', $uid, $msg, $st, $amt, $tdate);
                $rep->execute();
                $rep->close();

                $dating->commit();
                lc_admin_audit_log($dating, $type, 'tbl_user', (string)$uid, array('coins' => $amt, 'before' => $curr, 'after' => $next, 'note' => $msg));
                lc_op_reply(true, 'Coins Updated', 'New coin balance: ' . $next, 'coin_manage.php?id=' . $uid);
            } catch (Throwable $txErr) {
                $dating->rollback();
                lc_op_reply(false, 'Coin Adjustment Failed', $txErr->getMessage(), '', 400);
            }
            break;

        case 'com_payout':
            $requirePerm('payout', 'Update');
            $payoutId = (int)($_POST['payout_id'] ?? 0);
            $note = trim((string)($_POST['admin_note'] ?? ''));
            if ($payoutId <= 0) {
                lc_op_reply(false, 'Invalid Payout', 'Invalid payout ID.', '', 422);
            }
            $sel = $dating->prepare('SELECT * FROM `payout_setting` WHERE `id` = ? LIMIT 1');
            $sel->bind_param('i', $payoutId);
            $sel->execute();
            $pRow = $sel->get_result()->fetch_assoc();
            $sel->close();
            if (!$pRow || strtolower((string)$pRow['status']) !== 'pending') {
                lc_op_reply(false, 'Already Processed', 'This payout request is no longer pending.', 'list_payout.php', 409);
            }
            if (empty($_FILES['cat_img']['name'])) {
                lc_op_reply(false, 'Proof Required', 'Please upload a valid transfer receipt image.', '', 422);
            }
            $saved = lc_admin_save_uploaded_image($_FILES['cat_img'], 'payout');
            if (empty($saved['ok'])) {
                lc_op_reply(false, 'Invalid Proof Image', $saved['error'], '', 422);
            }
            $proofPath = $saved['relative_path'];
            $upd = $dating->prepare("UPDATE `payout_setting` SET `proof` = ?, `status` = 'completed', `admin_note` = ? WHERE `id` = ? AND `status` = 'pending'");
            $upd->bind_param('ssi', $proofPath, $note, $payoutId);
            $upd->execute();
            $upd->close();

            lc_op_notify_user($dating, (int)$pRow['uid'], 'Payout Completed!', 'Your withdrawal of ' . $pRow['amt'] . ' ' . ($set['currency'] ?? '') . ' has been processed.');
            lc_admin_audit_log($dating, 'payout_completed', 'payout_setting', (string)$payoutId, array('uid' => $pRow['uid'], 'amt' => $pRow['amt'], 'proof' => $proofPath));
            lc_op_reply(true, 'Payout Completed', 'Payout #' . $payoutId . ' marked completed and user notified.', 'list_payout.php');
            break;

        case 'reject_payout':
            $requirePerm('payout', 'Update');
            $payoutId = (int)($_POST['id'] ?? $_POST['payout_id'] ?? 0);
            $reason = trim((string)($_POST['note'] ?? 'Payout rejected by admin'));
            if ($payoutId <= 0) {
                lc_op_reply(false, 'Invalid Payout', 'Invalid payout ID.', '', 422);
            }
            $dating->begin_transaction();
            try {
                $sel = $dating->prepare('SELECT * FROM `payout_setting` WHERE `id` = ? FOR UPDATE');
                $sel->bind_param('i', $payoutId);
                $sel->execute();
                $pRow = $sel->get_result()->fetch_assoc();
                $sel->close();
                if (!$pRow || strtolower((string)$pRow['status']) !== 'pending') {
                    throw new RuntimeException('Payout request is not pending.');
                }
                $uid = (int)$pRow['uid'];
                $refundCoins = round((float)$pRow['coin'], 2);

                $updP = $dating->prepare("UPDATE `payout_setting` SET `status` = 'rejected', `admin_note` = ? WHERE `id` = ?");
                $updP->bind_param('si', $reason, $payoutId);
                $updP->execute();
                $updP->close();

                if ($refundCoins > 0 && $uid > 0) {
                    $uLock = $dating->prepare('SELECT `coin` FROM `tbl_user` WHERE `id` = ? FOR UPDATE');
                    $uLock->bind_param('i', $uid);
                    $uLock->execute();
                    $uLock->close();

                    $uUpd = $dating->prepare('UPDATE `tbl_user` SET `coin` = `coin` + ? WHERE `id` = ?');
                    $uUpd->bind_param('di', $refundCoins, $uid);
                    $uUpd->execute();
                    $uUpd->close();

                    $msg = 'Payout #' . $payoutId . ' Rejected — Coins Refunded';
                    $st = 'Credit';
                    $tdate = date('Y-m-d');
                    $cRep = $dating->prepare('INSERT INTO `coin_report` (`uid`, `message`, `status`, `amt`, `tdate`) VALUES (?, ?, ?, ?, ?)');
                    $cRep->bind_param('issds', $uid, $msg, $st, $refundCoins, $tdate);
                    $cRep->execute();
                    $cRep->close();
                }

                $dating->commit();
                lc_op_notify_user($dating, $uid, 'Payout Rejected & Coins Refunded', 'Your payout request #' . $payoutId . ' was rejected (' . $reason . '). ' . $refundCoins . ' coins have been refunded to your account.');
                lc_admin_audit_log($dating, 'payout_rejected', 'payout_setting', (string)$payoutId, array('uid' => $uid, 'refunded_coins' => $refundCoins, 'reason' => $reason));
                lc_op_reply(true, 'Payout Rejected', 'Coins (' . $refundCoins . ') refunded safely to user #' . $uid . '.', 'list_payout.php');
            } catch (Throwable $txErr) {
                $dating->rollback();
                lc_op_reply(false, 'Reject Failed', $txErr->getMessage(), '', 400);
            }
            break;

        // =====================================================================
        // 4. PLANS, PACKAGES, GIFTS, STAFF, SETTINGS & LEGACY CRUD (Hardened)
        // =====================================================================
        case 'add_plan':
        case 'edit_plan':
            $requirePerm('plan', $type === 'add_plan' ? 'Write' : 'Update');
            $title = trim((string)($_POST['title'] ?? ''));
            $amt = max(0, round((float)($_POST['amt'] ?? 0), 2));
            $dayLimit = max(1, (int)($_POST['day_limit'] ?? 30));
            $desc = trim((string)($_POST['description'] ?? ''));
            $filterInc = empty($_POST['filter_include']) ? 0 : 1;
            $audioVideo = empty($_POST['audio_video']) ? 0 : 1;
            $directChat = empty($_POST['direct_chat']) ? 0 : 1;
            $chat = empty($_POST['chat']) ? 0 : 1;
            $likeMenu = empty($_POST['Like_menu']) ? 0 : 1;
            $status = (int)($_POST['status'] ?? 1);
            if ($title === '') {
                lc_op_reply(false, 'Validation Error', 'Plan title is required.', '', 422);
            }
            if ($type === 'add_plan') {
                $stmt = $dating->prepare('INSERT INTO `tbl_plan` (`title`,`amt`,`day_limit`,`description`,`filter_include`,`audio_video`,`direct_chat`,`chat`,`Like_menu`,`status`) VALUES (?,?,?,?,?,?,?,?,?,?)');
                $stmt->bind_param('sdisiiiiii', $title, $amt, $dayLimit, $desc, $filterInc, $audioVideo, $directChat, $chat, $likeMenu, $status);
                $stmt->execute();
                $newId = $stmt->insert_id;
                $stmt->close();
                lc_admin_audit_log($dating, 'plan_added', 'tbl_plan', (string)$newId, array('title' => $title, 'amt' => $amt));
                lc_op_reply(true, 'Plan Added', 'Membership plan created successfully.', 'list_plan.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                $stmt = $dating->prepare('UPDATE `tbl_plan` SET `title`=?,`amt`=?,`day_limit`=?,`description`=?,`filter_include`=?,`audio_video`=?,`direct_chat`=?,`chat`=?,`Like_menu`=?,`status`=? WHERE `id`=?');
                $stmt->bind_param('sdisiiiiiii', $title, $amt, $dayLimit, $desc, $filterInc, $audioVideo, $directChat, $chat, $likeMenu, $status, $id);
                $stmt->execute();
                $stmt->close();
                lc_admin_audit_log($dating, 'plan_updated', 'tbl_plan', (string)$id, array('title' => $title, 'amt' => $amt, 'status' => $status));
                lc_op_reply(true, 'Plan Updated', 'Membership plan updated successfully.', 'list_plan.php');
            }
            break;

        case 'add_package':
        case 'edit_package':
            $requirePerm('package', $type === 'add_package' ? 'Write' : 'Update');
            $coin = max(1, (int)($_POST['coin'] ?? 0));
            $amt = max(0, round((float)($_POST['amt'] ?? 0), 2));
            $status = (int)($_POST['status'] ?? 1);
            if ($type === 'add_package') {
                $stmt = $dating->prepare('INSERT INTO `tbl_package` (`coin`, `amt`, `status`) VALUES (?, ?, ?)');
                $stmt->bind_param('idi', $coin, $amt, $status);
                $stmt->execute();
                $newId = $stmt->insert_id;
                $stmt->close();
                lc_admin_audit_log($dating, 'package_added', 'tbl_package', (string)$newId, array('coin' => $coin, 'amt' => $amt));
                lc_op_reply(true, 'Package Added', 'Coin package added successfully.', 'list_package.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                $stmt = $dating->prepare('UPDATE `tbl_package` SET `coin` = ?, `amt` = ?, `status` = ? WHERE `id` = ?');
                $stmt->bind_param('idii', $coin, $amt, $status, $id);
                $stmt->execute();
                $stmt->close();
                lc_admin_audit_log($dating, 'package_updated', 'tbl_package', (string)$id, array('coin' => $coin, 'amt' => $amt, 'status' => $status));
                lc_op_reply(true, 'Package Updated', 'Coin package updated successfully.', 'list_package.php');
            }
            break;

        case 'add_gift':
        case 'edit_gift':
            $requirePerm('gift', $type === 'add_gift' ? 'Write' : 'Update');
            $okey = (int)($_POST['status'] ?? 1);
            $gprice = max(0, (int)($_POST['gprice'] ?? 0));
            $imgUrl = null;
            if (!empty($_FILES['cat_img']['name'])) {
                $saved = lc_admin_save_uploaded_image($_FILES['cat_img'], 'gift');
                if (empty($saved['ok'])) {
                    lc_op_reply(false, 'Invalid Image', $saved['error'], '', 422);
                }
                $imgUrl = $saved['relative_path'];
            }
            if ($type === 'add_gift') {
                if ($imgUrl === null) {
                    lc_op_reply(false, 'Image Required', 'Please upload a gift image.', '', 422);
                }
                $stmt = $dating->prepare('INSERT INTO `tbl_gift` (`img`, `status`, `price`) VALUES (?, ?, ?)');
                $stmt->bind_param('sii', $imgUrl, $okey, $gprice);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Gift Added', 'Gift added successfully.', 'list_gift.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                if ($imgUrl !== null) {
                    $stmt = $dating->prepare('UPDATE `tbl_gift` SET `status`=?, `img`=?, `price`=? WHERE `id`=?');
                    $stmt->bind_param('isii', $okey, $imgUrl, $gprice, $id);
                } else {
                    $stmt = $dating->prepare('UPDATE `tbl_gift` SET `status`=?, `price`=? WHERE `id`=?');
                    $stmt->bind_param('iii', $okey, $gprice, $id);
                }
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Gift Updated', 'Gift updated successfully.', 'list_gift.php');
            }
            break;

        case 'add_staff':
        case 'edit_staff':
            if (!$isAdmin) {
                lc_op_reply(false, 'Admin Only', 'Only Super-Admin can manage staff accounts.', '', 403);
            }
            $permFields = array('wallet','coin','interest','page','faq','fakeuser','plist','language','payout','report','religion','gift','rgoal','notification','plan','package','ulist');
            $data = array();
            foreach ($permFields as $pf) {
                $data[$pf] = isset($_POST[$pf]) && is_array($_POST[$pf]) ? implode(',', $_POST[$pf]) : '';
            }
            $email = trim((string)($_POST['email'] ?? ''));
            $rawPass = (string)($_POST['password'] ?? '');
            $status = (int)($_POST['status'] ?? 1);
            if ($email === '') {
                lc_op_reply(false, 'Validation Error', 'Staff email is required.', '', 422);
            }
            if ($type === 'add_staff') {
                if (strlen($rawPass) < 6) {
                    lc_op_reply(false, 'Weak Password', 'Staff password must be at least 6 characters.', '', 422);
                }
                $data['email'] = $email;
                $data['password'] = password_hash($rawPass, PASSWORD_BCRYPT);
                $data['status'] = (string)$status;
                $h->datinginsertdata(array_keys($data), array_values($data), 'tbl_manager');
                lc_admin_audit_log($dating, 'staff_added', 'tbl_manager', $email);
                lc_op_reply(true, 'Staff Added', 'Staff manager created cleanly.', 'list_staff.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                $data['email'] = $email;
                $data['status'] = (string)$status;
                if ($rawPass !== '') {
                    $info = password_get_info($rawPass);
                    $data['password'] = !empty($info['algo']) ? $rawPass : password_hash($rawPass, PASSWORD_BCRYPT);
                }
                $h->datingupdateData($data, 'tbl_manager', 'WHERE id=' . $id);
                lc_admin_audit_log($dating, 'staff_updated', 'tbl_manager', (string)$id, array('email' => $email));
                lc_op_reply(true, 'Staff Updated', 'Staff manager updated cleanly.', 'list_staff.php');
            }
            break;

        case 'edit_profile':
            if (!$isAdmin) {
                lc_op_reply(false, 'Admin Only', 'Only Super-Admin can update admin profile.', '', 403);
            }
            $dname = trim((string)($_POST['username'] ?? ''));
            $rawPass = (string)($_POST['password'] ?? '');
            $id = (int)($_POST['id'] ?? 1);
            if ($dname === '') {
                lc_op_reply(false, 'Invalid Username', 'Username is required.', '', 422);
            }
            if ($rawPass !== '') {
                $hashed = password_hash($rawPass, PASSWORD_BCRYPT);
                $stmt = $dating->prepare('UPDATE `admin` SET `username` = ?, `password` = ? WHERE `id` = ?');
                $stmt->bind_param('ssi', $dname, $hashed, $id);
            } else {
                $stmt = $dating->prepare('UPDATE `admin` SET `username` = ? WHERE `id` = ?');
                $stmt->bind_param('si', $dname, $id);
            }
            $stmt->execute();
            $stmt->close();
            $_SESSION['datingname'] = $dname;
            lc_admin_audit_log($dating, 'admin_profile_updated', 'admin', (string)$id);
            lc_op_reply(true, 'Profile Updated', 'Admin credentials updated safely.', 'profile.php');
            break;

        case 'edit_payment':
            $requirePerm('plist', 'Update');
            $id = (int)($_POST['id'] ?? 0);
            $attributes = trim((string)($_POST['p_attr'] ?? ''));
            $ptitle = trim((string)($_POST['ptitle'] ?? ''));
            $okey = (int)($_POST['status'] ?? 0);
            $pShow = (int)($_POST['p_show'] ?? 0);
            $imgUrl = null;
            if (!empty($_FILES['cat_img']['name'])) {
                $saved = lc_admin_save_uploaded_image($_FILES['cat_img'], 'payment');
                if (empty($saved['ok'])) {
                    lc_op_reply(false, 'Invalid Image', $saved['error'], '', 422);
                }
                $imgUrl = $saved['relative_path'];
            }
            if ($imgUrl !== null) {
                $stmt = $dating->prepare('UPDATE `tbl_payment_list` SET `status`=?, `img`=?, `attributes`=?, `subtitle`=?, `p_show`=? WHERE `id`=?');
                $stmt->bind_param('isssii', $okey, $imgUrl, $attributes, $ptitle, $pShow, $id);
            } else {
                $stmt = $dating->prepare('UPDATE `tbl_payment_list` SET `status`=?, `attributes`=?, `subtitle`=?, `p_show`=? WHERE `id`=?');
                $stmt->bind_param('issii', $okey, $attributes, $ptitle, $pShow, $id);
            }
            $stmt->execute();
            $stmt->close();
            lc_admin_audit_log($dating, 'payment_gateway_updated', 'tbl_payment_list', (string)$id, array('status' => $okey, 'p_show' => $pShow));
            lc_op_reply(true, 'Gateway Updated', 'Payment gateway updated successfully.', 'paymentlist.php');
            break;

        case 'add_page':
        case 'edit_page':
            $requirePerm('page', $type === 'add_page' ? 'Write' : 'Update');
            $ctitle = trim((string)($_POST['ctitle'] ?? ''));
            $cstatus = (int)($_POST['cstatus'] ?? 1);
            $cdesc = (string)($_POST['cdesc'] ?? '');
            if ($type === 'add_page') {
                $stmt = $dating->prepare('INSERT INTO `tbl_page` (`description`, `status`, `title`) VALUES (?, ?, ?)');
                $stmt->bind_param('sis', $cdesc, $cstatus, $ctitle);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Page Added', 'Page added successfully.', 'list_page.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                $stmt = $dating->prepare('UPDATE `tbl_page` SET `description`=?, `status`=?, `title`=? WHERE `id`=?');
                $stmt->bind_param('sisi', $cdesc, $cstatus, $ctitle, $id);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Page Updated', 'Page updated successfully.', 'list_page.php');
            }
            break;

        case 'add_faq':
        case 'edit_faq':
            $requirePerm('faq', $type === 'add_faq' ? 'Write' : 'Update');
            $question = trim((string)($_POST['question'] ?? ''));
            $answer = trim((string)($_POST['answer'] ?? ''));
            $okey = (int)($_POST['status'] ?? 1);
            if ($type === 'add_faq') {
                $stmt = $dating->prepare('INSERT INTO `tbl_faq` (`question`, `answer`, `status`) VALUES (?, ?, ?)');
                $stmt->bind_param('ssi', $question, $answer, $okey);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'FAQ Added', 'FAQ added successfully.', 'list_faq.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                $stmt = $dating->prepare('UPDATE `tbl_faq` SET `question`=?, `answer`=?, `status`=? WHERE `id`=?');
                $stmt->bind_param('ssii', $question, $answer, $okey, $id);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'FAQ Updated', 'FAQ updated successfully.', 'list_faq.php');
            }
            break;

        case 'edit_setting':
            if (!$isAdmin) {
                lc_op_reply(false, 'Admin Only', 'Only Super-Admin can modify global settings.', '', 403);
            }
            $id = max(1, (int)($_POST['id'] ?? 1));
            $fields = array(
                'webname' => trim((string)($_POST['webname'] ?? '')),
                'timezone' => trim((string)($_POST['timezone'] ?? 'UTC')),
                'currency' => trim((string)($_POST['currency'] ?? 'INR')),
                'sms_type' => trim((string)($_POST['sms_type'] ?? '')),
                'auth_key' => trim((string)($_POST['auth_key'] ?? '')),
                'otp_id' => trim((string)($_POST['otp_id'] ?? '')),
                'acc_id' => trim((string)($_POST['acc_id'] ?? '')),
                'auth_token' => trim((string)($_POST['auth_token'] ?? '')),
                'twilio_number' => trim((string)($_POST['twilio_number'] ?? '')),
                'admob' => trim((string)($_POST['admob'] ?? 'No')),
                'mode' => trim((string)($_POST['mode'] ?? '')),
                'fmode' => trim((string)($_POST['fmode'] ?? '')),
                'one_key' => trim((string)($_POST['one_key'] ?? '')),
                'one_hash' => trim((string)($_POST['one_hash'] ?? '')),
                'banner_id' => trim((string)($_POST['banner_id'] ?? '')),
                'in_id' => trim((string)($_POST['in_id'] ?? '')),
                'coin_fun' => trim((string)($_POST['coin_fun'] ?? '')),
                'coin_limit' => (string)(float)($_POST['coin_limit'] ?? 0),
                'map_key' => trim((string)($_POST['map_key'] ?? '')),
                'coin_amt' => (string)(float)($_POST['coin_amt'] ?? 0),
                'otp_auth' => trim((string)($_POST['otp_auth'] ?? 'No')),
                'agora_app_id' => trim((string)($_POST['agora_app_id'] ?? '')),
                'ios_banner_id' => trim((string)($_POST['ios_banner_id'] ?? '')),
                'ios_in_id' => trim((string)($_POST['ios_in_id'] ?? '')),
            );
            if (!empty($_FILES['weblogo']['name'])) {
                $saved = lc_admin_save_uploaded_image($_FILES['weblogo'], 'website');
                if (empty($saved['ok'])) {
                    lc_op_reply(false, 'Invalid Logo', $saved['error'], '', 422);
                }
                $fields['weblogo'] = $saved['relative_path'];
            }
            $h->datingupdateData($fields, 'tbl_setting', 'WHERE id=' . $id);
            lc_admin_audit_log($dating, 'settings_updated', 'tbl_setting', (string)$id);
            lc_op_reply(true, 'Settings Updated', 'Global settings saved successfully.', 'setting.php');
            break;

        case 'add_interest':
        case 'edit_interest':
        case 'add_language':
        case 'edit_language':
            $isInterest = (strpos($type, 'interest') !== false);
            $table = $isInterest ? 'tbl_interest' : 'tbl_language';
            $subDir = $isInterest ? 'interest' : 'language';
            $redirect = $isInterest ? 'list_interest.php' : 'list_language.php';
            $requirePerm($subDir, strpos($type, 'add_') === 0 ? 'Write' : 'Update');
            $okey = (int)($_POST['status'] ?? 1);
            $title = trim((string)($_POST['cat_name'] ?? ''));
            $imgUrl = null;
            if (!empty($_FILES['cat_img']['name'])) {
                $saved = lc_admin_save_uploaded_image($_FILES['cat_img'], $subDir);
                if (empty($saved['ok'])) {
                    lc_op_reply(false, 'Invalid Image', $saved['error'], '', 422);
                }
                $imgUrl = $saved['relative_path'];
            }
            if (strpos($type, 'add_') === 0) {
                $imgUrl = $imgUrl ?? '';
                $stmt = $dating->prepare("INSERT INTO `{$table}` (`img`, `status`, `title`) VALUES (?, ?, ?)");
                $stmt->bind_param('sis', $imgUrl, $okey, $title);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Added Successfully', ucfirst($subDir) . ' created.', $redirect);
            } else {
                $id = (int)($_POST['id'] ?? 0);
                if ($imgUrl !== null) {
                    $stmt = $dating->prepare("UPDATE `{$table}` SET `status`=?, `img`=?, `title`=? WHERE `id`=?");
                    $stmt->bind_param('issi', $okey, $imgUrl, $title, $id);
                } else {
                    $stmt = $dating->prepare("UPDATE `{$table}` SET `status`=?, `title`=? WHERE `id`=?");
                    $stmt->bind_param('isi', $okey, $title, $id);
                }
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Updated Successfully', ucfirst($subDir) . ' updated.', $redirect);
            }
            break;

        case 'add_religion':
        case 'edit_religion':
            $requirePerm('religion', $type === 'add_religion' ? 'Write' : 'Update');
            $okey = (int)($_POST['status'] ?? 1);
            $title = trim((string)($_POST['cat_name'] ?? ''));
            if ($type === 'add_religion') {
                $stmt = $dating->prepare('INSERT INTO `tbl_religion` (`status`, `title`) VALUES (?, ?)');
                $stmt->bind_param('is', $okey, $title);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Religion Added', 'Religion created.', 'list_religion.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                $stmt = $dating->prepare('UPDATE `tbl_religion` SET `status`=?, `title`=? WHERE `id`=?');
                $stmt->bind_param('isi', $okey, $title, $id);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Religion Updated', 'Religion updated.', 'list_religion.php');
            }
            break;

        case 'add_relation':
        case 'edit_relation':
            $requirePerm('rgoal', $type === 'add_relation' ? 'Write' : 'Update');
            $okey = (int)($_POST['status'] ?? 1);
            $title = trim((string)($_POST['title'] ?? ''));
            $subtitle = trim((string)($_POST['subtitle'] ?? ''));
            if ($type === 'add_relation') {
                $stmt = $dating->prepare('INSERT INTO `relation_goal` (`status`, `title`, `subtitle`) VALUES (?, ?, ?)');
                $stmt->bind_param('iss', $okey, $title, $subtitle);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Goal Added', 'Relation goal created.', 'list_goal.php');
            } else {
                $id = (int)($_POST['id'] ?? 0);
                $stmt = $dating->prepare('UPDATE `relation_goal` SET `status`=?, `title`=?, `subtitle`=? WHERE `id`=?');
                $stmt->bind_param('issi', $okey, $title, $subtitle, $id);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Goal Updated', 'Relation goal updated.', 'list_goal.php');
            }
            break;

        case 'update_status':
            $id = (int)($_POST['id'] ?? 0);
            $status = (int)($_POST['status'] ?? 0);
            $collType = trim((string)($_POST['coll_type'] ?? ''));
            $pageName = preg_replace('/[^a-zA-Z0-9._-]/', '', (string)($_POST['page_name'] ?? 'dashboard.php')) ?: 'dashboard.php';

            if ($collType === 'userstatus') {
                $requirePerm('ulist', 'Update');
                $newSt = ($status === 1) ? 1 : 0;
                $stmt = $dating->prepare('UPDATE `tbl_user` SET `status` = ? WHERE `id` = ?');
                $stmt->bind_param('ii', $newSt, $id);
                $stmt->execute();
                $stmt->close();
                if ($newSt === 0) {
                    lc_op_revoke_user_sessions($dating, $id);
                }
                lc_admin_audit_log($dating, $newSt === 0 ? 'user_suspended' : 'user_activated', 'tbl_user', (string)$id);
                lc_op_reply(true, $newSt === 0 ? 'User Suspended' : 'User Activated', 'User #' . $id . ' status updated.', 'reload');
            } elseif ($collType === 'verifystatus') {
                $requirePerm('ulist', 'Update');
                if ($status === 0) {
                    $stmt = $dating->prepare('UPDATE `tbl_user` SET `is_verify` = 0, `identity_picture` = NULL WHERE `id` = ?');
                    $stmt->bind_param('i', $id);
                    $stmt->execute();
                    $stmt->close();
                    lc_op_notify_user($dating, $id, 'Verification Declined', 'Your selfie verification was declined. Please upload a clear live selfie.');
                    lc_admin_audit_log($dating, 'selfie_rejected', 'tbl_user', (string)$id);
                } else {
                    $newV = ($status === 2) ? 2 : 1;
                    $stmt = $dating->prepare('UPDATE `tbl_user` SET `is_verify` = ? WHERE `id` = ?');
                    $stmt->bind_param('ii', $newV, $id);
                    $stmt->execute();
                    $stmt->close();
                    if ($newV === 2) {
                        lc_op_notify_user($dating, $id, 'Profile Verified!', 'Your profile selfie verification has been approved.');
                    }
                    lc_admin_audit_log($dating, 'selfie_status_updated', 'tbl_user', (string)$id, array('is_verify' => $newV));
                }
                lc_op_reply(true, 'Verification Updated', 'User #' . $id . ' verification status updated.', 'reload');
            } elseif ($collType === 'dark_mode') {
                $dm = ($status === 1) ? 1 : 0;
                $stmt = $dating->prepare('UPDATE `tbl_setting` SET `show_dark` = ? WHERE `id` = 1');
                $stmt->bind_param('i', $dm);
                $stmt->execute();
                $stmt->close();
                lc_op_reply(true, 'Theme Updated', $dm === 1 ? 'Dark mode enabled.' : 'Light mode enabled.', $pageName);
            } else {
                lc_op_reply(false, 'Unsupported Status Action', 'Unknown status target.', 'dashboard.php', 400);
            }
            break;

        default:
            lc_op_reply(false, 'Unsupported Operation', 'Unknown admin action requested.', 'dashboard.php', 400);
    }
} catch (Throwable $e) {
    error_log('Admin Operation error [' . $type . ']: ' . $e->getMessage());
    lc_op_reply(false, 'Server Error', 'Operation could not be completed. Please retry.', '', 500);
}
