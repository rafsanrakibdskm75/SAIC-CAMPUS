<?php
declare(strict_types=1);

namespace SaicCampus\Middleware;

use SaicCampus\Core\Cache;
use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use SaicCampus\Core\Jwt;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Services\StorageService;
use Throwable;

final class AuthMiddleware
{
    public const WEB_SESSION_COOKIE = 'saic_web_token';
    public const WEB_REFRESH_COOKIE = 'saic_refresh_token';
    public const CSRF_COOKIE = 'saic_csrf';

    public static function accessSecret(): string
    {
        // Fail closed. A missing .env must never sign tokens with a
        // secret that ships in this public repository.
        return Env::requireSecret('JWT_ACCESS_SECRET');
    }

    /** @param array<string, mixed> $user */
    public static function signAccessToken(array $user): string
    {
        $tv = $user['token_version'] ?? $user['tokenVersion'] ?? 1;
        return Jwt::sign(
            ['sub' => (string) $user['id'], 'tv' => (int) $tv],
            self::accessSecret(),
            Env::str('JWT_ACCESS_TTL', '15m')
        );
    }

    /**
     * Web session cookies. Access + refresh tokens are HttpOnly so page
     * scripts (and any XSS) cannot read them; the CSRF cookie is readable
     * on purpose for the double-submit check on cookie-authenticated
     * mutating requests. Mobile clients keep using Bearer tokens.
     */
    public static function setWebSessionCookie(string $accessToken, ?string $refreshToken = null, ?int $refreshDays = null): void
    {
        $secure = Env::isProd() ? '; Secure' : '';
        $accessMaxAge = Jwt::parseTtlSeconds(Env::str('JWT_ACCESS_TTL', '15m'));
        Response::setHeader(
            'Set-Cookie',
            self::WEB_SESSION_COOKIE . '=' . rawurlencode($accessToken)
                . "; Path=/; HttpOnly; SameSite=Lax; Max-Age={$accessMaxAge}{$secure}",
            false
        );
        if ($refreshToken !== null && $refreshToken !== '') {
            $days = $refreshDays ?? Env::int('JWT_REFRESH_TTL_DAYS', 14);
            $maxAge = max(1, $days) * 86400;
            Response::setHeader(
                'Set-Cookie',
                self::WEB_REFRESH_COOKIE . '=' . rawurlencode($refreshToken)
                    . "; Path=/; HttpOnly; SameSite=Lax; Max-Age={$maxAge}{$secure}",
                false
            );
        }
        self::issueCsrfCookie();
    }

    public static function issueCsrfCookie(): void
    {
        $secure = Env::isProd() ? '; Secure' : '';
        Response::setHeader(
            'Set-Cookie',
            self::CSRF_COOKIE . '=' . bin2hex(random_bytes(32))
                . "; Path=/; SameSite=Lax; Max-Age=86400{$secure}",
            false
        );
    }

    public static function clearWebSessionCookie(): void
    {
        $secure = Env::isProd() ? '; Secure' : '';
        Response::setHeader('Set-Cookie', self::WEB_SESSION_COOKIE . "=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0{$secure}", false);
        Response::setHeader('Set-Cookie', self::WEB_REFRESH_COOKIE . "=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0{$secure}", false);
        // Also clear legacy scoped refresh cookie if still present in browser
        Response::setHeader('Set-Cookie', self::WEB_REFRESH_COOKIE . "=; Path=/api/v1/auth; HttpOnly; SameSite=Lax; Max-Age=0{$secure}", false);
        Response::setHeader('Set-Cookie', self::CSRF_COOKIE . "=; Path=/; SameSite=Lax; Max-Age=0{$secure}", false);
    }

    public static function csrfTokenMatches(Request $req): bool
    {
        $cookie = (string) ($req->cookies[self::CSRF_COOKIE] ?? '');
        $header = trim($req->header('x-csrf-token'));
        return $cookie !== '' && $header !== '' && hash_equals($cookie, $header);
    }

