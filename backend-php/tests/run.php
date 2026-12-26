<?php
declare(strict_types=1);

/**
 * Zero-dependency unit tests: php tests/run.php
 * Exit code 0 = all passed. No database needed.
 */

// Optional line-coverage gate (CI sets COVERAGE=1 and COVERAGE_MIN=NN with
// Xdebug loaded). Start collecting before any source file is included.
$coverageEnabled = getenv('COVERAGE') === '1' && function_exists('xdebug_start_code_coverage');
if ($coverageEnabled) {
    xdebug_start_code_coverage(XDEBUG_CC_UNUSED | XDEBUG_CC_DEAD_CODE);
}

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Cache;
use SaicCampus\Core\Env;
use SaicCampus\Core\Jwt;
use SaicCampus\Core\Request;
use SaicCampus\Core\Router;
use SaicCampus\Core\SecretBox;
use SaicCampus\Core\Validator;
use SaicCampus\Middleware\SecurityMiddleware;
use SaicCampus\Routes\AuthRoutes;
use SaicCampus\Services\StorageService;

$passed = 0;
$failed = 0;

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

function throws(callable $fn): bool
{
    try {
        $fn();
        return false;
    } catch (Throwable) {
        return true;
    }
}

echo "JWT\n";
$secret = str_repeat('a', 40);
$token = Jwt::sign(['sub' => 'user-1', 'tv' => 3], $secret, '15m');
$payload = Jwt::verify($token, $secret);
check('sign/verify roundtrip', ($payload['sub'] ?? '') === 'user-1');
check('wrong secret rejected', throws(static fn() => Jwt::verify($token, str_repeat('b', 40))));
$tampered = substr($token, 0, -2) . 'xx';
check('tampered signature rejected', throws(static fn() => Jwt::verify($tampered, $secret)));
$expHeader = Jwt::base64UrlEncode((string) json_encode(['alg' => 'HS256', 'typ' => 'JWT']));
$expPayload = Jwt::base64UrlEncode((string) json_encode(['sub' => 'user-1', 'iat' => time() - 7200, 'exp' => time() - 3600]));
$expired = $expHeader . '.' . $expPayload . '.'
    . Jwt::base64UrlEncode(hash_hmac('sha256', "{$expHeader}.{$expPayload}", $secret, true));
check('expired token rejected', throws(static fn() => Jwt::verify($expired, $secret)));
$noneHeader = Jwt::base64UrlEncode((string) json_encode(['alg' => 'none', 'typ' => 'JWT']));
$nonePayload = Jwt::base64UrlEncode((string) json_encode(['sub' => 'user-1', 'exp' => time() + 600]));
check('alg=none rejected', throws(static fn() => Jwt::verify("{$noneHeader}.{$nonePayload}.", $secret)));
check('ttl parsing', Jwt::parseTtlSeconds('15m') === 900 && Jwt::parseTtlSeconds('2h') === 7200
    && Jwt::parseTtlSeconds('7d') === 604800 && Jwt::parseTtlSeconds(120) === 120);

echo "Secrets fail closed\n";
check('short secret is weak', Env::isWeakSecretValue('abc123'));
check('placeholder secret is weak', Env::isWeakSecretValue('change-me-' . str_repeat('x', 40)));
check('dev-only secret is weak', Env::isWeakSecretValue('dev-only-' . str_repeat('x', 40)));
check('random-looking secret ok', !Env::isWeakSecretValue(bin2hex(random_bytes(32))));
putenv('SAIC_TEST_SECRET=short');
$_ENV['SAIC_TEST_SECRET'] = 'short';
check('requireSecret throws on weak value', throws(static fn() => Env::requireSecret('SAIC_TEST_SECRET')));
$strong = bin2hex(random_bytes(32));
putenv("SAIC_TEST_SECRET={$strong}");
$_ENV['SAIC_TEST_SECRET'] = $strong;
check('requireSecret returns strong value', Env::requireSecret('SAIC_TEST_SECRET') === $strong);

echo "SecretBox (SMTP password encryption)\n";
$box = SecretBox::encrypt('mailbox-password', $strong);
check('ciphertext differs from plaintext', $box !== 'mailbox-password' && SecretBox::isEncrypted($box));
check('decrypt roundtrip', SecretBox::decrypt($box, $strong) === 'mailbox-password');
check('wrong key does not decrypt', SecretBox::decrypt($box, str_repeat('z', 40)) !== 'mailbox-password');
check('legacy plaintext passes through', SecretBox::decrypt('old-plain', $strong) === 'old-plain');
check('empty stays empty', SecretBox::encrypt('', $strong) === '');

