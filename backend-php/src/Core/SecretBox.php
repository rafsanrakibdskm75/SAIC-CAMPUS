<?php
declare(strict_types=1);

namespace SaicCampus\Core;

use RuntimeException;

/**
 * Authenticated encryption for secrets stored in the database
 * (currently the SMTP password in platform_settings).
 *
 * Format: enc:v1:<base64(iv | tag | ciphertext)> using AES-256-GCM with a
 * key derived from the supplied key material. Values without the prefix are
 * treated as legacy plaintext so existing installs keep working until the
 * secret is saved again from the admin panel.
 */
final class SecretBox
{
    private const PREFIX = 'enc:v1:';
    private const CIPHER = 'aes-256-gcm';

    public static function isEncrypted(string $value): bool
    {
        return str_starts_with($value, self::PREFIX);
    }

    public static function encrypt(string $plain, string $keyMaterial): string
    {
        if ($plain === '') {
            return '';
        }
        if (!in_array(self::CIPHER, openssl_get_cipher_methods(), true)) {
            throw new RuntimeException('AES-256-GCM is not available in this PHP build');
        }
        $iv = random_bytes(12);
        $tag = '';
        $cipher = openssl_encrypt($plain, self::CIPHER, self::key($keyMaterial), OPENSSL_RAW_DATA, $iv, $tag);
        if ($cipher === false) {
            throw new RuntimeException('Could not encrypt secret');
        }
        return self::PREFIX . base64_encode($iv . $tag . $cipher);
    }

    public static function decrypt(string $stored, string $keyMaterial): string
    {
        if (!self::isEncrypted($stored)) {
            return $stored;
        }
        $raw = base64_decode(substr($stored, strlen(self::PREFIX)), true);
        if ($raw === false || strlen($raw) <= 28) {
            return '';
        }
        $iv = substr($raw, 0, 12);
        $tag = substr($raw, 12, 16);
        $cipher = substr($raw, 28);
        $plain = openssl_decrypt($cipher, self::CIPHER, self::key($keyMaterial), OPENSSL_RAW_DATA, $iv, $tag);
        return $plain === false ? '' : $plain;
    }

    private static function key(string $keyMaterial): string
    {
        return hash('sha256', $keyMaterial, true);
    }
}
