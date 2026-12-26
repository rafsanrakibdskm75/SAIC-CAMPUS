<?php
declare(strict_types=1);

/**
 * Migration / Rollback runner for profile_update_requests.
 *
 * Usage:
 *   php database/migrate-profile-requests.php up
 *   php database/migrate-profile-requests.php down
 */

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Db;

$direction = strtolower((string) ($argv[1] ?? 'up'));
if (!in_array($direction, ['up', 'down'], true)) {
    fwrite(STDERR, "Usage: php database/migrate-profile-requests.php [up|down]\n");
    exit(2);
}

$sqlFile = $direction === 'up'
    ? __DIR__ . DIRECTORY_SEPARATOR . 'migration-profile-requests.sql'
    : __DIR__ . DIRECTORY_SEPARATOR . 'rollback-profile-requests.sql';

$sql = file_get_contents($sqlFile);
if ($sql === false) {
    fwrite(STDERR, "[db:migrate-profile-requests] Could not read {$sqlFile}\n");
    exit(1);
}

try {
    Db::pdo()->exec($sql);
    echo "[db:migrate-profile-requests] Applied {$direction} migration successfully.\n";
} catch (Throwable $e) {
    fwrite(STDERR, "[db:migrate-profile-requests] Failed ({$direction}): " . $e->getMessage() . "\n");
    exit(1);
}
