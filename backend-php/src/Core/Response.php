<?php
declare(strict_types=1);

namespace SaicCampus\Core;

final class Response
{
    public static function setHeader(string $name, string $value, bool $replace = true): void
    {
        if (!headers_sent()) {
            header("{$name}: {$value}", $replace);
        }
    }

    public static function json(mixed $payload, int $status = 200): never
    {
        if (!headers_sent()) {
            http_response_code($status);
            header('Content-Type: application/json; charset=utf-8');
        }
        echo json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        exit;
    }

    public static function ok(mixed $data, int $status = 200, ?string $message = null): never
    {
        $body = ['success' => true, 'data' => $data];
        if ($message !== null && $message !== '') {
            $body['message'] = $message;
        }
        self::json($body, $status);
    }

    public static function fail(
        int $status,
        string $code,
        string $message,
        mixed $details = null
    ): never {
        $error = ['code' => $code, 'message' => $message];
        if ($details !== null) {
            $error['details'] = $details;
        }
        self::json(['success' => false, 'error' => $error], $status);
    }

    public static function text(string $content, int $status = 200, string $contentType = 'text/plain; charset=utf-8'): never
    {
        if (!headers_sent()) {
            http_response_code($status);
            header("Content-Type: {$contentType}");
        }
        echo $content;
        exit;
    }

    public static function redirect(string $location, int $status = 302): never
    {
        if (!headers_sent()) {
            http_response_code($status);
            header("Location: {$location}");
        }
        exit;
    }

    public static function sendFile(string $absPath, ?string $contentType = null, ?string $cacheControl = null): never
    {
        if (!is_file($absPath) || !is_readable($absPath)) {
            self::fail(404, 'FILE_NOT_FOUND', 'Requested file not found');
        }

        $mime = $contentType ?? self::detectMimeType($absPath);
        if (!headers_sent()) {
            http_response_code(200);
            header("Content-Type: {$mime}");
            header('Content-Length: ' . (string) filesize($absPath));
            if ($cacheControl !== null) {
                header("Cache-Control: {$cacheControl}");
            }
            $mtime = filemtime($absPath);
            if ($mtime !== false) {
                header('Last-Modified: ' . gmdate('D, d M Y H:i:s', $mtime) . ' GMT');
                header('ETag: "' . md5($absPath . '|' . $mtime . '|' . filesize($absPath)) . '"');
            }
        }
        readfile($absPath);
        exit;
    }

    public static function detectMimeType(string $path): string
    {
        $ext = strtolower(pathinfo($path, PATHINFO_EXTENSION));
        return match ($ext) {
            'html', 'htm' => 'text/html; charset=utf-8',
            'css' => 'text/css; charset=utf-8',
            'js', 'mjs' => 'application/javascript; charset=utf-8',
            'json' => 'application/json; charset=utf-8',
            'svg' => 'image/svg+xml',
            'png' => 'image/png',
            'jpg', 'jpeg' => 'image/jpeg',
            'webp' => 'image/webp',
            'gif' => 'image/gif',
            'ico' => 'image/x-icon',
            'pdf' => 'application/pdf',
            'txt' => 'text/plain; charset=utf-8',
            'xml' => 'application/xml; charset=utf-8',
            'doc' => 'application/msword',
            'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
            'ppt' => 'application/vnd.ms-powerpoint',
            'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
            'woff2' => 'font/woff2',
            'woff' => 'font/woff',
            default => (function_exists('mime_content_type') ? (mime_content_type($path) ?: 'application/octet-stream') : 'application/octet-stream'),
        };
    }
}
