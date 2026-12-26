<?php
declare(strict_types=1);

namespace SaicCampus\Services;

use SaicCampus\Core\Db;
use Throwable;

/**
 * Inspects backend-php/database/*.sql files against the live MySQL/MariaDB
 * schema, reports present/missing tables & columns, safely auto-creates
 * missing tables/columns, and runs ANALYZE TABLE diagnostics.
 *
 * Safety rules:
 * - Rollback scripts (`rollback-*.sql`) are never auto-executed.
 * - Never executes DROP, TRUNCATE, or DELETE statements.
 * - Only creates missing tables (CREATE TABLE IF NOT EXISTS) and adds missing
 *   columns (ALTER TABLE ... ADD COLUMN ...).
 */
final class DatabaseSchemaService
{
    /**
     * Extra idempotent column definitions mirrored from database/setup.php so
     * existing deployments can also detect & repair missing columns cleanly.
     *
     * @var array<string, array<string, string>>
     */
    private const COLUMN_ALTER_FALLBACKS = [
        'users' => [
            'avatar_storage_key' => 'ADD COLUMN avatar_storage_key VARCHAR(255) NULL AFTER full_name',
            'address' => 'ADD COLUMN address VARCHAR(255) NULL AFTER avatar_storage_key',
            'bio' => 'ADD COLUMN bio VARCHAR(255) NULL AFTER address',
            'date_of_birth' => 'ADD COLUMN date_of_birth DATE NULL AFTER bio',
            'blood_group' => 'ADD COLUMN blood_group VARCHAR(12) NULL AFTER date_of_birth',
            'id_card_locked' => 'ADD COLUMN id_card_locked TINYINT(1) NOT NULL DEFAULT 0 AFTER blood_group',
            'id_card_generated_at' => 'ADD COLUMN id_card_generated_at DATETIME(3) NULL AFTER id_card_locked',
        ],
        'teacher_profiles' => [
            'is_guide_teacher' => 'ADD COLUMN is_guide_teacher TINYINT(1) NOT NULL DEFAULT 0 AFTER qualification',
            'guide_section_id' => 'ADD COLUMN guide_section_id CHAR(36) NULL AFTER is_guide_teacher',
            'branch_id' => 'ADD COLUMN branch_id CHAR(36) NULL AFTER department_id',
        ],
        'student_profiles' => [
            'branch_id' => 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id',
        ],
        'pre_registered_students' => [
            'branch_id' => 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id',
            'current_term_id' => 'ADD COLUMN current_term_id CHAR(36) NULL AFTER branch_id',
        ],
    ];

    public static function defaultDatabaseDir(): string
    {
        return dirname(__DIR__, 2) . DIRECTORY_SEPARATOR . 'database';
    }

    public static function isRollbackFilename(string $fileName): bool
    {
        return str_starts_with(strtolower(basename($fileName)), 'rollback');
    }

