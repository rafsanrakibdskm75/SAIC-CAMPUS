<?php
declare(strict_types=1);

/**
 * MySQL Integration Tests: Auth lifecycle, session security, profile-update
 * workflow and IDOR/role boundary checks.
 *
 * Requires DATABASE_URL and BASE_URL (runs in GitHub Actions CI against the
 * MySQL 8.4 service container and local PHP server).
 */

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Cache;
use SaicCampus\Core\Db;
use SaicCampus\Middleware\SecurityMiddleware;

$base = rtrim((string) getenv('BASE_URL'), '/');
if ($base === '' || getenv('DATABASE_URL') === false) {
    echo "BASE_URL or DATABASE_URL not set; auth/security integration tests skipped\n";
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

/**
 * @return array{0:int,1:array<string,mixed>,2:string,3:array<string,string>}
 */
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
    $responseHeaders = [];
    foreach ($http_response_header ?? [] as $line) {
        if (preg_match('#^HTTP/\S+ (\d+)#', $line, $m)) {
            $status = (int) $m[1];
            $responseHeaders = [];
            continue;
        }
        $parts = explode(':', $line, 2);
        if (count($parts) === 2) {
            $responseHeaders[strtolower(trim($parts[0]))] = trim($parts[1]);
        }
    }
    $decoded = json_decode($raw, true);
    return [$status, is_array($decoded) ? $decoded : [], $raw, $responseHeaders];
}

function sqlPlaceholders(array $ids): string
{
    return implode(',', array_fill(0, count($ids), '?'));
}

$adminEmail = (string) (getenv('SEED_ADMIN_EMAIL') ?: 'admin@saiccampus.edu.bd');
$adminPass = (string) (getenv('SEED_ADMIN_PASSWORD') ?: 'CiTestAdminPass123!');
$testUserIds = [];
$testEmails = [];
$createdSessionId = null;
$createdBatchId = null;
$createdSectionId = null;

$program = Db::queryOne('SELECT id FROM programs LIMIT 1');
$dept = Db::queryOne('SELECT id FROM departments LIMIT 1');
$studentRole = Db::queryOne("SELECT id FROM roles WHERE code = 'STUDENT' LIMIT 1");
$session = Db::queryOne('SELECT id FROM academic_sessions LIMIT 1');
if (!$session) {
    $createdSessionId = Db::uuid();
    Db::execute(
        'INSERT INTO academic_sessions (id, code, name, is_active) VALUES (?, ?, ?, 1)',
        [$createdSessionId, 'CI-AUTH-2026', 'CI Auth Session 2026']
    );
    $session = ['id' => $createdSessionId];
}
$term = Db::queryOne('SELECT id FROM academic_terms LIMIT 1');
$batch = Db::queryOne('SELECT id FROM batches LIMIT 1');
if (!$batch && $dept) {
    $createdBatchId = Db::uuid();
    Db::execute(
        'INSERT INTO batches (id, department_id, session_id, code, name) VALUES (?, ?, ?, ?, ?)',
        [$createdBatchId, $dept['id'], $session['id'], 'CI-AUTH-B1', 'CI Auth Batch 1']
    );
    $batch = ['id' => $createdBatchId];
}
$section = Db::queryOne('SELECT id FROM sections LIMIT 1');
if (!$section && $batch) {
    $createdSectionId = Db::uuid();
    Db::execute(
        'INSERT INTO sections (id, batch_id, code, name) VALUES (?, ?, ?, ?)',
        [$createdSectionId, $batch['id'], 'CI-AUTH-A', 'Section A']
    );
    $section = ['id' => $createdSectionId];
}

