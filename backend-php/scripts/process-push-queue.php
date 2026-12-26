<?php
declare(strict_types=1);

/**
 * CLI worker for draining asynchronous FCM push notification jobs.
 *
 * Schedule via cron (e.g. every minute):
 *   * * * * * /usr/bin/php /path/to/backend-php/scripts/process-push-queue.php --limit=50
 */

if (PHP_SAPI !== 'cli') {
    http_response_code(403);
    exit('CLI only');
}

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Services\PushQueueService;

$limit = 50;
foreach ($argv as $arg) {
    if (str_starts_with($arg, '--limit=')) {
        $limit = max(1, min(200, (int) substr($arg, 8)));
    }
}

$result = PushQueueService::processBatch($limit);
echo json_encode($result, JSON_UNESCAPED_SLASHES | JSON_PRETTY_PRINT) . PHP_EOL;
exit($result['status'] === 'OAUTH_TOKEN_ERROR' ? 1 : 0);