    /**
     * Parse CREATE TABLE statements from a SQL string.
     *
     * @return array<string, array{name:string,createSql:string,columns:array<string,string>}>
     */
    public static function parseCreateTablesFromSql(string $sql): array
    {
        // Strip single-line -- comments and /* ... */ block comments
        $clean = preg_replace('/\/\*.*?\*\//s', '', $sql) ?? $sql;
        $clean = preg_replace('/^\s*--.*$/m', '', $clean) ?? $clean;

        $tables = [];
        $pattern = '/CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?`?([a-zA-Z0-9_]+)`?\s*\(/i';
        $offset = 0;
        $len = strlen($clean);

        while (preg_match($pattern, $clean, $m, PREG_OFFSET_CAPTURE, $offset) === 1) {
            $stmtStart = (int) $m[0][1];
            $tableName = strtolower((string) $m[1][0]);
            $openParenPos = $stmtStart + strlen($m[0][0]) - 1;

            // Find matching closing parenthesis for the column/constraint list
            $depth = 0;
            $inSingle = false;
            $inDouble = false;
            $inBacktick = false;
            $escaped = false;
            $closeParenPos = -1;

            for ($i = $openParenPos; $i < $len; $i++) {
                $ch = $clean[$i];
                if ($escaped) {
                    $escaped = false;
                    continue;
                }
                if ($ch === '\\' && ($inSingle || $inDouble)) {
                    $escaped = true;
                    continue;
                }
                if ($inSingle) {
                    if ($ch === "'") {
                        $inSingle = false;
                    }
                    continue;
                }
                if ($inDouble) {
                    if ($ch === '"') {
                        $inDouble = false;
                    }
                    continue;
                }
                if ($inBacktick) {
                    if ($ch === '`') {
                        $inBacktick = false;
                    }
                    continue;
                }

                if ($ch === "'") {
                    $inSingle = true;
                } elseif ($ch === '"') {
                    $inDouble = true;
                } elseif ($ch === '`') {
                    $inBacktick = true;
                } elseif ($ch === '(') {
                    $depth++;
                } elseif ($ch === ')') {
                    $depth--;
                    if ($depth === 0) {
                        $closeParenPos = $i;
                        break;
                    }
                }
            }

            if ($closeParenPos === -1) {
                break;
            }

            $semiPos = strpos($clean, ';', $closeParenPos);
            $stmtEnd = $semiPos !== false ? $semiPos : $len - 1;
            $rawStmt = trim(substr($clean, $stmtStart, $stmtEnd - $stmtStart + 1));
            $safeStmt = preg_replace(
                '/^CREATE\s+TABLE\s+(?!IF\s+NOT\s+EXISTS\b)/i',
                'CREATE TABLE IF NOT EXISTS ',
                $rawStmt
            ) ?? $rawStmt;

            $body = substr($clean, $openParenPos + 1, $closeParenPos - $openParenPos - 1);
            $columns = self::parseColumnsFromTableBody($body);

            $tables[$tableName] = [
                'name' => $tableName,
                'createSql' => $safeStmt,
                'columns' => $columns,
            ];

            $offset = $stmtEnd + 1;
        }

        return $tables;
    }

    /**
     * Extract column name => column definition map from a CREATE TABLE (...) body.
     *
     * @return array<string, string>
     */
    private static function parseColumnsFromTableBody(string $body): array
    {
        $items = self::splitTopLevelCommas($body);
        $columns = [];
        $nonColumnPrefixes = '/^(PRIMARY\s+KEY|UNIQUE(\s+KEY|\s+INDEX)?|INDEX|KEY|CONSTRAINT|FOREIGN\s+KEY|FULLTEXT|SPATIAL|CHECK)\b/i';

        foreach ($items as $item) {
            $trimmed = trim($item);
            if ($trimmed === '' || preg_match($nonColumnPrefixes, $trimmed) === 1) {
                continue;
            }
            if (preg_match('/^`?([a-zA-Z_][a-zA-Z0-9_]*)`?\s+(.+)$/s', $trimmed, $cm) === 1) {
                $colName = strtolower($cm[1]);
                $colDef = preg_replace('/\s+/', ' ', trim($cm[2])) ?? trim($cm[2]);
                $columns[$colName] = $colDef;
            }
        }

        return $columns;
    }

    /**
     * Split a SQL table body by top-level commas (ignoring commas inside
     * ENUM(...), DECIMAL(12,2), or quoted strings).
     *
     * @return array<int, string>
     */
    private static function splitTopLevelCommas(string $body): array
    {
        $parts = [];
        $buf = '';
        $depth = 0;
        $inSingle = false;
        $inDouble = false;
        $escaped = false;
        $len = strlen($body);

        for ($i = 0; $i < $len; $i++) {
            $ch = $body[$i];
            if ($escaped) {
                $buf .= $ch;
                $escaped = false;
                continue;
            }
            if ($ch === '\\' && ($inSingle || $inDouble)) {
                $buf .= $ch;
                $escaped = true;
                continue;
            }
            if ($inSingle) {
                $buf .= $ch;
                if ($ch === "'") {
                    $inSingle = false;
                }
                continue;
            }
            if ($inDouble) {
                $buf .= $ch;
                if ($ch === '"') {
                    $inDouble = false;
                }
                continue;
            }
            if ($ch === "'") {
                $inSingle = true;
                $buf .= $ch;
            } elseif ($ch === '"') {
                $inDouble = true;
                $buf .= $ch;
            } elseif ($ch === '(') {
                $depth++;
                $buf .= $ch;
            } elseif ($ch === ')') {
                $depth = max(0, $depth - 1);
                $buf .= $ch;
            } elseif ($ch === ',' && $depth === 0) {
                $parts[] = $buf;
                $buf = '';
            } else {
                $buf .= $ch;
            }
        }
        if (trim($buf) !== '') {
            $parts[] = $buf;
        }
        return $parts;
    }