echo "CORS\n";
check('allowlisted origin allowed', SecurityMiddleware::isOriginAllowed('https://app.example.com', ['https://app.example.com']));
check('unknown origin denied', !SecurityMiddleware::isOriginAllowed('https://evil.example.com', ['https://app.example.com']));
check('wildcard never reflects with credentials', !SecurityMiddleware::isOriginAllowed('https://evil.example.com', ['*']));
check('empty allowlist denies', !SecurityMiddleware::isOriginAllowed('https://app.example.com', []));

echo "Trusted proxies\n";
check('public peer is not trusted by default', !Request::isTrustedProxy('203.0.113.9', ''));
check('loopback peer is not trusted by default', !Request::isTrustedProxy('127.0.0.1', ''));
check('private peer is not trusted by default', !Request::isTrustedProxy('172.17.0.2', ''));
check('loopback peer trusted with explicit opt-in', Request::isTrustedProxy('127.0.0.1', '', true));
check('private peer trusted with explicit opt-in', Request::isTrustedProxy('172.17.0.2', '', true));
check('public peer still denied with opt-in', !Request::isTrustedProxy('203.0.113.9', '', true));
check('listed CIDR peer is trusted', Request::isTrustedProxy('203.0.113.9', '203.0.113.0/24'));
check('unlisted CIDR peer denied', !Request::isTrustedProxy('198.51.100.9', '203.0.113.0/24'));
check('xff ignored from untrusted peer', Request::resolveClientIp('203.0.113.9', '1.2.3.4', false) === '203.0.113.9');
check('xff honoured from trusted peer', Request::resolveClientIp('127.0.0.1', '1.2.3.4, 10.0.0.1', true) === '1.2.3.4');
check('garbage xff falls back to peer', Request::resolveClientIp('127.0.0.1', 'not-an-ip', true) === '127.0.0.1');
check('cidr /32 exact', Request::ipInCidr('203.0.113.9', '203.0.113.9/32') && !Request::ipInCidr('203.0.113.10', '203.0.113.9/32'));

echo "Router\n";
$router = new Router();
$hit = null;
$router->get('/api/v1/things/:id', static function (Request $req) use (&$hit): void {
    $hit = $req->params['id'] ?? null;
});
$router->get('/favicon.svg', static function (Request $req) use (&$hit): void {
    $hit = 'favicon';
});
$makeReq = static function (string $path): Request {
    $req = new Request();
    $req->method = 'GET';
    $req->path = $path;
    return $req;
};
$router->dispatch($makeReq('/api/v1/things/abc-123'));
check('path param captured', $hit === 'abc-123');
$hit = null;
$router->dispatch($makeReq('/faviconXsvg'));
check('dot in route is literal, not any-char', $hit === null);
$router->dispatch($makeReq('/favicon.svg'));
check('literal dotted route matches', $hit === 'favicon');

echo "All route classes register cleanly\n";
$bootRouter = new Router();
$allRoutesOk = true;
try {
    \SaicCampus\Routes\HealthRoutes::register($bootRouter);
    \SaicCampus\Routes\AuthRoutes::register($bootRouter);
    \SaicCampus\Routes\AcademicsRoutes::register($bootRouter);
    \SaicCampus\Routes\StudentsRoutes::register($bootRouter);
    \SaicCampus\Routes\TeachersRoutes::register($bootRouter);
    \SaicCampus\Routes\CampusRoutes::register($bootRouter);
    \SaicCampus\Routes\MessagesRoutes::register($bootRouter);
    \SaicCampus\Routes\NotificationsRoutes::register($bootRouter);
    \SaicCampus\Routes\AdminRoutes::register($bootRouter);
    \SaicCampus\Routes\BoardResultsRoutes::register($bootRouter);
    \SaicCampus\Routes\ProfileRequestsRoutes::register($bootRouter);
    \SaicCampus\Routes\BlueprintRoutes::register($bootRouter);
} catch (Throwable $e) {
    $allRoutesOk = false;
    echo '  route registration error: ' . $e->getMessage() . "\n";
}
check('all route classes register without throwing', $allRoutesOk);

