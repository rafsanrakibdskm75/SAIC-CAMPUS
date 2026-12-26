<?php
declare(strict_types=1);

namespace SaicCampus\Middleware;

use SaicCampus\Core\Cache;
use SaicCampus\Core\Env;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Validator;

final class SecurityMiddleware
{
    private const FORBIDDEN_KEYS = ['__proto__', 'constructor', 'prototype'];

    private const SCANNER_UA_REGEX =
        '/(sqlmap|nikto|acunetix|nessus|masscan|nmap|wpscan|dirbuster|gobuster|ffuf|havij|netsparker|appscan|zgrab)/i';

    private const PROBE_PATH_REGEX =
        '/(\/\.(env|git|htaccess|htpasswd|DS_Store)|wp-login\.php|wp-admin|xmlrpc\.php|phpmyadmin|adminer\.php|\/etc\/passwd|\.\.%2f|\.\.\/|\.\.\\\\)/i';

    private const SQLI_QUERY_REGEX =
        '/(\bunion\b\s+\bselect\b|\bor\b\s+[\'"]?\d+[\'"]?\s*=\s*[\'"]?\d+[\'"]?\s*(--|#|\/\*)|\bsleep\s*\(|\bbenchmark\s*\(|\bwaitfor\s+delay\b|\bload_file\s*\(|\binto\s+(out|dump)file\b|;\s*(drop|truncate|alter|delete)\s+table\b)/i';

    private const XSS_PATTERN_REGEX = '/(<\s*script\b|javascript\s*:|on(error|load|click|mouseover)\s*=)/i';

    private const MAX_FAILED_LOGINS = 5;
    private const MAX_FAILED_OTP = 5;
    private const LOCKOUT_MS = 15 * 60 * 1000;
    private const LOCKOUT_ALERT_COOLDOWN_MS = 60 * 60 * 1000;
    private const RESEND_COOLDOWN_MS = 30 * 1000;
    private const ESCALATING_BAN_MINUTES = [10, 20, 25];
    private const PASSWORD_COST_DEFAULT = 12;

    private static ?string $cspNonce = null;

    public static function cspNonce(): string
    {
        if (self::$cspNonce === null) {
            self::$cspNonce = rtrim(strtr(base64_encode(random_bytes(18)), '+/', '-_'), '=');
        }
        return self::$cspNonce;
    }

    public static function applySecurityHeaders(): void
    {
        if (headers_sent()) {
            return;
        }
        header_remove('X-Powered-By');
        header('X-Content-Type-Options: nosniff');
        header('X-Frame-Options: DENY');
        header('Referrer-Policy: strict-origin-when-cross-origin');
        header('Cross-Origin-Resource-Policy: same-origin');
        header('Permissions-Policy: camera=(), microphone=(), geolocation=()');
        header('X-Permitted-Cross-Domain-Policies: none');

        if (Env::isProd()) {
            header('Strict-Transport-Security: max-age=15552000; includeSubDomains');
        }

        header('Content-Security-Policy: ' . self::contentSecurityPolicy());
    }

    /**
     * Strict CSP: scripts only from same-origin files or per-response nonce.
     * Inline event-handler attributes (onclick/onerror/...) are intentionally
     * forbidden, so markup must bind listeners from JS instead.
     */
    public static function contentSecurityPolicy(): string
    {
        return implode('; ', [
            "default-src 'self'",
            "script-src 'self' 'nonce-" . self::cspNonce() . "'",
            "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com",
            "font-src 'self' https://fonts.gstatic.com data:",
            "img-src 'self' data: https:",
            "connect-src 'self'",
            "frame-src 'self' https://bteb.gov.bd https://*.bteb.gov.bd https://btebadmission.gov.bd https://btebresultszone.com https://*.gov.bd",
            "object-src 'none'",
            "frame-ancestors 'none'",
            "base-uri 'self'",
        ]);
    }

    /**
     * Credentialed CORS is allowlist-only. An empty list or '*' must never
     * reflect an arbitrary Origin back with credentials allowed.
     *
     * @param array<int,string> $allowed
     */
    public static function isOriginAllowed(string $origin, array $allowed): bool
    {
        if ($origin === '' || $allowed === [] || in_array('*', $allowed, true)) {
            return false;
        }
        return in_array($origin, $allowed, true);
    }

