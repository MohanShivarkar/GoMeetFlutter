<?php
/**
 * Firebase Auth Custom Token Issuer (Zero-Dependency RS256 JWT).
 *
 * Allows authenticated PHP Bearer-session users (`tbl_user.id`) to sign into
 * Firebase Auth with `uid = (string)$uid`, enabling strict participant-level
 * Firestore Security Rules (`request.auth != null && request.auth.uid == ...`).
 */
require_once __DIR__ . '/PushNotifier.php';

function lc_mint_firebase_custom_token(int $uid, array $extraClaims = array()): ?array
{
    if ($uid <= 0 || !function_exists('openssl_sign')) {
        return null;
    }

    $sa = lc_load_firebase_service_account();
    if ($sa === null || empty($sa['client_email']) || empty($sa['private_key'])) {
        return null;
    }

    $now = time();
    $exp = $now + 3600; // Firebase Custom Token max lifetime is 1 hour

    $header = lc_base64url_encode(json_encode(array('alg' => 'RS256', 'typ' => 'JWT')));
    $payloadData = array(
        'iss' => (string)$sa['client_email'],
        'sub' => (string)$sa['client_email'],
        'aud' => 'https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit',
        'iat' => $now,
        'exp' => $exp,
        'uid' => (string)$uid,
    );
    if (!empty($extraClaims)) {
        $payloadData['claims'] = $extraClaims;
    }

    $payload = lc_base64url_encode(json_encode($payloadData));
    $unsigned = $header . '.' . $payload;
    $signature = '';
    if (!@openssl_sign($unsigned, $signature, (string)$sa['private_key'], OPENSSL_ALGO_SHA256)) {
        return null;
    }

    return array(
        'custom_token' => $unsigned . '.' . lc_base64url_encode($signature),
        'uid' => (string)$uid,
        'expires_at' => gmdate('Y-m-d\TH:i:s\Z', $exp),
    );
}