echo "Uploads\n";
check('extension from mime, not filename', StorageService::extensionForMime('image/png') === 'png'
    && StorageService::extensionForMime('application/x-php') === 'bin');
$tmp = tempnam(sys_get_temp_dir(), 'saic-test-');
file_put_contents($tmp, "\x89PNG\r\n\x1a\n" . str_repeat("\0", 32));
check('png magic accepted', StorageService::verifyUploadedFileMagicBytes($tmp, 'image/png'));
check('png as jpeg rejected', !StorageService::verifyUploadedFileMagicBytes($tmp, 'image/jpeg'));
file_put_contents($tmp, '<?php echo 1;');
check('php disguised as text rejected', !StorageService::verifyUploadedFileMagicBytes($tmp, 'text/plain'));
file_put_contents($tmp, 'plain notes');
check('plain text accepted', StorageService::verifyUploadedFileMagicBytes($tmp, 'text/plain'));
file_put_contents($tmp, "\xd0\xcf\x11\xe0" . str_repeat("\0", 32));
check('legacy doc OLE magic accepted', StorageService::verifyUploadedFileMagicBytes($tmp, 'application/msword'));
@unlink($tmp);

echo "Student lookup privacy\n";
check('phone masked', AuthRoutes::maskPhone('01712345678') === '01*****678');
check('short phone fully masked', AuthRoutes::maskPhone('123') === '***');
check('empty phone stays empty', AuthRoutes::maskPhone('') === '');

echo "Validator\n";
check('email', Validator::isEmail('a@b.edu.bd') && !Validator::isEmail('not-an-email'));
check('uuid', Validator::isUuid('123e4567-e89b-12d3-a456-426614174000') && !Validator::isUuid('nope'));

echo "Password policy + CSP nonce + cache mutate\n";
check('short password rejected', SecurityMiddleware::validatePasswordStrength('abc1234') !== null);
check('8-char password with letter+number accepted', SecurityMiddleware::validatePasswordStrength('Abcd1234') === null);
check('common password rejected', SecurityMiddleware::validatePasswordStrength('password123') !== null);
$jwtClaims = Jwt::verify(Jwt::sign(['sub' => 'u1'], str_repeat('s', 40)), str_repeat('s', 40));
check('totp rfc4226 vector', \SaicCampus\Services\TotpService::codeForCounter('12345678901234567890', 1) === '287082');
$totpSecret = \SaicCampus\Services\TotpService::generateSecret();
$totpCode = \SaicCampus\Services\TotpService::codeForCounter(\SaicCampus\Services\TotpService::base32Decode($totpSecret), intdiv(time(), 30));
check('totp verify roundtrip', \SaicCampus\Services\TotpService::verify($totpSecret, $totpCode) && !\SaicCampus\Services\TotpService::verify($totpSecret, '000000'));
check('jwt iss/aud claims', ($jwtClaims['iss'] ?? '') === Jwt::ISSUER && ($jwtClaims['aud'] ?? '') === Jwt::AUDIENCE);
check('strong password accepted', SecurityMiddleware::validatePasswordStrength('Campus#2026x') === null);
check('csp nonce stable per request', SecurityMiddleware::cspNonce() === SecurityMiddleware::cspNonce() && strlen(SecurityMiddleware::cspNonce()) >= 16);
$csp = SecurityMiddleware::contentSecurityPolicy();
check(
    'csp uses nonces and forbids inline event handler attributes',
    str_contains($csp, "script-src 'self' 'nonce-" . SecurityMiddleware::cspNonce() . "'")
        && !str_contains($csp, 'script-src-attr')
);
$inlineHandlerFiles = [];
$publicRoot = dirname(__DIR__) . '/public';
if (is_dir($publicRoot)) {
    $iterator = new RecursiveIteratorIterator(
        new RecursiveDirectoryIterator($publicRoot, FilesystemIterator::SKIP_DOTS)
    );
    foreach ($iterator as $file) {
        if (!$file instanceof SplFileInfo || !$file->isFile()) {
            continue;
        }
        if (!in_array(strtolower($file->getExtension()), ['html', 'js'], true)) {
            continue;
        }
        $contents = file_get_contents($file->getPathname());
        if (is_string($contents) && preg_match('/\son(?:click|error|load|change|input|submit|mouseover|mouseout|keydown|keyup|focus|blur)\s*=/i', $contents) === 1) {
            $inlineHandlerFiles[] = $file->getFilename();
        }
    }
}
check(
    'public HTML/JS contains no inline event handler attributes',
    $inlineHandlerFiles === []
);
$mutKey = 'test:mutate:' . bin2hex(random_bytes(4));
Cache::mutate($mutKey, static fn($p) => [['count' => 1], 60000]);
$after = Cache::mutate($mutKey, static fn($p) => [['count' => (int) $p['count'] + 1], 60000]);
check('cache mutate increments', $after['count'] === 2);
Cache::delete($mutKey);