    public static function applyCors(Request $req): void
    {
        $origin = $req->header('origin');
        $allowedRaw = Env::str('CORS_ORIGINS', 'http://localhost:3000,http://localhost:3001');
        $allowed = array_values(array_filter(array_map('trim', explode(',', $allowedRaw))));

        if ($origin !== '') {
            Response::setHeader('Vary', 'Origin');
            if (self::isOriginAllowed($origin, $allowed)) {
                Response::setHeader('Access-Control-Allow-Origin', $origin);
                Response::setHeader('Access-Control-Allow-Credentials', 'true');
            }
        }
        Response::setHeader('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS');
        Response::setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization, X-Requested-With, X-CSRF-Token');

        if ($req->method === 'OPTIONS') {
            http_response_code(204);
            exit;
        }
    }

    public static function securityShield(Request $req): void
    {
        $ua = $req->header('user-agent');
        if ($ua !== '' && preg_match(self::SCANNER_UA_REGEX, $ua) === 1) {
            Response::fail(403, 'SECURITY_BLOCKED', 'Automated vulnerability scanner traffic is not permitted');
        }

        if (preg_match(self::PROBE_PATH_REGEX, $req->originalUrl) === 1) {
            Response::fail(403, 'SECURITY_BLOCKED', 'Suspicious path probe blocked');
        }

        // Collapse duplicate query parameters (HPP) & sanitize
        foreach ($req->query as $k => $v) {
            if (in_array((string) $k, self::FORBIDDEN_KEYS, true)) {
                unset($req->query[$k]);
                continue;
            }
            if (is_array($v)) {
                $req->query[$k] = end($v);
            }
        }
        $req->query = self::sanitizeValue($req->query);
        $req->body = self::sanitizeValue($req->body);

        // Regex payload blocking is opt-in (WAF_PAYLOAD_FILTER=true). Prepared
        // statements and output escaping are the real SQLi/XSS defenses; the
        // regexes reject legitimate content such as "sleep(8)" or "or 1=1"
        // in notices, messages and bios, so they are off by default.
        if (self::payloadFilterEnabled()) {
            if (self::inspectForAttackPayload($req->query) !== null) {
                Response::fail(400, 'MALICIOUS_INPUT', 'Request blocked by security filter');
            }

            if (!empty($req->body)) {
                $bodyCopy = $req->body;
                unset($bodyCopy['password'], $bodyCopy['currentPassword'], $bodyCopy['newPassword']);
                if (self::inspectForAttackPayload($bodyCopy) !== null) {
                    Response::fail(400, 'MALICIOUS_INPUT', 'Request payload blocked by security filter');
                }
            }
        }
    }

    public static function payloadFilterEnabled(): bool
    {
        return Env::bool('WAF_PAYLOAD_FILTER', false);
    }

    /**
     * Exposed for tests/diagnostics: returns the matched pattern name or null.
     */
    public static function containsAttackPayload(mixed $value): ?string
    {
        return self::inspectForAttackPayload($value);
    }

    private static function sanitizeValue(mixed $value, int $depth = 0): mixed
    {
        if ($depth > 10 || $value === null) {
            return $value;
        }
        if (is_string($value)) {
            return str_replace("\0", '', $value);
        }
        if (is_array($value)) {
            $clean = [];
            foreach ($value as $k => $v) {
                if (is_string($k) && in_array($k, self::FORBIDDEN_KEYS, true)) {
                    continue;
                }
                $clean[$k] = self::sanitizeValue($v, $depth + 1);
            }
            return $clean;
        }
        return $value;
    }

    private static function inspectForAttackPayload(mixed $value, int $depth = 0): ?string
    {
        if ($depth > 8 || $value === null) {
            return null;
        }
        if (is_string($value)) {
            if (preg_match(self::SQLI_QUERY_REGEX, $value) === 1) {
                return 'SQLI_PATTERN';
            }
            if (preg_match(self::XSS_PATTERN_REGEX, $value) === 1) {
                return 'XSS_PATTERN';
            }
            return null;
        }
        if (is_array($value)) {
            foreach ($value as $item) {
                $hit = self::inspectForAttackPayload($item, $depth + 1);
                if ($hit !== null) {
                    return $hit;
                }
            }
        }
        return null;
    }

