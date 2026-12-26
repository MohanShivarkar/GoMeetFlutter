<?php
/**
 * Pure-PHP Agora RTC AccessToken2 (version `007`) generator.
 *
 * Implements Agora's official AccessToken2 binary format:
 * - ServiceRtc (type = 1) with JoinChannel (1), PublishAudio (2),
 *   PublishVideo (3), and PublishData (4) privileges.
 * - HMAC-SHA256 signing key derivation (issueTs + salt) + zlib deflate + base64.
 * - Zero external Composer dependencies.
 */

const LC_AGORA_TOKEN_VERSION = '007';
const LC_AGORA_SERVICE_TYPE_RTC = 1;
const LC_AGORA_PRIV_JOIN_CHANNEL = 1;
const LC_AGORA_PRIV_PUBLISH_AUDIO = 2;
const LC_AGORA_PRIV_PUBLISH_VIDEO = 3;
const LC_AGORA_PRIV_PUBLISH_DATA = 4;

const LC_AGORA_ROLE_PUBLISHER = 1;
const LC_AGORA_ROLE_SUBSCRIBER = 2;

function lc_agora_pack_uint16($val)
{
    return pack('v', $val & 0xFFFF);
}

function lc_agora_pack_uint32($val)
{
    return pack('V', $val & 0xFFFFFFFF);
}

function lc_agora_pack_string($str)
{
    $bytes = (string)$str;
    return lc_agora_pack_uint16(strlen($bytes)) . $bytes;
}

function lc_agora_pack_map_uint32($map)
{
    ksort($map, SORT_NUMERIC);
    $out = lc_agora_pack_uint16(count($map));
    foreach ($map as $k => $v) {
        $out .= lc_agora_pack_uint16((int)$k) . lc_agora_pack_uint32((int)$v);
    }
    return $out;
}

/**
 * Generates an Agora RTC AccessToken2 (`007...`) for a numeric UID or account string.
 *
 * @param string     $appId          32-char Agora App ID
 * @param string     $appCertificate 32-char Agora Primary App Certificate
 * @param string     $channelName    Agora channel name
 * @param int|string $uid            Numeric UID (0 = wildcard) or string account
 * @param int        $role           LC_AGORA_ROLE_PUBLISHER or LC_AGORA_ROLE_SUBSCRIBER
 * @param int        $tokenExpire    Token lifetime in seconds (default 3600)
 * @param int|null   $issueTs        Optional UNIX timestamp override (for deterministic tests)
 * @param int|null   $salt           Optional random salt override (for deterministic tests)
 * @return string
 */
function lc_agora_build_rtc_token(
    $appId,
    $appCertificate,
    $channelName,
    $uid,
    $role = LC_AGORA_ROLE_PUBLISHER,
    $tokenExpire = 3600,
    $issueTs = null,
    $salt = null
) {
    $appId = trim((string)$appId);
    $appCertificate = trim((string)$appCertificate);
    $channelName = trim((string)$channelName);

    if (strlen($appId) !== 32 || !ctype_xdigit($appId)) {
        throw new InvalidArgumentException('Invalid Agora App ID.');
    }
    if (strlen($appCertificate) !== 32 || !ctype_xdigit($appCertificate)) {
        throw new InvalidArgumentException('Invalid Agora App Certificate.');
    }
    if ($channelName === '' || strlen($channelName) > 64) {
        throw new InvalidArgumentException('Invalid Agora channel name.');
    }

    $issueTs = $issueTs !== null ? (int)$issueTs : time();
    $salt = $salt !== null ? (int)$salt : random_int(1, 99999999);
    $expire = max(60, min(86400, (int)$tokenExpire));

    $uidStr = ((string)$uid === '0' || $uid === 0) ? '' : (string)$uid;

    // Build ServiceRtc payload
    $privileges = array(
        LC_AGORA_PRIV_JOIN_CHANNEL => $expire,
    );
    if ((int)$role === LC_AGORA_ROLE_PUBLISHER) {
        $privileges[LC_AGORA_PRIV_PUBLISH_AUDIO] = $expire;
        $privileges[LC_AGORA_PRIV_PUBLISH_VIDEO] = $expire;
        $privileges[LC_AGORA_PRIV_PUBLISH_DATA] = $expire;
    }

    $serviceRtc = lc_agora_pack_uint16(LC_AGORA_SERVICE_TYPE_RTC)
        . lc_agora_pack_map_uint32($privileges)
        . lc_agora_pack_string($channelName)
        . lc_agora_pack_string($uidStr);

    // Build signing content
    $signingContent = lc_agora_pack_string($appId)
        . lc_agora_pack_uint32($issueTs)
        . lc_agora_pack_uint32($expire)
        . lc_agora_pack_uint32($salt)
        . lc_agora_pack_uint16(1) // 1 service (ServiceRtc)
        . $serviceRtc;

    // Derive signing key per official Agora AccessToken2 spec:
    // Step 1: HMAC-SHA256(data = appCertificate, key = packUint32(issueTs))
    // Step 2: HMAC-SHA256(data = step1,          key = packUint32(salt))
    $signing = hash_hmac('sha256', $appCertificate, lc_agora_pack_uint32($issueTs), true);
    $signing = hash_hmac('sha256', $signing, lc_agora_pack_uint32($salt), true);
    $signature = hash_hmac('sha256', $signingContent, $signing, true);

    $rawToken = lc_agora_pack_string($signature) . $signingContent;
    $compressed = gzcompress($rawToken, 6);
    if ($compressed === false) {
        throw new RuntimeException('Failed to compress Agora RTC token.');
    }

    return LC_AGORA_TOKEN_VERSION . base64_encode($compressed);
}

/**
 * Parses a LoveCloud call channel (`<uidA>_<uidB>`) into its two integer participant IDs.
 * Returns null if the channel does not follow the two-participant format.
 */
function lc_agora_parse_channel_participants($channel)
{
    $cleaned = trim((string)$channel);
    if (!preg_match('/^([1-9][0-9]*)_([1-9][0-9]*)$/', $cleaned, $m)) {
        return null;
    }
    return array((int)$m[1], (int)$m[2]);
}
