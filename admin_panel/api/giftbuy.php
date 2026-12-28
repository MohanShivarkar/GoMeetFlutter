<?php
/**
 * Gift Transfer Endpoint — Hardened with prepared statements, positive coin
 * validation, bidirectional block check, and deadlock-safe transactional lock.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/PushNotifier.php';

header('Content-Type: application/json; charset=utf-8');

$data = lc_request_json();
$senderId = (int)lc_require_authenticated_uid($dating, $data['sender_id'] ?? null);
$receiverId = isset($data['receiver_id']) && is_numeric($data['receiver_id']) ? (int)$data['receiver_id'] : 0;
$requestedCoin = isset($data['coin']) && is_numeric($data['coin']) ? (int)$data['coin'] : -1;
$rawGiftImg = trim((string)($data['gift_img'] ?? ''));

if ($receiverId <= 0 || $rawGiftImg === '' || $requestedCoin < 0) {
    lc_json_response(400, false, 'Valid receiver_id, gift_img, and non-negative coin amount are required.');
}

if ($receiverId === $senderId) {
    lc_json_response(422, false, 'You cannot send a gift to yourself.');
}

if (lc_is_blocked_between($dating, $senderId, $receiverId)) {
    lc_json_response(403, false, 'You cannot send gifts to this user.');
}

$giftImages = array_values(array_filter(array_map('trim', explode(',', $rawGiftImg))));
if (empty($giftImages) || count($giftImages) > 20) {
    lc_json_response(422, false, 'Please select between 1 and 20 gifts.');
}

// Compute authoritative coin total from tbl_gift when all selected gift images match catalog
$computedCoin = 0;
$catalogMatchedAll = true;
foreach ($giftImages as $img) {
    $giftRow = lc_row(
        $dating,
        'SELECT price FROM tbl_gift WHERE img = ? AND status = 1 LIMIT 1',
        's',
        array($img)
    );
    if ($giftRow !== null) {
        $computedCoin += max(0, (int)$giftRow['price']);
    } else {
        $catalogMatchedAll = false;
    }
}
$coin = $catalogMatchedAll ? $computedCoin : $requestedCoin;
if ($coin < 0) {
    lc_json_response(422, false, 'Invalid gift coin amount.');
}

$today = gmdate('Y-m-d');
$firstLockId = min($senderId, $receiverId);
$secondLockId = max($senderId, $receiverId);

$dating->begin_transaction();
try {
    $lockStmt = $dating->prepare('SELECT id, name, coin FROM tbl_user WHERE id IN (?, ?) AND status = 1 ORDER BY id ASC FOR UPDATE');
    $lockStmt->bind_param('ii', $firstLockId, $secondLockId);
    $lockStmt->execute();
    $rows = $lockStmt->get_result()->fetch_all(MYSQLI_ASSOC);
    $lockStmt->close();

    $byId = array();
    foreach ($rows as $r) {
        $byId[(int)$r['id']] = $r;
    }

    if (!isset($byId[$senderId]) || !isset($byId[$receiverId])) {
        $dating->rollback();
        lc_json_response(404, false, 'Sender or recipient account not found.');
    }

    $senderCoins = (int)$byId[$senderId]['coin'];
    $receiverCoins = (int)$byId[$receiverId]['coin'];

    if ($senderCoins < $coin) {
        $dating->rollback();
        lc_json_response(200, false, 'Insufficient coin balance. Please top up your coins.', array(
            'coin' => (string)$senderCoins,
        ));
    }

    $giftIns = $dating->prepare('INSERT INTO gift_collect (sender_id, receiver_id, gift_img) VALUES (?, ?, ?)');
    foreach ($giftImages as $img) {
        $safeImg = substr($img, 0, 255);
        $giftIns->bind_param('iis', $senderId, $receiverId, $safeImg);
        $giftIns->execute();
    }
    $giftIns->close();

    $newSenderCoins = $senderCoins - $coin;
    $newReceiverCoins = $receiverCoins + $coin;

    if ($coin > 0) {
        $u1 = lc_statement($dating, 'UPDATE tbl_user SET coin = ? WHERE id = ?', 'ii', array($newSenderCoins, $senderId));
        $u1->close();
        $u2 = lc_statement($dating, 'UPDATE tbl_user SET coin = ? WHERE id = ?', 'ii', array($newReceiverCoins, $receiverId));
        $u2->close();

        $c1 = lc_statement(
            $dating,
            'INSERT INTO coin_report (uid, message, status, amt, tdate) VALUES (?, ?, ?, ?, ?)',
            'issis',
            array($receiverId, 'Gift Coin Balance Added!!', 'Credit', $coin, $today)
        );
        $c1->close();

        $c2 = lc_statement(
            $dating,
            'INSERT INTO coin_report (uid, message, status, amt, tdate) VALUES (?, ?, ?, ?, ?)',
            'issis',
            array($senderId, 'Gift Coin Transfer Successfully!!', 'Debit', $coin, $today)
        );
        $c2->close();
    }

    $dating->commit();

    $senderName = trim((string)($byId[$senderId]['name'] ?? 'Someone'));
    try {
        lc_send_fcm_push(
            $dating,
            $receiverId,
            'New Gift Received!',
            $senderName . ' sent you a gift!',
            array('type' => 'message', 'id' => (string)$senderId, 'name' => $senderName),
            true
        );
    } catch (Throwable $ignore) {}

    lc_json_response(200, true, 'Gift Transfer Successfully!!', array(
        'coin' => (string)$newSenderCoins,
    ));
} catch (Throwable $e) {
    $dating->rollback();
    error_log('giftbuy.php error: ' . $e->getMessage());
    lc_json_response(500, false, 'Unable to send gift right now.');
}
