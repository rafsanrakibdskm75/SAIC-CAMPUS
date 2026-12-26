<?php
declare(strict_types=1);

/**
 * Repository secret scan (zero dependencies, CI + local safe).
 *
 * Usage: php scripts/check-secrets.php
 * Exit code 0 = clean, 1 = potential secret committed.
 *
 * Scans git-tracked files only (falls back to a filtered directory walk when
 * git is unavailable). Patterns are intentionally high-confidence to avoid
 * blocking on placeholders or CI test constants.
 */

$root = dirname(__DIR__, 2);
$files = [];

$git = @proc_open(
    ['git', '-C', $root, 'ls-files', '-z'],
    [1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
    $pipes
);
if (is_resource($git)) {
    $out = stream_get_contents($pipes[1]);
    $err = stream_get_contents($pipes[2]);
    fclose($pipes[1]);
    fclose($pipes[2]);
    $code = proc_close($git);
    if ($code === 0 && is_string($out) && $out !== '') {
        foreach (explode("\0", $out) as $rel) {
            if ($rel !== '') {
                $files[] = $rel;
            }
        }
    } elseif ($err !== '') {
        fwrite(STDERR, $err);
    }
}

if ($files === []) {
    $skipDirs = [
        '.git', 'node_modules', 'vendor', 'build', '.dart_tool', '.gradle',
        'storage', 'Pods', 'DerivedData', '.idea', '.vscode',
    ];
    $it = new RecursiveIteratorIterator(
        new RecursiveCallbackFilterIterator(
            new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS),
            static function (SplFileInfo $current) use ($skipDirs): bool {
                return !($current->isDir() && in_array($current->getFilename(), $skipDirs, true));
            }
        )
    );
    foreach ($it as $file) {
        if ($file instanceof SplFileInfo && $file->isFile()) {
            $files[] = ltrim(substr($file->getPathname(), strlen($root)), DIRECTORY_SEPARATOR);
        }
    }
}

$sensitiveNames = [
    '/^\.env(?:\.(?:production|local|txt))?$/',
    '/(^|\/)key\.properties$/',
    '/(^|\/)google-services\.json$/',
    '/(^|\/)GoogleService-Info\.plist$/',
    '/\.(?:pem|key|p12|jks|keystore)$/i',
];

$contentChecks = [
    'private key block' => '/-----BEGIN (?:RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY-----/',
    'AWS access key' => '/\bAKIA[0-9A-Z]{16}\b/',
    'GitHub token' => '/\bgh[pousr]_[A-Za-z0-9]{36,}\b/',
    'Google API key' => '/\bAIza[0-9A-Za-z_-]{35}\b/',
    'Slack token' => '/\bxox[baprs]-[A-Za-z0-9-]{10,}\b/',
    'Stripe live key' => '/\bsk_live_[A-Za-z0-9]{16,}\b/',
];

$envAssignment = '/^\s*(?:export\s+)?(JWT_ACCESS_SECRET|BACKUP_ENCRYPTION_KEY|INSTALL_SECRET|SMTP_PASS|DB_PASSWORD|SMTP_PASSWORD|FCM_SERVICE_ACCOUNT_JSON)\s*[:=]\s*[\'"]?([^\s\'"#]{16,})/m';
$placeholder = '/ci-test|test-|example|change-me|placeholder|dev-only|your-|replace|xxxx|\$\{|\$[A-Z_]+/i';

$findings = [];
$scanned = 0;

foreach ($files as $rel) {
    $base = basename($rel);
    if ($rel === '.env.example' || $rel === 'backend-php/.env.example') {
        continue;
    }
    $abs = $root . DIRECTORY_SEPARATOR . $rel;
    if (!is_file($abs) || filesize($abs) > 2 * 1024 * 1024) {
        continue;
    }

    foreach ($sensitiveNames as $re) {
        if (preg_match($re, $rel) === 1) {
            $findings[] = "{$rel}: sensitive file should not be committed";
        }
    }

    $content = @file_get_contents($abs);
    if (!is_string($content) || str_contains($content, "\0")) {
        continue;
    }
    $scanned++;

    foreach ($contentChecks as $label => $re) {
        if (preg_match($re, $content) === 1) {
            $findings[] = "{$rel}: {$label} detected";
        }
    }

    if (preg_match_all($envAssignment, $content, $matches, PREG_SET_ORDER) > 0) {
        foreach ($matches as $m) {
            if (preg_match($placeholder, $m[2]) === 1) {
                continue;
            }
            if (str_starts_with($rel, 'backend-php/tests/') || $rel === '.github/workflows/ci.yml') {
                continue;
            }
            $findings[] = "{$rel}: hardcoded {$m[1]} value";
        }
    }
}

if ($findings !== []) {
    fwrite(STDERR, "Secret scan failed:\n");
    foreach (array_unique($findings) as $finding) {
        fwrite(STDERR, "  - {$finding}\n");
    }
    exit(1);
}

echo "Secret scan clean ({$scanned} text files checked)\n";
exit(0);
