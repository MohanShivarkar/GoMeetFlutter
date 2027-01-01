<?php
/**
 * Public Payment Gateway Catalog Endpoint (`GET /api/paymentgateway.php`)
 *
 * Security hardening:
 * - Selects explicit non-secret columns only.
 * - Strips gateway secret keys from `attributes` — only returns a validated
 *   public Razorpay Key ID (`rzp_test_*` / `rzp_live_*`) for Razorpay rows;
 *   returns empty `attributes` for all other gateways.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: public, max-age=60');

try {
    $sel = $dating->query(
        'SELECT id, title, img, subtitle, attributes, status, p_show FROM tbl_payment_list WHERE status = 1 ORDER BY id ASC'
    );
    $gateways = array();
    if ($sel) {
        while ($row = $sel->fetch_assoc()) {
            $title = (string)($row['title'] ?? '');
            $safeAttributes = '';
            if (stripos($title, 'razorpay') !== false) {
                $parts = array_map('trim', explode(',', (string)($row['attributes'] ?? '')));
                $candidateKeyId = $parts[0] ?? '';
                if (preg_match('/^rzp_(test|live)_[A-Za-z0-9]+$/', $candidateKeyId) === 1) {
                    $safeAttributes = $candidateKeyId;
                }
            }
            $gateways[] = array(
                'id' => (string)($row['id'] ?? ''),
                'title' => $title,
                'img' => (string)($row['img'] ?? ''),
                'subtitle' => (string)($row['subtitle'] ?? ''),
                'attributes' => $safeAttributes,
                'status' => (string)($row['status'] ?? '0'),
                'p_show' => (string)($row['p_show'] ?? '0'),
            );
        }
    }

    echo json_encode(array(
        'paymentdata' => $gateways,
        'ResponseCode' => '200',
        'Result' => 'true',
        'ResponseMsg' => 'Payment Gateway List Founded!',
    ));
} catch (Throwable $e) {
    http_response_code(500);
    echo json_encode(array(
        'paymentdata' => array(),
        'ResponseCode' => '500',
        'Result' => 'false',
        'ResponseMsg' => 'Unable to load payment gateways right now.',
    ));
}