    /**
     * Issue an access/refresh pair and persist the refresh session.
     *
     * @param array<string, mixed> $user
     * @return array{accessToken:string,refreshToken:string,expiresInSeconds:int}
     */
    public static function issueTokenPair(array $user, Request $req, ?string $familyId = null, ?int $ttlDays = null): array
    {
        $accessToken = self::signAccessToken($user);
        $rawRefresh = Jwt::base64UrlEncode(random_bytes(48));
        $days = $ttlDays ?? Env::int('JWT_REFRESH_TTL_DAYS', 14);
        Db::execute(
            'INSERT INTO refresh_sessions (id, user_id, family_id, token_hash, user_agent, ip_address, expires_at)
             VALUES (?, ?, ?, ?, ?, ?, ?)',
            [
                Db::uuid(),
                $user['id'],
                $familyId ?? Db::uuid(),
                hash('sha256', $rawRefresh),
                substr($req->header('user-agent'), 0, 250),
                substr($req->ip, 0, 60),
                gmdate('Y-m-d H:i:s.000', time() + $days * 86400),
            ]
        );
        return [
            'accessToken' => $accessToken,
            'refreshToken' => $rawRefresh,
            'expiresInSeconds' => Jwt::parseTtlSeconds(Env::str('JWT_ACCESS_TTL', '15m')),
        ];
    }

    /**
     * Rotate a refresh token. Reuse of a revoked/expired token revokes the
     * whole family. Returns tokens + the raw user row, or null.
     *
     * @return array{tokens:array<string, mixed>,user:array<string, mixed>}|null
     */
    public static function rotateRefreshSession(string $rawRefresh, Request $req): ?array
    {
        $trimmed = trim($rawRefresh);
        if ($trimmed === '') {
            return null;
        }
        $hash = hash('sha256', $trimmed);
        $result = Db::withTransaction(static function () use ($hash, $req): ?array {
            $session = Db::queryOne('SELECT * FROM refresh_sessions WHERE token_hash = ? FOR UPDATE', [$hash]);
            if (!$session) {
                return null;
            }
            $expired = strtotime((string) $session['expires_at'] . ' UTC') < time();
            if (!empty($session['revoked_at']) || $expired) {
                Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE family_id = ? AND revoked_at IS NULL', [$session['family_id']]);
                return null;
            }
            $user = Db::queryOne('SELECT id, token_version, is_active, account_status FROM users WHERE id = ?', [$session['user_id']]);
            if (!$user || empty($user['is_active']) || $user['account_status'] === 'SUSPENDED' || $user['account_status'] === 'DEACTIVATED') {
                return null;
            }
            Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE id = ?', [$session['id']]);
            $tokens = self::issueTokenPair($user, $req, (string) $session['family_id']);
            return ['tokens' => $tokens, 'user' => $user];
        });
        if ($result === null) {
            return null;
        }
        self::setWebSessionCookie($result['tokens']['accessToken'], $result['tokens']['refreshToken']);
        return $result;
    }

    /**
     * Silent web refresh for page gates when the access cookie expired.
     *
     * @return array<string, mixed>|null
     */
    public static function resolveWebUserWithRefresh(Request $req): ?array
    {
        $user = self::resolveWebUser($req);
        if ($user) {
            return $user;
        }
        $rawRefresh = (string) ($req->cookies[self::WEB_REFRESH_COOKIE] ?? '');
        if ($rawRefresh === '') {
            return null;
        }
        try {
            $rotated = self::rotateRefreshSession($rawRefresh, $req);
        } catch (Throwable) {
            return null;
        }
        if (!$rotated) {
            return null;
        }
        return self::loadAuthUser((string) $rotated['user']['id'], (int) $rotated['user']['token_version']);
    }

    /** @return array<string, mixed>|null */
    public static function resolveWebUser(Request $req): ?array
    {
        $token = $req->cookies[self::WEB_SESSION_COOKIE] ?? null;
        if (!is_string($token) || $token === '') {
            return null;
        }
        try {
            $payload = Jwt::verify($token, self::accessSecret());
            $user = self::loadAuthUser((string) ($payload['sub'] ?? ''), (int) ($payload['tv'] ?? 0));
            if (!$user || !empty($user['revoked'])) {
                return null;
            }
            if (($user['accountStatus'] ?? '') === 'SUSPENDED' || ($user['accountStatus'] ?? '') === 'DEACTIVATED') {
                return null;
            }
            return $user;
        } catch (Throwable) {
            return null;
        }
    }

    /** @return array<string, mixed>|null */
    public static function resolveAnyUser(Request $req): ?array
    {
        if (is_array($req->user)) {
            return $req->user;
        }
        $authHeader = $req->header('authorization');
        $bearer = str_starts_with($authHeader, 'Bearer ') ? trim(substr($authHeader, 7)) : '';
        if ($bearer !== '') {
            try {
                $payload = Jwt::verify($bearer, self::accessSecret());
                $user = self::loadAuthUser((string) ($payload['sub'] ?? ''), (int) ($payload['tv'] ?? 0));
                if ($user && empty($user['revoked']) && ($user['accountStatus'] ?? '') !== 'SUSPENDED' && ($user['accountStatus'] ?? '') !== 'DEACTIVATED') {
                    return $user;
                }
            } catch (Throwable) {
            }
        }
        return self::resolveWebUser($req);
    }

