<?php
/**
 * Issues a Firebase Auth Custom Token bound to the authenticated PHP session UID.
 *
 * Used by the Flutter Web PWA to establish `request.auth.uid == myUid` in
 * Firebase Auth so strict participant-checked Firestore rules can be enforced.
 */
require dirname(dirname(__FILE__)) . '/inc/Connection.php';
require_once dirname(dirname(__FILE__)) . '/inc/SessionAuth.php';
require_once dirname(dirname(__FILE__)) . '/inc/FirebaseCustomAuth.php';

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: private, no-store');

$data = lc_request_json();
$session = lc_require_authenticated_session($dating, $data['uid'] ?? null);
$uid = (int)$session['uid'];

$issued = lc_mint_firebase_custom_token($uid);
if ($issued === null) {
    lc_json_response(503, false, 'Firebase custom token issuer is not configured on this server.', array(
        'code' => 'FIREBASE_AUTH_UNCONFIGURED',
    ));
}

$issued['firebase_custom_token'] = $issued['custom_token'];
lc_json_response(200, true, 'Firebase custom token issued.', $issued);