    public static function validateUuidParams(Request $req): void
    {
        foreach ($req->params as $key => $value) {
            if ($key === 'id' || str_ends_with($key, 'Id')) {
                if (is_string($value) && !Validator::isUuid($value)) {
                    Response::fail(400, 'INVALID_ID', "Parameter '{$key}' must be a valid UUID");
                }
            }
        }
    }

    public static function rateLimit(
        Request $req,
        string $bucket,
        int $maxRequests,
        int $windowMs,
        string $code = 'RATE_LIMITED',
        string $message = 'Too many requests, please retry shortly.',
        ?string $subject = null
    ): void {
        $maxRequests = max(1, $maxRequests);
        // Optional subject (e.g. an account email) is hashed so cache
        // filenames never contain PII and long values stay bounded.
        $key = "rl:{$bucket}:" . ($subject !== null ? hash('sha256', $subject) : $req->ip);
        $now = (int) (microtime(true) * 1000);
        $state = Cache::mutate($key, static function ($prev) use ($now, $windowMs) {
            if (!is_array($prev) || ($prev['resetAt'] ?? 0) <= $now) {
                $next = ['count' => 1, 'resetAt' => $now + $windowMs];
            } else {
                $next = ['count' => (int) $prev['count'] + 1, 'resetAt' => (int) $prev['resetAt']];
            }
            return [$next, max(1000, (int) $next['resetAt'] - $now)];
        });

        $remainingMs = max(1000, (int) $state['resetAt'] - $now);

        $remaining = max(0, $maxRequests - (int) $state['count']);
        Response::setHeader('RateLimit-Limit', (string) $maxRequests);
        Response::setHeader('RateLimit-Remaining', (string) $remaining);
        Response::setHeader('RateLimit-Reset', (string) ceil($remainingMs / 1000));

        if ((int) $state['count'] > $maxRequests) {
            Response::setHeader('Retry-After', (string) max(1, (int) ceil($remainingMs / 1000)));
            Response::fail(429, $code, $message);
        }
    }

    public static function apiLimiter(): callable
    {
        return static function (Request $req): void {
            // Default 600/min per IP so a whole campus behind one NAT IP can
            // load the app without throttling itself. Override per deployment.
            self::rateLimit(
                $req,
                'api_v1',
                max(60, Env::int('API_RATE_LIMIT_PER_MINUTE', 600)),
                60_000,
                'RATE_LIMITED',
                'Too many requests, please retry shortly.'
            );
        };
    }

    public static function authLoginLimiter(): callable
    {
        return static function (Request $req): void {
            self::rateLimit(
                $req,
                'auth_login',
                max(10, Env::int('AUTH_LOGIN_IP_LIMIT', 60)),
                15 * 60 * 1000,
                'TOO_MANY_ATTEMPTS',
                'Too many login attempts from this network. Please wait a few minutes.'
            );
        };
    }

    /**
     * Per-account login throttle. Complements the per-IP limiter so a
     * distributed attack cannot brute-force one account, while a campus
     * behind a shared NAT IP does not lock itself out.
     */
    public static function enforceLoginAccountLimit(Request $req, string $email): void
    {
        $normalized = strtolower(trim($email));
        if ($normalized === '') {
            return;
        }
        self::rateLimit(
            $req,
            'auth_login_account',
            max(5, Env::int('AUTH_LOGIN_ACCOUNT_LIMIT', 12)),
            15 * 60 * 1000,
            'TOO_MANY_ATTEMPTS',
            'Too many login attempts for this account. Please wait a few minutes.',
            $normalized
        );
    }

    public static function authRecoveryLimiter(): callable
    {
        return static function (Request $req): void {
            self::rateLimit(
                $req,
                'auth_recovery',
                max(10, Env::int('AUTH_RECOVERY_IP_LIMIT', 60)),
                15 * 60 * 1000,
                'TOO_MANY_ATTEMPTS',
                'Too many recovery attempts from this network. Please wait a few minutes.'
            );
        };
    }

