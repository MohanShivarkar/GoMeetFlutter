<?php
/**
 * Razorpay Server-to-Server Webhook Endpoint (`POST /api/razorpay_webhook.php`)
 *
 * Security controls:
 * - Raw body HMAC-SHA256 verification using dedicated `razorpay_webhook_secret`.
 * - Event freshness / timestamp validation (rejects replays outside 300s window).
 * - Deduplication via `tbl_razorpay_webhook_events` (`X-Razorpay-Event-Id`).
 * - Strict server-side verification of payment status, amount (paise), and currency
 *   against `tbl_razorpay_orders` before idempotent fulfillment.
 */
require_once dirname(dirname(__FILE__)) . '/inc/RazorpayHelper.php';

if (realpath(__FILE__) === realpath($_SERVER['SCRIPT_FILENAME'] ?? '')) {
    require dirname(dirname(__FILE__)) . '/inc/Connection.php';
    require dirname(dirname(__FILE__)) . '/inc/Gomeet.php';
    header('Content-Type: application/json; charset=utf-8');
}

/**
 * Pure testable webhook validator & processor so automated tests can exercise
 * every security edge case locally without touching production.
 */
function lc_process_razorpay_webhook(
    ?mysqli $dating,
    array $set,
    string $rawBody,
    string $sigHeader,
    string $eventIdHeader,
    string $webhookSecret,
    ?int $nowTs = null
): array {
    $now = $nowTs ?? time();

    if ($webhookSecret === '') {
        return ['http_code' => 503, 'body' => ['ok' => false, 'code' => 'WEBHOOK_SECRET_NOT_CONFIGURED', 'error' => 'Webhook secret is not configured.']];
    }
    if ($sigHeader === '') {
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'MISSING_SIGNATURE', 'error' => 'Missing X-Razorpay-Signature header.']];
    }
    if ($rawBody === '') {
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'EMPTY_BODY', 'error' => 'Empty webhook payload.']];
    }

    $expected = hash_hmac('sha256', $rawBody, $webhookSecret);
    if (!hash_equals($expected, $sigHeader)) {
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'INVALID_SIGNATURE', 'error' => 'Invalid webhook signature.']];
    }

    $event = json_decode($rawBody, true);
    if (!is_array($event)) {
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'MALFORMED_JSON', 'error' => 'Malformed JSON payload.']];
    }

    // Timestamp / replay window validation (5-minute tolerance, max 60s future clock skew)
    if (isset($event['created_at']) && is_numeric($event['created_at'])) {
        $createdAt = (int)$event['created_at'];
        if (($now - $createdAt) > 300 || ($createdAt - $now) > 60) {
            return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'STALE_EVENT', 'error' => 'Webhook timestamp outside acceptable replay window.']];
        }
    }

    $eventName = (string)($event['event'] ?? '');
    $isCaptureEvent = ($eventName === 'payment.captured' || $eventName === 'order.paid');
    $isReversalEvent = in_array($eventName, ['refund.processed', 'payment.refunded', 'payment.dispute.created'], true);

    if (!$isCaptureEvent && !$isReversalEvent) {
        return ['http_code' => 200, 'body' => ['ok' => true, 'ignored' => $eventName]];
    }

    if ($isReversalEvent) {
        lc_razorpay_ensure_table($dating);
        $dating->query("CREATE TABLE IF NOT EXISTS `tbl_razorpay_webhook_events` (
            `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
            `event_id` VARCHAR(128) NOT NULL,
            `event_type` VARCHAR(64) NOT NULL,
            `order_id` VARCHAR(64) NOT NULL DEFAULT '',
            `payment_id` VARCHAR(64) NOT NULL DEFAULT '',
            `received_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `uniq_rzp_event_id` (`event_id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

        $refundEntity = $event['payload']['refund']['entity'] ?? null;
        $paymentEntity = $event['payload']['payment']['entity'] ?? null;
        $disputeEntity = $event['payload']['dispute']['entity'] ?? null;

        $paymentId = '';
        $orderId = '';
        if (is_array($refundEntity)) {
            $paymentId = trim((string)($refundEntity['payment_id'] ?? ''));
        }
        if ($paymentId === '' && is_array($disputeEntity)) {
            $paymentId = trim((string)($disputeEntity['payment_id'] ?? ''));
        }
        if (is_array($paymentEntity)) {
            if ($paymentId === '') {
                $paymentId = trim((string)($paymentEntity['id'] ?? ''));
            }
            $orderId = trim((string)($paymentEntity['order_id'] ?? ''));
        }

        if ($paymentId === '' && $orderId === '') {
            return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'MISSING_IDS', 'error' => 'Missing payment_id or order_id for reversal event.']];
        }

        $dedupeId = trim($eventIdHeader) !== ''
            ? substr(trim($eventIdHeader), 0, 128)
            : 'hash:' . hash('sha256', $eventName . '|' . $orderId . '|' . $paymentId);

        $dedupeStmt = $dating->prepare(
            'INSERT IGNORE INTO tbl_razorpay_webhook_events (event_id, event_type, order_id, payment_id) VALUES (?, ?, ?, ?)'
        );
        $dedupeStmt->bind_param('ssss', $dedupeId, $eventName, $orderId, $paymentId);
        $dedupeStmt->execute();
        $isNewEvent = ($dedupeStmt->affected_rows === 1);
        $dedupeStmt->close();

        if (!$isNewEvent) {
            return ['http_code' => 200, 'body' => ['ok' => true, 'duplicate_event' => true, 'payment_id' => $paymentId]];
        }

        $orderRow = null;
        if ($paymentId !== '') {
            $stmt = $dating->prepare('SELECT * FROM tbl_razorpay_orders WHERE payment_id = ? LIMIT 1');
            $stmt->bind_param('s', $paymentId);
            $stmt->execute();
            $orderRow = $stmt->get_result()->fetch_assoc();
            $stmt->close();
        }
        if (!$orderRow && $orderId !== '') {
            $stmt = $dating->prepare('SELECT * FROM tbl_razorpay_orders WHERE order_id = ? LIMIT 1');
            $stmt->bind_param('s', $orderId);
            $stmt->execute();
            $orderRow = $stmt->get_result()->fetch_assoc();
            $stmt->close();
        }

        if (!$orderRow) {
            return ['http_code' => 200, 'body' => ['ok' => true, 'ignored' => 'unknown_order']];
        }

        $rev = lc_razorpay_reverse_order($dating, $orderRow, $eventName, $dedupeId);
        return ['http_code' => !empty($rev['ok']) ? 200 : 500, 'body' => $rev];
    }

    $paymentEntity = $event['payload']['payment']['entity'] ?? null;
    if (!is_array($paymentEntity)) {
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'MISSING_PAYMENT_ENTITY', 'error' => 'Missing payment entity in payload.']];
    }

    $orderId = trim((string)($paymentEntity['order_id'] ?? ''));
    $paymentId = trim((string)($paymentEntity['id'] ?? ''));
    $paymentStatus = strtolower(trim((string)($paymentEntity['status'] ?? '')));
    $paidAmountPaise = isset($paymentEntity['amount']) && is_numeric($paymentEntity['amount']) ? (int)$paymentEntity['amount'] : -1;
    $paidCurrency = strtoupper(trim((string)($paymentEntity['currency'] ?? '')));

    if ($orderId === '' || $paymentId === '') {
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'MISSING_IDS', 'error' => 'Missing order_id or payment_id.']];
    }

    if ($paymentStatus !== 'captured') {
        return ['http_code' => 200, 'body' => ['ok' => true, 'ignored' => 'non_captured_status:' . $paymentStatus]];
    }

    lc_razorpay_ensure_table($dating);
    $dating->query("CREATE TABLE IF NOT EXISTS `tbl_razorpay_webhook_events` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `event_id` VARCHAR(128) NOT NULL,
        `event_type` VARCHAR(64) NOT NULL,
        `order_id` VARCHAR(64) NOT NULL DEFAULT '',
        `payment_id` VARCHAR(64) NOT NULL DEFAULT '',
        `received_at` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uniq_rzp_event_id` (`event_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4");

    // Deduplicate by X-Razorpay-Event-Id when provided (or deterministic hash fallback)
    $dedupeId = trim($eventIdHeader) !== ''
        ? substr(trim($eventIdHeader), 0, 128)
        : 'hash:' . hash('sha256', $eventName . '|' . $orderId . '|' . $paymentId);

    $dedupeStmt = $dating->prepare(
        'INSERT IGNORE INTO tbl_razorpay_webhook_events (event_id, event_type, order_id, payment_id) VALUES (?, ?, ?, ?)'
    );
    $dedupeStmt->bind_param('ssss', $dedupeId, $eventName, $orderId, $paymentId);
    $dedupeStmt->execute();
    $isNewEvent = ($dedupeStmt->affected_rows === 1);
    $dedupeStmt->close();

    if (!$isNewEvent) {
        return ['http_code' => 200, 'body' => ['ok' => true, 'duplicate_event' => true, 'order_id' => $orderId]];
    }

    $stmt = $dating->prepare('SELECT * FROM tbl_razorpay_orders WHERE order_id = ? LIMIT 1');
    $stmt->bind_param('s', $orderId);
    $stmt->execute();
    $orderRow = $stmt->get_result()->fetch_assoc();
    $stmt->close();

    if (!$orderRow) {
        return ['http_code' => 200, 'body' => ['ok' => true, 'ignored' => 'unknown_order']];
    }

    // Strict amount & currency validation against server-created order
    $expectedPaise = (int)$orderRow['amount_paise'];
    $expectedCurrency = strtoupper(trim((string)($orderRow['currency'] ?? 'INR')));

    if ($paidAmountPaise !== $expectedPaise) {
        error_log("Razorpay webhook amount mismatch for order {$orderId}: expected {$expectedPaise}, got {$paidAmountPaise}");
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'AMOUNT_MISMATCH', 'error' => 'Captured amount does not match order amount.']];
    }
    if ($paidCurrency !== $expectedCurrency) {
        error_log("Razorpay webhook currency mismatch for order {$orderId}: expected {$expectedCurrency}, got {$paidCurrency}");
        return ['http_code' => 400, 'body' => ['ok' => false, 'code' => 'CURRENCY_MISMATCH', 'error' => 'Captured currency does not match order currency.']];
    }

    $res = lc_razorpay_fulfill_order($dating, $set, $orderRow, $paymentId, 'webhook:' . substr($sigHeader, 0, 64));
    return ['http_code' => !empty($res['ok']) ? 200 : 500, 'body' => $res];
}

// Execute HTTP handler only when invoked directly (not when required by unit tests)
if (realpath(__FILE__) === realpath($_SERVER['SCRIPT_FILENAME'] ?? '')) {
    $rawBody = (string)file_get_contents('php://input');
    $sigHeader = (string)($_SERVER['HTTP_X_RAZORPAY_SIGNATURE'] ?? '');
    $eventIdHeader = (string)($_SERVER['HTTP_X_RAZORPAY_EVENT_ID'] ?? '');

    $creds = lc_razorpay_credentials($dating);
    $secret = $creds['webhook_secret'];
    if ($secret === '' && getenv('LOVECLOUD_ALLOW_WEBHOOK_KEY_SECRET') === '1') {
        $secret = $creds['key_secret'];
    }

    $outcome = lc_process_razorpay_webhook($dating, $set, $rawBody, $sigHeader, $eventIdHeader, $secret);
    http_response_code($outcome['http_code']);
    echo json_encode($outcome['body']);
}
