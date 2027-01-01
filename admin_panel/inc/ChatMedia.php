<?php
/**
 * Chat media attachment validation & storage helpers for chat_media_upload.php
 * and chat_media_file.php.
 *
 * Enforces:
 * - Strict media type classification (image, audio, file)
 * - Size caps (5 MB for images, 10 MB for voice messages and files)
 * - Magic-byte & MIME validation
 * - Explicit rejection of executable/script uploads
 * - Canonical room directory layout under images/chat_media/{roomId}/
 */
require_once __DIR__ . '/ProfileMedia.php';

const LC_CHAT_MAX_IMAGE_BYTES = 5242880;   // 5 MB
const LC_CHAT_MAX_AUDIO_BYTES = 10485760;  // 10 MB
const LC_CHAT_MAX_FILE_BYTES  = 10485760;  // 10 MB

/**
 * Canonical 1-on-1 Firestore room ID (matches ChatServices.conversationIdFor).
 */
function lc_chat_room_id($uidA, $uidB)
{
    $a = trim((string)$uidA);
    $b = trim((string)$uidB);
    if ($a === '' || $b === '' || $a === $b) {
        throw new InvalidArgumentException('A chat room requires two distinct user IDs.');
    }
    $ids = array($a, $b);
    sort($ids, SORT_STRING);
    return $ids[0] . '_' . $ids[1];
}

/**
 * Sanitizes an original client filename for display/metadata storage.
 */
function lc_chat_sanitize_filename($name, $fallbackExt = 'bin')
{
    $base = basename(str_replace('\\', '/', (string)$name));
    $clean = preg_replace('/[^A-Za-z0-9._ -]/', '_', $base);
    $clean = trim((string)$clean, ". \t\n\r\0\x0B");
    if ($clean === '') {
        return 'attachment.' . $fallbackExt;
    }
    if (strlen($clean) > 120) {
        $ext = pathinfo($clean, PATHINFO_EXTENSION);
        $stem = substr(pathinfo($clean, PATHINFO_FILENAME), 0, 100);
        $clean = $ext !== '' ? ($stem . '.' . $ext) : $stem;
    }
    return $clean;
}

/**
 * Detects MIME type from raw bytes using finfo (with safe fallback).
 */
function lc_chat_detect_mime($bytes)
{
    if (function_exists('finfo_open')) {
        $finfo = @finfo_open(FILEINFO_MIME_TYPE);
        if ($finfo) {
            $mime = @finfo_buffer($finfo, $bytes);
            @finfo_close($finfo);
            if (is_string($mime) && $mime !== '') {
                return strtolower(trim($mime));
            }
        }
    }
    return 'application/octet-stream';
}

/**
 * Validates raw chat media bytes and returns normalized metadata:
 * `['media_type' => ..., 'ext' => ..., 'mime' => ..., 'size' => ...]`.
 */