    /**
     * Discover and parse all `.sql` files in the database directory.
     *
     * @return array{
     *   files: array<int, array{fileName:string,path:string,sizeBytes:int,isRollback:bool,tables:array<string,array{name:string,createSql:string,columns:array<string,string>}>}>,
     *   expectedTables: array<string, array{name:string,primarySourceFile:string,sourceFiles:array<int,string>,createSql:string,columns:array<string,string>}>
     * }
     */
    public static function scanSqlDirectory(?string $databaseDir = null): array
    {
        $dir = $databaseDir ?? self::defaultDatabaseDir();
        $entries = is_dir($dir) ? @scandir($dir) : false;
        $sqlNames = [];
        if (is_array($entries)) {
            foreach ($entries as $entry) {
                if (str_ends_with(strtolower($entry), '.sql') && is_file($dir . DIRECTORY_SEPARATOR . $entry)) {
                    $sqlNames[] = $entry;
                }
            }
        }

        // Deterministic ordering: schema.sql first, then migration-*.sql, then others, then rollback-*.sql
        usort($sqlNames, static function (string $a, string $b): int {
            $rank = static function (string $name): int {
                $l = strtolower($name);
                if ($l === 'schema.sql') {
                    return 0;
                }
                if (self::isRollbackFilename($l)) {
                    return 3;
                }
                if (str_starts_with($l, 'migration')) {
                    return 1;
                }
                return 2;
            };
            $ra = $rank($a);
            $rb = $rank($b);
            return $ra !== $rb ? ($ra <=> $rb) : strcmp($a, $b);
        });

        $files = [];
        $expectedTables = [];

        foreach ($sqlNames as $fileName) {
            $abs = $dir . DIRECTORY_SEPARATOR . $fileName;
            $raw = (string) @file_get_contents($abs);
            $isRollback = self::isRollbackFilename($fileName);
            $parsedTables = $isRollback ? [] : self::parseCreateTablesFromSql($raw);

            $files[] = [
                'fileName' => $fileName,
                'path' => $abs,
                'sizeBytes' => (int) (@filesize($abs) ?: 0),
                'isRollback' => $isRollback,
                'tables' => $parsedTables,
            ];

            if ($isRollback) {
                continue;
            }

            foreach ($parsedTables as $tName => $tDef) {
                if (!isset($expectedTables[$tName])) {
                    $expectedTables[$tName] = [
                        'name' => $tName,
                        'primarySourceFile' => $fileName,
                        'sourceFiles' => [$fileName],
                        'createSql' => $tDef['createSql'],
                        'columns' => $tDef['columns'],
                    ];
                } else {
                    if (!in_array($fileName, $expectedTables[$tName]['sourceFiles'], true)) {
                        $expectedTables[$tName]['sourceFiles'][] = $fileName;
                    }
                    // Merge any additional columns defined in migration files
                    foreach ($tDef['columns'] as $colName => $colDef) {
                        if (!isset($expectedTables[$tName]['columns'][$colName])) {
                            $expectedTables[$tName]['columns'][$colName] = $colDef;
                        }
                    }
                }
            }
        }

        return [
            'files' => $files,
            'expectedTables' => $expectedTables,
        ];
    }

