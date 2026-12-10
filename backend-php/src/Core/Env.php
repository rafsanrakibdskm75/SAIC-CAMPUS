<?php
declare(strict_types=1);

namespace SaicCampus\Core;

final class Env
{
    private static bool $loaded = false;
    private static array $values = [];

    public static function load(?string $envPath = null): void
    {
        if (self::$loaded) {
            return;
        }
        $root = dirname(__DIR__, 2);

        // 1. Load .env file first (also checks common Windows/cPanel variants if .env is missing)
        $envCandidates = $envPath !== null
            ? [$envPath]
            : [
                $root . DIRECTORY_SEPARATOR . '.env',
                $root . DIRECTORY_SEPARATOR . '.env.production',
                $root . DIRECTORY_SEPARATOR . '.env.local',
                $root . DIRECTORY_SEPARATOR . '.env.txt',
            ];

        foreach ($envCandidates as $candidate) {
            if (!is_file($candidate) || !is_readable($candidate)) {
                continue;
            }
            $raw = file_get_contents($candidate);
            if ($raw === false) {
                continue;
            }
            $raw = preg_replace('/^\xEF\xBB\xBF/', '', $raw) ?? $raw;
            $lines = preg_split('/\r\n|\r|\n/', $raw) ?: [];
            foreach ($lines as $line) {
                $trimmed = trim($line);
                if ($trimmed === '' || str_starts_with($trimmed, '#')) {
                    continue;
                }
                if (str_starts_with($trimmed, 'export ')) {
                    $trimmed = trim(substr($trimmed, 7));
                }
                $eqPos = strpos($trimmed, '=');
                if ($eqPos === false) {
                    continue;
                }
                $key = trim(substr($trimmed, 0, $eqPos));
                $val = trim(substr($trimmed, $eqPos + 1));
                if (
                    strlen($val) >= 2 && (
                        (str_starts_with($val, '"') && str_ends_with($val, '"')) ||
                        (str_starts_with($val, "'") && str_ends_with($val, "'"))
                    )
                ) {
                    $val = substr($val, 1, -1);
                }
                if ($key !== '') {
                    self::$values[$key] = $val;
                    $_ENV[$key] = $val;
                    if (function_exists('putenv')) {
                        @putenv("{$key}={$val}");
                    }
                }
            }
            break;
        }

        // 2. Optional PHP array config (config.php / env.php) overrides .env if present (most reliable on shared hosting)
        foreach (['config.php', 'env.php'] as $phpFile) {
            $phpConfigPath = $root . DIRECTORY_SEPARATOR . $phpFile;
            if (is_file($phpConfigPath) && is_readable($phpConfigPath)) {
                $cfgArr = require $phpConfigPath;
                if (is_array($cfgArr)) {
                    foreach ($cfgArr as $k => $v) {
                        $key = trim((string) $k);
                        if ($key !== '') {
                            $strVal = (string) $v;
                            self::$values[$key] = $strVal;
                            $_ENV[$key] = $strVal;
                            if (function_exists('putenv')) {
                                @putenv("{$key}={$strVal}");
                            }
                        }
                    }
                }
            }
        }

        self::$loaded = true;
    }

    public static function get(string $key, mixed $default = null): mixed
    {
        self::load();
        if (array_key_exists($key, self::$values)) {
            return self::$values[$key];
        }
        if (array_key_exists($key, $_ENV)) {
            return $_ENV[$key];
        }
        $envVal = getenv($key);
        if ($envVal !== false) {
            return $envVal;
        }
        if (array_key_exists($key, $_SERVER) && is_scalar($_SERVER[$key])) {
            return $_SERVER[$key];
        }
        return $default;
    }

    /**
     * Non-sensitive diagnostics to help debug missing .env / config.php on shared hosting.
     *
     * @return array<string, mixed>
     */
    public static function diagnostics(): array
    {
        self::load();
        $root = self::rootDir();
        $files = [];
        foreach (['config.php', 'env.php', '.env', '.env.production', '.env.local', '.env.txt'] as $name) {
            $p = $root . DIRECTORY_SEPARATOR . $name;
            $files[$name] = is_file($p) ? (is_readable($p) ? 'FOUND_READABLE' : 'FOUND_NOT_READABLE') : 'MISSING';
        }
        return [
            'rootDir' => $root,
            'files' => $files,
            'loadedKeyCount' => count(self::$values),
            'hasInstallSecret' => array_key_exists('INSTALL_SECRET', self::$values) || getenv('INSTALL_SECRET') !== false || array_key_exists('INSTALL_SECRET', $_ENV),
        ];
    }

    public static function str(string $key, string $default = ''): string
    {
        $v = self::get($key, $default);
        return trim((string) ($v ?? $default));
    }

    public static function int(string $key, int $default = 0): int
    {
        $v = self::get($key);
        if ($v === null || $v === '') {
            return $default;
        }
        return (int) $v;
    }

    public static function bool(string $key, bool $default = false): bool
    {
        $v = self::get($key);
        if ($v === null || $v === '') {
            return $default;
        }
        return in_array(strtolower(trim((string) $v)), ['true', '1', 'yes', 'on'], true);
    }

    public static function nodeEnv(): string
    {
        $v = strtolower(self::str('NODE_ENV', self::str('APP_ENV', 'development')));
        return in_array($v, ['development', 'test', 'production'], true) ? $v : 'development';
    }

    public static function isProd(): bool
    {
        return self::nodeEnv() === 'production';
    }

    /**
     * @return array{host:string,port:int,user:string,password:string,database:string}
     */
    public static function getMysqlConfig(): array
    {
        $dbUrl = self::str('DATABASE_URL', '');
        if ($dbUrl !== '') {
            $parsed = parse_url($dbUrl);
            if (is_array($parsed) && !empty($parsed['host'])) {
                return [
                    'host' => (string) ($parsed['host'] ?? self::str('DB_HOST', 'localhost')),
                    'port' => (int) ($parsed['port'] ?? self::int('DB_PORT', 3306)),
                    'user' => urldecode((string) ($parsed['user'] ?? self::str('DB_USER', 'root'))),
                    'password' => urldecode((string) ($parsed['pass'] ?? (string) self::get('DB_PASSWORD', ''))),
                    'database' => ltrim((string) ($parsed['path'] ?? ''), '/') ?: self::str('DB_NAME', 'saic_campus_dev'),
                ];
            }
        }

        return [
            'host' => self::str('DB_HOST', 'localhost'),
            'port' => self::int('DB_PORT', 3306),
            'user' => self::str('DB_USER', 'root'),
            'password' => (string) self::get('DB_PASSWORD', ''),
            'database' => self::str('DB_NAME', 'saic_campus_dev'),
        ];
    }

    public static function rootDir(): string
    {
        return dirname(__DIR__, 2);
    }

    public static function storageRoot(): string
    {
        $rel = self::str('STORAGE_LOCAL_ROOT', './storage');
        if (preg_match('#^([A-Za-z]:[\\\\/]|/)#', $rel)) {
            return rtrim($rel, '/\\');
        }
        return self::rootDir() . DIRECTORY_SEPARATOR . ltrim(str_replace(['./', '.\\'], '', $rel), '/\\');
    }

    public static function publicDir(): string
    {
        return self::rootDir() . DIRECTORY_SEPARATOR . 'public';
    }
}