function lc_validate_chat_media($bytes, $requestedType, $originalName = '')
{
    if (!is_string($bytes) || $bytes === '') {
        throw new InvalidArgumentException('Uploaded attachment is empty.');
    }

    $size = strlen($bytes);
    $type = strtolower(trim((string)$requestedType));
    if (!in_array($type, array('image', 'audio', 'file'), true)) {
        throw new InvalidArgumentException('Invalid media_type. Must be image, audio, or file.');
    }

    $clientExt = strtolower(pathinfo((string)$originalName, PATHINFO_EXTENSION));
    $blockedExts = array(
        'php', 'phtml', 'php3', 'php4', 'php5', 'phar',
        'js', 'mjs', 'cjs', 'html', 'htm', 'xhtml', 'svg',
        'exe', 'dll', 'bat', 'cmd', 'sh', 'bash', 'ps1', 'vbs', 'msi', 'com',
    );
    if ($clientExt !== '' && in_array($clientExt, $blockedExts, true)) {
        throw new InvalidArgumentException('This file type is not permitted for security reasons.');
    }

    if ($type === 'image') {
        if ($size > LC_CHAT_MAX_IMAGE_BYTES) {
            throw new InvalidArgumentException('Images must be 5 MB or smaller.');
        }
        $ext = lc_detect_image_extension($bytes);
        $info = @getimagesizefromstring($bytes);
        $mime = isset($info['mime']) ? strtolower((string)$info['mime']) : ('image/' . $ext);
        return array(
            'media_type' => 'image',
            'ext' => $ext,
            'mime' => $mime,
            'size' => $size,
        );
    }

    if ($type === 'audio') {
        if ($size > LC_CHAT_MAX_AUDIO_BYTES) {
            throw new InvalidArgumentException('Voice messages must be 10 MB or smaller.');
        }
        $detectedMime = lc_chat_detect_mime($bytes);
        $audioMap = array(
            'audio/webm' => array('ext' => 'webm', 'mime' => 'audio/webm'),
            'video/webm' => array('ext' => 'webm', 'mime' => 'audio/webm'),
            'audio/ogg'  => array('ext' => 'ogg',  'mime' => 'audio/ogg'),
            'application/ogg' => array('ext' => 'ogg', 'mime' => 'audio/ogg'),
            'audio/mpeg' => array('ext' => 'mp3',  'mime' => 'audio/mpeg'),
            'audio/mp3'  => array('ext' => 'mp3',  'mime' => 'audio/mpeg'),
            'audio/wav'  => array('ext' => 'wav',  'mime' => 'audio/wav'),
            'audio/x-wav' => array('ext' => 'wav', 'mime' => 'audio/wav'),
            'audio/mp4'  => array('ext' => 'm4a',  'mime' => 'audio/mp4'),
            'audio/x-m4a' => array('ext' => 'm4a', 'mime' => 'audio/mp4'),
            'video/mp4'  => array('ext' => 'm4a',  'mime' => 'audio/mp4'),
            'audio/aac'  => array('ext' => 'aac',  'mime' => 'audio/aac'),
        );

        // Fallback magic-byte sniffing for WebM/EBML, Ogg, RIFF/WAV, ID3/MP3, MP4/ftyp
        if (!isset($audioMap[$detectedMime])) {
            $head4 = substr($bytes, 0, 4);
            $head12 = substr($bytes, 0, 12);
            if ($head4 === "\x1A\x45\xDF\xA3") {
                $detectedMime = 'audio/webm';
            } elseif ($head4 === 'OggS') {
                $detectedMime = 'audio/ogg';
            } elseif ($head4 === 'RIFF' && substr($head12, 8, 4) === 'WAVE') {
                $detectedMime = 'audio/wav';
            } elseif (substr($bytes, 0, 3) === 'ID3' || (ord($bytes[0]) === 0xFF && (ord($bytes[1]) & 0xE0) === 0xE0)) {
                $detectedMime = 'audio/mpeg';
            } elseif (substr($head12, 4, 4) === 'ftyp') {
                $detectedMime = 'audio/mp4';
            }
        }

        if (!isset($audioMap[$detectedMime])) {
            throw new InvalidArgumentException('Unsupported voice recording format. Use WebM, OGG, MP3, WAV, or M4A.');
        }

        return array(
            'media_type' => 'audio',
            'ext' => $audioMap[$detectedMime]['ext'],
            'mime' => $audioMap[$detectedMime]['mime'],
            'size' => $size,
        );
    }

    // Generic file attachment
    if ($size > LC_CHAT_MAX_FILE_BYTES) {
        throw new InvalidArgumentException('Files must be 10 MB or smaller.');
    }

    $allowedFileExts = array(
        'pdf'  => 'application/pdf',
        'txt'  => 'text/plain',
        'csv'  => 'text/csv',
        'doc'  => 'application/msword',
        'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'xls'  => 'application/vnd.ms-excel',
        'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        'ppt'  => 'application/vnd.ms-powerpoint',
        'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'zip'  => 'application/zip',
        'jpg'  => 'image/jpeg',
        'jpeg' => 'image/jpeg',
        'png'  => 'image/png',
        'webp' => 'image/webp',
        'gif'  => 'image/gif',
        'mp3'  => 'audio/mpeg',
        'wav'  => 'audio/wav',
        'ogg'  => 'audio/ogg',
        'm4a'  => 'audio/mp4',
        'webm' => 'audio/webm',
    );

    if ($clientExt === '' || !isset($allowedFileExts[$clientExt])) {
        throw new InvalidArgumentException('Unsupported file type. Allowed: PDF, TXT, CSV, Office docs, ZIP, images, or audio.');
    }

    // Basic signature checks for common document formats & script-injection guard
    if ($clientExt === 'pdf' && strncmp($bytes, '%PDF-', 5) !== 0) {
        throw new InvalidArgumentException('Invalid PDF file.');
    }
    if (in_array($clientExt, array('zip', 'docx', 'xlsx', 'pptx'), true) && strncmp($bytes, "PK\x03\x04", 4) !== 0) {
        throw new InvalidArgumentException('Invalid compressed/Office archive file.');
    }
    if (in_array($clientExt, array('jpg', 'jpeg', 'png', 'webp', 'gif'), true)) {
        lc_detect_image_extension($bytes);
    }
    if (in_array($clientExt, array('txt', 'csv'), true)) {
        if (preg_match('/<\?(php|=)|<script\b/i', $bytes)) {
            throw new InvalidArgumentException('Text files containing script tags are not permitted.');
        }
    }

    return array(
        'media_type' => 'file',
        'ext' => $clientExt,
        'mime' => $allowedFileExts[$clientExt],
        'size' => $size,
    );
}

