<?php
declare(strict_types=1);

/**
 * MySQL Integration, RBAC Authorization & Async Push Queue Tests.
 *
 * Requires DATABASE_URL and BASE_URL (runs automatically in GitHub Actions CI
 * against the MySQL 8.4 service container and local PHP server).
 */

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Db;
use SaicCampus\Services\PushQueueService;

$base = rtrim((string) getenv('BASE_URL'), '/');
if ($base === '' || getenv('DATABASE_URL') === false) {
    echo "BASE_URL or DATABASE_URL not set; integration/RBAC/push tests skipped\n";
    exit(0);
}

$passed = 0;
$failed = 0;

function check(string $name, bool $ok, string $detail = ''): void
{
    global $passed, $failed;
    if ($ok) {
        $passed++;
        echo "  ok   {$name}\n";
    } else {
        $failed++;
        echo "  FAIL {$name}" . ($detail !== '' ? " ({$detail})" : '') . "\n";
    }
}

function httpJson(string $method, string $url, ?array $body = null, ?string $token = null): array
{
    $headers = ['Accept: application/json'];
    $content = null;
    if ($body !== null) {
        $headers[] = 'Content-Type: application/json';
        $content = json_encode($body);
    }
    if ($token !== null && $token !== '') {
        $headers[] = 'Authorization: Bearer ' . $token;
    }
    $ctx = stream_context_create([
        'http' => [
            'method' => $method,
            'header' => implode("\r\n", $headers),
            'content' => $content ?? '',
            'ignore_errors' => true,
            'timeout' => 10,
        ],
    ]);
    $raw = (string) @file_get_contents($url, false, $ctx);
    $status = 0;
    foreach ($http_response_header ?? [] as $line) {
        if (preg_match('#^HTTP/\S+ (\d+)#', $line, $m)) {
            $status = (int) $m[1];
        }
    }
    $decoded = json_decode($raw, true);
    return [$status, is_array($decoded) ? $decoded : [], $raw];
}

// 1. Verify migrated schema tables exist
foreach ([
    'student_invoices',
    'books',
    'book_issues',
    'transport_routes',
    'leave_requests',
    'attendance_corrections',
    'push_notification_jobs',
    'email_templates',
    'teacher_student_assignments',
    'board_result_records',
] as $table) {
    $row = Db::queryOne(
        'SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?',
        [$table]
    );
    check("table exists: {$table}", $row !== null);
}

// 2. Unauthenticated boundary checks
[$st] = httpJson('GET', "{$base}/api/v1/students/me/fees");
check('unauthenticated blocked on /students/me/fees', $st === 401, "got {$st}");

[$st] = httpJson('GET', "{$base}/api/v1/admin/notifications/push-queue");
check('unauthenticated blocked on /admin/notifications/push-queue', $st === 401, "got {$st}");

[$st] = httpJson('POST', "{$base}/api/v1/admin/notifications/push-queue/process", ['limit' => 10]);
check('unauthenticated blocked on /admin/notifications/push-queue/process', $st === 401, "got {$st}");

// 3. Admin login
$adminEmail = (string) (getenv('SEED_ADMIN_EMAIL') ?: 'admin@saiccampus.edu.bd');
$adminPass = (string) (getenv('SEED_ADMIN_PASSWORD') ?: 'CiTestAdminPass123!');
[$st, $loginData] = httpJson('POST', "{$base}/api/v1/auth/login", [
    'email' => $adminEmail,
    'password' => $adminPass,
]);
$adminToken = (string) ($loginData['data']['accessToken'] ?? '');
check('admin login succeeds', $st === 200 && $adminToken !== '', "status={$st}");

// Admin push queue stats never leak secrets and report fcmConfigured=false in CI
[$st, $pqData, $pqRaw] = httpJson('GET', "{$base}/api/v1/admin/notifications/push-queue", null, $adminToken);
check('admin can read push queue stats', $st === 200 && ($pqData['data']['tableReady'] ?? false) === true, "status={$st}");
check('push queue stats do not leak private_key', !str_contains($pqRaw, 'private_key'));

