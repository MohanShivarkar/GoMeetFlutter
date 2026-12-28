<?php
/**
 * Public Feature Flags Endpoint (`GET /api/feature_flags.php`)
 *
 * Returns non-secret boolean feature flags for the active environment with a
 * 60-second CDN/client cache so operators can disable problematic features
 * quickly without redeploying the PWA.
 */
define('LC_ALLOW_DB_FAILURE', true);
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/FeatureFlags.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: public, max-age=60, stale-while-revalidate=120');

$payload = lc_get_feature_flags($dating instanceof mysqli ? $dating : null);
echo json_encode(array(
    'ResponseCode' => '200',
    'Result' => 'true',
    'environment' => $payload['environment'],
    'source' => $payload['source'],
    'ttl_seconds' => 60,
    'flags' => $payload['flags'],
));
