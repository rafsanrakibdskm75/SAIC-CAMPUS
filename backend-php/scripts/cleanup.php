<?php
declare(strict_types=1);

/**
 * CLI maintenance worker: prune expired sessions/tokens and old audit rows.
 *
 * Schedule daily via cron (e.g. 03:15):
 *   15 3 * * * /usr/bin/php /path/to/backend-php/scripts/cleanup.php
 *
 * Optional flags:
 *   --audit-days=365   retention for audit_logs (min 30)
 *   --login-days=90    retention for login_attempts (min 7)
 *   --dry-run          report row counts without deleting
 */

if (PHP_SAPI !== 'cli') {
    http_response_code(403);
    exit('CLI only');
}

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Cache;
use SaicCampus\Core\Db;

$auditDays = 365;
$loginDays = 90;
$dryRun = false;
foreach ($argv as $arg) {
    if (str_starts_with($arg, '--audit-days=')) {
        $auditDays = max(30, (int) substr($arg, 13));
    } elseif (str_starts_with($arg, '--login-days=')) {
        $loginDays = max(7, (int) substr($arg, 13));
    } elseif ($arg === '--dry-run') {
        $dryRun = true;
    }
}

$jobs = [
    'expiredRefreshSessions' => [
        'SELECT COUNT(*) AS c FROM refresh_sessions
         WHERE expires_at < NOW(3)
            OR (revoked_at IS NOT NULL AND revoked_at < DATE_SUB(NOW(3), INTERVAL 30 DAY))',
        'DELETE FROM refresh_sessions
         WHERE expires_at < NOW(3)
            OR (revoked_at IS NOT NULL AND revoked_at < DATE_SUB(NOW(3), INTERVAL 30 DAY))',
    ],
    'expiredSecurityTokens' => [
        'SELECT COUNT(*) AS c FROM security_tokens
         WHERE expires_at < NOW(3)
            OR (used_at IS NOT NULL AND used_at < DATE_SUB(NOW(3), INTERVAL 7 DAY))',
        'DELETE FROM security_tokens
         WHERE expires_at < NOW(3)
            OR (used_at IS NOT NULL AND used_at < DATE_SUB(NOW(3), INTERVAL 7 DAY))',
    ],
    'oldLoginAttempts' => [
        "SELECT COUNT(*) AS c FROM login_attempts WHERE created_at < DATE_SUB(NOW(3), INTERVAL {$loginDays} DAY)",
        "DELETE FROM login_attempts WHERE created_at < DATE_SUB(NOW(3), INTERVAL {$loginDays} DAY)",
    ],
    'oldAuditLogs' => [
        "SELECT COUNT(*) AS c FROM audit_logs WHERE created_at < DATE_SUB(NOW(3), INTERVAL {$auditDays} DAY)",
        "DELETE FROM audit_logs WHERE created_at < DATE_SUB(NOW(3), INTERVAL {$auditDays} DAY)",
    ],
];

$summary = ['dryRun' => $dryRun, 'deleted' => [], 'cacheFilesRemoved' => 0];

try {
    foreach ($jobs as $name => [$countSql, $deleteSql]) {
        if ($dryRun) {
            $row = Db::queryOne($countSql);
            $summary['deleted'][$name] = (int) ($row['c'] ?? 0);
            continue;
        }
        $stmt = Db::pdo()->prepare($deleteSql);
        $stmt->execute();
        $summary['deleted'][$name] = $stmt->rowCount();
    }

    if (!$dryRun) {
        $before = is_dir(\SaicCampus\Core\Env::storageRoot() . '/.cache')
            ? count(glob(\SaicCampus\Core\Env::storageRoot() . '/.cache/*') ?: [])
            : 0;
        Cache::gcExpired(5000);
        $after = is_dir(\SaicCampus\Core\Env::storageRoot() . '/.cache')
            ? count(glob(\SaicCampus\Core\Env::storageRoot() . '/.cache/*') ?: [])
            : 0;
        $summary['cacheFilesRemoved'] = max(0, $before - $after);
    }

    echo json_encode($summary, JSON_UNESCAPED_SLASHES | JSON_PRETTY_PRINT) . PHP_EOL;
    exit(0);
} catch (Throwable $e) {
    fwrite(STDERR, '[cleanup] Failed: ' . $e->getMessage() . PHP_EOL);
    exit(1);
}