    /**
     * Compare expected schema against live MySQL/MariaDB tables and columns.
     *
     * @param array<string, array<string, mixed>>|null $liveTablesOverride  Optional test override
     * @param array<string, array<int, string>>|null   $liveColumnsOverride Optional test override
     * @return array<string, mixed>
     */
    public static function inspect(
        ?string $databaseDir = null,
        ?array $liveTablesOverride = null,
        ?array $liveColumnsOverride = null,
        ?string $dbNameOverride = null
    ): array {
        $scan = self::scanSqlDirectory($databaseDir);
        $expectedTables = $scan['expectedTables'];

        if ($liveTablesOverride !== null && $liveColumnsOverride !== null) {
            $dbName = $dbNameOverride ?? 'test_db';
            $liveTables = $liveTablesOverride;
            $liveColumns = $liveColumnsOverride;
        } else {
            $dbNameRow = Db::queryOne('SELECT DATABASE() AS db_name');
            $dbName = (string) ($dbNameRow['db_name'] ?? '');

            $liveTables = [];
            $tableRows = Db::query(
                'SELECT TABLE_NAME, ENGINE, TABLE_ROWS, DATA_LENGTH, INDEX_LENGTH, TABLE_COLLATION, CREATE_TIME, UPDATE_TIME
                 FROM INFORMATION_SCHEMA.TABLES
                 WHERE TABLE_SCHEMA = DATABASE()
                 ORDER BY TABLE_NAME'
            );
            foreach ($tableRows as $tr) {
                $tn = strtolower((string) ($tr['TABLE_NAME'] ?? ''));
                if ($tn === '') {
                    continue;
                }
                $liveTables[$tn] = [
                    'name' => $tn,
                    'engine' => $tr['ENGINE'] ?? null,
                    'rows' => (int) ($tr['TABLE_ROWS'] ?? 0),
                    'sizeBytes' => (int) ($tr['DATA_LENGTH'] ?? 0) + (int) ($tr['INDEX_LENGTH'] ?? 0),
                    'collation' => $tr['TABLE_COLLATION'] ?? null,
                    'createdAt' => $tr['CREATE_TIME'] ?? null,
                    'updatedAt' => $tr['UPDATE_TIME'] ?? null,
                ];
            }

            $liveColumns = [];
            $colRows = Db::query(
                'SELECT TABLE_NAME, COLUMN_NAME
                 FROM INFORMATION_SCHEMA.COLUMNS
                 WHERE TABLE_SCHEMA = DATABASE()
                 ORDER BY TABLE_NAME, ORDINAL_POSITION'
            );
            foreach ($colRows as $cr) {
                $tn = strtolower((string) ($cr['TABLE_NAME'] ?? ''));
                $cn = strtolower((string) ($cr['COLUMN_NAME'] ?? ''));
                if ($tn !== '' && $cn !== '') {
                    $liveColumns[$tn][] = $cn;
                }
            }
        }

        $tableReports = [];
        $okCount = 0;
        $missingCount = 0;
        $missingColTablesCount = 0;
        $extraCount = 0;

        foreach ($expectedTables as $tName => $def) {
            $exists = isset($liveTables[$tName]);
            $expectedColNames = array_keys($def['columns']);
            $actualColNames = $liveColumns[$tName] ?? [];
            $missingCols = $exists
                ? array_values(array_diff($expectedColNames, $actualColNames))
                : [];

            if (!$exists) {
                $status = 'MISSING';
                $missingCount++;
            } elseif (!empty($missingCols)) {
                $status = 'MISSING_COLUMNS';
                $missingColTablesCount++;
            } else {
                $status = 'OK';
                $okCount++;
            }

            $live = $liveTables[$tName] ?? null;
            $tableReports[] = [
                'name' => $tName,
                'status' => $status,
                'exists' => $exists,
                'primarySourceFile' => $def['primarySourceFile'],
                'sourceFiles' => $def['sourceFiles'],
                'expectedColumnCount' => count($expectedColNames),
                'actualColumnCount' => count($actualColNames),
                'missingColumns' => $missingCols,
                'rows' => $live['rows'] ?? 0,
                'sizeBytes' => $live['sizeBytes'] ?? 0,
                'engine' => $live['engine'] ?? null,
                'collation' => $live['collation'] ?? null,
            ];
        }

        foreach ($liveTables as $tName => $live) {
            if (isset($expectedTables[$tName])) {
                continue;
            }
            $extraCount++;
            $tableReports[] = [
                'name' => $tName,
                'status' => 'EXTRA',
                'exists' => true,
                'primarySourceFile' => null,
                'sourceFiles' => [],
                'expectedColumnCount' => 0,
                'actualColumnCount' => count($liveColumns[$tName] ?? []),
                'missingColumns' => [],
                'rows' => $live['rows'] ?? 0,
                'sizeBytes' => $live['sizeBytes'] ?? 0,
                'engine' => $live['engine'] ?? null,
                'collation' => $live['collation'] ?? null,
            ];
        }

        // Sort: MISSING first, then MISSING_COLUMNS, then OK, then EXTRA
        $statusRank = ['MISSING' => 0, 'MISSING_COLUMNS' => 1, 'OK' => 2, 'EXTRA' => 3];
        usort($tableReports, static function (array $a, array $b) use ($statusRank): int {
            $ra = $statusRank[$a['status']] ?? 9;
            $rb = $statusRank[$b['status']] ?? 9;
            return $ra !== $rb ? ($ra <=> $rb) : strcmp((string) $a['name'], (string) $b['name']);
        });

        $sqlFileReports = [];
        $appliedSqlFiles = 0;
        $pendingSqlFiles = 0;

        foreach ($scan['files'] as $file) {
            $isRollback = $file['isRollback'];
            $fileTableNames = array_keys($file['tables']);
            $presentInFile = [];
            $missingInFile = [];

            foreach ($fileTableNames as $tn) {
                if (isset($liveTables[$tn])) {
                    $presentInFile[] = $tn;
                } else {
                    $missingInFile[] = $tn;
                }
            }

            if ($isRollback) {
                $fileStatus = 'ROLLBACK_ONLY';
            } elseif (count($fileTableNames) === 0) {
                $fileStatus = 'NO_TABLES';
            } elseif (count($missingInFile) === 0) {
                $fileStatus = 'APPLIED';
                $appliedSqlFiles++;
            } elseif (count($presentInFile) === 0) {
                $fileStatus = 'PENDING';
                $pendingSqlFiles++;
            } else {
                $fileStatus = 'PARTIAL';
                $pendingSqlFiles++;
            }

            $sqlFileReports[] = [
                'fileName' => $file['fileName'],
                'sizeBytes' => $file['sizeBytes'],
                'isRollback' => $isRollback,
                'totalTables' => count($fileTableNames),
                'presentTables' => count($presentInFile),
                'missingTables' => count($missingInFile),
                'missingTableNames' => $missingInFile,
                'status' => $fileStatus,
            ];
        }

        $presentExpected = $okCount + $missingColTablesCount;

        return [
            'databaseName' => $dbName,
            'checkedAtUtc' => Db::isoUtc(),
            'summary' => [
                'expectedTables' => count($expectedTables),
                'presentTables' => $presentExpected,
                'okTables' => $okCount,
                'missingTables' => $missingCount,
                'missingColumnsTables' => $missingColTablesCount,
                'extraTables' => $extraCount,
                'totalSqlFiles' => count($sqlFileReports),
                'appliedSqlFiles' => $appliedSqlFiles,
                'pendingSqlFiles' => $pendingSqlFiles,
                'isHealthy' => $missingCount === 0 && $missingColTablesCount === 0,
            ],
            'sqlFiles' => $sqlFileReports,
            'tables' => $tableReports,
        ];
    }

