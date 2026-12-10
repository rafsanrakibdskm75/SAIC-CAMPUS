<?php
declare(strict_types=1);

/**
 * Router script for PHP built-in development server:
 *   php -S 0.0.0.0:3001 router.php
 */
$uriPath = parse_url((string) ($_SERVER['REQUEST_URI'] ?? '/'), PHP_URL_PATH) ?: '/';
$publicAsset = __DIR__ . DIRECTORY_SEPARATOR . 'public' . str_replace('/', DIRECTORY_SEPARATOR, $uriPath);

if (str_starts_with($uriPath, '/assets/') && is_file($publicAsset)) {
    return false;
}

require __DIR__ . '/index.php';
