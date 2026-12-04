<?php
/**
 * Shared profile-edit & image-upload helpers for edit_profile.php and
 * pro_image.php. Enforces real image magic-byte validation, file size caps,
 * safe upload directory creation, and strict ownership checks on kept photos.
 */
require_once __DIR__ . '/DiscoveryMatch.php';
require_once __DIR__ . '/UserSafety.php';

const LC_MAX_IMAGE_BYTES = 5242880; // 5 MB
const LC_MAX_PROFILE_PHOTOS = 6;

/**
 * Validates raw image bytes using PHP's real image parser (magic bytes +
 * dimensions) and returns a canonical file extension.
 */
function lc_detect_image_extension($bytes)
{
    if (!is_string($bytes) || $bytes === '') {
        throw new InvalidArgumentException('Uploaded image is empty.');
    }
    if (strlen($bytes) > LC_MAX_IMAGE_BYTES) {
        throw new InvalidArgumentException('Each photo must be 5 MB or smaller.');
    }
    $info = @getimagesizefromstring($bytes);
    if ($info === false || empty($info['mime'])) {
        throw new InvalidArgumentException('Only valid JPEG, PNG, WebP, or GIF images are allowed.');
    }
    $mimeMap = array(
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
    );
    $mime = strtolower((string)$info['mime']);
    if (!isset($mimeMap[$mime])) {
        throw new InvalidArgumentException('Unsupported image format. Please use JPEG, PNG, WebP, or GIF.');
    }
    return $mimeMap[$mime];
}

function lc_ensure_upload_dir($relativeDir)
{
    $relativeDir = trim(str_replace('\\', '/', $relativeDir), '/');
    $absDir = dirname(__DIR__) . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $relativeDir);
    if (!is_dir($absDir) && !@mkdir($absDir, 0755, true) && !is_dir($absDir)) {
        throw new RuntimeException('Unable to prepare image storage directory.');
    }
    return array($relativeDir, $absDir);
}

function lc_unique_image_filename($ext)
{
    $rand = function_exists('random_bytes')
        ? bin2hex(random_bytes(6))
        : uniqid('', true) . mt_rand(1000, 9999);
    return date('YmdHis') . '_' . $rand . '.' . $ext;
}

/**
 * Validates and persists multipart uploaded profile gallery images.
 * Supports field keys `otherpic0..N` and `other_pic0..N`.
 * Rolls back any files written during this request if a later file fails.
 */
function lc_save_uploaded_other_pics($files, $count, $maxAllowed = LC_MAX_PROFILE_PHOTOS)
{
    if ($count <= 0) {
        return array();
    }
    if ($count > $maxAllowed) {
        throw new InvalidArgumentException('You can have at most ' . LC_MAX_PROFILE_PHOTOS . ' profile photos.');
    }

    list($relDir, $absDir) = lc_ensure_upload_dir('images/other_pic');
    $savedRelative = array();
    $savedAbsolute = array();

    try {
        for ($i = 0; $i < $count; $i++) {
            $key = isset($files['otherpic' . $i])
                ? ('otherpic' . $i)
                : (isset($files['other_pic' . $i]) ? ('other_pic' . $i) : null);
            if ($key === null || !isset($files[$key])) {
                continue;
            }
            $file = $files[$key];
            $err = isset($file['error']) ? (int)$file['error'] : UPLOAD_ERR_NO_FILE;
            if ($err === UPLOAD_ERR_NO_FILE) {
                continue;
            }
            if ($err !== UPLOAD_ERR_OK) {
                if ($err === UPLOAD_ERR_INI_SIZE || $err === UPLOAD_ERR_FORM_SIZE) {
                    throw new InvalidArgumentException('Each photo must be 5 MB or smaller.');
                }
                throw new InvalidArgumentException('One of the uploaded photos failed to transfer. Please try again.');
            }
            $tmpName = $file['tmp_name'] ?? '';
            if ($tmpName === '' || !is_file($tmpName)) {
                throw new InvalidArgumentException('Uploaded photo could not be read.');
            }
            $size = @filesize($tmpName);
            if ($size === false || $size <= 0 || $size > LC_MAX_IMAGE_BYTES) {
                throw new InvalidArgumentException('Each photo must be 5 MB or smaller.');
            }
            $bytes = @file_get_contents($tmpName);
            $ext = lc_detect_image_extension($bytes);
            $filename = lc_unique_image_filename($ext);
            $destAbs = $absDir . DIRECTORY_SEPARATOR . $filename;
            if (@file_put_contents($destAbs, $bytes) === false) {
                throw new RuntimeException('Unable to save uploaded photo.');
            }
            $savedAbsolute[] = $destAbs;
            $savedRelative[] = $relDir . '/' . $filename;
        }
        return $savedRelative;
    } catch (Throwable $exception) {
        foreach ($savedAbsolute as $file) {
            if (is_file($file)) {
                @unlink($file);
            }
        }
        throw $exception;
    }
}