    /**
     * Safely auto-create missing tables and missing columns.
     *
     * @return array<string, mixed>
     */
    public static function sync(
        ?string $onlyTable = null,
        ?string $onlySqlFile = null,
        ?string $databaseDir = null
    ): array {
        $onlyTableNorm = $onlyTable !== null && trim($onlyTable) !== '' ? strtolower(trim($onlyTable)) : null;
        $onlySqlFileNorm = $onlySqlFile !== null && trim($onlySqlFile) !== '' ? basename(trim($onlySqlFile)) : null;

        if ($onlySqlFileNorm !== null && self::isRollbackFilename($onlySqlFileNorm)) {
            return [
                'ok' => false,
                'error' => 'Rollback SQL files cannot be auto-executed.',
                'createdTables' => [],
                'addedColumns' => [],
                'errors' => ['Rollback SQL files cannot be auto-executed.'],
            ];
        }

        $scan = self::scanSqlDirectory($databaseDir);
        $before = self::inspect($databaseDir);
        $expectedTables = $scan['expectedTables'];

        $createdTables = [];
        $addedColumns = [];
        $errors = [];

        $pdo = Db::pdo();
        $pdo->exec('SET FOREIGN_KEY_CHECKS = 0');
        try {
            foreach ($before['tables'] as $tbl) {
                $tName = (string) $tbl['name'];
                if ($tbl['status'] === 'EXTRA' || $tbl['status'] === 'OK') {
                    continue;
                }
                if ($onlyTableNorm !== null && $tName !== $onlyTableNorm) {
                    continue;
                }
                if ($onlySqlFileNorm !== null && !in_array($onlySqlFileNorm, $tbl['sourceFiles'], true)) {
                    continue;
                }
                if (!isset($expectedTables[$tName])) {
                    continue;
                }

                $def = $expectedTables[$tName];

                if ($tbl['status'] === 'MISSING') {
                    try {
                        $pdo->exec($def['createSql']);
                        $createdTables[] = $tName;
                    } catch (Throwable $e) {
                        $errors[] = "Table {$tName}: " . $e->getMessage();
                    }
                    continue;
                }

                if ($tbl['status'] === 'MISSING_COLUMNS') {
                    foreach ($tbl['missingColumns'] as $colName) {
                        $alterClause = self::COLUMN_ALTER_FALLBACKS[$tName][$colName] ?? null;
                        if ($alterClause === null && isset($def['columns'][$colName])) {
                            $colDef = $def['columns'][$colName];
                            // Strip inline PRIMARY KEY if adding column to existing table
                            $safeColDef = preg_replace('/\bPRIMARY\s+KEY\b/i', '', $colDef) ?? $colDef;
                            $alterClause = "ADD COLUMN `{$colName}` " . trim($safeColDef);
                        }
                        if ($alterClause === null) {
                            continue;
                        }
                        try {
                            $pdo->exec("ALTER TABLE `{$tName}` {$alterClause}");
                            $addedColumns[] = "{$tName}.{$colName}";
                        } catch (Throwable $e) {
                            $errors[] = "Column {$tName}.{$colName}: " . $e->getMessage();
                        }
                    }
                }
            }
        } finally {
            try {
                $pdo->exec('SET FOREIGN_KEY_CHECKS = 1');
            } catch (Throwable) {
            }
        }

        $after = self::inspect($databaseDir);

        return [
            'ok' => empty($errors),
            'createdTables' => $createdTables,
            'addedColumns' => $addedColumns,
            'errors' => $errors,
            'inspection' => $after,
        ];
    }