    /** @param array<string, mixed>|null $user */
    public static function isAdminOrHigher(?array $user): bool
    {
        if (!is_array($user)) {
            return false;
        }
        $roles = is_array($user['roles'] ?? null) ? $user['roles'] : [];
        return in_array('SUPER_ADMIN', $roles, true) || in_array('ADMIN', $roles, true);
    }

    public static function requireWebAuth(): callable
    {
        return static function (Request $req): void {
            $user = self::resolveWebUserWithRefresh($req);
            if (!$user) {
                self::clearWebSessionCookie();
                $nextUrl = rawurlencode($req->originalUrl ?: '/portal');
                Response::redirect("/login?next={$nextUrl}", 302);
            }
            $req->user = $user;
        };
    }

    public static function requireWebAdmin(): callable
    {
        return static function (Request $req): void {
            $user = self::resolveWebUserWithRefresh($req);
            if (!$user) {
                self::clearWebSessionCookie();
                $nextUrl = rawurlencode($req->originalUrl ?: '/admin');
                Response::redirect("/login?next={$nextUrl}", 302);
            }
            $roles = $user['roles'] ?? [];
            $isAdmin = in_array('SUPER_ADMIN', $roles, true) || in_array('ADMIN', $roles, true);
            if (!$isAdmin) {
                Response::redirect('/portal', 302);
            }
            $req->user = $user;
        };
    }

    public static function redirectIfAuthenticated(): callable
    {
        return static function (Request $req): void {
            $user = self::resolveWebUserWithRefresh($req);
            if ($user) {
                $roles = $user['roles'] ?? [];
                $isAdmin = in_array('SUPER_ADMIN', $roles, true) || in_array('ADMIN', $roles, true);
                Response::redirect($isAdmin ? '/admin' : '/portal', 302);
            }
        };
    }

