<?php
/**
 * Razorpay Server-Side Helper for LoveCloud PWA
 *
 * - Reads public Key ID from tbl_payment_list (id = 1) or env RAZORPAY_KEY_ID.
 * - Reads private Key Secret strictly server-side from tbl_setting.razorpay_key_secret
 *   or env RAZORPAY_KEY_SECRET (never returned by any public API).
 * - Creates official Razorpay Orders via https://api.razorpay.com/v1/orders.
 * - Verifies HMAC-SHA256 payment & webhook signatures in constant time.
 * - Tracks orders in tbl_razorpay_orders for strict idempotency.
 */

if (!function_exists('lc_razorpay_credentials')) {
    function lc_razorpay_credentials(mysqli $dating): array
    {
        $keyId = '';
        $keySecret = '';
        $webhookSecret = '';

        $res = $dating->query("SELECT attributes FROM tbl_payment_list WHERE id = 1 LIMIT 1");
        if ($res && ($row = $res->fetch_assoc())) {
            $raw = trim((string)($row['attributes'] ?? ''));
            if ($raw !== '' && strpos($raw, ',') !== false) {
                $parts = array_map('trim', explode(',', $raw));
                $keyId = $parts[0] ?? '';
                if (!empty($parts[1])) {
                    $keySecret = $parts[1];
                }
            } elseif ($raw !== '' && $raw !== 'rzp_key') {
                $keyId = $raw;
            }
        }

        // Prefer dedicated server-side column in tbl_setting for secret (not exposed by paymentgateway.php)
        $colCheck = $dating->query("SHOW COLUMNS FROM tbl_setting LIKE 'razorpay_key_secret'");
        if ($colCheck && $colCheck->num_rows > 0) {
            $sRes = $dating->query("SELECT razorpay_key_secret FROM tbl_setting LIMIT 1");
            if ($sRes && ($sRow = $sRes->fetch_assoc())) {
                $dbSecret = trim((string)($sRow['razorpay_key_secret'] ?? ''));
                if ($dbSecret !== '') {
                    $keySecret = $dbSecret;
                }
            }
        }

        $whCheck = $dating->query("SHOW COLUMNS FROM tbl_setting LIKE 'razorpay_webhook_secret'");
        if ($whCheck && $whCheck->num_rows > 0) {
            $wRes = $dating->query("SELECT razorpay_webhook_secret FROM tbl_setting LIMIT 1");
            if ($wRes && ($wRow = $wRes->fetch_assoc())) {
                $webhookSecret = trim((string)($wRow['razorpay_webhook_secret'] ?? ''));
            }
        }

        if ($keyId === '') {
            $keyId = trim((string)(getenv('RAZORPAY_KEY_ID') ?: ''));
        }
        if ($keySecret === '') {
            $keySecret = trim((string)(getenv('RAZORPAY_KEY_SECRET') ?: ''));
        }
        if ($webhookSecret === '') {
            $webhookSecret = trim((string)(getenv('RAZORPAY_WEBHOOK_SECRET') ?: ''));
        }

        return [
            'key_id' => $keyId,
            'key_secret' => $keySecret,
            'webhook_secret' => $webhookSecret,
            'mode' => (strpos($keyId, 'rzp_live_') === 0) ? 'live' : 'test',
        ];
    }
}

if (!function_exists('lc_razorpay_currency')) {
    function lc_razorpay_currency(array $set): string
    {
        $raw = strtoupper(trim((string)($set['currency'] ?? 'INR')));
        if ($raw === '₹' || $raw === 'RS' || $raw === 'RS.' || $raw === 'INR' || $raw === '') {
            return 'INR';
        }
        if ($raw === '$' || $raw === 'USD') {
            return 'USD';
        }
        if ($raw === '€' || $raw === 'EUR') {
            return 'EUR';
        }
        if ($raw === '£' || $raw === 'GBP') {
            return 'GBP';
        }
        return preg_match('/^[A-Z]{3}$/', $raw) ? $raw : 'INR';
    }
}

if (!function_exists('lc_razorpay_ensure_table')) {
    function lc_razorpay_ensure_table(mysqli $dating): void
    {
        $sql = "CREATE TABLE IF NOT EXISTS `tbl_razorpay_orders` (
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
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4";
        $dating->query($sql);
    }
}