    /**
     * Run MySQL ANALYZE TABLE on all existing tables (or a single table).
     *
     * @return array<string, mixed>
     */
    public static function analyzeTables(?string $onlyTable = null): array
    {
        $onlyNorm = $onlyTable !== null && trim($onlyTable) !== '' ? strtolower(trim($onlyTable)) : null;

        $rows = Db::query(
            'SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = DATABASE() ORDER BY TABLE_NAME'
        );

        $results = [];
        $okCount = 0;
        $warningCount = 0;

        foreach ($rows as $row) {
            $tName = (string) ($row['TABLE_NAME'] ?? '');
            if ($tName === '' || preg_match('/^[a-zA-Z0-9_]+$/', $tName) !== 1) {
                continue;
            }
            if ($onlyNorm !== null && strtolower($tName) !== $onlyNorm) {
                continue;
            }
            try {
                $analyzeRows = Db::query("ANALYZE TABLE `{$tName}`");
                $last = $analyzeRows[count($analyzeRows) - 1] ?? [];
                $msgType = (string) ($last['Msg_type'] ?? 'status');
                $msgText = (string) ($last['Msg_text'] ?? 'OK');
                $isOk = strtolower($msgText) === 'ok' || strtolower($msgText) === 'table is already up to date';
                if ($isOk) {
                    $okCount++;
                } else {
                    $warningCount++;
                }
                $results[] = [
                    'table' => strtolower($tName),
                    'msgType' => $msgType,
                    'msgText' => $msgText,
                    'ok' => $isOk,
                ];
            } catch (Throwable $e) {
                $warningCount++;
                $results[] = [
                    'table' => strtolower($tName),
                    'msgType' => 'error',
                    'msgText' => $e->getMessage(),
                    'ok' => false,
                ];
            }
        }

        return [
            'analyzedAtUtc' => Db::isoUtc(),
            'analyzedCount' => count($results),
            'okCount' => $okCount,
            'warningCount' => $warningCount,
            'results' => $results,
        ];
    }
}