    /** @return array<string, mixed>|null */
    public static function loadAuthUser(string $userId, int $tokenVersion): ?array
    {
        $cacheKey = "auth:user:{$userId}:v{$tokenVersion}";
        $cached = Cache::get($cacheKey);
        if (is_array($cached)) {
            return $cached;
        }

        try {
            $user = Db::queryOne(
                'SELECT id, email, phone, full_name, avatar_storage_key, address, bio, date_of_birth,
                        blood_group, id_card_locked, id_card_generated_at, account_status, token_version, is_active
                 FROM users WHERE id = ?',
                [$userId]
            );
        } catch (Throwable) {
            $user = Db::queryOne(
                'SELECT id, email, phone, full_name, account_status, token_version, is_active
                 FROM users WHERE id = ?',
                [$userId]
            );
        }

        if (!$user || empty($user['is_active'])) {
            return null;
        }
        if ((int) $user['token_version'] !== $tokenVersion) {
            return ['revoked' => true];
        }

        $roleRows = Db::query(
            'SELECT r.code FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = ?',
            [$userId]
        );
        $permRows = Db::query(
            'SELECT DISTINCT p.code FROM permissions p
             LEFT JOIN role_permissions rp ON rp.permission_id = p.id
             LEFT JOIN user_roles ur ON ur.role_id = rp.role_id AND ur.user_id = ?
             LEFT JOIN user_permissions up ON up.permission_id = p.id AND up.user_id = ?
             WHERE ur.user_id IS NOT NULL OR up.user_id IS NOT NULL',
            [$userId, $userId]
        );

        $roles = array_map(static fn(array $r) => (string) $r['code'], $roleRows);
        $perms = array_map(static fn(array $p) => (string) $p['code'], $permRows);
        sort($perms);

        $teacherMeta = null;
        if (in_array('TEACHER', $roles, true)) {
            try {
                $teacherMeta = Db::queryOne(
                    'SELECT tp.id, tp.employee_code, tp.designation, tp.is_guide_teacher, tp.guide_section_id,
                            d.code AS department_code, d.name AS department_name, br.name AS branch_name
                     FROM teacher_profiles tp
                     JOIN departments d ON d.id = tp.department_id
                     LEFT JOIN branches br ON br.id = tp.branch_id
                     WHERE tp.user_id = ? LIMIT 1',
                    [$userId]
                );
            } catch (Throwable) {
                $teacherMeta = null;
            }
        }

        $studentMeta = null;
        if (in_array('STUDENT', $roles, true)) {
            try {
                $studentMeta = Db::queryOne(
                    'SELECT sp.id, sp.student_id_number, sp.verified_student_id_number,
                            d.code AS department_code, d.name AS department_name,
                            ses.code AS session_code, ses.name AS session_name,
                            b.code AS batch_code, sec.code AS section_code, br.name AS branch_name
                     FROM student_profiles sp
                     JOIN departments d ON d.id = sp.department_id
                     JOIN academic_sessions ses ON ses.id = sp.session_id
                     JOIN batches b ON b.id = sp.batch_id
                     JOIN sections sec ON sec.id = sp.section_id
                     LEFT JOIN branches br ON br.id = sp.branch_id
                     WHERE sp.user_id = ? LIMIT 1',
                    [$userId]
                );
            } catch (Throwable) {
                $studentMeta = null;
            }
        }

        $avatarKey = $user['avatar_storage_key'] ?? null;
        $dob = $user['date_of_birth'] ?? null;
        $studentIdNum = ($studentMeta['student_id_number'] ?? null) ?: ($studentMeta['verified_student_id_number'] ?? null);
        $empCode = $teacherMeta['employee_code'] ?? null;

        $authUser = [
            'id' => (string) $user['id'],
            'email' => (string) $user['email'],
            'phone' => $user['phone'] ?? null,
            'fullName' => (string) $user['full_name'],
            'avatarUrl' => $avatarKey ? StorageService::createSignedDownloadUrl((string) $avatarKey) : null,
            'address' => $user['address'] ?? null,
            'bio' => $user['bio'] ?? null,
            'dateOfBirth' => $dob ? substr((string) $dob, 0, 10) : null,
            'bloodGroup' => $user['blood_group'] ?? null,
            'idCardLocked' => (bool) ($user['id_card_locked'] ?? false),
            'idCardGeneratedAt' => $user['id_card_generated_at'] ?? null,
            'accountStatus' => (string) $user['account_status'],
            'tokenVersion' => (int) $user['token_version'],
            'roles' => $roles,
            'permissions' => $perms,
            'isGuideTeacher' => (bool) ($teacherMeta['is_guide_teacher'] ?? false),
            'guideSectionId' => $teacherMeta['guide_section_id'] ?? null,
            'studentIdNumber' => $studentIdNum,
            'employeeCode' => $empCode,
            'uniqueId' => $studentIdNum ?: $empCode,
            'departmentCode' => ($studentMeta['department_code'] ?? null) ?: ($teacherMeta['department_code'] ?? null),
            'departmentName' => ($studentMeta['department_name'] ?? null) ?: ($teacherMeta['department_name'] ?? null),
            'sessionCode' => $studentMeta['session_code'] ?? null,
            'sessionName' => $studentMeta['session_name'] ?? null,
            'batchCode' => $studentMeta['batch_code'] ?? null,
            'sectionCode' => $studentMeta['section_code'] ?? null,
            'branchName' => ($studentMeta['branch_name'] ?? null) ?: ($teacherMeta['branch_name'] ?? null) ?: 'Mirpur-14',
            'designation' => $teacherMeta['designation'] ?? null,
        ];

        Cache::set($cacheKey, $authUser, 15_000);
        return $authUser;
    }

    public static function invalidateUserAuthCache(string $userId): void
    {
        Cache::deleteByPrefix("auth:user:{$userId}:");
    }

    public static function requireAuth(): callable
    {
        return static function (Request $req): void {
            $header = $req->header('authorization');
            $isBearer = str_starts_with($header, 'Bearer ');
            $token = $isBearer ? trim(substr($header, 7)) : trim((string) ($req->cookies[self::WEB_SESSION_COOKIE] ?? ''));
            if ($token === '') {
                Response::fail(401, 'UNAUTHORIZED', 'Authentication is required');
            }
            // Cookie-authenticated mutations need the CSRF double-submit
            // header. Bearer requests are not ambient credentials, so
            // they do not need it.
            if (!$isBearer && in_array($req->method, ['POST', 'PUT', 'PATCH', 'DELETE'], true)
                && !self::csrfTokenMatches($req)) {
                Response::fail(403, 'CSRF_TOKEN_INVALID', 'Missing or invalid CSRF token');
            }
            try {
                $payload = Jwt::verify($token, self::accessSecret());
                $user = self::loadAuthUser((string) ($payload['sub'] ?? ''), (int) ($payload['tv'] ?? 0));
                if (!$user) {
                    Response::fail(401, 'UNAUTHORIZED', 'User account is inactive or no longer exists');
                }
                if (!empty($user['revoked'])) {
                    Response::fail(401, 'TOKEN_REVOKED', 'Session invalidated; please sign in again');
                }
                if (($user['accountStatus'] ?? '') === 'SUSPENDED' || ($user['accountStatus'] ?? '') === 'DEACTIVATED') {
                    Response::fail(
                        403,
                        'ACCOUNT_DISABLED',
                        "Account status {$user['accountStatus']} cannot access the platform"
                    );
                }
                $req->user = $user;
                // Sessions from before the CSRF cookie existed get one
                // issued on their next authenticated request.
                if (!$isBearer && trim((string) ($req->cookies[self::CSRF_COOKIE] ?? '')) === '') {
                    self::issueCsrfCookie();
                }
            } catch (Throwable $e) {
                // A missing/weak JWT secret is a server misconfiguration,
                // not a bad token. Surface it as 500 so it gets fixed.
                if (str_contains($e->getMessage(), 'JWT_ACCESS_SECRET')) {
                    throw $e;
                }
                Response::fail(401, 'UNAUTHORIZED', 'Invalid or expired access token');
            }
        };
    }