if (!function_exists('lc_razorpay_create_order')) {
    function lc_razorpay_create_order(
        string $keyId,
        string $keySecret,
        int $amountPaise,
        string $currency,
        string $receipt,
        array $notes = []
    ): array {
        $payload = [
            'amount' => $amountPaise,
            'currency' => $currency,
            'receipt' => substr($receipt, 0, 40),
            'payment_capture' => 1,
        ];
        if (!empty($notes)) {
            $payload['notes'] = $notes;
        }

        $ch = curl_init('https://api.razorpay.com/v1/orders');
        curl_setopt_array($ch, [
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_POST => true,
            CURLOPT_USERPWD => $keyId . ':' . $keySecret,
            CURLOPT_HTTPHEADER => ['Content-Type: application/json'],
            CURLOPT_POSTFIELDS => json_encode($payload),
            CURLOPT_TIMEOUT => 20,
            CURLOPT_CONNECTTIMEOUT => 10,
        ]);
        $raw = curl_exec($ch);
        $httpCode = (int)curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErr = curl_error($ch);
        curl_close($ch);

        if ($raw === false || $curlErr !== '') {
            return [
                'ok' => false,
                'http_code' => $httpCode,
                'error' => 'Network error contacting Razorpay: ' . $curlErr,
            ];
        }

        $decoded = json_decode($raw, true);
        if ($httpCode >= 200 && $httpCode < 300 && is_array($decoded) && !empty($decoded['id'])) {
            return [
                'ok' => true,
                'http_code' => $httpCode,
                'order' => $decoded,
            ];
        }

        $errMsg = 'Razorpay order creation failed.';
        if (is_array($decoded) && isset($decoded['error']['description'])) {
            $errMsg = (string)$decoded['error']['description'];
        }
        return [
            'ok' => false,
            'http_code' => $httpCode,
            'error' => $errMsg,
            'raw' => $decoded,
        ];
    }
}

if (!function_exists('lc_razorpay_verify_signature')) {
    function lc_razorpay_verify_signature(
        string $orderId,
        string $paymentId,
        string $signature,
        string $keySecret
    ): bool {
        if ($orderId === '' || $paymentId === '' || $signature === '' || $keySecret === '') {
            return false;
        }
        $expected = hash_hmac('sha256', $orderId . '|' . $paymentId, $keySecret);
        return hash_equals($expected, $signature);
    }
}