echo "BoardResultService (user-initiated DB caching & content-hash updates)\n";
check(
    'textile curriculum alias normalizes to diploma_in_textile_engineering',
    \SaicCampus\Services\BoardResultService::normalizeCurriculum('diploma_in_textile') === 'diploma_in_textile_engineering'
);
check(
    'all 20 BTEB curriculums are supported',
    count(\SaicCampus\Services\BoardResultService::BTEB_CURRICULUMS) === 20
        && \SaicCampus\Services\BoardResultService::isSupportedCurriculum('diploma_in_textile_engineering')
        && !\SaicCampus\Services\BoardResultService::isSupportedCurriculum('unknown_curriculum')
);
$rscArraySample = '5a:["$","$L5a",null,{"results":[{"roll":754281,"curriculumId":"diploma_in_engineering","regulation":2022,"semesterResults":[{"semester":1,"status":"passed","results":[{"gpa":3.45}]}]}]}]';
$parsedArray = \SaicCampus\Services\BoardResultService::extractEmbeddedResultJson($rscArraySample, 'diploma_in_engineering', '2022');
check('extracts current BTEB RSC results[] array format', is_array($parsedArray) && (string) ($parsedArray['roll'] ?? '') === '754281');
$rscLegacySample = '{"result":{"roll":"700123","curriculumId":"diploma_in_engineering","regulation":"2022","semesterResults":[]}}';
$parsedLegacy = \SaicCampus\Services\BoardResultService::extractEmbeddedResultJson($rscLegacySample, 'diploma_in_engineering', '2022');
check('extracts legacy BTEB RSC result{} object format', is_array($parsedLegacy) && (string) ($parsedLegacy['roll'] ?? '') === '700123');

$memStore = new class {
    /** @var array<string, array<string, mixed>> */
    public array $rows = [];

    private function key(string $roll, string $curriculum, string $regulation): string
    {
        return "{$roll}|{$curriculum}|{$regulation}";
    }

    public function find(string $roll, string $curriculum, string $regulation): ?array
    {
        return $this->rows[$this->key($roll, $curriculum, $regulation)] ?? null;
    }

    public function insert(
        string $id,
        string $roll,
        string $curriculum,
        string $regulation,
        string $payloadJson,
        string $contentHash,
        string $now
    ): void {
        $this->rows[$this->key($roll, $curriculum, $regulation)] = [
            'id' => $id,
            'roll' => $roll,
            'curriculum' => $curriculum,
            'regulation' => $regulation,
            'payload_json' => $payloadJson,
            'content_hash' => $contentHash,
            'last_fetched_at' => $now,
            'last_changed_at' => $now,
            'created_at' => $now,
            'updated_at' => $now,
        ];
    }

    public function updatePayload(string $id, string $payloadJson, string $contentHash, string $now): void
    {
        foreach ($this->rows as $k => $row) {
            if ($row['id'] === $id) {
                $this->rows[$k]['payload_json'] = $payloadJson;
                $this->rows[$k]['content_hash'] = $contentHash;
                $this->rows[$k]['last_fetched_at'] = $now;
                $this->rows[$k]['last_changed_at'] = $now;
                $this->rows[$k]['updated_at'] = $now;
            }
        }
    }

    public function touchFetchedAt(string $id, string $now): void
    {
        foreach ($this->rows as $k => $row) {
            if ($row['id'] === $id) {
                $this->rows[$k]['last_fetched_at'] = $now;
            }
        }
    }
};

