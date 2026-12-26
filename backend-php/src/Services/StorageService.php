<?php
declare(strict_types=1);

namespace SaicCampus\Services;

use RuntimeException;
use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;

final class StorageService
{
    /** Stored extension always comes from the validated MIME type, never
     *  from the uploader's filename (a .php name must stay impossible). */
    private const MIME_EXTENSIONS = [
        'image/jpeg' => 'jpg',
        'image/png' => 'png',
        'image/webp' => 'webp',
        'application/pdf' => 'pdf',
        'application/msword' => 'doc',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document' => 'docx',
        'application/vnd.ms-powerpoint' => 'ppt',
        'application/vnd.openxmlformats-officedocument.presentationml.presentation' => 'pptx',
        'text/plain' => 'txt',
    ];

    private const ALLOWED_MIME = [
        'image/jpeg',
        'image/png',
        'image/webp',
        'application/pdf',
        'application/msword',
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        'application/vnd.ms-powerpoint',
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
        'text/plain',
    ];

    public static function root(): string
    {
        $root = Env::storageRoot();
        if (!is_dir($root)) {
            @mkdir($root, 0775, true);
        }
        return realpath($root) ?: $root;
    }

    /**
     * Middleware that accepts a single uploaded file into storage/<folder>.
     * Stores metadata on $req->uploadedFile (or null if no file was sent).
     */
    public static function uploadSingle(string $fieldName, string $folder = 'uploads', int $maxBytes = 26214400): callable
    {
        return static function (Request $req) use ($fieldName, $folder, $maxBytes): void {
            $req->uploadedFile = null;
            if (!isset($req->files[$fieldName]) || !is_array($req->files[$fieldName])) {
                return;
            }
            $file = $req->files[$fieldName];
            $err = (int) ($file['error'] ?? UPLOAD_ERR_NO_FILE);
            if ($err === UPLOAD_ERR_NO_FILE) {
                return;
            }
            if ($err !== UPLOAD_ERR_OK) {
                Response::fail(400, 'UPLOAD_ERROR', 'File upload failed (error code ' . $err . ')');
            }
            $size = (int) ($file['size'] ?? 0);
            if ($size > $maxBytes) {
                Response::fail(400, 'FILE_TOO_LARGE', 'Uploaded file exceeds maximum allowed size');
            }

            $tmpPath = (string) ($file['tmp_name'] ?? '');
            $originalName = (string) ($file['name'] ?? 'file');
            // Never trust client-supplied $_FILES['type']; detect MIME from disk
            $mime = '';
            if (function_exists('finfo_open') && is_file($tmpPath)) {
                $finfo = finfo_open(FILEINFO_MIME_TYPE);
                if ($finfo !== false) {
                    $detected = finfo_file($finfo, $tmpPath);
                    finfo_close($finfo);
                    if (is_string($detected) && $detected !== '' && $detected !== 'application/octet-stream') {
                        $mime = $detected;
                    }
                }
            }

            if ($mime === '' || !in_array($mime, self::ALLOWED_MIME, true)) {
                Response::fail(400, 'UNSUPPORTED_FILE_TYPE', 'Unsupported or unrecognized file type');
            }
            if (!is_file($tmpPath) || !self::verifyUploadedFileMagicBytes($tmpPath, $mime)) {
                Response::fail(400, 'UNSUPPORTED_FILE_TYPE', 'File contents do not match the declared type');
            }

            $destDir = self::root() . DIRECTORY_SEPARATOR . $folder;
            if (!is_dir($destDir)) {
                @mkdir($destDir, 0775, true);
            }

            $ext = self::extensionForMime($mime);
            $filename = (string) (int) (microtime(true) * 1000) . '-' . Db::uuid() . ".{$ext}";
            $destPath = $destDir . DIRECTORY_SEPARATOR . $filename;

            $moved = is_uploaded_file($tmpPath) ? @move_uploaded_file($tmpPath, $destPath) : @rename($tmpPath, $destPath);
            if (!$moved) {
                Response::fail(500, 'UPLOAD_SAVE_FAILED', 'Could not save uploaded file to storage');
            }

            $req->uploadedFile = [
                'path' => $destPath,
                'mimetype' => $mime,
                'originalname' => $originalName,
                'size' => $size,
            ];
        };
    }

    public static function extensionForMime(string $mimeType): string
    {
        return self::MIME_EXTENSIONS[$mimeType] ?? 'bin';
    }