    public static function registerLimiter(): callable
    {
        return static function (Request $req): void {
            self::rateLimit(
                $req,
                'register',
                max(5, Env::int('AUTH_REGISTER_IP_LIMIT', 60)),
                60 * 60 * 1000,
                'TOO_MANY_REGISTRATIONS',
                'Too many registration requests from this network. Please wait a while.'
            );
        };
    }

    private static function lockoutKey(string $email, string $ip): string
    {
        return 'lockout:' . hash('sha256', strtolower(trim($email)) . '|' . trim($ip));
    }

    /**
     * Progressive delay after repeated failures for the same account+IP.
     * Keying by account+IP stops an attacker on another network from locking
     * a student out, while the per-account throttle caps distributed guessing.
     */
    private static function lockoutDelayMs(int $failures): int
    {
        if ($failures < self::MAX_FAILED_LOGINS) {
            return 0;
        }
        $step = min($failures - self::MAX_FAILED_LOGINS, 6);
        return min(self::LOCKOUT_MS, 30_000 * (2 ** $step));
    }

    public static function accountLockoutRetryAfter(string $email, string $ip = ''): int
    {
        $state = Cache::get(self::lockoutKey($email, $ip));
        if (!is_array($state)) {
            return 0;
        }
        $lockedUntil = (int) ($state['lockedUntil'] ?? 0);
        $now = (int) (microtime(true) * 1000);
        if ($lockedUntil <= $now) {
            return 0;
        }
        return (int) ceil(($lockedUntil - $now) / 1000);
    }

    public static function checkAccountLockout(string $email, string $ip = ''): bool
    {
        return self::accountLockoutRetryAfter($email, $ip) > 0;
    }

    /**
     * @return array{count:int,justLocked:bool,retryAfterSeconds:int}
     */
    public static function recordFailedLogin(string $email, string $ip = ''): array
    {
        $key = self::lockoutKey($email, $ip);
        $now = (int) (microtime(true) * 1000);
        $state = Cache::mutate($key, static function ($prev) use ($now) {
            $count = (is_array($prev) ? (int) ($prev['count'] ?? 0) : 0) + 1;
            $delayMs = self::lockoutDelayMs($count);
            $next = [
                'count' => $count,
                'lockedUntil' => $delayMs > 0 ? $now + $delayMs : 0,
            ];
            return [$next, max(self::LOCKOUT_MS, $delayMs)];
        });
        $count = (int) $state['count'];
        return [
            'count' => $count,
            'justLocked' => $count === self::MAX_FAILED_LOGINS,
            'retryAfterSeconds' => self::accountLockoutRetryAfter($email, $ip),
        ];
    }

    public static function clearFailedLogins(string $email, string $ip = ''): void
    {
        Cache::delete(self::lockoutKey($email, $ip));
    }

    /**
     * Send at most one lockout alert email per account per hour so failed
     * logins cannot be used as a mail-spam amplifier.
     */
    public static function claimLockoutAlert(string $email): bool
    {
        $key = 'lockout-alert:' . hash('sha256', strtolower(trim($email)));
        if (Cache::get($key) !== null) {
            return false;
        }
        Cache::set($key, 1, self::LOCKOUT_ALERT_COOLDOWN_MS);
        return true;
    }

    public static function passwordCost(): int
    {
        return max(10, min(15, Env::int('BCRYPT_COST', self::PASSWORD_COST_DEFAULT)));
    }

    public static function hashPassword(string $password): string
    {
        return password_hash($password, PASSWORD_BCRYPT, ['cost' => self::passwordCost()]);
    }

    public static function passwordNeedsRehash(string $hash): bool
    {
        return $hash !== '' && password_needs_rehash($hash, PASSWORD_BCRYPT, ['cost' => self::passwordCost()]);
    }

    public static function checkOtpLockout(string $email, string $purpose): bool
    {
        $state = Cache::get("otp-lock:{$purpose}:{$email}");
        return is_array($state) && ((int) ($state['count'] ?? 0) >= self::MAX_FAILED_OTP);
    }