$upstreamCalls = 0;
$fakeClock = '2026-12-01 10:00:00.000';
$upstreamResponse = [
    'ok' => true,
    'status' => 200,
    'data' => [
        'roll' => '700123',
        'curriculumId' => 'diploma_in_engineering',
        'regulation' => '2022',
        'deptCode' => '66',
        'institute' => ['name' => 'SAIC Institute', 'code' => '50123'],
        'semesterResults' => [
            [
                'semester' => 1,
                'status' => 'passed',
                'results' => [
                    ['gpa' => 3.75, 'date' => '2026-06-01', 'promotionType' => 'Regular', 'failedSubjects' => []],
                ],
            ],
        ],
        'currentFailedSubjects' => [],
    ],
    'errorCode' => null,
    'errorMessage' => null,
];

$boardSvc = new \SaicCampus\Services\BoardResultService(
    upstreamFetcher: static function (string $roll, string $cur, string $reg) use (&$upstreamCalls, &$upstreamResponse): array {
        $upstreamCalls++;
        return $upstreamResponse;
    },
    store: $memStore,
    clock: static function () use (&$fakeClock): string {
        return $fakeClock;
    }
);

// 1. Initial lookup (cache miss) -> contacts upstream once and persists to DB
$r1 = $boardSvc->lookup('700123', 'diploma_in_engineering', '2022', false);
check(
    'initial lookup fetches upstream once and saves',
    $r1['ok'] === true && $upstreamCalls === 1 && ($r1['data']['cached'] ?? true) === false && ($r1['data']['updated'] ?? false) === true
);

// 2. Normal lookup 30 days later -> MUST serve from DB without contacting BTEB
$fakeClock = '2026-12-31 10:00:00.000';
$r2 = $boardSvc->lookup('700123', 'diploma_in_engineering', '2022', false);
check(
    'subsequent normal lookup never contacts BTEB regardless of age',
    $r2['ok'] === true
        && $upstreamCalls === 1
        && ($r2['data']['cached'] ?? false) === true
        && ($r2['data']['updated'] ?? true) === false
        && ($r2['data']['lastFetchedAt'] ?? '') === '2026-12-01T10:00:00.000Z'
);

// 3. Manual refresh with identical content (different key order) -> unchanged, preserves lastChangedAt, updates lastFetchedAt
$upstreamResponse['data']['semesterResults'][0]['results'][0] = [
    'failedSubjects' => [],
    'promotionType' => 'Regular',
    'date' => '2026-06-01',
    'gpa' => 3.75,
];
$fakeClock = '2026-12-31 12:00:00.000';
$r3 = $boardSvc->lookup('700123', 'diploma_in_engineering', '2022', true);
check(
    'manual refresh with unchanged result preserves lastChangedAt and updates lastFetchedAt only',
    $r3['ok'] === true
        && $upstreamCalls === 2
        && ($r3['data']['cached'] ?? false) === true
        && ($r3['data']['updated'] ?? true) === false
        && ($r3['data']['lastFetchedAt'] ?? '') === '2026-12-31T12:00:00.000Z'
        && ($r3['data']['lastChangedAt'] ?? '') === '2026-12-01T10:00:00.000Z'
);

// 4. Manual refresh with changed semester GPA -> updates payload, hash, and lastChangedAt
$upstreamResponse['data']['semesterResults'][] = [
    'semester' => 2,
    'status' => 'passed',
    'results' => [
        ['gpa' => 3.92, 'date' => '2026-12-20', 'promotionType' => 'Regular', 'failedSubjects' => []],
    ],
];
$fakeClock = '2026-12-31 14:00:00.000';
$r4 = $boardSvc->lookup('700123', 'diploma_in_engineering', '2022', true);
check(
    'manual refresh with changed semester updates DB and bumps lastChangedAt',
    $r4['ok'] === true
        && $upstreamCalls === 3
        && ($r4['data']['cached'] ?? true) === false
        && ($r4['data']['updated'] ?? false) === true
        && count($r4['data']['semesterResults'] ?? []) === 2
        && ($r4['data']['lastChangedAt'] ?? '') === '2026-12-31T14:00:00.000Z'
);

// 5. Manual refresh when upstream fails -> safely returns cached result with stale=true and refreshError
$upstreamResponse = [
    'ok' => false,
    'status' => 502,
    'data' => null,
    'errorCode' => 'UPSTREAM_UNREACHABLE',
    'errorMessage' => 'BTEB temporarily unreachable',
];
$fakeClock = '2026-12-31 15:00:00.000';
$r5 = $boardSvc->lookup('700123', 'diploma_in_engineering', '2022', true);
check(
    'upstream failure on refresh retains cached data with stale=true and refreshError',
    $r5['ok'] === true
        && ($r5['data']['cached'] ?? false) === true
        && ($r5['data']['stale'] ?? false) === true
        && ($r5['data']['updated'] ?? true) === false
        && ($r5['data']['refreshError'] ?? '') === 'BTEB temporarily unreachable'
        && count($r5['data']['semesterResults'] ?? []) === 2
        && ($r5['data']['lastFetchedAt'] ?? '') === '2026-12-31T14:00:00.000Z'
);

