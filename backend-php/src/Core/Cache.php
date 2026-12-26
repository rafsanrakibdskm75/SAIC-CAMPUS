<?php
declare(strict_types=1);

namespace SaicCampus\Core;

/**
 * File-backed TTL cache stored in storage/.cache so rate limiters,
 * account lockouts, OTP cooldowns, auth cache, and BTEB lookups persist across PHP requests.
 */
final class Cache
{
    private static ?string $cacheDir = null;

    private static function dir(): string
    {
        if (self::$cacheDir === null) {
            $dir = Env::storageRoot() . DIRECTORY_SEPARATOR . '.cache';
            if (!is_dir($dir)) {
                @mkdir($dir, 0775, true);
            }
            self::$cacheDir = $dir;
        }
        return self::$cacheDir;
    }

    private static function filePath(string $key): string
    {
        $safePrefix = preg_replace('/[^a-zA-Z0-9_-]/', '_', substr($key, 0, 32)) ?: 'k';
        $hash = hash('sha256', $key);
        return self::dir() . DIRECTORY_SEPARATOR . $safePrefix . '_' . $hash . '.json';
    }

    public static function get(string $key): mixed
    {
        $path = self::filePath($key);
        if (!is_file($path)) {
            return null;
        }
        $raw = @file_get_contents($path);
        if ($raw === false) {
            return null;
        }
        $entry = json_decode($raw, true);
        if (!is_array($entry) || !isset($entry['expiresAt'])) {
            @unlink($path);
            return null;
        }
        if ((int) (microtime(true) * 1000) > (int) $entry['expiresAt']) {
            @unlink($path);
            return null;
        }
        return $entry['value'] ?? null;
    }

    public static function set(string $key, mixed $value, int $ttlMs = 30000): bool
    {
        if ($ttlMs <= 0) {
            return true;
        }
        $path = self::filePath($key);
        $payload = json_encode([
            'key' => $key,
            'expiresAt' => (int) (microtime(true) * 1000) + $ttlMs,
            'value' => $value,
        ], JSON_UNESCAPED_UNICODE);

        $written = false;
        if ($payload !== false) {
            $written = @file_put_contents($path, $payload, LOCK_EX) !== false;
        }
        // Probabilistic lightweight GC (~1% of writes) to prevent inode leaks
        if (mt_rand(1, 100) === 1) {
            self::gcExpired();
        }
        return $written;
    }

    /**
     * Atomically read-modify-write a cache entry under an exclusive file
     * lock, so concurrent requests cannot lose increments (rate limits,
     * lockout counters). $fn receives the current value (or null) and
     * returns [newValue, ttlMs].
     */
    public static function mutate(string $key, callable $fn): mixed
    {
        $path = self::filePath($key);
        $lockPath = $path . '.lock';
        $lock = @fopen($lockPath, 'c');
        if ($lock === false) {
            // Fail closed: an unlocked read-modify-write lets concurrent
            // requests race past rate limits and lockout counters.
            throw new \RuntimeException('Cache lock unavailable; refusing unlocked mutation');
        }
        try {
            if (!flock($lock, LOCK_EX)) {
                throw new \RuntimeException('Cache lock could not be acquired');
            }
            [$value, $ttlMs] = $fn(self::get($key));
            if (!self::set($key, $value, (int) $ttlMs)) {
                throw new \RuntimeException('Cache write failed');
            }
            return $value;
        } finally {
            @flock($lock, LOCK_UN);
            @fclose($lock);
        }
    }

    public static function delete(string $key): void
    {
        $path = self::filePath($key);
        if (is_file($path)) {
            @unlink($path);
        }
        $lockPath = $path . '.lock';
        if (is_file($lockPath)) {
            @unlink($lockPath);
        }
    }

    public static function deleteByPrefix(string $prefix): void
    {
        $dir = self::dir();
        if (!is_dir($dir)) {
            return;
        }
        $files = @scandir($dir);
        if (!is_array($files)) {
            return;
        }
        $safePrefix = preg_replace('/[^a-zA-Z0-9_-]/', '_', substr($prefix, 0, 32)) ?: '';
        foreach ($files as $file) {
            if (!str_ends_with($file, '.json')) {
                continue;
            }
            if ($safePrefix !== '' && !str_starts_with($file, $safePrefix)) {
                continue;
            }
            $full = $dir . DIRECTORY_SEPARATOR . $file;
            $raw = @file_get_contents($full);
            if ($raw === false) {
                continue;
            }
            $entry = json_decode($raw, true);
            if (is_array($entry) && isset($entry['key']) && str_starts_with((string) $entry['key'], $prefix)) {
                @unlink($full);
                if (is_file($full . '.lock')) {
                    @unlink($full . '.lock');
                }
            }
        }
    }

    public static function gcExpired(int $maxScan = 150): void
    {
        $dir = self::dir();
        if (!is_dir($dir)) {
            return;
        }
        $files = @scandir($dir);
        if (!is_array($files)) {
            return;
        }
        $nowMs = (int) (microtime(true) * 1000);
        $nowSec = time();
        $scanned = 0;
        foreach ($files as $file) {
            if ($file === '.' || $file === '..') {
                continue;
            }
            if ($scanned >= $maxScan) {
                break;
            }
            $full = $dir . DIRECTORY_SEPARATOR . $file;
            if (str_ends_with($file, '.json')) {
                $scanned++;
                $raw = @file_get_contents($full);
                $entry = is_string($raw) ? json_decode($raw, true) : null;
                if (!is_array($entry) || !isset($entry['expiresAt']) || $nowMs > (int) $entry['expiresAt']) {
                    @unlink($full);
                    if (is_file($full . '.lock')) {
                        @unlink($full . '.lock');
                    }
                }
            } elseif (str_ends_with($file, '.lock')) {
                $scanned++;
                $baseJson = substr($full, 0, -5);
                $mtime = @filemtime($full);
                if (!is_file($baseJson) && ($mtime === false || ($nowSec - $mtime) > 3600)) {
                    @unlink($full);
                }
            }
        }
    }

    public static function clear(): void
    {
        $dir = self::dir();
        if (!is_dir($dir)) {
            return;
        }
        $files = @scandir($dir);
        if (!is_array($files)) {
            return;
        }
        foreach ($files as $file) {
            if (str_ends_with($file, '.json') || str_ends_with($file, '.lock')) {
                @unlink($dir . DIRECTORY_SEPARATOR . $file);
            }
        }
    }
}