if (!function_exists('lc_razorpay_fulfill_order')) {
    /**
     * Atomically fulfills a verified Razorpay order (`plan`, `wallet`, or `package`).
     * Safe against duplicate/concurrent calls thanks to conditional UPDATE on `status = 'created'`.
     */
    function lc_razorpay_fulfill_order(
        mysqli $dating,
        array $set,
        array $orderRow,
        string $paymentId,
        string $signature
    ): array {
        $orderId = (string)$orderRow['order_id'];
        $uid = (int)$orderRow['uid'];
        $purpose = (string)$orderRow['purpose'];
        $refId = (int)$orderRow['reference_id'];
        $amountDisplay = (float)$orderRow['amount_display'];
        $walletUsed = (float)$orderRow['wallet_used'];

        // Claim order atomically so double-callbacks or webhook + client race never double-credit
        $stmt = $dating->prepare(
            "UPDATE tbl_razorpay_orders SET status = 'paid', payment_id = ?, signature = ?, paid_at = NOW() WHERE order_id = ? AND status = 'created'"
        );
        $stmt->bind_param('sss', $paymentId, $signature, $orderId);
        $stmt->execute();
        $claimed = $stmt->affected_rows;
        $stmt->close();

        if ($claimed === 0) {
            // Already fulfilled previously — return current user state idempotently
            $uRes = $dating->query("SELECT wallet, coin, plan_id, is_subscribe FROM tbl_user WHERE id = " . $uid . " LIMIT 1");
            $uRow = $uRes ? $uRes->fetch_assoc() : [];
            return [
                'ok' => true,
                'already_fulfilled' => true,
                'purpose' => $purpose,
                'message' => 'Payment already verified and applied.',
                'wallet' => $uRow['wallet'] ?? '0',
                'coin' => $uRow['coin'] ?? '0',
            ];
        }

        $h = new Gomeet($dating);
        $datetime = date('Y-m-d H:i:s');
        $today = date('Y-m-d');

        if ($purpose === 'plan') {
            $planRes = $dating->query("SELECT * FROM tbl_plan WHERE id = " . $refId . " LIMIT 1");
            $plan = $planRes ? $planRes->fetch_assoc() : null;
            if (!$plan) {
                return ['ok' => false, 'message' => 'Plan not found for fulfillment.'];
            }
            $dayLimit = (int)($plan['day_limit'] ?? 30);
            $tillDate = date('Y-m-d', strtotime('+ ' . $dayLimit . ' day'));
            $planTitle = (string)($plan['title'] ?? 'Premium');
            $planAmt = (string)($plan['amt'] ?? $amountDisplay);
            $planDesc = (string)($plan['description'] ?? '');

            $notifTitle = 'Plan Purchased Successfully';
            $notifDesc = $planTitle . ' Plan active from ' . $today . ' to ' . $tillDate . '. Payment Gateway: Razorpay. Transaction Id: ' . $paymentId;
            $h->datinginsertdata_Api(
                ['uid', 'datetime', 'title', 'description'],
                [(string)$uid, $datetime, $notifTitle, $notifDesc],
                'tbl_notification'
            );

            $historyId = $h->datinginsertdata_Api_Id(
                [
                    'uid', 'plan_id', 'p_name', 't_date', 'amount', 'day',
                    'plan_title', 'plan_description', 'expire_date', 'start_date',
                    'trans_id', 'p_method_id',
                ],
                [
                    (string)$uid, (string)$refId, 'Razorpay', $datetime, $planAmt, (string)$dayLimit,
                    $planTitle, $planDesc, $tillDate, $today,
                    $paymentId, '1',
                ],
                'plan_purchase_history'
            );

            $h->datingupdateData_Api(
                [
                    'plan_start_date' => $today,
                    'plan_end_date' => $tillDate,
                    'plan_id' => (string)$refId,
                    'is_subscribe' => '1',
                    'history_id' => (string)$historyId,
                ],
                'tbl_user',
                'where id=' . $uid
            );

            return [
                'ok' => true,
                'already_fulfilled' => false,
                'purpose' => 'plan',
                'plan_id' => (string)$refId,
                'plan_title' => $planTitle,
                'expire_date' => $tillDate,
                'transaction_id' => $paymentId,
                'message' => 'Plan Purchase Successfully!',
            ];
        }

        if ($purpose === 'wallet') {
            $uRes = $dating->query("SELECT wallet FROM tbl_user WHERE id = " . $uid . " LIMIT 1");
            $uRow = $uRes ? $uRes->fetch_assoc() : null;
            if (!$uRow) {
                return ['ok' => false, 'message' => 'User account not found.'];
            }
            $newWallet = round(((float)$uRow['wallet']) + $amountDisplay, 2);
            $h->datingupdateData_Api(['wallet' => (string)$newWallet], 'tbl_user', 'where id=' . $uid);
            $h->datinginsertdata_Api(
                ['uid', 'message', 'status', 'amt', 'tdate'],
                [(string)$uid, 'Wallet Top-Up via Razorpay (' . $paymentId . ')', 'Credit', (string)$amountDisplay, $today],
                'wallet_report'
            );

            return [
                'ok' => true,
                'already_fulfilled' => false,
                'purpose' => 'wallet',
                'wallet' => (string)$newWallet,
                'transaction_id' => $paymentId,
                'message' => 'Wallet updated successfully!',
            ];
        }

        if ($purpose === 'package') {
            $pkgRes = $dating->query("SELECT * FROM tbl_package WHERE id = " . $refId . " LIMIT 1");
            $pkg = $pkgRes ? $pkgRes->fetch_assoc() : null;
            if (!$pkg) {
                return ['ok' => false, 'message' => 'Coin package not found.'];
            }
            $coinsToAdd = (int)($pkg['coin'] ?? 0);
            $uRes = $dating->query("SELECT wallet, coin FROM tbl_user WHERE id = " . $uid . " LIMIT 1");
            $uRow = $uRes ? $uRes->fetch_assoc() : null;
            if (!$uRow) {
                return ['ok' => false, 'message' => 'User account not found.'];
            }

            $newCoins = ((int)$uRow['coin']) + $coinsToAdd;
            $updateFields = ['coin' => (string)$newCoins];
            $newWallet = (float)$uRow['wallet'];

            if ($walletUsed > 0) {
                $newWallet = max(0.0, round($newWallet - $walletUsed, 2));
                $updateFields['wallet'] = (string)$newWallet;
                $h->datinginsertdata_Api(
                    ['uid', 'message', 'status', 'amt', 'tdate'],
                    [(string)$uid, 'Wallet Used in Coin Package Purchase', 'Debit', (string)$walletUsed, $today],
                    'wallet_report'
                );
            }

            $h->datingupdateData_Api($updateFields, 'tbl_user', 'where id=' . $uid);
            $h->datinginsertdata_Api(
                ['uid', 'message', 'status', 'amt', 'tdate'],
                [(string)$uid, 'Coin Balance Added via Razorpay (' . $paymentId . ')', 'Credit', (string)$coinsToAdd, $today],
                'coin_report'
            );

            return [
                'ok' => true,
                'already_fulfilled' => false,
                'purpose' => 'package',
                'coin' => (string)$newCoins,
                'wallet' => (string)$newWallet,
                'coins_added' => $coinsToAdd,
                'transaction_id' => $paymentId,
                'message' => 'Package Purchase Successfully!',
            ];
        }

        return ['ok' => false, 'message' => 'Unsupported payment purpose.'];
    }
}