// 6. Invalid/malformed/mismatched-roll payload never overwrites valid cached data
$upstreamResponse = [
    'ok' => true,
    'status' => 200,
    'data' => ['roll' => '999999', 'semesterResults' => []],
    'errorCode' => null,
    'errorMessage' => null,
];
$r6 = $boardSvc->lookup('700123', 'diploma_in_engineering', '2022', true);
check(
    'invalid/mismatched payload never overwrites cached data',
    $r6['ok'] === true
        && ($r6['data']['stale'] ?? false) === true
        && ($r6['data']['roll'] ?? '') === '700123'
        && count($r6['data']['semesterResults'] ?? []) === 2
);

// 7. Invalid payload on uncached roll is rejected and not stored
$r7 = $boardSvc->lookup('888888', 'diploma_in_engineering', '2022', false);
check(
    'invalid payload on uncached roll fails and is not persisted',
    $r7['ok'] === false && $memStore->find('888888', 'diploma_in_engineering', '2022') === null
);

echo "DatabaseSchemaService (SQL scanning, missing tables/columns, rollback protection)\n";
$scan = \SaicCampus\Services\DatabaseSchemaService::scanSqlDirectory();
check('scans database SQL files and finds schema.sql', count($scan['files']) >= 3 && isset($scan['expectedTables']['users']) && isset($scan['expectedTables']['board_result_records']));
$rollbackMarked = false;
foreach ($scan['files'] as $sf) {
    if ($sf['fileName'] === 'rollback-board-results.sql') {
        $rollbackMarked = $sf['isRollback'] === true && $sf['tables'] === [];
    }
}
check('rollback SQL files are flagged and excluded from expected tables', $rollbackMarked);

$mockInspect = \SaicCampus\Services\DatabaseSchemaService::inspect(
    databaseDir: null,
    liveTablesOverride: [
        'users' => ['name' => 'users', 'engine' => 'InnoDB', 'rows' => 5, 'sizeBytes' => 16384, 'collation' => 'utf8mb4_unicode_ci'],
        'custom_extra_table' => ['name' => 'custom_extra_table', 'engine' => 'InnoDB', 'rows' => 1, 'sizeBytes' => 16384, 'collation' => 'utf8mb4_unicode_ci'],
    ],
    liveColumnsOverride: [
        'users' => ['id', 'email'], // intentionally missing remaining columns
        'custom_extra_table' => ['id'],
    ],
    dbNameOverride: 'saic_test'
);
check(
    'inspect classifies MISSING, MISSING_COLUMNS, and EXTRA tables accurately',
    ($mockInspect['summary']['missingTables'] ?? 0) >= 1
        && ($mockInspect['summary']['missingColumnsTables'] ?? 0) === 1
        && ($mockInspect['summary']['extraTables'] ?? 0) === 1
        && ($mockInspect['summary']['isHealthy'] ?? true) === false
);
$rollbackSync = \SaicCampus\Services\DatabaseSchemaService::sync(null, 'rollback-board-results.sql');
check('sync refuses rollback SQL files', ($rollbackSync['ok'] ?? true) === false);

echo "Env precedence + security hardening\n";
putenv('APP_ENV=production');
putenv('NODE_ENV=development');
check('APP_ENV wins over legacy NODE_ENV', Env::nodeEnv() === 'production');
putenv('APP_ENV');
putenv('NODE_ENV');

$hash12 = SecurityMiddleware::hashPassword('Campus#2026x');
check('new password hash uses bcrypt cost 12', str_starts_with($hash12, '$2y$12$'));
check('legacy cost-10 hash needs rehash', SecurityMiddleware::passwordNeedsRehash('$2y$10$usesomesillystringfore7hnbRJHxXVLeakoG8K30oukPsA.ztMG'));
check('fresh cost-12 hash does not need rehash', !SecurityMiddleware::passwordNeedsRehash($hash12));

