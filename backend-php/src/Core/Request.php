<?php
declare(strict_types=1);

namespace SaicCampus\Core;

final class Request
{
    public string $method;
    public string $path;
    public string $originalUrl;
    public array $query = [];
    public array $body = [];
    public array $headers = [];
    public array $cookies = [];
    public array $params = [];
    public array $files = [];
    public string $ip = '';
    public ?array $user = null;
    public ?array $uploadedFile = null;

    public static function capture(): self
    {
        $req = new self();
        $req->method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
        $req->originalUrl = (string) ($_SERVER['REQUEST_URI'] ?? '/');
        $parsedPath = parse_url($req->originalUrl, PHP_URL_PATH);
        $path = is_string($parsedPath) && $parsedPath !== '' ? $parsedPath : '/';

        // Strip subfolder prefix when deployed in a subdirectory on shared hosting
        $scriptDir = str_replace('\\', '/', dirname((string) ($_SERVER['SCRIPT_NAME'] ?? '/index.php')));
        $scriptDir = rtrim($scriptDir, '/');
        if ($scriptDir !== '' && $scriptDir !== '/' && str_starts_with($path, $scriptDir)) {
            $path = substr($path, strlen($scriptDir)) ?: '/';
        }

        $req->path = $path === '/' ? '/' : rtrim($path, '/');

        $req->query = $_GET;
        $req->cookies = $_COOKIE;
        $req->files = $_FILES;

        // Collect normalized lowercase headers
        $headers = [];
        if (function_exists('getallheaders')) {
            foreach (getallheaders() as $k => $v) {
                $headers[strtolower((string) $k)] = is_array($v) ? implode(', ', $v) : (string) $v;
            }
        }
        foreach ($_SERVER as $k => $v) {
            if (str_starts_with($k, 'HTTP_')) {
                $name = strtolower(str_replace('_', '-', substr($k, 5)));
                if (!isset($headers[$name])) {
                    $headers[$name] = (string) $v;
                }
            }
        }
        if (isset($_SERVER['CONTENT_TYPE']) && !isset($headers['content-type'])) {
            $headers['content-type'] = (string) $_SERVER['CONTENT_TYPE'];
        }
        if (isset($_SERVER['REDIRECT_HTTP_AUTHORIZATION']) && !isset($headers['authorization'])) {
            $headers['authorization'] = (string) $_SERVER['REDIRECT_HTTP_AUTHORIZATION'];
        }
        if (isset($_SERVER['REDIRECT_REDIRECT_HTTP_AUTHORIZATION']) && !isset($headers['authorization'])) {
            $headers['authorization'] = (string) $_SERVER['REDIRECT_REDIRECT_HTTP_AUTHORIZATION'];
        }
        if (isset($_SERVER['HTTP_X_AUTH_TOKEN']) && !isset($headers['authorization'])) {
            $headers['authorization'] = 'Bearer ' . trim((string) $_SERVER['HTTP_X_AUTH_TOKEN']);
        }
        $req->headers = $headers;

        // Client IP (trust proxy)
        $xff = $req->header('x-forwarded-for');
        if ($xff !== '') {
            $parts = explode(',', $xff);
            $req->ip = trim($parts[0]);
        } else {
            $req->ip = (string) ($_SERVER['REMOTE_ADDR'] ?? '127.0.0.1');
        }

        // Parse request body
        $contentType = strtolower($req->header('content-type'));
        if (str_contains($contentType, 'application/json')) {
            $raw = file_get_contents('php://input');
            if (is_string($raw) && $raw !== '') {
                $decoded = json_decode($raw, true);
                if (is_array($decoded)) {
                    $req->body = $decoded;
                }
            }
        } elseif (!empty($_POST)) {
            $req->body = $_POST;
        } else {
            $raw = file_get_contents('php://input');
            if (is_string($raw) && $raw !== '') {
                if (str_starts_with(trim($raw), '{') || str_starts_with(trim($raw), '[')) {
                    $decoded = json_decode($raw, true);
                    if (is_array($decoded)) {
                        $req->body = $decoded;
                    }
                } else {
                    parse_str($raw, $parsed);
                    if (is_array($parsed)) {
                        $req->body = $parsed;
                    }
                }
            }
        }

        return $req;
    }

    public function header(string $name, string $default = ''): string
    {
        return $this->headers[strtolower($name)] ?? $default;
    }

    public function isSecure(): bool
    {
        $proto = strtolower(trim(explode(',', $this->header('x-forwarded-proto'))[0] ?? ''));
        if ($proto === 'https') {
            return true;
        }
        return (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off')
            || ((int) ($_SERVER['SERVER_PORT'] ?? 80) === 443);
    }

    public function origin(): string
    {
        $proto = $this->isSecure() ? 'https' : 'http';
        $host = $this->header('x-forwarded-host') ?: ($this->header('host') ?: 'localhost:3001');
        return "{$proto}://{$host}";
    }
}