/**
 * Writes validated chat media to `images/chat_media/{roomId}/{unique}.{ext}`.
 */
function lc_save_chat_media($roomId, $bytes, $ext)
{
    if (!preg_match('/^[0-9]+_[0-9]+$/', $roomId)) {
        throw new InvalidArgumentException('Invalid chat room identifier.');
    }
    list($relDir, $absDir) = lc_ensure_upload_dir('images/chat_media/' . $roomId);
    $filename = lc_unique_image_filename($ext);
    $destAbs = $absDir . DIRECTORY_SEPARATOR . $filename;
    if (@file_put_contents($destAbs, $bytes) === false) {
        throw new RuntimeException('Unable to save chat attachment.');
    }
    return $relDir . '/' . $filename;
}

const LC_CHAT_MEDIA_SIGNED_TTL_SECONDS = 3600; // 1 hour

/**
 * Returns the HMAC secret used to sign private chat media download URLs.
 * Requires LOVECLOUD_MEDIA_SIGNING_SECRET (or LOVECLOUD_MFA_KEY) in production;
 * fails closed (empty string) in production if neither secret is configured.
 */
function lc_chat_media_signing_secret()
{
    $secret = trim((string)(getenv('LOVECLOUD_MEDIA_SIGNING_SECRET') ?: ''));
    if ($secret !== '') {
        return hash('sha256', 'lc_media_v1|' . $secret);
    }
    $mfaKey = trim((string)(getenv('LOVECLOUD_MFA_KEY') ?: ''));
    if ($mfaKey !== '') {
        return hash('sha256', 'lc_media_mfa_v1|' . $mfaKey);
    }
    $env = strtolower(trim((string)(getenv('LOVECLOUD_ENV') ?: '')));
    if ($env === 'production') {
        return '';
    }
    // Non-production local dev fallback only
    return hash('sha256', 'lc_media_local_dev|' . __DIR__);
}

/**
 * Generates short-lived HMAC-SHA256 query parameters for private chat media access.
 */
function lc_chat_sign_media_params($normalizedPath, $uid, $ttlSeconds = LC_CHAT_MEDIA_SIGNED_TTL_SECONDS)
{
    $secret = lc_chat_media_signing_secret();
    $uidInt = (int)$uid;
    if ($secret === '' || $uidInt <= 0) {
        throw new RuntimeException('Media signing secret is not configured.');
    }
    $exp = time() + max(60, min(86400, (int)$ttlSeconds));
    $sig = hash_hmac('sha256', $normalizedPath . '|' . $uidInt . '|' . $exp, $secret);
    return array(
        'path' => $normalizedPath,
        'u' => (string)$uidInt,
        'exp' => (string)$exp,
        'sig' => $sig,
    );
}

/**
 * Verifies HMAC-SHA256 signed URL parameters for private chat media.
 */
function lc_chat_verify_media_signature($normalizedPath, $signedUid, $exp, $sig)
{
    $secret = lc_chat_media_signing_secret();
    $uidInt = (int)$signedUid;
    $expInt = (int)$exp;
    if ($secret === '' || $uidInt <= 0 || $expInt < time() || !is_string($sig) || $sig === '') {
        return false;
    }
    $expected = hash_hmac('sha256', $normalizedPath . '|' . $uidInt . '|' . $expInt, $secret);
    return hash_equals($expected, $sig);
}