try {
    // 1. Admin login
    [$st, $adminLogin] = httpJson('POST', "{$base}/api/v1/auth/login", [
        'email' => $adminEmail,
        'password' => $adminPass,
    ]);
    $adminToken = (string) ($adminLogin['data']['accessToken'] ?? '');
    check('admin login succeeds', $st === 200 && $adminToken !== '', "status={$st}");

    if ($program && $dept && $studentRole && $session && $batch && $section) {
        $runId = substr(str_replace('-', '', Db::uuid()), 0, 8);
        $password = 'CiStudentPass123!';
        $makeStudent = static function (string $label) use (
            $runId,
            $password,
            $program,
            $dept,
            $session,
            $term,
            $batch,
            $section,
            $studentRole,
            &$testUserIds,
            &$testEmails
        ): array {
            $userId = Db::uuid();
            $profileId = Db::uuid();
            $email = "ci.auth.{$label}.{$runId}@saic.local";
            $roll = "CI-AUTH-{$label}-{$runId}";
            $testUserIds[] = $userId;
            $testEmails[] = $email;
            // Insert a legacy cost-10 hash: login must transparently rehash it.
            $legacyHash = password_hash($password, PASSWORD_BCRYPT, ['cost' => 10]);
            Db::execute(
                "INSERT INTO users (id, email, password_hash, full_name, account_status, is_active)
                 VALUES (?, ?, ?, ?, 'VERIFIED', 1)",
                [$userId, $email, $legacyHash, "CI Auth {$label}"]
            );
            Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$userId, $studentRole['id']]);
            Db::execute(
                'INSERT INTO student_profiles (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, term_id, batch_id, section_id)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                [
                    $profileId,
                    $userId,
                    $roll,
                    $roll,
                    $program['id'],
                    $dept['id'],
                    $session['id'],
                    $term['id'] ?? null,
                    $batch['id'],
                    $section['id'],
                ]
            );
            return ['id' => $userId, 'email' => $email, 'password' => $password];
        };

        $studentA = $makeStudent('a');
        $studentB = $makeStudent('b');

        // 2. Login defaults + transparent bcrypt cost-12 upgrade
        [$st, $loginA] = httpJson('POST', "{$base}/api/v1/auth/login", [
            'email' => $studentA['email'],
            'password' => $studentA['password'],
        ]);
        $tokenA = (string) ($loginA['data']['accessToken'] ?? '');
        $refreshA = (string) ($loginA['data']['refreshToken'] ?? '');
        check('student login succeeds', $st === 200 && $tokenA !== '' && $refreshA !== '', "status={$st}");
        check('rememberMe defaults to false', ($loginA['data']['rememberMe'] ?? null) === false);
        $hashAfterLogin = (string) (Db::queryOne('SELECT password_hash FROM users WHERE id = ?', [$studentA['id']])['password_hash'] ?? '');
        check('legacy cost-10 hash rehashed to cost-12 on login', str_starts_with($hashAfterLogin, '$2y$12$'));
        $shortSession = Db::queryOne(
            'SELECT TIMESTAMPDIFF(HOUR, created_at, expires_at) AS ttl_hours FROM refresh_sessions WHERE token_hash = ?',
            [hash('sha256', $refreshA)]
        );
        check(
            'default refresh session is short-lived (~1 day)',
            $shortSession !== null && (int) $shortSession['ttl_hours'] >= 20 && (int) $shortSession['ttl_hours'] <= 26,
            'ttl=' . (string) ($shortSession['ttl_hours'] ?? 'missing')
        );

        // 3. rememberMe=true persists a long-lived session
        [$st, $loginPersist] = httpJson('POST', "{$base}/api/v1/auth/login", [
            'email' => $studentA['email'],
            'password' => $studentA['password'],
            'rememberMe' => true,
        ]);
        $persistRefresh = (string) ($loginPersist['data']['refreshToken'] ?? '');
        check(
            'rememberMe=true returns true and long-lived refresh session',
            $st === 200 && ($loginPersist['data']['rememberMe'] ?? null) === true && $persistRefresh !== '',
            "status={$st}"
        );
        $longSession = Db::queryOne(
            'SELECT TIMESTAMPDIFF(HOUR, created_at, expires_at) AS ttl_hours FROM refresh_sessions WHERE token_hash = ?',
            [hash('sha256', $persistRefresh)]
        );
        check(
            'rememberMe session refresh TTL is at least 30 days',
            $longSession !== null && (int) $longSession['ttl_hours'] >= 700,
            'ttl=' . (string) ($longSession['ttl_hours'] ?? 'missing')
        );

        // 4. Refresh rotation + reuse detection revokes the whole family
        [$st, $rotated] = httpJson('POST', "{$base}/api/v1/auth/refresh", ['refreshToken' => $persistRefresh]);
        $rotatedRefresh = (string) ($rotated['data']['refreshToken'] ?? '');
        check(
            'refresh rotates to a new token',
            $st === 200 && $rotatedRefresh !== '' && $rotatedRefresh !== $persistRefresh,
            "status={$st}"
        );
        [$stReuse] = httpJson('POST', "{$base}/api/v1/auth/refresh", ['refreshToken' => $persistRefresh]);
        check('reusing an old refresh token is rejected', $stReuse === 401, "status={$stReuse}");
        [$stFamily] = httpJson('POST', "{$base}/api/v1/auth/refresh", ['refreshToken' => $rotatedRefresh]);
        check('refresh reuse revokes the rotated family token too', $stFamily === 401, "status={$stFamily}");

        // 5. Logout revokes the refresh token
        [$st, $loginLogout] = httpJson('POST', "{$base}/api/v1/auth/login", [
            'email' => $studentA['email'],
            'password' => $studentA['password'],
        ]);
        $logoutRefresh = (string) ($loginLogout['data']['refreshToken'] ?? '');
        [$st] = httpJson('POST', "{$base}/api/v1/auth/logout", ['refreshToken' => $logoutRefresh]);
        check('logout succeeds', $st === 200, "status={$st}");
        [$st] = httpJson('POST', "{$base}/api/v1/auth/refresh", ['refreshToken' => $logoutRefresh]);
        check('logged-out refresh token is rejected', $st === 401, "status={$st}");

        // 6. Progressive lockout: 5 failures lock account+IP with Retry-After
        $lockUserId = Db::uuid();
        $lockEmail = "ci.auth.lock.{$runId}@saic.local";
        $testUserIds[] = $lockUserId;
        $testEmails[] = $lockEmail;
        Db::execute(
            "INSERT INTO users (id, email, password_hash, full_name, account_status, is_active)
             VALUES (?, ?, ?, 'CI Lockout User', 'VERIFIED', 1)",
            [$lockUserId, $lockEmail, SecurityMiddleware::hashPassword($password)]
        );
        $failStatuses = [];
        for ($i = 0; $i < 5; $i++) {
            [$failSt] = httpJson('POST', "{$base}/api/v1/auth/login", [
                'email' => $lockEmail,
                'password' => 'WrongPassword123!',
            ]);
            $failStatuses[] = $failSt;
        }
        check(
            'five failed logins return 401 before lockout',
            $failStatuses === [401, 401, 401, 401, 401],
            'statuses=' . implode(',', $failStatuses)
        );
        [$lockSt, $lockBody, , $lockHeaders] = httpJson('POST', "{$base}/api/v1/auth/login", [
            'email' => $lockEmail,
            'password' => $password,
        ]);
        $retryAfter = (int) ($lockHeaders['retry-after'] ?? 0);
        $retryBody = (int) ($lockBody['data']['retryAfterSeconds'] ?? 0);
        check(
            'sixth attempt is blocked with Retry-After even with correct password',
            $lockSt === 429 && ($lockBody['error']['code'] ?? '') === 'ACCOUNT_LOCKED' && $retryAfter > 0 && $retryBody > 0,
            "status={$lockSt}, retryAfter={$retryAfter}"
        );

        // 7. Profile update workflow + IDOR/role boundaries
        [$st, $profileGet] = httpJson('GET', "{$base}/api/v1/auth/me/profile-update-request", null, $tokenA);
        check(
            'student can read own editable profile',
            $st === 200 && ($profileGet['data']['roleType'] ?? '') === 'STUDENT',
            "status={$st}"
        );

        [$st, $submitRes] = httpJson('POST', "{$base}/api/v1/auth/me/profile-update-request", [
            'address' => 'CI Auth Street 42',
            'reason' => 'Integration test address update',
        ], $tokenA);
        $requestId = (string) ($submitRes['data']['request']['id'] ?? '');
        check(
            'student submits profile update request',
            $st === 200 && $requestId !== '' && ($submitRes['data']['updatedExisting'] ?? null) === false,
            "status={$st}"
        );
        $liveAddress = Db::queryOne('SELECT address FROM users WHERE id = ?', [$studentA['id']])['address'] ?? null;
        check('profile request does not mutate live profile before approval', $liveAddress === null);

        // Student B logs in for IDOR checks
        [$st, $loginB] = httpJson('POST', "{$base}/api/v1/auth/login", [
            'email' => $studentB['email'],
            'password' => $studentB['password'],
        ]);
        $tokenB = (string) ($loginB['data']['accessToken'] ?? '');
        check('second student login succeeds', $st === 200 && $tokenB !== '', "status={$st}");

        [$st] = httpJson('DELETE', "{$base}/api/v1/auth/me/profile-update-request/{$requestId}", null, $tokenB);
        check('student B cannot cancel student A profile request (IDOR)', $st === 404, "status={$st}");
        [$st] = httpJson('POST', "{$base}/api/v1/admin/profile-update-requests/{$requestId}/approve", [], $tokenB);
        check('student B cannot approve profile request (role boundary)', $st === 403, "status={$st}");
        [$st] = httpJson('GET', "{$base}/api/v1/admin/profile-update-requests", null, $tokenB);
        check('student B cannot list admin profile requests', $st === 403, "status={$st}");

        [$st, $adminList] = httpJson('GET', "{$base}/api/v1/admin/profile-update-requests?status=PENDING", null, $adminToken);
        $foundPending = false;
        foreach (($adminList['data']['items'] ?? []) as $item) {
            if (($item['id'] ?? '') === $requestId) {
                $foundPending = (($item['user']['id'] ?? '') === $studentA['id']);
                break;
            }
        }
        check('admin sees pending profile request with user metadata', $st === 200 && $foundPending, "status={$st}");

        [$st] = httpJson('POST', "{$base}/api/v1/admin/profile-update-requests/{$requestId}/approve", [
            'reviewNotes' => 'Approved by CI integration test',
        ], $adminToken);
        check('admin approves profile update request', $st === 200, "status={$st}");
        $approvedAddress = Db::queryOne('SELECT address FROM users WHERE id = ?', [$studentA['id']])['address'] ?? null;
        check('approved profile change is applied to live user', $approvedAddress === 'CI Auth Street 42');
        [$st] = httpJson('POST', "{$base}/api/v1/admin/profile-update-requests/{$requestId}/approve", [], $adminToken);
        check('already-reviewed profile request cannot be approved twice', $st === 409, "status={$st}");

        [$st, $submitRes2] = httpJson('POST', "{$base}/api/v1/auth/me/profile-update-request", [
            'bio' => 'CI test bio change',
        ], $tokenA);
        $requestId2 = (string) ($submitRes2['data']['request']['id'] ?? '');
        check('student submits second profile request', $st === 200 && $requestId2 !== '', "status={$st}");
        [$st] = httpJson('POST', "{$base}/api/v1/admin/profile-update-requests/{$requestId2}/reject", [
            'reviewNotes' => 'Rejected by CI integration test',
        ], $adminToken);
        check('admin rejects profile update request', $st === 200, "status={$st}");
        $bioAfterReject = Db::queryOne('SELECT bio FROM users WHERE id = ?', [$studentA['id']])['bio'] ?? null;
        check('rejected profile change does not mutate live user', $bioAfterReject === null);

        // 8. Session ownership: B deleting A's session must not revoke it; revoke-all kicks B out
        [$st, $sessionsA] = httpJson('GET', "{$base}/api/v1/auth/sessions", null, $tokenA);
        $sessionAId = (string) ($sessionsA['data']['sessions'][0]['id'] ?? '');
        check('student A can list own active sessions', $st === 200 && $sessionAId !== '', "status={$st}");
        if ($sessionAId !== '') {
            [$st] = httpJson('DELETE', "{$base}/api/v1/auth/sessions/{$sessionAId}", null, $tokenB);
            $rowA = Db::queryOne('SELECT revoked_at FROM refresh_sessions WHERE id = ?', [$sessionAId]);
            check(
                'student B cannot revoke student A session (IDOR)',
                $st === 200 && ($rowA['revoked_at'] ?? null) === null,
                "status={$st}"
            );
        }
        [$st] = httpJson('POST', "{$base}/api/v1/auth/sessions/revoke-all", [], $tokenB);
        check('student B revoke-all succeeds', $st === 200, "status={$st}");
        [$st] = httpJson('GET', "{$base}/api/v1/auth/me", null, $tokenB);
        check('revoke-all invalidates existing access token', $st === 401, "status={$st}");
    } else {
        check('seed academic hierarchy present for auth integration tests', false, 'missing seeded program/dept/section/role');
    }
} catch (Throwable $e) {
    check('auth/security integration harness completed', false, $e->getMessage());
} finally {
    if ($testUserIds !== []) {
        $in = sqlPlaceholders($testUserIds);
        try {
            Db::execute("DELETE FROM audit_logs WHERE actor_user_id IN ({$in})", $testUserIds);
        } catch (Throwable) {
        }
        try {
            Db::execute("DELETE FROM profile_update_requests WHERE user_id IN ({$in})", $testUserIds);
        } catch (Throwable) {
        }
        Db::execute("DELETE FROM users WHERE id IN ({$in})", $testUserIds);
    }
    if ($testEmails !== []) {
        $in = sqlPlaceholders($testEmails);
        Db::execute("DELETE FROM login_attempts WHERE email IN ({$in})", $testEmails);
        foreach ($testEmails as $email) {
            // Lockout is keyed by account+IP; CI requests come from 127.0.0.1.
            Cache::delete('lockout:' . hash('sha256', strtolower($email) . '|127.0.0.1'));
            Cache::delete('lockout-alert:' . hash('sha256', strtolower($email)));
        }
    }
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

echo "\n{$passed} passed, {$failed} failed\n";
exit($failed === 0 ? 0 : 1);
