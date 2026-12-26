<?php
declare(strict_types=1);

/**
 * Copyright (c) 2026 Md Nahidul Islam and Mrh Rafi.
 * SAIC CAMPUS — one-time web installer for shared hosting without SSH.
 *
 * 1. Upload backend-php/ to the hosting account.
 * 2. Create the MySQL database, then set DB_*, JWT_ACCESS_SECRET,
 *    STORAGE_SIGNING_SECRET, SEED_ADMIN_PASSWORD and INSTALL_SECRET
 *    (random, at least 32 characters) in .env or config.php.
 * 3. Open install.php and enter the install secret. It is sent by POST,
 *    never in the URL, so it stays out of browser history and access logs.
 * 4. Delete install.php from the server as soon as it finishes.
 *
 * The installer never prints diagnostics to unauthenticated visitors:
 * no paths, no config presence, no secret length.
 */

require_once __DIR__ . '/src/bootstrap.php';

use SaicCampus\Core\Cache;
use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use SaicCampus\Core\Request;

header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');
header('X-Frame-Options: DENY');

$method = strtoupper((string) ($_SERVER['REQUEST_METHOD'] ?? 'GET'));
$expectedSecret = Env::str('INSTALL_SECRET', '');
$installerReady = !Env::isWeakSecretValue($expectedSecret, 32);

if ($method !== 'POST') {
    header('Content-Type: text/html; charset=utf-8');
    if (!$installerReady) {
        http_response_code(403);
        echo '<!doctype html><title>Installer disabled</title>'
            . '<p>The installer is disabled. Set a random INSTALL_SECRET of at least '
            . '32 characters in .env or config.php, then reload this page. '
            . 'Delete install.php when setup is done.</p>';
        exit;
    }
    echo '<!doctype html><html lang="en"><head><meta charset="utf-8">'
        . '<meta name="viewport" content="width=device-width,initial-scale=1">'
        . '<title>SAIC CAMPUS installer</title></head><body>'
        . '<h1>SAIC CAMPUS installer</h1>'
        . '<p>This runs the database schema and baseline seed once. '
        . 'Delete install.php from the server immediately afterwards.</p>'
        . '<form method="post" autocomplete="off">'
        . '<label>Install secret <input type="password" name="secret" required '
        . 'autocomplete="off" style="min-width:320px"></label> '
        . '<button type="submit">Run installer</button></form>'
        . '</body></html>';
    exit;
}

header('Content-Type: text/plain; charset=utf-8');

$req = Request::capture();
$lockFile = Env::storageRoot() . DIRECTORY_SEPARATOR . '.installed.lock';
if (is_file($lockFile)) {
    http_response_code(403);
    echo "Installer already completed. Delete install.php from the server.\n";
    exit;
}

// Enforce IP brute-force lockout BEFORE comparing secrets.
$attemptKey = 'install-attempts:' . $req->ip;
$existingState = Cache::get($attemptKey);
if (is_array($existingState) && (int) ($existingState['count'] ?? 0) > 10) {
    http_response_code(429);
    echo "Too many attempts. Try again later.\n";
    exit;
}

$providedSecret = trim((string) ($_POST['secret'] ?? $req->header('x-install-secret')));

if (!$installerReady || !hash_equals($expectedSecret, $providedSecret)) {
    // Slow down guessing without revealing which part was wrong.
    $state = Cache::mutate($attemptKey, static function ($prev): array {
        $next = ['count' => (is_array($prev) ? (int) ($prev['count'] ?? 0) : 0) + 1];
        return [$next, 60 * 60 * 1000];
    });
    if ((int) ($state['count'] ?? 0) > 10) {
        http_response_code(429);
        echo "Too many attempts. Try again later.\n";
        exit;
    }
    http_response_code(403);
    echo "Forbidden.\n";
    exit;
}

try {
    $cfg = Env::getMysqlConfig();
    echo "SAIC CAMPUS installer\n";
    echo "Database: {$cfg['database']} @ {$cfg['host']}:{$cfg['port']}\n\n";

    $pdo = Db::pdo();
    $schemaSql = file_get_contents(__DIR__ . '/database/schema.sql');
    if ($schemaSql === false) {
        throw new RuntimeException('Cannot read database/schema.sql');
    }
    $pdo->exec($schemaSql);
    echo "[OK] Applied database/schema.sql\n";

    ob_start();
    require __DIR__ . '/database/seed.php';
    echo trim((string) ob_get_clean()) . "\n";

    @file_put_contents($lockFile, gmdate('c') . "\n");
    echo "\nDone. Installer locked. Delete install.php from the server now.\n";
} catch (Throwable $e) {
    error_log('[SAIC INSTALL ERROR] ' . $e->getMessage());
    http_response_code(500);
    echo "[ERROR] Installation failed. Check server error logs for details.\n";
}
