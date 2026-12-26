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
    public bool $trustedProxy = false;
    public ?array $user = null;
    public ?array $uploadedFile = null;

    /** '' at domain root, '/Backend' when installed in a subfolder (XAMPP htdocs\\Backend). */
    public static function basePath(): string
    {
        $scriptName = str_replace('\\', '/', (string) ($_SERVER['SCRIPT_NAME'] ?? '/index.php'));
        if (basename($scriptName) !== 'index.php') {
            return '';
        }
        $dir = rtrim(dirname($scriptName), '/');
        return ($dir === '' || $dir === '/' || $dir === '.') ? '' : $dir;
    }

    public static function capture(): self
    {
        $req = new self();
        $req->method = strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET');
        $req->originalUrl = (string) ($_SERVER['REQUEST_URI'] ?? '/');
        $parsedPath = parse_url($req->originalUrl, PHP_URL_PATH);
        $path = is_string($parsedPath) && $parsedPath !== '' ? $parsedPath : '/';

        // Strip subfolder prefix when deployed in a subdirectory on shared
        // hosting. Only when the front controller actually ran: under the
        // PHP built-in server SCRIPT_NAME is the requested path itself, and
        // stripping its directory would eat /assets, /api, and so on.
        $scriptName = str_replace('\\', '/', (string) ($_SERVER['SCRIPT_NAME'] ?? '/index.php'));
        if (basename($scriptName) === 'index.php') {
            $scriptDir = rtrim(dirname($scriptName), '/');
            if ($scriptDir !== '' && $scriptDir !== '/' && str_starts_with($path, $scriptDir . '/')) {
                $path = substr($path, strlen($scriptDir)) ?: '/';
            }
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

        // Client IP. Forwarded headers are only honoured when the direct
        // peer is a trusted proxy (loopback/private, or listed in
        // TRUSTED_PROXIES). Otherwise any visitor could spoof
        // X-Forwarded-For and walk around IP rate limits and lockouts.
        $remoteAddr = trim((string) ($_SERVER['REMOTE_ADDR'] ?? '127.0.0.1'));
        $req->trustedProxy = self::isTrustedProxy($remoteAddr, Env::str('TRUSTED_PROXIES', ''));
        $req->ip = self::resolveClientIp($remoteAddr, $req->header('x-forwarded-for'), $req->trustedProxy);

        // Parse request body (capped: JSON/form payloads here are small;
        // file uploads arrive via $_FILES and are size-checked there).
        // Also enforce cap on streamed/chunked reads where CONTENT_LENGTH is 0.
        $maxBodyBytes = 1024 * 1024;
        $contentLength = (int) ($_SERVER['CONTENT_LENGTH'] ?? 0);
        if ($contentLength > $maxBodyBytes && empty($_FILES)) {
            http_response_code(413);
            header('Content-Type: application/json; charset=utf-8');
            echo json_encode(['success' => false, 'error' => ['code' => 'PAYLOAD_TOO_LARGE', 'message' => 'Request body too large']]);
            exit;
        }
        $readBoundedInput = static function () use ($maxBodyBytes): string {
            $raw = file_get_contents('php://input', false, null, 0, $maxBodyBytes + 1);
            if (!is_string($raw)) {
                return '';
            }
            if (strlen($raw) > $maxBodyBytes) {
                http_response_code(413);
                header('Content-Type: application/json; charset=utf-8');
                echo json_encode(['success' => false, 'error' => ['code' => 'PAYLOAD_TOO_LARGE', 'message' => 'Request body too large']]);
                exit;
            }
            return $raw;
        };
        $contentType = strtolower($req->header('content-type'));
        if (str_contains($contentType, 'application/json')) {
            $raw = $readBoundedInput();
            if ($raw !== '') {
                $decoded = json_decode($raw, true);
                if (is_array($decoded)) {
                    $req->body = $decoded;
                }
            }
        } elseif (!empty($_POST)) {
            $req->body = $_POST;
        } else {
            $raw = $readBoundedInput();
            if ($raw !== '') {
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
        if ($this->trustedProxy) {
            $proto = strtolower(trim(explode(',', $this->header('x-forwarded-proto'))[0] ?? ''));
            if ($proto === 'https') {
                return true;
            }
        }
        return (!empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off')
            || ((int) ($_SERVER['SERVER_PORT'] ?? 80) === 443);
    }

    public function origin(): string
    {
        $proto = $this->isSecure() ? 'https' : 'http';
        $host = ($this->trustedProxy ? $this->header('x-forwarded-host') : '')
            ?: ($this->header('host') ?: 'localhost:3001');
        $host = strtolower(trim(explode(',', $host)[0]));
        if (preg_match('/^[a-z0-9.-]+(:\d{1,5})?$/', $host) !== 1) {
            $host = 'localhost:3001';
        }
        return "{$proto}://{$host}";
    }

    public static function resolveClientIp(string $remoteAddr, string $forwardedFor, bool $trustedProxy): string
    {
        if ($trustedProxy && trim($forwardedFor) !== '') {
            $first = trim(explode(',', $forwardedFor)[0]);
            if (filter_var($first, FILTER_VALIDATE_IP) !== false) {
                return $first;
            }
        }
        return $remoteAddr !== '' ? $remoteAddr : '127.0.0.1';
    }

    /**
     * @param string $trustedList Comma-separated IPs or CIDRs from TRUSTED_PROXIES.
     */
    public static function isTrustedProxy(string $remoteAddr, string $trustedList): bool
    {
        if (filter_var($remoteAddr, FILTER_VALIDATE_IP) === false) {
            return false;
        }
        foreach (array_filter(array_map('trim', explode(',', $trustedList))) as $entry) {
            if ($entry === $remoteAddr || self::ipInCidr($remoteAddr, $entry)) {
                return true;
            }
        }
        // A loopback/private peer means a local reverse proxy in front of
        // PHP (typical VPS / Docker setup), not a direct visitor.
        return filter_var(
            $remoteAddr,
            FILTER_VALIDATE_IP,
            FILTER_FLAG_NO_PRIV_RANGE | FILTER_FLAG_NO_RES_RANGE
        ) === false;
    }

    public static function ipInCidr(string $ip, string $cidr): bool
    {
        if (!str_contains($cidr, '/')) {
            return false;
        }
        [$subnet, $bitsRaw] = explode('/', $cidr, 2);
        $ipBin = @inet_pton($ip);
        $subnetBin = @inet_pton(trim($subnet));
        if ($ipBin === false || $subnetBin === false || strlen($ipBin) !== strlen($subnetBin)) {
            return false;
        }
        $bits = (int) $bitsRaw;
        $maxBits = strlen($ipBin) * 8;
        if ($bits < 0 || $bits > $maxBits) {
            return false;
        }
        $fullBytes = intdiv($bits, 8);
        if ($fullBytes > 0 && substr($ipBin, 0, $fullBytes) !== substr($subnetBin, 0, $fullBytes)) {
            return false;
        }
        $remaining = $bits % 8;
        if ($remaining === 0) {
            return true;
        }
        $mask = (0xFF << (8 - $remaining)) & 0xFF;
        return (ord($ipBin[$fullBytes]) & $mask) === (ord($subnetBin[$fullBytes]) & $mask);
    }
}