// Admin cannot access student-only /students/me/fees without student profile
[$st] = httpJson('GET', "{$base}/api/v1/students/me/fees", null, $adminToken);
check('admin without student profile blocked on /students/me/fees', $st === 403, "got {$st}");

// 4. Provision a temporary verified student (and minimal cohort if not seeded) for RBAC + Student Services + Push Queue tests
$stuUserId = Db::uuid();
$stuProfileId = Db::uuid();
$stuEmail = 'ci.student.' . substr(str_replace('-', '', $stuUserId), 0, 8) . '@saic.local';
$stuPassword = 'CiStudentPass123!';
$program = Db::queryOne('SELECT id FROM programs LIMIT 1');
$dept = Db::queryOne('SELECT id FROM departments LIMIT 1');
$studentRole = Db::queryOne("SELECT id FROM roles WHERE code = 'STUDENT' LIMIT 1");
$createdSessionId = null;
$createdBatchId = null;
$createdSectionId = null;

$session = Db::queryOne('SELECT id FROM academic_sessions LIMIT 1');
if (!$session) {
    $createdSessionId = Db::uuid();
    Db::execute(
        'INSERT INTO academic_sessions (id, code, name, is_active) VALUES (?, ?, ?, 1)',
        [$createdSessionId, 'CI-2026', 'CI Session 2026']
    );
    $session = ['id' => $createdSessionId];
}
$term = Db::queryOne('SELECT id FROM academic_terms LIMIT 1');
$batch = Db::queryOne('SELECT id FROM batches LIMIT 1');
if (!$batch && $dept) {
    $createdBatchId = Db::uuid();
    Db::execute(
        'INSERT INTO batches (id, department_id, session_id, code, name) VALUES (?, ?, ?, ?, ?)',
        [$createdBatchId, $dept['id'], $session['id'], 'CI-B1', 'CI Batch 1']
    );
    $batch = ['id' => $createdBatchId];
}
$section = Db::queryOne('SELECT id FROM sections LIMIT 1');
if (!$section && $batch) {
    $createdSectionId = Db::uuid();
    Db::execute(
        'INSERT INTO sections (id, batch_id, code, name) VALUES (?, ?, ?, ?)',
        [$createdSectionId, $batch['id'], 'CI-A', 'Section A']
    );
    $section = ['id' => $createdSectionId];
}

