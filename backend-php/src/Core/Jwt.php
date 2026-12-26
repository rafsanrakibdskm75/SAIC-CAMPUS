<?php
declare(strict_types=1);

namespace SaicCampus\Core;

use RuntimeException;

/**
 * Dependency-free HS256 JWT implementation compatible with jsonwebtoken (Node.js).
 */
final class Jwt
{
    public const ISSUER = 'saic-campus';
    public const AUDIENCE = 'saic-campus-users';

    public static function base64UrlEncode(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }

    public static function base64UrlDecode(string $data): string
    {
        $remainder = strlen($data) % 4;
        if ($remainder > 0) {
            $data .= str_repeat('=', 4 - $remainder);
        }
        $decoded = base64_decode(strtr($data, '-_', '+/'), true);
        if ($decoded === false) {
            throw new RuntimeException('Invalid base64url segment');
        }
        return $decoded;
    }

    public static function parseTtlSeconds(string|int $ttl): int
    {
        if (is_int($ttl) || ctype_digit((string) $ttl)) {
            return max(1, (int) $ttl);
        }
        $str = strtolower(trim((string) $ttl));
        if (preg_match('/^(\d+)\s*(s|m|h|d)$/', $str, $m)) {
            $num = (int) $m[1];
            return match ($m[2]) {
                's' => $num,
                'm' => $num * 60,
                'h' => $num * 3600,
                default => $num * 86400,
            };
        }
        return 900;
    }

    /**
     * @param array<string, mixed> $payload
     */
    public static function sign(array $payload, string $secret, string|int $expiresIn = '15m'): string
    {
        $now = time();
        $header = ['alg' => 'HS256', 'typ' => 'JWT'];
        $claims = array_merge($payload, [
            'iss' => self::ISSUER,
            'aud' => self::AUDIENCE,
            'iat' => $now,
            'nbf' => $now,
            'exp' => $now + self::parseTtlSeconds($expiresIn),
        ]);

        $h64 = self::base64UrlEncode((string) json_encode($header));
        $p64 = self::base64UrlEncode((string) json_encode($claims));
        $sig = hash_hmac('sha256', "{$h64}.{$p64}", $secret, true);
        $s64 = self::base64UrlEncode($sig);

        return "{$h64}.{$p64}.{$s64}";
    }

    /**
     * @return array<string, mixed>
     */
    public static function verify(string $token, string $secret): array
    {
        $parts = explode('.', $token);
        if (count($parts) !== 3) {
            throw new RuntimeException('Malformed JWT');
        }
        [$h64, $p64, $s64] = $parts;

        $header = json_decode(self::base64UrlDecode($h64), true);
        if (!is_array($header) || ($header['alg'] ?? '') !== 'HS256') {
            throw new RuntimeException('Unsupported JWT algorithm');
        }

        $expected = hash_hmac('sha256', "{$h64}.{$p64}", $secret, true);
        $actual = self::base64UrlDecode($s64);
        if (!hash_equals($expected, $actual)) {
            throw new RuntimeException('Invalid JWT signature');
        }

        $payload = json_decode(self::base64UrlDecode($p64), true);
        if (!is_array($payload)) {
            throw new RuntimeException('Invalid JWT payload');
        }

        if (($payload['iss'] ?? '') !== self::ISSUER || ($payload['aud'] ?? '') !== self::AUDIENCE) {
            throw new RuntimeException('Invalid JWT issuer or audience');
        }
        if (isset($payload['nbf']) && time() < (int) $payload['nbf']) {
            throw new RuntimeException('JWT not yet valid');
        }
        if (!isset($payload['exp']) || time() > (int) $payload['exp']) {
            throw new RuntimeException('JWT expired');
        }

        return $payload;
    }
}
