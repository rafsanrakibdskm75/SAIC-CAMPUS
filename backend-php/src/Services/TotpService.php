<?php
declare(strict_types=1);

namespace SaicCampus\Services;

/**
 * RFC 6238 TOTP (SHA-1, 30s step, 6 digits) for optional MFA.
 * Secrets are base32; storage encryption is the caller's job (SecretBox).
 */
final class TotpService
{
    private const ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

    public static function generateSecret(): string
    {
        return self::base32Encode(random_bytes(20));
    }

    public static function otpauthUrl(string $secret, string $account): string
    {
        return 'otpauth://totp/' . rawurlencode('SAIC CAMPUS:' . $account)
            . '?secret=' . $secret . '&issuer=' . rawurlencode('SAIC CAMPUS')
            . '&algorithm=SHA1&digits=6&period=30';
    }

    public static function verify(string $secret, string $code, ?int $time = null): bool
    {
        $code = preg_replace('/\s+/', '', trim($code)) ?? '';
        if (preg_match('/^\d{6}$/', $code) !== 1) {
            return false;
        }
        $key = self::base32Decode($secret);
        if ($key === '') {
            return false;
        }
        $counter = intdiv($time ?? time(), 30);
        foreach ([$counter - 1, $counter, $counter + 1] as $c) {
            if (hash_equals(self::codeForCounter($key, $c), $code)) {
                return true;
            }
        }
        return false;
    }

    public static function codeForCounter(string $key, int $counter): string
    {
        $binary = pack('J', $counter);
        $hash = hash_hmac('sha1', $binary, $key, true);
        $offset = ord($hash[19]) & 0x0f;
        $value = ((ord($hash[$offset]) & 0x7f) << 24)
            | ((ord($hash[$offset + 1]) & 0xff) << 16)
            | ((ord($hash[$offset + 2]) & 0xff) << 8)
            | (ord($hash[$offset + 3]) & 0xff);
        return str_pad((string) ($value % 1000000), 6, '0', STR_PAD_LEFT);
    }

    public static function base32Encode(string $data): string
    {
        $bits = 0;
        $value = 0;
        $out = '';
        foreach (str_split($data) as $char) {
            $value = ($value << 8) | ord($char);
            $bits += 8;
            while ($bits >= 5) {
                $out .= self::ALPHABET[($value >> ($bits - 5)) & 31];
                $bits -= 5;
            }
        }
        if ($bits > 0) {
            $out .= self::ALPHABET[($value << (5 - $bits)) & 31];
        }
        return $out;
    }

    public static function base32Decode(string $secret): string
    {
        $secret = strtoupper(preg_replace('/[^A-Za-z2-7]/', '', $secret) ?? '');
        $bits = 0;
        $value = 0;
        $out = '';
        foreach (str_split($secret) as $char) {
            $pos = strpos(self::ALPHABET, $char);
            if ($pos === false) {
                return '';
            }
            $value = ($value << 5) | $pos;
            $bits += 5;
            if ($bits >= 8) {
                $out .= chr(($value >> ($bits - 8)) & 0xff);
                $bits -= 8;
            }
        }
        return $out;
    }
}