/**
 * Decodes, validates, and writes a base64 profile picture.
 */
function lc_save_base64_profile_pic($rawImg)
{
    if (!is_string($rawImg) || trim($rawImg) === '') {
        throw new InvalidArgumentException('An image payload is required.');
    }
    $cleaned = preg_replace('#^data:image/[a-zA-Z0-9.+-]+;base64,#i', '', trim($rawImg));
    $cleaned = str_replace(' ', '+', $cleaned);
    // Reject absurdly oversized base64 strings before decoding (~7.2 MB encoded > 5 MB raw)
    if (strlen($cleaned) > 7600000) {
        throw new InvalidArgumentException('Profile photo must be 5 MB or smaller.');
    }
    $bytes = base64_decode($cleaned, true);
    if ($bytes === false) {
        throw new InvalidArgumentException('Invalid image encoding.');
    }
    $ext = lc_detect_image_extension($bytes);
    list($relDir, $absDir) = lc_ensure_upload_dir('images/profile');
    $filename = lc_unique_image_filename($ext);
    $destAbs = $absDir . DIRECTORY_SEPARATOR . $filename;
    if (@file_put_contents($destAbs, $bytes) === false) {
        throw new RuntimeException('Unable to save profile photo.');
    }
    return $relDir . '/' . $filename;
}

/**
 * Parses `imlist` (`$;`-separated) while restricting kept images strictly to
 * paths the user already owns (prevents arbitrary path injection via imlist).
 */
function lc_sanitize_kept_images($imlist, $existingUser)
{
    if (!is_string($imlist)) {
        return array();
    }
    $trimmed = trim($imlist);
    if ($trimmed === '' || $trimmed === '0') {
        return array();
    }

    $owned = array();
    foreach (lc_profile_images($existingUser) as $img) {
        $owned[$img] = true;
    }
    if (!empty($existingUser['profile_pic'])) {
        $owned[trim((string)$existingUser['profile_pic'])] = true;
    }

    $kept = array();
    foreach (explode('$;', $trimmed) as $candidate) {
        $path = trim($candidate);
        if ($path !== '' && $path !== '0' && isset($owned[$path])) {
            $kept[] = $path;
        }
    }
    return array_values(array_unique($kept));
}

function lc_normalize_ccode($ccode)
{
    $clean = trim(strip_tags((string)$ccode));
    $clean = ltrim($clean, '+');
    return $clean === '' ? '' : '+' . $clean;
}

function lc_normalize_birth_date($birthDate, $fallback)
{
    $candidate = trim((string)$birthDate);
    if (preg_match('/^\d{4}-\d{2}-\d{2}$/', $candidate)) {
        $dt = DateTimeImmutable::createFromFormat('!Y-m-d', $candidate);
        if ($dt && $dt->format('Y-m-d') === $candidate) {
            return $candidate;
        }
    }
    return (string)$fallback;
}
