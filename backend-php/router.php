<?php
declare(strict_types=1);

/**
 * Router script for PHP built-in development server:
 *   php -S 0.0.0.0:3001 router.php
 */
$uriPath = parse_url((string) ($_SERVER['REQUEST_URI'] ?? '/'), PHP_URL_PATH) ?: '/';

// Assets under /assets/ are served by index.php from public/assets/.
// Returning false here would make the built-in server look for them at
// the document root instead, where they do not exist.

// The one-time installer is a real file at the root (Apache serves it
// directly); mirror that on the built-in server.
if ($uriPath === '/install.php' && is_file(__DIR__ . '/install.php')) {
    return false;
}

require __DIR__ . '/index.php';
