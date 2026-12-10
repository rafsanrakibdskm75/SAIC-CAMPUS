<?php
declare(strict_types=1);

/**
 * SAIC CAMPUS — One-Time Web Installer for Shared Hosting (No SSH Required)
 *
 * Usage:
 *   1. Upload backend-php/ to your shared hosting (public_html/ or htdocs/)
 *   2. Create a MySQL database in cPanel / VistaPanel and put DB_* + INSTALL_SECRET in .env
 *   3. Visit: https://yourdomain.com/install.php?key=YOUR_INSTALL_SECRET
 *   4. DELETE install.php immediately after installation completes!
 */

require_once __DIR__ . '/src/bootstrap.php';

use SaicCampus\Core\Db;
use SaicCampus\Core\Env;

header('Content-Type: text/plain; charset=utf-8');
header('Cache-Control: no-store');

$expectedSecret = Env::str('INSTALL_SECRET', '');
$providedSecret = trim((string) ($_GET['key'] ?? ''));

if ($expectedSecret === '' || strlen($expectedSecret) < 12) {
    http_response_code(403);
    $diag = Env::diagnostics();
    $status = $expectedSecret === '' ? 'NOT SET' : ('TOO SHORT (' . strlen($expectedSecret) . ' chars, need >= 12)');
    echo "INSTALLER DISABLED.\n";
    echo "Set INSTALL_SECRET (min 12 chars) in .env or config.php to run web installation, then delete install.php.\n\n";
    echo "Diagnostics:\n";
    echo "  App folder: {$diag['rootDir']}\n";
    echo "  INSTALL_SECRET: {$status}\n";
    echo "  Loaded keys: {$diag['loadedKeyCount']}\n";
    foreach ($diag['files'] as $fname => $fstate) {
        echo "  {$fname}: {$fstate}\n";
    }
    exit;
}

if (!hash_equals($expectedSecret, $providedSecret)) {
    http_response_code(403);
    $diag = Env::diagnostics();
    echo "FORBIDDEN: Invalid or missing ?key=... parameter.\n\n";
    echo "Usage: install.php?key=YOUR_INSTALL_SECRET&seed=full\n";
    echo "Diagnostics:\n";
    echo "  Provided ?key= length: " . strlen($providedSecret) . "\n";
    echo "  Expected INSTALL_SECRET length: " . strlen($expectedSecret) . "\n";
    echo "  config.php: " . ($diag['files']['config.php'] ?? 'UNKNOWN') . "\n";
    echo "  .env: " . ($diag['files']['.env'] ?? 'UNKNOWN') . "\n";
    exit;
}

try {
    $cfg = Env::getMysqlConfig();
    echo "SAIC CAMPUS Shared-Host Web Installer\n";
    echo "=====================================\n";
    echo "Database: {$cfg['database']} @ {$cfg['host']}:{$cfg['port']}\n\n";

    // 1. Apply schema.sql
    $pdo = Db::pdo();
    $schemaPath = __DIR__ . '/database/schema.sql';
    $schemaSql = file_get_contents($schemaPath);
    if ($schemaSql === false) {
        throw new RuntimeException('Cannot read database/schema.sql');
    }
    $pdo->exec($schemaSql);
    echo "[OK] Applied database/schema.sql\n";

    // 2. Run baseline seed (Institution, Mirpur-14 Branch, Settings, Programs, Departments, Roles, Permissions, Super Admin)
    ob_start();
    require __DIR__ . '/database/seed.php';
    $seedOutput = ob_get_clean();
    echo trim((string) $seedOutput) . "\n";

    // Optional: ?seed=full runs seedupdate.php (sample Campus Admin, Guide Teacher, Teacher, Student)
    if (($_GET['seed'] ?? '') === 'full') {
        ob_start();
        require __DIR__ . '/database/seedupdate.php';
        $fullOutput = ob_get_clean();
        echo trim((string) $fullOutput) . "\n";
    }

    echo "\nDONE! IMPORTANT: Delete install.php from your server now for security.\n";
} catch (Throwable $e) {
    http_response_code(500);
    echo "[ERROR] " . $e->getMessage() . "\n";
}
