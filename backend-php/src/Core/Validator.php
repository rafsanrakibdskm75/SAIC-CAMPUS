<?php
declare(strict_types=1);

namespace SaicCampus\Core;

final class Validator
{
    public const UUID_REGEX = '/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i';

    public static function isEmail(mixed $value): bool
    {
        if (!is_string($value)) {
            return false;
        }
        return filter_var(trim($value), FILTER_VALIDATE_EMAIL) !== false;
    }

    /** Escape LIKE wildcards so a search for % or _ matches literally. */
    public static function likeContains(string $value): string
    {
        return '%' . addcslashes($value, '\\%_') . '%';
    }

    public static function isUuid(mixed $value): bool
    {
        return is_string($value) && preg_match(self::UUID_REGEX, trim($value)) === 1;
    }

    public static function isEmailList(mixed $value): bool
    {
        if (!is_string($value)) {
            return false;
        }
        $trimmed = trim($value);
        if (strlen($trimmed) < 3) {
            return false;
        }
        $parts = array_filter(array_map('trim', explode(',', $trimmed)), static fn(string $s) => $s !== '');
        if (empty($parts)) {
            return false;
        }
        foreach ($parts as $email) {
            if (!self::isEmail($email)) {
                return false;
            }
        }
        return true;
    }

    public static function strLenBetween(mixed $value, int $min, int $max = 100000): bool
    {
        if (!is_string($value)) {
            return false;
        }
        $len = mb_strlen(trim($value));
        return $len >= $min && $len <= $max;
    }
}