    public static function recordFailedOtp(string $email, string $purpose): void
    {
        $key = "otp-lock:{$purpose}:{$email}";
        Cache::mutate($key, static function ($prev) {
            $next = ['count' => (is_array($prev) ? (int) ($prev['count'] ?? 0) : 0) + 1];
            return [$next, self::LOCKOUT_MS];
        });
    }

    public static function clearFailedOtp(string $email, string $purpose): void
    {
        Cache::delete("otp-lock:{$purpose}:{$email}");
    }

    public static function validatePasswordStrength(string $password): ?string
    {
        if (strlen($password) < 8) {
            return 'Password must be at least 8 characters long';
        }
        if (preg_match('/[A-Za-z]/', $password) !== 1 || preg_match('/\d/', $password) !== 1) {
            return 'Password must include at least one letter and one number';
        }
        $common = ['password123', '1234567890', 'qwerty1234', 'bangladesh', 'saic123456', 'student123', 'teacher123', 'admin12345', 'iloveyou12', 'football12', 'password', '12345678'];
        if (in_array(strtolower($password), $common, true)) {
            return 'That password is too common. Choose a different one';
        }
        return null;
    }

    /**
     * @return array{allowed:bool,code?:string,retryAfterSeconds?:int,message?:string}
     */
    public static function checkRecoveryRequestGuard(string $email): array
    {
        $now = (int) (microtime(true) * 1000);
        $state = Cache::get("rec-guard:{$email}");
        if (!is_array($state)) {
            $state = ['attempts' => 0, 'strikes' => 0, 'lastSentAt' => 0, 'bannedUntil' => 0];
        }

        if ((int) $state['bannedUntil'] > $now) {
            $remainingSec = (int) ceil(((int) $state['bannedUntil'] - $now) / 1000);
            $remainingMin = (int) ceil($remainingSec / 60);
            return [
                'allowed' => false,
                'code' => 'TEMP_BANNED',
                'retryAfterSeconds' => $remainingSec,
                'message' => "Too many reset code requests. Temporarily blocked for {$remainingMin} minute(s). Please try again later.",
            ];
        }

        $sinceLast = $now - (int) $state['lastSentAt'];
        if ((int) $state['lastSentAt'] > 0 && $sinceLast < self::RESEND_COOLDOWN_MS) {
            $waitSec = (int) ceil((self::RESEND_COOLDOWN_MS - $sinceLast) / 1000);
            return [
                'allowed' => false,
                'code' => 'COOLDOWN_ACTIVE',
                'retryAfterSeconds' => $waitSec,
                'message' => "Please wait {$waitSec} second(s) before requesting a new code.",
            ];
        }

        return ['allowed' => true];
    }

    /**
     * @return array{banned:bool,banMinutes?:int,retryAfterSeconds?:int,cooldownSeconds?:int}
     */
    public static function recordRecoveryRequest(string $email): array
    {
        $now = (int) (microtime(true) * 1000);
        $outcome = ['banned' => false, 'cooldownSeconds' => 30];
        Cache::mutate("rec-guard:{$email}", static function ($prev) use ($now, &$outcome): array {
            $state = is_array($prev)
                ? $prev
                : ['attempts' => 0, 'strikes' => 0, 'lastSentAt' => 0, 'bannedUntil' => 0];

            $state['attempts'] = (int) ($state['attempts'] ?? 0) + 1;
            $state['lastSentAt'] = $now;

            if ($state['attempts'] >= 3) {
                $idx = min((int) ($state['strikes'] ?? 0), count(self::ESCALATING_BAN_MINUTES) - 1);
                $banMinutes = self::ESCALATING_BAN_MINUTES[$idx];
                $state['strikes'] = (int) ($state['strikes'] ?? 0) + 1;
                $state['attempts'] = 0;
                $state['bannedUntil'] = $now + $banMinutes * 60 * 1000;
                $outcome = [
                    'banned' => true,
                    'banMinutes' => $banMinutes,
                    'retryAfterSeconds' => $banMinutes * 60,
                ];
            } else {
                $outcome = ['banned' => false, 'cooldownSeconds' => 30];
            }
            return [$state, 2 * 60 * 60 * 1000];
        });
        return $outcome;
    }
}
