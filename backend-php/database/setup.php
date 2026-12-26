<?php
declare(strict_types=1);

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Env;

$cfg = Env::getMysqlConfig();

function connectMysql(array $cfg, bool $withDb = true): PDO
{
    $dsn = sprintf(
        'mysql:host=%s;port=%d%s;charset=utf8mb4',
        $cfg['host'],
        $cfg['port'],
        $withDb ? ';dbname=' . $cfg['database'] : ''
    );
    return new PDO($dsn, $cfg['user'], $cfg['password'], [
        PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
        PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
    ]);
}

try {
    try {
        $pdo = connectMysql($cfg, true);
    } catch (Throwable) {
        $pdo = connectMysql($cfg, false);
    }

    try {
        $dbName = str_replace('`', '', $cfg['database']);
        $pdo->exec("CREATE DATABASE IF NOT EXISTS `{$dbName}` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci");
    } catch (Throwable) {
        // On cPanel / shared hosting, the database already exists and CREATE DATABASE may be restricted.
    }

    $dbName = str_replace('`', '', $cfg['database']);
    $pdo->exec("USE `{$dbName}`");

    $schemaPath = __DIR__ . DIRECTORY_SEPARATOR . 'schema.sql';
    $schemaSql = file_get_contents($schemaPath);
    if ($schemaSql === false) {
        throw new RuntimeException("Could not read {$schemaPath}");
    }
    $pdo->exec($schemaSql);

    // Apply idempotent blueprint & module migrations
    foreach (['migration-blueprint.sql', 'migration-board-results.sql', 'migration-profile-requests.sql'] as $migrationFile) {
        $migrationPath = __DIR__ . DIRECTORY_SEPARATOR . $migrationFile;
        if (is_file($migrationPath)) {
            $migrationSql = file_get_contents($migrationPath);
            if ($migrationSql === false) {
                throw new RuntimeException("Could not read {$migrationPath}");
            }
            $pdo->exec($migrationSql);
        }
    }

    // Idempotent column migrations for existing deployments
    $ensureColumn = static function (string $table, string $column, string $alterSql) use ($pdo, $cfg): void {
        $stmt = $pdo->prepare(
            'SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
             WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND COLUMN_NAME = ?'
        );
        $stmt->execute([$cfg['database'], $table, $column]);
        if (!$stmt->fetch()) {
            $pdo->exec("ALTER TABLE {$table} {$alterSql}");
        }
    };

    $ensureColumn('users', 'avatar_storage_key', 'ADD COLUMN avatar_storage_key VARCHAR(255) NULL AFTER full_name');
    $ensureColumn('users', 'address', 'ADD COLUMN address VARCHAR(255) NULL AFTER avatar_storage_key');
    $ensureColumn('users', 'bio', 'ADD COLUMN bio VARCHAR(255) NULL AFTER address');
    $ensureColumn('users', 'date_of_birth', 'ADD COLUMN date_of_birth DATE NULL AFTER bio');
    $ensureColumn('users', 'blood_group', 'ADD COLUMN blood_group VARCHAR(12) NULL AFTER date_of_birth');
    $ensureColumn('users', 'id_card_locked', 'ADD COLUMN id_card_locked TINYINT(1) NOT NULL DEFAULT 0 AFTER blood_group');
    $ensureColumn('users', 'id_card_generated_at', 'ADD COLUMN id_card_generated_at DATETIME(3) NULL AFTER id_card_locked');
    $ensureColumn('teacher_profiles', 'is_guide_teacher', 'ADD COLUMN is_guide_teacher TINYINT(1) NOT NULL DEFAULT 0 AFTER qualification');
    $ensureColumn('teacher_profiles', 'guide_section_id', 'ADD COLUMN guide_section_id CHAR(36) NULL AFTER is_guide_teacher');
    $ensureColumn('teacher_profiles', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER department_id');
    $ensureColumn('student_profiles', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id');
    $ensureColumn('pre_registered_students', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id');
    $ensureColumn('pre_registered_students', 'current_term_id', 'ADD COLUMN current_term_id CHAR(36) NULL AFTER branch_id');

    // Idempotent index migrations for existing deployments (cleanup worker).
    $ensureIndex = static function (string $table, string $index, string $alterSql) use ($pdo, $cfg): void {
        $stmt = $pdo->prepare(
            'SELECT INDEX_NAME FROM INFORMATION_SCHEMA.STATISTICS
             WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND INDEX_NAME = ? LIMIT 1'
        );
        $stmt->execute([$cfg['database'], $table, $index]);
        if (!$stmt->fetch()) {
            $pdo->exec("ALTER TABLE {$table} {$alterSql}");
        }
    };

    $ensureIndex('refresh_sessions', 'idx_refresh_expires', 'ADD INDEX idx_refresh_expires (expires_at)');
    $ensureIndex('security_tokens', 'idx_sec_tok_expires', 'ADD INDEX idx_sec_tok_expires (expires_at)');
    $ensureIndex('login_attempts', 'idx_login_created', 'ADD INDEX idx_login_created (created_at)');

    echo "[db:setup] MySQL database `{$cfg['database']}` and all tables are ready.\n";
} catch (Throwable $e) {
    fwrite(STDERR, "[db:setup] Failed: " . $e->getMessage() . "\n");
    exit(1);
}
