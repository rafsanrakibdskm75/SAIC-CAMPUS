<?php
declare(strict_types=1);

/**
 * HTTP smoke tests against a running server:
 *   BASE_URL=http://127.0.0.1:3001 php tests/smoke.php
 * Skips (exit 0) when BASE_URL is not set.
 */

$base = rtrim((string) getenv('BASE_URL'), '/');
if ($base === '') {
    echo "BASE_URL not set, smoke tests skipped\n";
    exit(0);
}

$passed = 0;
$failed = 0;

function httpGet(string $url): array
{
    $ctx = stream_context_create(['http' => ['ignore_errors' => true, 'timeout' => 10]]);
    $body = (string) @file_get_contents($url, false, $ctx);
    $status = 0;
    foreach ($http_response_header ?? [] as $line) {
        if (preg_match('#^HTTP/\S+ (\d+)#', $line, $m)) {
            $status = (int) $m[1];
        }
    }
    return [$status, $body];
}

function check(string $name, bool $ok): void
{
    global $passed, $failed;
    if ($ok) {
        $passed++;
        echo "  ok   {$name}\n";
    } else {
        $failed++;
        echo "  FAIL {$name}\n";
    }
}

[$status, $body] = httpGet("{$base}/api/v1/health");
check('health returns 200', $status === 200);
check('health leaks no backend detail', !str_contains($body, 'database') && !str_contains($body, 'smtp') && !str_contains($body, 'storage'));

[$status, $body] = httpGet("{$base}/api/v1/settings/public");
check('public settings return 200', $status === 200);
check('public settings leak no smtp keys', !str_contains($body, 'smtp_'));

[$status, $body] = httpGet("{$base}/api/v1/auth/student-lookup?studentIdNumber=NOPE-404");
check('student lookup for unknown id is safe', $status === 200 && !str_contains($body, 'guardianPhone":'));

[$status, $body] = httpGet("{$base}/install.php");
check(
    'installer prints no diagnostics to visitors',
    !str_contains($body, 'FOUND_READABLE')
        && !str_contains($body, 'loadedKeyCount')
        && !str_contains($body, 'rootDir')
);

[$status] = httpGet("{$base}/api/v1/admin/settings");
check('admin settings require auth', $status === 401 || $status === 403);

echo "\n{$passed} passed, {$failed} failed\n";
exit($failed === 0 ? 0 : 1);
