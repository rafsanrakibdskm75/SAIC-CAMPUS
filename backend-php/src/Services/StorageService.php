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
            $mime = (string) ($file['type'] ?? '');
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

            if (!in_array($mime, self::ALLOWED_MIME, true)) {
                Response::fail(400, 'UNSUPPORTED_FILE_TYPE', "Unsupported file type: {$mime}");
            }

            $destDir = self::root() . DIRECTORY_SEPARATOR . $folder;
            if (!is_dir($destDir)) {
                @mkdir($destDir, 0775, true);
            }

            $ext = strtolower((string) pathinfo($originalName, PATHINFO_EXTENSION));
            $ext = preg_replace('/[^a-z0-9]/', '', substr($ext, 0, 10)) ?: '';
            $filename = (string) (int) (microtime(true) * 1000) . '-' . Db::uuid() . ($ext !== '' ? ".{$ext}" : '');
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
        if ($mimeType === 'application/pdf') {
            return substr($buf, 0, 4) === '%PDF';
        }
        if (
            $mimeType === 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' ||
            $mimeType === 'application/vnd.openxmlformats-officedocument.presentationml.presentation'
        ) {
            return $b0 === 0x50 && $b1 === 0x4b && ($b2 === 0x03 || $b2 === 0x05);
        }
        if (
            $mimeType === 'text/plain' ||
            $mimeType === 'application/msword' ||
            $mimeType === 'application/vnd.ms-powerpoint'
        ) {
            return true;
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

    public static function createSignedDownloadUrl(string $storageKey, string $fileName = ''): string
    {
        $ttl = Env::int('STORAGE_SIGNED_URL_TTL_SECONDS', 300);
        $secret = Env::str('STORAGE_SIGNING_SECRET', 'dev-only-saic-storage-signing-secret-32-chars');
        $exp = time() + $ttl;
        $sig = hash_hmac('sha256', "{$storageKey}|{$exp}", $secret);

        $params = [
            'key' => $storageKey,
            'exp' => (string) $exp,
            'sig' => $sig,
        ];
        if ($fileName !== '') {
            $params['name'] = $fileName;
        }
        return '/api/v1/storage/download?' . http_build_query($params);
    }

    public static function verifySignedDownload(string $storageKey, mixed $exp, mixed $sig): bool
    {
        if ($storageKey === '' || !is_numeric($exp)) {
            return false;
        }
        $expNum = (int) $exp;
        if (time() > $expNum) {
            return false;
        }
        $secret = Env::str('STORAGE_SIGNING_SECRET', 'dev-only-saic-storage-signing-secret-32-chars');
        $expected = hash_hmac('sha256', "{$storageKey}|{$expNum}", $secret);
        return hash_equals($expected, (string) ($sig ?? ''));
    }

    public static function removeFile(?array $uploadedFile): void
    {
        if ($uploadedFile && !empty($uploadedFile['path']) && is_file((string) $uploadedFile['path'])) {
            @unlink((string) $uploadedFile['path']);
        }
    }
}