check('payload regex filter is off by default', !SecurityMiddleware::payloadFilterEnabled());
check('attack pattern detector recognizes SQLi', SecurityMiddleware::containsAttackPayload('1 or 1=1 --') === 'SQLI_PATTERN');
check('attack pattern detector recognizes XSS', SecurityMiddleware::containsAttackPayload('<script>alert(1)</script>') === 'XSS_PATTERN');

$lockEmail = 'lockout-test-' . bin2hex(random_bytes(4)) . '@example.com';
$lockIp = '198.51.100.77';
$lockResult = ['count' => 0, 'justLocked' => false, 'retryAfterSeconds' => 0];
for ($i = 0; $i < 4; $i++) {
    $lockResult = SecurityMiddleware::recordFailedLogin($lockEmail, $lockIp);
}
check(
    'no lockout before threshold',
    $lockResult['count'] === 4 && !SecurityMiddleware::checkAccountLockout($lockEmail, $lockIp)
);
$lockResult = SecurityMiddleware::recordFailedLogin($lockEmail, $lockIp);
check(
    'fifth failure triggers progressive lockout',
    $lockResult['justLocked']
        && SecurityMiddleware::checkAccountLockout($lockEmail, $lockIp)
        && $lockResult['retryAfterSeconds'] > 0
);
check('lockout is scoped to account+IP', !SecurityMiddleware::checkAccountLockout($lockEmail, '198.51.100.78'));
check(
    'lockout alert is throttled per account',
    SecurityMiddleware::claimLockoutAlert($lockEmail) && !SecurityMiddleware::claimLockoutAlert($lockEmail)
);
SecurityMiddleware::clearFailedLogins($lockEmail, $lockIp);
Cache::delete('lockout-alert:' . hash('sha256', strtolower($lockEmail)));
check('successful login clears lockout', !SecurityMiddleware::checkAccountLockout($lockEmail, $lockIp));

$cacheDirProp = new ReflectionProperty(Cache::class, 'cacheDir');
$blocker = tempnam(sys_get_temp_dir(), 'saic-cache-block-');
$cacheDirProp->setValue(null, $blocker);
check(
    'cache mutate fails closed when the lock cannot be opened',
    throws(static fn() => Cache::mutate('test:failclosed', static fn($p) => [['count' => 1], 1000]))
);
$cacheDirProp->setValue(null, null);
@unlink($blocker);

echo "\n{$passed} passed, {$failed} failed\n";
$exitCode = $failed === 0 ? 0 : 1;

if ($coverageEnabled) {
    $srcRoot = realpath(dirname(__DIR__) . '/src');
    $srcRoot = $srcRoot !== false ? $srcRoot . DIRECTORY_SEPARATOR : '';
    $coverage = xdebug_get_code_coverage();
    $total = 0;
    $covered = 0;
    $perFile = [];
    foreach ($coverage as $file => $lines) {
        $file = (string) $file;
        if ($srcRoot === '' || !str_starts_with($file, $srcRoot)) {
            continue;
        }
        $fileTotal = 0;
        $fileCovered = 0;
        foreach ($lines as $state) {
            // Xdebug: 1 = executed, -1 = executable but not executed,
            // -2 = dead code (excluded from the denominator).
            if ($state === -2) {
                continue;
            }
            $fileTotal++;
            if ($state === 1) {
                $fileCovered++;
            }
        }
        if ($fileTotal === 0) {
            continue;
        }
        $total += $fileTotal;
        $covered += $fileCovered;
        $perFile[substr($file, strlen($srcRoot))] = [$fileCovered, $fileTotal];
    }
    $pct = $total > 0 ? ($covered / $total) * 100.0 : 0.0;
    printf("Line coverage (src/): %.1f%% (%d/%d lines)\n", $pct, $covered, $total);
    asort($perFile);
    $lowest = array_slice($perFile, 0, 5, true);
    foreach ($lowest as $name => [$fc, $ft]) {
        printf("  lowest: %s %.0f%% (%d/%d)\n", $name, $ft > 0 ? ($fc / $ft) * 100 : 0, $fc, $ft);
    }
    $minCoverage = (float) (getenv('COVERAGE_MIN') ?: '0');
    if ($minCoverage > 0 && $pct < $minCoverage) {
        echo "FAIL line coverage {$pct}% is below COVERAGE_MIN={$minCoverage}%\n";
        $exitCode = 1;
    }
}

exit($exitCode);
