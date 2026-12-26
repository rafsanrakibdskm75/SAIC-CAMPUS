<?php
declare(strict_types=1);

/**
 * Migration / Rollback runner for board_result_records.
 *
 * Usage:
 *   php database/migrate-board-results.php up
 *   php database/migrate-board-results.php down
 */

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Db;

$direction = strtolower((string) ($argv[1] ?? 'up'));
if (!in_array($direction, ['up', 'down'], true)) {
    fwrite(STDERR, "Usage: php database/migrate-board-results.php [up|down]\n");
    exit(2);
}

$sqlFile = $direction === 'up'
    ? __DIR__ . DIRECTORY_SEPARATOR . 'migration-board-results.sql'
    : __DIR__ . DIRECTORY_SEPARATOR . 'rollback-board-results.sql';

$sql = file_get_contents($sqlFile);
if ($sql === false) {
    fwrite(STDERR, "[db:migrate-board-results] Could not read {$sqlFile}\n");
    exit(1);
}

try {
    Db::pdo()->exec($sql);
    echo "[db:migrate-board-results] Applied {$direction} migration successfully.\n";
} catch (Throwable $e) {
    fwrite(STDERR, "[db:migrate-board-results] Failed ({$direction}): " . $e->getMessage() . "\n");
    exit(1);
}
