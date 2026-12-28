<?php
/**
 * Server-Controlled Feature Flag Registry for LoveCloud.
 *
 * - Safe defaults keep all existing production features enabled.
 * - Environment-scoped (`LOVECLOUD_ENV=production|development`).
 * - Falls back gracefully to defaults if DB is unreachable or table missing.
 * - Feature flags control UX/rollouts ONLY and NEVER replace authorization checks.
 */

function lc_default_feature_flags(): array
{
    return array(
        'discovery_v2' => true,
        'web_push_notifications' => true,
        'voice_notes' => true,
        'video_calling' => true,
        'premium_plans' => true,
        'razorpay_checkout' => true,
        'totp_mfa' => true,
        'experimental_ui' => false,
    );
}

function lc_get_feature_flags(?mysqli $dating): array
{
    $flags = lc_default_feature_flags();
    $env = strtolower(trim((string)(getenv('LOVECLOUD_ENV') ?: 'production')));
    if ($env !== 'development') {
        $env = 'production';
    }

    if (!($dating instanceof mysqli) || $dating->connect_errno) {
        return array('environment' => $env, 'source' => 'defaults', 'flags' => $flags);
    }

    try {
        $tbl = $dating->query("SHOW TABLES LIKE 'tbl_feature_flags'");
        if (!$tbl || $tbl->num_rows === 0) {
            return array('environment' => $env, 'source' => 'defaults', 'flags' => $flags);
        }

        $stmt = $dating->prepare('SELECT flag_key, enabled FROM tbl_feature_flags WHERE environment = ?');
        $stmt->bind_param('s', $env);
        $stmt->execute();
        $res = $stmt->get_result();
        while ($row = $res->fetch_assoc()) {
            $key = trim((string)($row['flag_key'] ?? ''));
            if ($key !== '' && array_key_exists($key, $flags)) {
                $flags[$key] = ((int)$row['enabled'] === 1);
            }
        }
        $stmt->close();
        return array('environment' => $env, 'source' => 'database', 'flags' => $flags);
    } catch (Throwable $e) {
        return array('environment' => $env, 'source' => 'defaults', 'flags' => $flags);
    }
}