    public static function requirePermissions(string ...$required): callable
    {
        return static function (Request $req) use ($required): void {
            $user = $req->user;
            if (!$user) {
                Response::fail(401, 'UNAUTHORIZED', 'Authentication required');
            }
            if (in_array('SUPER_ADMIN', $user['roles'] ?? [], true)) {
                return;
            }
            $perms = $user['permissions'] ?? [];
            foreach ($required as $perm) {
                if (!in_array($perm, $perms, true)) {
                    Response::fail(403, 'FORBIDDEN', 'Insufficient permissions for this action');
                }
            }
        };
    }

    public static function requireVerifiedStudent(): callable
    {
        return static function (Request $req): void {
            $user = $req->user;
            if (!$user) {
                Response::fail(401, 'UNAUTHORIZED', 'Authentication required');
            }
            if (($user['accountStatus'] ?? '') !== 'VERIFIED') {
                Response::fail(403, 'STUDENT_NOT_VERIFIED', 'Your student account must be verified first');
            }
        };
    }

    public static function requireSuperAdmin(): callable
    {
        return static function (Request $req): void {
            $user = $req->user;
            if (!$user) {
                Response::fail(401, 'UNAUTHORIZED', 'Authentication required');
            }
            if (!in_array('SUPER_ADMIN', $user['roles'] ?? [], true)) {
                Response::fail(403, 'FORBIDDEN', 'Only Super Admin can change system settings');
            }
        };
    }

    public static function requireAdminOrSuperAdmin(): callable
    {
        return static function (Request $req): void {
            $user = $req->user;
            if (!$user) {
                Response::fail(401, 'UNAUTHORIZED', 'Authentication required');
            }
            $roles = $user['roles'] ?? [];
            if (!in_array('SUPER_ADMIN', $roles, true) && !in_array('ADMIN', $roles, true)) {
                Response::fail(403, 'FORBIDDEN', 'Administrator access is required');
            }
        };
    }

    public static function requireTeacherOrAdmin(): callable
    {
        return static function (Request $req): void {
            $user = $req->user;
            if (!$user) {
                Response::fail(401, 'UNAUTHORIZED', 'Authentication required');
            }
            $roles = $user['roles'] ?? [];
            $isAdmin = in_array('SUPER_ADMIN', $roles, true) || in_array('ADMIN', $roles, true);
            $isVerifiedTeacher = in_array('TEACHER', $roles, true) && ($user['accountStatus'] ?? '') === 'VERIFIED';
            if (!$isAdmin && !$isVerifiedTeacher) {
                Response::fail(403, 'FORBIDDEN', 'Only verified Teachers or Administrators can perform this action');
            }
        };
    }

    public static function requireStudentProvisionAccess(): callable
    {
        return static function (Request $req): void {
            $user = $req->user;
            if (!$user) {
                Response::fail(401, 'UNAUTHORIZED', 'Authentication required');
            }
            $roles = $user['roles'] ?? [];
            $perms = $user['permissions'] ?? [];
            $isAdmin = in_array('SUPER_ADMIN', $roles, true)
                || in_array('ADMIN', $roles, true)
                || in_array('STUDENT_MANAGE', $perms, true);
            $isGuideTeacher = in_array('TEACHER', $roles, true)
                && ($user['accountStatus'] ?? '') === 'VERIFIED'
                && !empty($user['isGuideTeacher']);

            if (!$isAdmin && !$isGuideTeacher) {
                Response::fail(
                    403,
                    'FORBIDDEN',
                    'Only administrators or designated Guide Teachers can create or pre-register students'
                );
            }
        };
    }
}
