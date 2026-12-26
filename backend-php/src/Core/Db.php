<?php
declare(strict_types=1);

namespace SaicCampus\Core;

use PDO;
use PDOException;
use PDOStatement;
use Throwable;

final class Db
{
    private static ?PDO $pdo = null;

    public static function pdo(): PDO
    {
        if (self::$pdo instanceof PDO) {
            return self::$pdo;
        }

        $cfg = Env::getMysqlConfig();
        $dsn = sprintf(
            'mysql:host=%s;port=%d;dbname=%s;charset=utf8mb4',
            $cfg['host'],
            $cfg['port'],
            $cfg['database']
        );

        $pdo = new PDO($dsn, $cfg['user'], $cfg['password'], [
            PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
            PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
            PDO::ATTR_EMULATE_PREPARES => false,
            PDO::ATTR_STRINGIFY_FETCHES => false,
            PDO::MYSQL_ATTR_INIT_COMMAND => "SET NAMES utf8mb4 COLLATE utf8mb4_unicode_ci, time_zone = '+00:00'",
        ]);

        self::$pdo = $pdo;
        return $pdo;
    }

    /**
     * Bind parameters with proper PDO types so LIMIT ? and NULL values work with native prepares.
     *
     * @param array<int, mixed> $params
     */
    private static function bindAndExecute(PDOStatement $stmt, array $params): PDOStatement
    {
        $idx = 1;
        foreach ($params as $value) {
            if ($value === null) {
                $stmt->bindValue($idx, null, PDO::PARAM_NULL);
            } elseif (is_int($value)) {
                $stmt->bindValue($idx, $value, PDO::PARAM_INT);
            } elseif (is_bool($value)) {
                $stmt->bindValue($idx, $value ? 1 : 0, PDO::PARAM_INT);
            } else {
                $stmt->bindValue($idx, (string) $value, PDO::PARAM_STR);
            }
            $idx++;
        }
        $stmt->execute();
        return $stmt;
    }

    /**
     * @param array<int, mixed> $params
     * @return array<int, array<string, mixed>>
     */
    public static function query(string $sql, array $params = []): array
    {
        $stmt = self::pdo()->prepare($sql);
        self::bindAndExecute($stmt, $params);
        if ($stmt->columnCount() > 0) {
            return $stmt->fetchAll();
        }
        return [];
    }

    /**
     * @param array<int, mixed> $params
     * @return array<string, mixed>|null
     */
    public static function queryOne(string $sql, array $params = []): ?array
    {
        $rows = self::query($sql, $params);
        return $rows[0] ?? null;
    }

    /**
     * @param array<int, mixed> $params
     */
    public static function execute(string $sql, array $params = []): int
    {
        $stmt = self::pdo()->prepare($sql);
        self::bindAndExecute($stmt, $params);
        return $stmt->rowCount();
    }

    /**
     * @template T
     * @param callable():T $fn
     * @return T
     */
    public static function withTransaction(callable $fn): mixed
    {
        $pdo = self::pdo();
        $started = !$pdo->inTransaction();
        if ($started) {
            $pdo->beginTransaction();
        }
        try {
            $result = $fn();
            if ($started && $pdo->inTransaction()) {
                $pdo->commit();
            }
            return $result;
        } catch (Throwable $e) {
            if ($started && $pdo->inTransaction()) {
                $pdo->rollBack();
            }
            throw $e;
        }
    }

    /**
     * @return array{ok:bool,engine:string,database:string,host:string,error?:string}
     */
    public static function checkHealth(): array
    {
        $cfg = Env::getMysqlConfig();
        try {
            self::query('SELECT 1 AS ok');
            return [
                'ok' => true,
                'engine' => 'mysql',
                'database' => $cfg['database'],
                'host' => $cfg['host'],
            ];
        } catch (Throwable $e) {
            return [
                'ok' => false,
                'engine' => 'mysql',
                'database' => $cfg['database'],
                'host' => $cfg['host'],
                'error' => $e->getMessage(),
            ];
        }
    }

    public static function isDuplicateError(Throwable $e): bool
    {
        if ($e instanceof PDOException) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            return $code === 1062 || $e->getCode() === '23000';
        }
        return false;
    }

    public static function isConstraintError(Throwable $e): bool
    {
        if ($e instanceof PDOException) {
            $code = (int) ($e->errorInfo[1] ?? 0);
            return in_array($code, [1048, 1216, 1452], true);
        }
        return false;
    }

    public static function uuid(): string
    {
        $data = random_bytes(16);
        $data[6] = chr((ord($data[6]) & 0x0f) | 0x40);
        $data[8] = chr((ord($data[8]) & 0x3f) | 0x80);
        return vsprintf('%s%s-%s-%s-%s-%s%s%s', str_split(bin2hex($data), 4));
    }

    public static function nowUtc(): string
    {
        return gmdate('Y-m-d H:i:s.v');
    }

    public static function isoUtc(?int $timestamp = null): string
    {
        $ts = $timestamp ?? time();
        return gmdate('Y-m-d\TH:i:s.000\Z', $ts);
    }
}