    public static function verifyUploadedFileMagicBytes(string $absPath, string $mimeType): bool
    {
        $fp = @fopen($absPath, 'rb');
        if ($fp === false) {
            return false;
        }
        $buf = fread($fp, 12);
        fclose($fp);
        if (!is_string($buf) || strlen($buf) < 4) {
            return false;
        }

        $b0 = ord($buf[0]);
        $b1 = ord($buf[1]);
        $b2 = ord($buf[2]);
        $b3 = ord($buf[3]);

        if ($mimeType === 'image/jpeg') {
            return $b0 === 0xff && $b1 === 0xd8 && $b2 === 0xff;
        }
        if ($mimeType === 'image/png') {
            return $b0 === 0x89 && $b1 === 0x50 && $b2 === 0x4e && $b3 === 0x47;
        }
        if ($mimeType === 'image/webp') {
            return strlen($buf) >= 12 && substr($buf, 0, 4) === 'RIFF' && substr($buf, 8, 4) === 'WEBP';
        }
        if ($mimeType === 'image/gif') {
            return substr($buf, 0, 6) === 'GIF87a' || substr($buf, 0, 6) === 'GIF89a';
        }
        if ($mimeType === 'video/mp4') {
            return strlen($buf) >= 8 && substr($buf, 4, 4) === 'ftyp';
        }
        if ($mimeType === 'video/webm') {
            return $b0 === 0x1a && $b1 === 0x45 && $b2 === 0xdf && $b3 === 0xa3;
        }
        if ($mimeType === 'application/pdf') {
            return substr($buf, 0, 4) === '%PDF';
        }
        if (
            $mimeType === 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' ||
            $mimeType === 'application/vnd.openxmlformats-officedocument.presentationml.presentation'
        ) {
            return $b0 === 0x50 && $b1 === 0x4b && ($b2 === 0x03 || $b2 === 0x05);
        }
        if ($mimeType === 'application/msword' || $mimeType === 'application/vnd.ms-powerpoint') {
            // Legacy Office OLE2 compound file signature D0 CF 11 E0.
            return $b0 === 0xd0 && $b1 === 0xcf && $b2 === 0x11 && $b3 === 0xe0;
        }
        if ($mimeType === 'text/plain') {
            $content = strtolower((string) @file_get_contents($absPath, false, null, 0, 512 * 1024));
            return !str_contains($content, '<?php') && !str_contains($content, '<script');
        }
        return false;
    }

    public static function toStorageKey(string $absPath): string
    {
        $root = str_replace('\\', '/', self::root());
        $norm = str_replace('\\', '/', realpath($absPath) ?: $absPath);
        if (str_starts_with($norm, $root . '/')) {
            return substr($norm, strlen($root) + 1);
        }
        return ltrim($norm, '/');
    }

    public static function resolveStoragePath(string $storageKey): string
    {
        $root = self::root();
        $normalized = ltrim(str_replace('\\', '/', $storageKey), '/');
        if ($normalized === '' || str_contains($normalized, '..')) {
            throw new RuntimeException('Invalid storage path');
        }
        $candidate = $root . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $normalized);
        $realRoot = realpath($root) ?: $root;
        $realFile = realpath($candidate);
        if ($realFile !== false) {
            if (!str_starts_with(str_replace('\\', '/', $realFile), str_replace('\\', '/', $realRoot) . '/')) {
                throw new RuntimeException('Invalid storage path');
            }
            return $realFile;
        }
        return $candidate;
    }

    public static function isSensitiveStorageKey(string $storageKey): bool
    {
        $norm = ltrim(str_replace('\\', '/', $storageKey), '/');
        return str_starts_with($norm, 'college-ids/')
            || str_starts_with($norm, 'submissions/')
            || str_starts_with($norm, 'id-cards/');
    }

    public static function createSignedDownloadUrl(string $storageKey, string $fileName = '', ?string $userId = null): string
    {
        $ttl = Env::int('STORAGE_SIGNED_URL_TTL_SECONDS', 300);
        $secret = Env::requireSecret('STORAGE_SIGNING_SECRET');
        $exp = time() + $ttl;
        $safeName = str_replace(['"', "\r", "\n"], '', $fileName);
        $boundUid = trim((string) ($userId ?? ''));
        $sig = hash_hmac('sha256', "{$storageKey}|{$exp}|{$safeName}|{$boundUid}", $secret);

        $params = [
            'key' => $storageKey,
            'exp' => (string) $exp,
            'sig' => $sig,
        ];
        if ($safeName !== '') {
            $params['name'] = $safeName;
        }
        if ($boundUid !== '') {
            $params['uid'] = $boundUid;
        }
        return '/api/v1/storage/download?' . http_build_query($params);
    }

    public static function verifySignedDownload(string $storageKey, mixed $exp, mixed $sig, string $fileName = '', string $boundUid = ''): bool
    {
        if ($storageKey === '' || !is_numeric($exp)) {
            return false;
        }
        $expNum = (int) $exp;
        if (time() > $expNum) {
            return false;
        }
        $secret = Env::requireSecret('STORAGE_SIGNING_SECRET');
        $safeName = str_replace(['"', "\r", "\n"], '', $fileName);
        $expected = hash_hmac('sha256', "{$storageKey}|{$expNum}|{$safeName}|{$boundUid}", $secret);
        return hash_equals($expected, (string) ($sig ?? ''));
    }

    /** @param array<string, mixed>|null $uploadedFile */
    public static function removeFile(?array $uploadedFile): void
    {
        if ($uploadedFile && !empty($uploadedFile['path']) && is_file((string) $uploadedFile['path'])) {
            @unlink((string) $uploadedFile['path']);
        }
    }
}