if ($program && $dept && $session && $batch && $section && $studentRole) {
    try {
        Db::execute(
            "INSERT INTO users (id, email, password_hash, full_name, account_status, is_active)
             VALUES (?, ?, ?, 'CI Test Student', 'VERIFIED', 1)",
            [$stuUserId, $stuEmail, password_hash($stuPassword, PASSWORD_BCRYPT)]
        );
        Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$stuUserId, $studentRole['id']]);
        Db::execute(
            'INSERT INTO student_profiles (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, term_id, batch_id, section_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
            [$stuProfileId, $stuUserId, 'CI-STU-001', 'CI-STU-001', $program['id'], $dept['id'], $session['id'], $term['id'] ?? null, $batch['id'], $section['id']]
        );

        [$st, $stuLogin] = httpJson('POST', "{$base}/api/v1/auth/login", [
            'email' => $stuEmail,
            'password' => $stuPassword,
        ]);
        $stuToken = (string) ($stuLogin['data']['accessToken'] ?? '');
        check('verified student login succeeds', $st === 200 && $stuToken !== '', "status={$st}");

        // Student RBAC blocks
        [$st] = httpJson('GET', "{$base}/api/v1/admin/notifications/push-queue", null, $stuToken);
        check('student blocked from /admin/notifications/push-queue', $st === 403, "got {$st}");

        [$st] = httpJson('POST', "{$base}/api/v1/admin/notifications/push-queue/process", ['limit' => 5], $stuToken);
        check('student blocked from processing push queue', $st === 403, "got {$st}");

        [$st] = httpJson('GET', "{$base}/api/v1/admin/fees", null, $stuToken);
        check('student blocked from /admin/fees', $st === 403, "got {$st}");

        // Admin creates invoice -> Student reads /students/me/fees
        [$st, $invRes] = httpJson('POST', "{$base}/api/v1/admin/fees/invoices", [
            'studentProfileId' => $stuProfileId,
            'title' => 'CI Tuition Invoice',
            'totalAmount' => 4500,
        ], $adminToken);
        check('admin creates invoice for student', $st === 201, "status={$st}");

        [$st, $feesRes] = httpJson('GET', "{$base}/api/v1/students/me/fees", null, $stuToken);
        $due = (float) ($feesRes['data']['summary']['totalDue'] ?? -1);
        check('student sees own invoice due amount', $st === 200 && abs($due - 4500.0) < 0.01, "status={$st}, due={$due}");

        // Student library & transport endpoints return 200
        [$st] = httpJson('GET', "{$base}/api/v1/students/me/library", null, $stuToken);
        check('student can read /students/me/library', $st === 200, "status={$st}");

        [$st] = httpJson('GET', "{$base}/api/v1/students/me/transport", null, $stuToken);
        check('student can read /students/me/transport', $st === 200, "status={$st}");

        // Student leave submit -> list -> cancel
        [$st, $lvRes] = httpJson('POST', "{$base}/api/v1/students/me/requests/leave", [
            'leaveType' => 'SICK',
            'fromDate' => '2026-12-27',
            'toDate' => '2026-12-28',
            'reason' => 'CI Integration Test Leave',
        ], $stuToken);
        $leaveId = (string) ($lvRes['data']['id'] ?? '');
        check('student submits leave request', $st === 201 && $leaveId !== '', "status={$st}");

        [$st, $reqRes] = httpJson('GET', "{$base}/api/v1/students/me/requests", null, $stuToken);
        $foundLeave = false;
        foreach (($reqRes['data']['leaveRequests'] ?? []) as $lr) {
            if (($lr['id'] ?? '') === $leaveId) {
                $foundLeave = true;
            }
        }
        check('student sees submitted leave in /students/me/requests', $st === 200 && $foundLeave);

        [$st] = httpJson('DELETE', "{$base}/api/v1/students/me/requests/leave/{$leaveId}", null, $stuToken);
        check('student cancels pending leave request', $st === 200, "status={$st}");

        // 5. PushQueueService unit/integration checks against MySQL
        $noTokJob = PushQueueService::enqueue($stuUserId, 'NOTICE', 'No Token', 'Should not enqueue');
        check('push queue skips user with no active device token', $noTokJob === null);

        Db::execute(
            'INSERT INTO device_tokens (id, user_id, platform, token, is_active) VALUES (?, ?, \'ANDROID\', ?, 1)',
            [Db::uuid(), $stuUserId, 'ci-fake-device-token-' . $stuUserId]
        );
        $enqueuedId = PushQueueService::enqueue($stuUserId, 'NOTICE', 'CI Notice', 'Test push body', '/student/notices');
        check('push queue enqueues job for user with active device token', $enqueuedId !== null);

        // Opt-out preference prevents enqueue
        Db::execute(
            'INSERT INTO notification_preferences (id, user_id, category, in_app_enabled, push_enabled, email_enabled)
             VALUES (?, ?, \'EXAM\', 1, 0, 1)',
            [Db::uuid(), $stuUserId]
        );
        $optedOutJob = PushQueueService::enqueue($stuUserId, 'EXAM', 'Opted Out', 'Should skip');
        check('push queue respects push_enabled=0 preference', $optedOutJob === null);

        // Without FCM credentials, processBatch returns FCM_NOT_CONFIGURED and leaves job PENDING
        $batchRes = PushQueueService::processBatch(10);
        check(
            'push queue returns FCM_NOT_CONFIGURED safely without credentials',
            ($batchRes['status'] ?? '') === 'FCM_NOT_CONFIGURED' && ($batchRes['sent'] ?? -1) === 0
        );
        $stillPending = Db::queryOne('SELECT status FROM push_notification_jobs WHERE id = ?', [$enqueuedId]);
        check('queued push job remains PENDING when FCM not configured', ($stillPending['status'] ?? '') === 'PENDING');

        // 6. Board results migration/rollback & MySQL persistence check
        $rollbackSql = (string) file_get_contents(dirname(__DIR__) . '/database/rollback-board-results.sql');
        $migrateSql = (string) file_get_contents(dirname(__DIR__) . '/database/migration-board-results.sql');
        Db::pdo()->exec($rollbackSql);
        $afterDrop = Db::queryOne(
            'SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?',
            ['board_result_records']
        );
        check('board_result_records rollback drops table cleanly', $afterDrop === null);
        Db::pdo()->exec($migrateSql);
        $afterUp = Db::queryOne(
            'SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?',
            ['board_result_records']
        );
        check('board_result_records migration recreates table cleanly', $afterUp !== null);

        $mysqlUpstreamHits = 0;
        $mysqlPayload = [
            'roll' => '712345',
            'curriculumId' => 'diploma_in_engineering',
            'regulation' => '2022',
            'deptCode' => '66',
            'institute' => ['name' => 'SAIC Institute', 'code' => '50123'],
            'semesterResults' => [
                ['semester' => 1, 'status' => 'passed', 'results' => [['gpa' => 3.80, 'date' => '2026-06-01', 'promotionType' => 'Regular', 'failedSubjects' => []]]],
            ],
            'currentFailedSubjects' => [],
        ];
        $mysqlSvc = new \SaicCampus\Services\BoardResultService(
            upstreamFetcher: static function () use (&$mysqlUpstreamHits, &$mysqlPayload): array {
                $mysqlUpstreamHits++;
                return ['ok' => true, 'status' => 200, 'data' => $mysqlPayload, 'errorCode' => null, 'errorMessage' => null];
            }
        );
        $m1 = $mysqlSvc->lookup('712345', 'diploma_in_engineering', '2022', false);
        $m2 = $mysqlSvc->lookup('712345', 'diploma_in_engineering', '2022', false);
        check('MySQL board_result_records cache hit avoids second upstream call', $m1['ok'] && $m2['ok'] && $mysqlUpstreamHits === 1 && ($m2['data']['cached'] ?? false) === true);
        Db::execute('DELETE FROM board_result_records WHERE roll = ?', ['712345']);

        // 7. DatabaseSchemaService MySQL inspect, auto-create missing table, and analyze
        Db::pdo()->exec($rollbackSql);
        $inspBefore = \SaicCampus\Services\DatabaseSchemaService::inspect();
        check(
            'DatabaseSchemaService detects dropped board_result_records as MISSING',
            ($inspBefore['summary']['missingTables'] ?? 0) >= 1
        );
        $syncRes = \SaicCampus\Services\DatabaseSchemaService::sync('board_result_records');
        check(
            'DatabaseSchemaService auto-creates missing board_result_records table',
            ($syncRes['ok'] ?? false) === true && in_array('board_result_records', $syncRes['createdTables'] ?? [], true)
        );
        $analyzeRes = \SaicCampus\Services\DatabaseSchemaService::analyzeTables('board_result_records');
        check(
            'DatabaseSchemaService analyzes board_result_records cleanly',
            ($analyzeRes['analyzedCount'] ?? 0) === 1 && ($analyzeRes['okCount'] ?? 0) === 1
        );
    } finally {
        Db::execute('DELETE FROM users WHERE id = ?', [$stuUserId]);
        if ($createdSectionId !== null) {
            Db::execute('DELETE FROM sections WHERE id = ?', [$createdSectionId]);
        }
        if ($createdBatchId !== null) {
            Db::execute('DELETE FROM batches WHERE id = ?', [$createdBatchId]);
        }
        if ($createdSessionId !== null) {
            Db::execute('DELETE FROM academic_sessions WHERE id = ?', [$createdSessionId]);
        }
    }
} else {
    check('seed academic hierarchy present for student integration tests', false, 'missing seeded program/dept/section');
}

echo "\n{$passed} passed, {$failed} failed\n";
exit($failed === 0 ? 0 : 1);
