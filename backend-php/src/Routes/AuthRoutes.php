<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use SaicCampus\Core\Jwt;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Core\Validator;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Middleware\SecurityMiddleware;
use SaicCampus\Services\AuditService;
use SaicCampus\Services\MailTemplatesService;
use SaicCampus\Core\SecretBox;
use SaicCampus\Services\IdCardPdfService;
use SaicCampus\Services\StorageService;
use SaicCampus\Services\TotpService;
use Throwable;

final class AuthRoutes
{
    private const VALID_BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

    private const BIO_COOKIE = 'saic_bio_token';
    // Precomputed bcrypt hash used only to spend the same time on unknown
    // accounts as on a wrong password, so login timing does not reveal
    // whether an email is registered.
    // nosemgrep: generic.secrets.security.detected-bcrypt-hash.detected-bcrypt-hash -- non-credential timing hash
    private const DUMMY_PASSWORD_HASH = '$2y$12$US7JxPESY8D4E1PqmE5DHupj7iIZBO3upuNpgs1L13EksAVyvXEX.';

    private static function recordLoginAttempt(string $email, Request $req, bool $success): void
    {
        try {
            Db::execute(
                'INSERT INTO login_attempts (id, email, ip_address, success) VALUES (?, ?, ?, ?)',
                [Db::uuid(), $email, $req->ip, $success ? 1 : 0]
            );
        } catch (Throwable) {
            // Logging must never break login (e.g. migration not run yet).
        }
    }

    private static function setBiometricCookie(string $rawToken): void
    {
        $secure = Env::isProd() ? '; Secure' : '';
        header('Set-Cookie: ' . self::BIO_COOKIE . '=' . rawurlencode($rawToken)
            . '; Max-Age=' . (180 * 24 * 3600) . '; Path=/api/v1/auth; HttpOnly; SameSite=Lax' . $secure, false);
    }

    private static function clearBiometricCookie(): void
    {
        $secure = Env::isProd() ? '; Secure' : '';
        header('Set-Cookie: ' . self::BIO_COOKIE . '=; Max-Age=0; Path=/api/v1/auth; HttpOnly; SameSite=Lax' . $secure, false);
    }

    private static function hashToken(string $raw): string
    {
        return hash('sha256', $raw);
    }

    private static function generateSixDigitCode(): string
    {
        return (string) random_int(100000, 999999);
    }

    private static function hashCode(string $code): string
    {
        $normalized = preg_replace('/\s+/', '', trim($code)) ?? '';
        return hash('sha256', $normalized);
    }

    public static function maskPhone(string $phone): string
    {
        $digits = preg_replace('/\D+/', '', $phone) ?? '';
        if (strlen($digits) < 7) {
            return $digits === '' ? '' : '***';
        }
        return substr($digits, 0, 2) . '*****' . substr($digits, -3);
    }

    /**
     * @param array<string, mixed> $user
     * @return array{accessToken:string,refreshToken:string,expiresInSeconds:int}
     */
    private static function issueTokenPair(array $user, Request $req, ?string $familyId = null, ?int $ttlDays = null): array
    {
        return AuthMiddleware::issueTokenPair($user, $req, $familyId, $ttlDays);
    }

    public static function register(Router $router): void
    {
        $uploadCollegeId = StorageService::uploadSingle('collegeIdImage', 'college-ids', 5 * 1024 * 1024);
        $uploadAvatar = StorageService::uploadSingle('avatar', 'avatars', 5 * 1024 * 1024);

        // ───────────────────── LOGIN ─────────────────────
        $router->post(
            '/api/v1/auth/login',
            SecurityMiddleware::authLoginLimiter(),
            static function (Request $req): void {
                $identifierRaw = trim((string) ($req->body['identifier'] ?? $req->body['email'] ?? ''));
                $password = (string) ($req->body['password'] ?? '');
                // Opt-in persistent sessions: default is a short 1-day refresh.
                $rememberMe = array_key_exists('rememberMe', $req->body) ? (bool) $req->body['rememberMe'] : false;

                if (strlen($identifierRaw) < 2 || strlen($password) < 6) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Email, phone number, or Student ID and password are required');
                }

                $identifierKey = strtolower($identifierRaw);
                SecurityMiddleware::enforceLoginAccountLimit($req, $identifierKey);
                $lockRetry = SecurityMiddleware::accountLockoutRetryAfter($identifierKey, $req->ip);
                if ($lockRetry > 0) {
                    Response::setHeader('Retry-After', (string) $lockRetry);
                    Response::fail(
                        429,
                        'ACCOUNT_LOCKED',
                        'Too many failed login attempts. Please wait ' . max(1, (int) ceil($lockRetry / 60)) . ' minute(s) and try again.',
                        ['retryAfterSeconds' => $lockRetry]
                    );
                }

                // Resolve user by Email, Phone Number, or Student ID Number
                $user = null;
                if (Validator::isEmail($identifierRaw)) {
                    $user = Db::queryOne(
                        'SELECT id, email, full_name, password_hash, account_status, token_version, is_active FROM users WHERE email = ?',
                        [$identifierKey]
                    );
                } else {
                    $digitsOnly = preg_replace('/\D+/', '', $identifierRaw) ?? '';
                    $user = Db::queryOne(
                        'SELECT u.id, u.email, u.full_name, u.password_hash, u.account_status, u.token_version, u.is_active
                         FROM users u
                         LEFT JOIN student_profiles sp ON sp.user_id = u.id
                         WHERE sp.student_id_number = ?
                            OR sp.verified_student_id_number = ?
                            OR u.phone = ?
                            OR (? <> "" AND REPLACE(REPLACE(REPLACE(COALESCE(u.phone, ""), " ", ""), "-", ""), "+", "") = ?)
                         LIMIT 1',
                        [$identifierRaw, $identifierRaw, $identifierRaw, $digitsOnly, $digitsOnly]
                    );
                }
                $email = $user ? strtolower((string) $user['email']) : $identifierKey;
                if (!$user || empty($user['is_active'])) {
                    // Spend the same bcrypt time as a real hash check so timing
                    // does not reveal whether the account exists.
                    $timingOnly = password_verify($password, self::DUMMY_PASSWORD_HASH);
                    unset($timingOnly);
                    SecurityMiddleware::recordFailedLogin($identifierKey, $req->ip);
                    self::recordLoginAttempt($email, $req, false);
                    Response::fail(401, 'INVALID_CREDENTIALS', 'Invalid credentials or password');
                }
                if (!password_verify($password, (string) $user['password_hash'])) {
                    self::recordLoginAttempt($email, $req, false);
                    $lockState = SecurityMiddleware::recordFailedLogin($identifierKey, $req->ip);
                    if ($lockState['justLocked'] && SecurityMiddleware::claimLockoutAlert($email)) {
                        MailTemplatesService::sendAccountLockoutAlert((string) $user['email'], (string) $user['full_name'], $req->ip);
                    }
                    Response::fail(401, 'INVALID_CREDENTIALS', 'Invalid credentials or password');
                }

                // Transparently upgrade legacy bcrypt cost-10 hashes on login.
                if (SecurityMiddleware::passwordNeedsRehash((string) $user['password_hash'])) {
                    Db::execute(
                        'UPDATE users SET password_hash = ? WHERE id = ?',
                        [SecurityMiddleware::hashPassword($password), $user['id']]
                    );
                }

                try {
                    $mfa = Db::queryOne('SELECT secret_enc, enabled FROM user_mfa WHERE user_id = ?', [$user['id']]);
                } catch (Throwable) {
                    $mfa = null;
                }
                if ($mfa && !empty($mfa['enabled'])) {
                    $totpCode = (string) ($req->body['totpCode'] ?? '');
                    if ($totpCode === '') {
                        Response::fail(401, 'MFA_REQUIRED', 'Enter the 6-digit code from your authenticator app');
                    }
                    $secret = SecretBox::decrypt((string) $mfa['secret_enc'], Env::requireSecret('JWT_ACCESS_SECRET'));
                    if (!TotpService::verify($secret, $totpCode)) {
                        self::recordLoginAttempt($email, $req, false);
                        SecurityMiddleware::recordFailedLogin($identifierKey, $req->ip);
                        Response::fail(401, 'MFA_INVALID', 'That authenticator code is not correct');
                    }
                }

                SecurityMiddleware::clearFailedLogins($identifierKey, $req->ip);
                if ($user['account_status'] === 'SUSPENDED' || $user['account_status'] === 'DEACTIVATED') {
                    Response::fail(403, 'ACCOUNT_DISABLED', "Account is {$user['account_status']}");
                }

                $authUser = AuthMiddleware::loadAuthUser((string) $user['id'], (int) $user['token_version']);
                try {
                    $ps = AdminRoutes::loadPlatformSettings();
                    if (
                        strtolower((string) ($ps['maintenance_mode'] ?? 'false')) === 'true' &&
                        !AuthMiddleware::isAdminOrHigher($authUser)
                    ) {
                        $mMsg = (string) ($ps['maintenance_message'] ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.');
                        Response::fail(503, 'MAINTENANCE_MODE', $mMsg);
                    }
                } catch (Throwable) {
                }
                Db::execute('UPDATE users SET last_login_at = NOW(3) WHERE id = ?', [$user['id']]);
                self::recordLoginAttempt($email, $req, true);
                $refreshDays = $rememberMe ? max(Env::int('JWT_REFRESH_TTL_DAYS', 14), 30) : 1;
                $tokens = self::issueTokenPair($user, $req, Db::uuid(), $refreshDays);
                AuthMiddleware::setWebSessionCookie($tokens['accessToken'], $tokens['refreshToken']);

                Response::ok(array_merge($tokens, ['user' => $authUser, 'rememberMe' => $rememberMe]));
            }
        );

        // ───────────────────── MFA (TOTP, opt-in) ─────────────────────
        $router->get('/api/v1/auth/mfa/status', AuthMiddleware::requireAuth(), static function (Request $req): void {
            try {
                $row = Db::queryOne('SELECT enabled FROM user_mfa WHERE user_id = ?', [$req->user['id']]);
            } catch (Throwable) {
                $row = null;
            }
            Response::ok(['enabled' => !empty($row['enabled'])]);
        });

        $router->post('/api/v1/auth/mfa/enroll', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $secret = TotpService::generateSecret();
            $enc = SecretBox::encrypt($secret, Env::requireSecret('JWT_ACCESS_SECRET'));
            Db::execute(
                'INSERT INTO user_mfa (user_id, secret_enc, enabled) VALUES (?, ?, 0)
                 ON DUPLICATE KEY UPDATE secret_enc = VALUES(secret_enc), enabled = 0',
                [$req->user['id'], $enc]
            );
            AuditService::record($req->user['id'], 'MFA_ENROLL_STARTED', 'user', $req->user['id']);
            Response::ok([
                'secret' => $secret,
                'otpauthUrl' => TotpService::otpauthUrl($secret, (string) $req->user['email']),
            ], 201);
        });

        $router->post('/api/v1/auth/mfa/confirm', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $row = Db::queryOne('SELECT secret_enc FROM user_mfa WHERE user_id = ?', [$req->user['id']]);
            if (!$row) {
                Response::fail(400, 'MFA_NOT_STARTED', 'Start MFA setup first');
            }
            $secret = SecretBox::decrypt((string) $row['secret_enc'], Env::requireSecret('JWT_ACCESS_SECRET'));
            if (!TotpService::verify($secret, (string) ($req->body['code'] ?? ''))) {
                Response::fail(401, 'MFA_INVALID', 'That authenticator code is not correct');
            }
            Db::execute('UPDATE user_mfa SET enabled = 1 WHERE user_id = ?', [$req->user['id']]);
            AuditService::record($req->user['id'], 'MFA_ENABLED', 'user', $req->user['id']);
            Response::ok(['enabled' => true]);
        });

        $router->post('/api/v1/auth/mfa/disable', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $me = Db::queryOne('SELECT password_hash FROM users WHERE id = ?', [$req->user['id']]);
            if (!$me || !password_verify((string) ($req->body['password'] ?? ''), (string) $me['password_hash'])) {
                Response::fail(403, 'REAUTH_REQUIRED', 'Enter your password to turn off MFA');
            }
            Db::execute('DELETE FROM user_mfa WHERE user_id = ?', [$req->user['id']]);
            AuditService::record($req->user['id'], 'MFA_DISABLED', 'user', $req->user['id']);
            Response::ok(['enabled' => false]);
        });

        // ───────────────────── BIOMETRIC LOGIN ─────────────────────
        $router->get(
            '/api/v1/auth/biometric/status',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                try {
                    $devices = Db::query(
                        'SELECT id, device_label, last_used_at, created_at
                         FROM biometric_credentials
                         WHERE user_id = ? AND revoked_at IS NULL
                         ORDER BY created_at DESC',
                        [$req->user['id']]
                    );
                } catch (Throwable) {
                    $devices = [];
                }
                Response::ok(['enabled' => count($devices) > 0, 'count' => count($devices), 'devices' => $devices, 'thisBrowser' => !empty($req->cookies[self::BIO_COOKIE])]);
            }
        );

        $router->post(
            '/api/v1/auth/biometric/enroll',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $deviceLabel = substr((string) (($req->body['deviceLabel'] ?? '') ?: $req->header('user-agent') ?: 'Campus Device'), 0, 120);
                $rawToken = Jwt::base64UrlEncode(random_bytes(48));
                $credHash = self::hashToken($rawToken);
                $id = Db::uuid();

                Db::execute(
                    'INSERT INTO biometric_credentials (id, user_id, device_label, credential_hash) VALUES (?, ?, ?, ?)',
                    [$id, $req->user['id'], $deviceLabel, $credHash]
                );
                AuditService::record($req->user['id'], 'BIOMETRIC_ENROLLED', 'biometric_credential', $id, ['deviceLabel' => $deviceLabel]);
                // Web keeps the token in an HttpOnly cookie, never localStorage.
                // The body copy stays for the mobile app's secure storage.
                self::setBiometricCookie($rawToken);

                Response::ok([
                    'credentialId' => $id,
                    'biometricToken' => $rawToken,
                    'email' => $req->user['email'],
                    'deviceLabel' => $deviceLabel,
                ], 201);
            }
        );

        $router->delete(
            '/api/v1/auth/biometric/disable',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                Db::execute('UPDATE biometric_credentials SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [$req->user['id']]);
                AuditService::record($req->user['id'], 'BIOMETRIC_DISABLED', 'user', $req->user['id']);
                self::clearBiometricCookie();
                Response::ok(['disabled' => true]);
            }
        );

        $router->post(
            '/api/v1/auth/biometric/login',
            SecurityMiddleware::authLoginLimiter(),
            static function (Request $req): void {
                $emailRaw = (string) ($req->body['email'] ?? '');
                $biometricToken = (string) ($req->body['biometricToken'] ?? '')
                    ?: (string) ($req->cookies[self::BIO_COOKIE] ?? '');
                if (!Validator::isEmail($emailRaw) || strlen($biometricToken) < 20) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Valid email and biometric token are required');
                }
                $email = strtolower(trim($emailRaw));
                SecurityMiddleware::enforceLoginAccountLimit($req, $email);
                $lockRetry = SecurityMiddleware::accountLockoutRetryAfter($email, $req->ip);
                if ($lockRetry > 0) {
                    Response::setHeader('Retry-After', (string) $lockRetry);
                    Response::fail(
                        429,
                        'ACCOUNT_LOCKED',
                        'Too many failed login attempts. Please wait ' . max(1, (int) ceil($lockRetry / 60)) . ' minute(s) and try again.',
                        ['retryAfterSeconds' => $lockRetry]
                    );
                }

                $user = Db::queryOne(
                    'SELECT id, email, full_name, account_status, token_version, is_active FROM users WHERE email = ?',
                    [$email]
                );
                if (!$user || empty($user['is_active'])) {
                    Response::fail(401, 'INVALID_BIOMETRIC', 'Fingerprint credential is not recognized on this account');
                }
                if ($user['account_status'] === 'SUSPENDED' || $user['account_status'] === 'DEACTIVATED') {
                    Response::fail(403, 'ACCOUNT_DISABLED', "Account is {$user['account_status']}");
                }

                $credHash = self::hashToken($biometricToken);
                $cred = Db::queryOne(
                    'SELECT id FROM biometric_credentials WHERE user_id = ? AND credential_hash = ? AND revoked_at IS NULL LIMIT 1',
                    [$user['id'], $credHash]
                );
                if (!$cred) {
                    SecurityMiddleware::recordFailedLogin($email, $req->ip);
                    self::recordLoginAttempt($email, $req, false);
                    Response::fail(401, 'INVALID_BIOMETRIC', 'Fingerprint login was revoked or expired. Please sign in with password.');
                }

                // Enforce TOTP MFA even on biometric sign-in if enabled on this account.
                $mfaRow = Db::queryOne('SELECT secret_enc, enabled FROM user_mfa WHERE user_id = ?', [$user['id']]);
                if ($mfaRow && !empty($mfaRow['enabled'])) {
                    $totpCode = trim((string) ($req->body['totpCode'] ?? ''));
                    if ($totpCode === '') {
                        Response::fail(401, 'MFA_REQUIRED', 'Enter your 6-digit authenticator code to complete sign-in');
                    }
                    $secret = SecretBox::decrypt((string) $mfaRow['secret_enc'], Env::requireSecret('JWT_ACCESS_SECRET'));
                    if (!TotpService::verify($secret, $totpCode)) {
                        SecurityMiddleware::recordFailedLogin($email, $req->ip);
                        self::recordLoginAttempt($email, $req, false);
                        Response::fail(401, 'INVALID_MFA', 'Invalid authenticator code');
                    }
                }

                SecurityMiddleware::clearFailedLogins($email, $req->ip);
                self::recordLoginAttempt($email, $req, true);
                Db::execute('UPDATE biometric_credentials SET last_used_at = NOW(3) WHERE id = ?', [$cred['id']]);
                Db::execute('UPDATE users SET last_login_at = NOW(3) WHERE id = ?', [$user['id']]);
                $tokens = self::issueTokenPair($user, $req, Db::uuid(), max(Env::int('JWT_REFRESH_TTL_DAYS', 14), 30));
                $authUser = AuthMiddleware::loadAuthUser((string) $user['id'], (int) $user['token_version']);
                AuthMiddleware::setWebSessionCookie($tokens['accessToken'], $tokens['refreshToken']);
                AuditService::record((string) $user['id'], 'BIOMETRIC_LOGIN_SUCCESS', 'biometric_credential', (string) $cred['id']);

                Response::ok(array_merge($tokens, ['user' => $authUser, 'biometric' => true]));
            }
        );

        // ───────────────────── REFRESH & LOGOUT ─────────────────────
        $router->post('/api/v1/auth/refresh', static function (Request $req): void {
            $bodyRefresh = trim((string) ($req->body['refreshToken'] ?? ''));
            $cookieRefresh = trim((string) ($req->cookies[AuthMiddleware::WEB_REFRESH_COOKIE] ?? ''));
            if ($bodyRefresh === '' && $cookieRefresh !== '' && !AuthMiddleware::csrfTokenMatches($req)) {
                Response::fail(403, 'CSRF_TOKEN_INVALID', 'Missing or invalid CSRF token');
            }
            $rawRefresh = $bodyRefresh !== '' ? $bodyRefresh : $cookieRefresh;
            if ($rawRefresh === '') {
                Response::fail(400, 'VALIDATION_ERROR', 'refreshToken is required');
            }
            $rotated = AuthMiddleware::rotateRefreshSession($rawRefresh, $req);
            if (!$rotated) {
                AuthMiddleware::clearWebSessionCookie();
                Response::fail(401, 'TOKEN_REVOKED', 'Refresh token expired or revoked');
            }
            Response::ok($rotated['tokens']);
        });

        $router->post('/api/v1/auth/logout', static function (Request $req): void {
            $bodyRefresh = trim((string) ($req->body['refreshToken'] ?? ''));
            $cookieRefresh = trim((string) ($req->cookies[AuthMiddleware::WEB_REFRESH_COOKIE] ?? ''));
            if ($bodyRefresh === '' && $cookieRefresh !== '' && !AuthMiddleware::csrfTokenMatches($req)) {
                Response::fail(403, 'CSRF_TOKEN_INVALID', 'Missing or invalid CSRF token');
            }
            $rawRefresh = $bodyRefresh !== '' ? $bodyRefresh : $cookieRefresh;
            if ($rawRefresh !== '') {
                Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE token_hash = ?', [self::hashToken($rawRefresh)]);
            }
            AuthMiddleware::clearWebSessionCookie();
            Response::ok(['loggedOut' => true]);
        });

        // ───────────────────── PROFILE, AVATAR, ID CARD, PASSWORD ─────────────────────
        $router->get('/api/v1/auth/me', AuthMiddleware::requireAuth(), static function (Request $req): void {
            Response::ok(['user' => $req->user]);
        });

        $router->patch('/api/v1/auth/me/profile', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $roles = $req->user['roles'] ?? [];
            $isAdminActor = in_array('SUPER_ADMIN', $roles, true) || in_array('ADMIN', $roles, true);
            $isLocked = !empty($req->user['idCardLocked']) && !$isAdminActor;

            $rawRoll = $req->body['studentIdNumber'] ?? ($req->body['boardRoll'] ?? null);
            $tryingLocked =
                (array_key_exists('fullName', $req->body) && trim((string) $req->body['fullName']) !== trim((string) ($req->user['fullName'] ?? ''))) ||
                (array_key_exists('bloodGroup', $req->body) && strtoupper(trim((string) ($req->body['bloodGroup'] ?? ''))) !== strtoupper(trim((string) ($req->user['bloodGroup'] ?? '')))) ||
                ($rawRoll !== null && trim((string) $rawRoll) !== trim((string) ($req->user['studentIdNumber'] ?? '')));

            if ($isLocked && $tryingLocked) {
                Response::fail(
                    403,
                    'ID_CARD_LOCKED',
                    'Your ID card is permanently saved. Only an Admin or Super Admin can modify Name, ID No, Blood Group, or Photo.'
                );
            }

            $updates = [];
            $params = [];

            if (!$isLocked && array_key_exists('fullName', $req->body) && mb_strlen(trim((string) $req->body['fullName'])) >= 2) {
                $updates[] = 'full_name = ?';
                $params[] = mb_substr(trim((string) $req->body['fullName']), 0, 160);
            }
            if (!$isLocked && array_key_exists('bloodGroup', $req->body)) {
                $bg = strtoupper(trim((string) ($req->body['bloodGroup'] ?? '')));
                if ($bg !== '' && !in_array($bg, self::VALID_BLOOD_GROUPS, true)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid blood group. Choose A+, A-, B+, B-, AB+, AB-, O+, or O-.');
                }
                $updates[] = 'blood_group = ?';
                $params[] = $bg !== '' ? $bg : null;
            }
            if (array_key_exists('phone', $req->body)) {
                $updates[] = 'phone = ?';
                $params[] = !empty($req->body['phone']) ? substr(trim((string) $req->body['phone']), 0, 32) : null;
            }
            if (array_key_exists('address', $req->body)) {
                $updates[] = 'address = ?';
                $params[] = !empty($req->body['address']) ? mb_substr(trim((string) $req->body['address']), 0, 255) : null;
            }
            if (array_key_exists('bio', $req->body)) {
                $updates[] = 'bio = ?';
                $params[] = !empty($req->body['bio']) ? mb_substr(trim((string) $req->body['bio']), 0, 255) : null;
            }
            if (array_key_exists('dateOfBirth', $req->body)) {
                $dob = trim((string) ($req->body['dateOfBirth'] ?? ''));
                $updates[] = 'date_of_birth = ?';
                $params[] = preg_match('/^\d{4}-\d{2}-\d{2}$/', $dob) === 1 ? $dob : null;
            }

            if (!empty($updates)) {
                $params[] = $req->user['id'];
                Db::execute('UPDATE users SET ' . implode(', ', $updates) . ' WHERE id = ?', $params);
            }

            if (!$isLocked && $rawRoll !== null && strlen(trim((string) $rawRoll)) >= 2) {
                Db::execute('UPDATE student_profiles SET student_id_number = ? WHERE user_id = ?', [substr(trim((string) $rawRoll), 0, 64), $req->user['id']]);
            }
            if (array_key_exists('guardianPhone', $req->body)) {
                $gp = !empty($req->body['guardianPhone']) ? substr(trim((string) $req->body['guardianPhone']), 0, 32) : null;
                Db::execute('UPDATE student_profiles SET guardian_phone = ? WHERE user_id = ?', [$gp, $req->user['id']]);
            }

            AuthMiddleware::invalidateUserAuthCache($req->user['id']);
            $updated = AuthMiddleware::loadAuthUser($req->user['id'], (int) $req->user['tokenVersion']);
            Response::ok(['user' => $updated]);
        });

        $router->post(
            '/api/v1/auth/me/avatar',
            AuthMiddleware::requireAuth(),
            $uploadAvatar,
            static function (Request $req): void {
                if (!empty($req->user['idCardLocked']) && !AuthMiddleware::isAdminOrHigher($req->user)) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(
                        403,
                        'ID_CARD_LOCKED',
                        'Your ID card is permanently saved. Only an Admin or Super Admin can modify your photo.'
                    );
                }
                if (!$req->uploadedFile) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Please choose a profile picture (JPG, PNG, or WebP)');
                }
                if (!StorageService::verifyUploadedFileMagicBytes((string) $req->uploadedFile['path'], (string) $req->uploadedFile['mimetype'])) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(400, 'INVALID_FILE_SIGNATURE', 'Profile picture must be a valid JPG, PNG, or WebP image');
                }
                $previous = Db::queryOne('SELECT avatar_storage_key FROM users WHERE id = ?', [$req->user['id']]);
                $oldKey = isset($previous['avatar_storage_key']) ? (string) $previous['avatar_storage_key'] : '';
                $key = StorageService::toStorageKey((string) $req->uploadedFile['path']);
                Db::execute('UPDATE users SET avatar_storage_key = ? WHERE id = ?', [$key, $req->user['id']]);
                if ($oldKey !== '' && $oldKey !== $key) {
                    try {
                        $oldPath = StorageService::resolveStoragePath($oldKey);
                        if (is_file($oldPath)) {
                            @unlink($oldPath);
                        }
                    } catch (\Throwable) {
                        // Ignore stale or missing previous avatar files.
                    }
                }
                AuthMiddleware::invalidateUserAuthCache($req->user['id']);
                $updated = AuthMiddleware::loadAuthUser($req->user['id'], (int) $req->user['tokenVersion']);
                Response::ok(['user' => $updated]);
            }
        );

        $router->delete(
            '/api/v1/auth/me/avatar',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                if (!empty($req->user['idCardLocked']) && !AuthMiddleware::isAdminOrHigher($req->user)) {
                    Response::fail(
                        403,
                        'ID_CARD_LOCKED',
                        'Your ID card is permanently saved. Only an Admin or Super Admin can modify your photo.'
                    );
                }
                $previous = Db::queryOne('SELECT avatar_storage_key FROM users WHERE id = ?', [$req->user['id']]);
                $oldKey = isset($previous['avatar_storage_key']) ? (string) $previous['avatar_storage_key'] : '';
                Db::execute('UPDATE users SET avatar_storage_key = NULL WHERE id = ?', [$req->user['id']]);
                if ($oldKey !== '') {
                    try {
                        $oldPath = StorageService::resolveStoragePath($oldKey);
                        if (is_file($oldPath)) {
                            @unlink($oldPath);
                        }
                    } catch (\Throwable) {
                        // Ignore stale or missing previous avatar files.
                    }
                }
                AuthMiddleware::invalidateUserAuthCache($req->user['id']);
                $updated = AuthMiddleware::loadAuthUser($req->user['id'], (int) $req->user['tokenVersion']);
                Response::ok(['user' => $updated]);
            }
        );

        $router->post('/api/v1/auth/me/id-card/lock', AuthMiddleware::requireAuth(), static function (Request $req): void {
            if (empty($req->user['fullName'])) {
                Response::fail(400, 'VALIDATION_ERROR', 'Full name is required before saving your ID card');
            }
            if (empty($req->user['bloodGroup'])) {
                Response::fail(400, 'VALIDATION_ERROR', 'Please set your Blood Group first before permanently saving your ID card');
            }
            Db::execute('UPDATE users SET id_card_locked = 1, id_card_generated_at = NOW(3) WHERE id = ?', [$req->user['id']]);
            AuthMiddleware::invalidateUserAuthCache($req->user['id']);
            AuditService::record($req->user['id'], 'ID_CARD_PERMANENTLY_SAVED', 'user', $req->user['id']);
            $updated = AuthMiddleware::loadAuthUser($req->user['id'], (int) $req->user['tokenVersion']);
            Response::ok(['user' => $updated, 'locked' => true]);
        });

        // Downloadable ID card (print-ready PDF). Own card for any signed-in
        // user; admin/super-admin can download any user's card.
        $sendIdCard = static function (array $u): void {
            $roles = $u['roles'] ?? [];
            $isTeacher = in_array('TEACHER', $roles, true) || in_array('GUIDE_TEACHER', $roles, true);
            $avatarPath = null;
            $row = Db::queryOne('SELECT avatar_storage_key FROM users WHERE id = ?', [$u['id']]);
            if (!empty($row['avatar_storage_key'])) {
                try {
                    $avatarPath = StorageService::resolveStoragePath((string) $row['avatar_storage_key']);
                } catch (Throwable) {
                    $avatarPath = null;
                }
            }
            $idNo = (string) ($u['uniqueId'] ?? $u['studentIdNumber'] ?? $u['employeeCode'] ?? '');
            $pdf = IdCardPdfService::render([
                'name' => (string) ($u['fullName'] ?? ''),
                'idNo' => $idNo !== '' ? $idNo : 'Pending',
                'dept' => (string) ($u['departmentName'] ?? $u['departmentCode'] ?? 'SAIC CAMPUS'),
                'detailLabel' => $isTeacher ? 'Designation' : 'Session',
                'detail' => $isTeacher
                    ? (string) ($u['designation'] ?? 'Faculty')
                    : trim((string) (($u['sessionName'] ?? $u['sessionCode'] ?? '') . ' ' . ($u['batchCode'] ?? ''))),
                'blood' => (string) ($u['bloodGroup'] ?? ''),
                'branch' => (string) ($u['branchName'] ?? 'Mirpur-14'),
                'type' => $isTeacher ? 'FACULTY ID CARD' : 'STUDENT ID CARD',
                'verified' => !empty($u['idCardLocked']),
                'avatarPath' => $avatarPath,
            ]);
            $safe = preg_replace('/[^A-Za-z0-9_-]/', '', $idNo) ?: 'card';
            Response::setHeader('Content-Disposition', 'attachment; filename="SAIC-ID-Card-' . $safe . '.pdf"');
            Response::setHeader('Cache-Control', 'no-store');
            Response::text($pdf, 200, 'application/pdf');
        };

        $router->get('/api/v1/auth/me/id-card/download', AuthMiddleware::requireAuth(), static function (Request $req) use ($sendIdCard): void {
            $sendIdCard($req->user);
        });

        $router->get('/api/v1/admin/users/:userId/id-card/download', AuthMiddleware::requireAuth(), static function (Request $req) use ($sendIdCard): void {
            $roles = $req->user['roles'] ?? [];
            if (!in_array('SUPER_ADMIN', $roles, true) && !in_array('ADMIN', $roles, true)) {
                Response::fail(403, 'FORBIDDEN', 'Only Admin or Super Admin can download another user ID card');
            }
            $target = Db::queryOne('SELECT id, token_version FROM users WHERE id = ?', [(string) $req->params['userId']]);
            if (!$target) {
                Response::fail(404, 'USER_NOT_FOUND', 'User not found');
            }
            $u = AuthMiddleware::loadAuthUser((string) $target['id'], (int) $target['token_version']);
            if (!$u || !empty($u['revoked'])) {
                Response::fail(404, 'USER_NOT_FOUND', 'User not found');
            }
            AuditService::record($req->user['id'], 'ID_CARD_DOWNLOADED', 'user', (string) $target['id']);
            $sendIdCard($u);
        });

        $router->patch('/api/v1/admin/users/:userId/id-card', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $roles = $req->user['roles'] ?? [];
            if (!in_array('SUPER_ADMIN', $roles, true) && !in_array('ADMIN', $roles, true)) {
                Response::fail(403, 'FORBIDDEN', 'Only Admin or Super Admin can modify or unlock a user ID card');
            }
            $target = Db::queryOne('SELECT id FROM users WHERE id = ?', [$req->params['userId']]);
            if (!$target) {
                Response::fail(404, 'NOT_FOUND', 'User not found');
            }

            $updates = [];
            $params = [];
            if (array_key_exists('fullName', $req->body) && mb_strlen(trim((string) $req->body['fullName'])) >= 2) {
                $updates[] = 'full_name = ?';
                $params[] = mb_substr(trim((string) $req->body['fullName']), 0, 160);
            }
            if (array_key_exists('bloodGroup', $req->body)) {
                $bg = strtoupper(trim((string) ($req->body['bloodGroup'] ?? '')));
                if ($bg !== '' && !in_array($bg, self::VALID_BLOOD_GROUPS, true)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid blood group');
                }
                $updates[] = 'blood_group = ?';
                $params[] = $bg !== '' ? $bg : null;
            }
            if (isset($req->body['idCardLocked']) && is_bool($req->body['idCardLocked'])) {
                $updates[] = 'id_card_locked = ?';
                $params[] = $req->body['idCardLocked'] ? 1 : 0;
            }
            if (!empty($updates)) {
                $params[] = $target['id'];
                Db::execute('UPDATE users SET ' . implode(', ', $updates) . ' WHERE id = ?', $params);
            }
            if (array_key_exists('studentIdNumber', $req->body) && strlen(trim((string) $req->body['studentIdNumber'])) >= 2) {
                Db::execute('UPDATE student_profiles SET student_id_number = ? WHERE user_id = ?', [
                    substr(trim((string) $req->body['studentIdNumber']), 0, 64),
                    $target['id'],
                ]);
            }
            AuthMiddleware::invalidateUserAuthCache((string) $target['id']);
            AuditService::record($req->user['id'], 'ADMIN_ID_CARD_UPDATED', 'user', (string) $target['id'], [
                'fullName' => $req->body['fullName'] ?? null,
                'bloodGroup' => $req->body['bloodGroup'] ?? null,
                'idCardLocked' => $req->body['idCardLocked'] ?? null,
            ]);
            Response::ok(['updated' => true, 'userId' => $target['id']]);
        });

        $router->post('/api/v1/auth/me/change-password', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $currentPassword = (string) ($req->body['currentPassword'] ?? '');
            $newPassword = (string) ($req->body['newPassword'] ?? '');
            if (strlen($currentPassword) < 6 || strlen($newPassword) < 8) {
                Response::fail(400, 'VALIDATION_ERROR', 'currentPassword and newPassword (min 8 chars) are required');
            }
            $pwErr = SecurityMiddleware::validatePasswordStrength($newPassword);
            if ($pwErr !== null) {
                Response::fail(400, 'WEAK_PASSWORD', $pwErr);
            }

            $row = Db::queryOne('SELECT password_hash, email, full_name FROM users WHERE id = ?', [$req->user['id']]);
            if (!$row || !password_verify($currentPassword, (string) $row['password_hash'])) {
                Response::fail(400, 'INVALID_PASSWORD', 'Current password is incorrect');
            }

            $newHash = SecurityMiddleware::hashPassword($newPassword);
            Db::execute('UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ?', [$newHash, $req->user['id']]);
            Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [$req->user['id']]);
            AuthMiddleware::invalidateUserAuthCache($req->user['id']);
            MailTemplatesService::sendPasswordChangedAlert((string) $row['email'], (string) $row['full_name'], $req->ip);
            Response::ok(['changed' => true]);
        });

        // ───────────────────── STUDENT LOOKUP & REGISTRATION ─────────────────────
        $router->get('/api/v1/auth/student-lookup', SecurityMiddleware::registerLimiter(), static function (Request $req): void {
            $rawId = trim((string) ($req->query['studentIdNumber'] ?? ''));
            if (strlen($rawId) < 2) {
                Response::fail(400, 'VALIDATION_ERROR', 'studentIdNumber query parameter is required');
            }
            if (Db::queryOne('SELECT id FROM student_profiles WHERE student_id_number = ? OR verified_student_id_number = ? LIMIT 1', [$rawId, $rawId])) {
                Response::ok(['found' => true, 'alreadyRegistered' => true, 'student' => null]);
            }

            $pre = Db::queryOne(
                'SELECT prs.id, prs.student_id_number, prs.full_name, prs.phone, prs.guardian_phone,
                        prs.program_id, prs.department_id, prs.session_id, prs.batch_id, prs.section_id,
                        prs.branch_id, prs.current_term_id, prs.claimed_by_user_id,
                        p.code AS program_code, p.name AS program_name,
                        d.code AS department_code, d.name AS department_name,
                        ses.code AS session_code, ses.name AS session_name,
                        b.code AS batch_code, b.name AS batch_name,
                        sec.code AS section_code, sec.name AS section_name,
                        br.code AS branch_code, br.name AS branch_name
                 FROM pre_registered_students prs
                 JOIN programs p ON p.id = prs.program_id
                 JOIN departments d ON d.id = prs.department_id
                 JOIN academic_sessions ses ON ses.id = prs.session_id
                 JOIN batches b ON b.id = prs.batch_id
                 JOIN sections sec ON sec.id = prs.section_id
                 LEFT JOIN branches br ON br.id = prs.branch_id
                 WHERE prs.student_id_number = ?
                 LIMIT 1',
                [$rawId]
            );
            if (!$pre) {
                Response::ok(['found' => false, 'alreadyRegistered' => false, 'student' => null]);
            }
            if (!empty($pre['claimed_by_user_id'])) {
                Response::ok(['found' => true, 'alreadyRegistered' => true, 'student' => null]);
            }

            Response::ok([
                'found' => true,
                'alreadyRegistered' => false,
                'student' => [
                    'id' => $pre['id'],
                    'studentIdNumber' => $pre['student_id_number'],
                    'fullName' => $pre['full_name'],
                    // Public endpoint: never hand out full phone numbers
                    // for an unclaimed student record.
                    'phoneMasked' => self::maskPhone((string) ($pre['phone'] ?? '')),
                    'guardianPhoneMasked' => self::maskPhone((string) ($pre['guardian_phone'] ?? '')),
                    'programId' => $pre['program_id'],
                    'programCode' => $pre['program_code'],
                    'programName' => $pre['program_name'],
                    'departmentId' => $pre['department_id'],
                    'departmentCode' => $pre['department_code'],
                    'departmentName' => $pre['department_name'],
                    'sessionId' => $pre['session_id'],
                    'sessionCode' => $pre['session_code'],
                    'sessionName' => $pre['session_name'],
                    'batchId' => $pre['batch_id'],
                    'batchCode' => $pre['batch_code'],
                    'batchName' => $pre['batch_name'],
                    'sectionId' => $pre['section_id'],
                    'sectionCode' => $pre['section_code'],
                    'sectionName' => $pre['section_name'],
                    'branchId' => $pre['branch_id'] ?? null,
                    'branchCode' => $pre['branch_code'] ?? null,
                    'branchName' => $pre['branch_name'] ?? null,
                    'termId' => $pre['current_term_id'] ?? null,
                ],
            ]);
        });

        $router->post(
            '/api/v1/auth/register/student',
            SecurityMiddleware::registerLimiter(),
            $uploadCollegeId,
            static function (Request $req): void {
                $rawStudentId = trim((string) ($req->body['studentIdNumber'] ?? ''));
                $preReg = $rawStudentId !== ''
                    ? Db::queryOne('SELECT * FROM pre_registered_students WHERE student_id_number = ? AND claimed_by_user_id IS NULL LIMIT 1', [$rawStudentId])
                    : null;

                // Path A: Claiming a pre-registered student record
                if ($preReg) {
                    $emailRaw = (string) ($req->body['email'] ?? '');
                    $password = (string) ($req->body['password'] ?? '');
                    if (!Validator::isEmail($emailRaw) || SecurityMiddleware::validatePasswordStrength($password) !== null) {
                        StorageService::removeFile($req->uploadedFile);
                        Response::fail(400, 'VALIDATION_ERROR', 'Valid email and password (min 10 chars, letter + number) are required to activate your student account');
                    }
                    if ($req->uploadedFile && !StorageService::verifyUploadedFileMagicBytes((string) $req->uploadedFile['path'], (string) $req->uploadedFile['mimetype'])) {
                        StorageService::removeFile($req->uploadedFile);
                        Response::fail(400, 'INVALID_FILE_SIGNATURE', 'Uploaded file signature does not match an allowed image/PDF type');
                    }
                    $email = strtolower(trim($emailRaw));
                    if (Db::queryOne('SELECT id FROM users WHERE email = ?', [$email])) {
                        StorageService::removeFile($req->uploadedFile);
                        Response::fail(409, 'EMAIL_EXISTS', 'An account with this email already exists');
                    }
                    if (Db::queryOne('SELECT id FROM student_profiles WHERE student_id_number = ? OR verified_student_id_number = ?', [$preReg['student_id_number'], $preReg['student_id_number']])) {
                        StorageService::removeFile($req->uploadedFile);
                        Response::fail(409, 'STUDENT_ID_EXISTS', 'An account for this College Student ID / Roll already exists. Please sign in.');
                    }

                    $passwordHash = SecurityMiddleware::hashPassword($password);
                    $phone = !empty($req->body['phone']) ? trim((string) $req->body['phone']) : ($preReg['phone'] ?? null);

                    $created = Db::withTransaction(static function () use ($email, $phone, $preReg, $passwordHash): array {
                        $userId = Db::uuid();
                        $profileId = Db::uuid();
                        Db::execute(
                            "INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
                             VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
                            [$userId, $email, $phone, $preReg['full_name'], $passwordHash]
                        );
                        $studentRole = Db::queryOne('SELECT id FROM roles WHERE code = ?', ['STUDENT']);
                        if ($studentRole) {
                            Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$userId, $studentRole['id']]);
                        }
                        Db::execute(
                            'INSERT INTO student_profiles
                               (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, guardian_phone)
                             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                            [
                                $profileId,
                                $userId,
                                $preReg['student_id_number'],
                                $preReg['student_id_number'],
                                $preReg['program_id'],
                                $preReg['department_id'],
                                $preReg['session_id'],
                                $preReg['batch_id'],
                                $preReg['section_id'],
                                $preReg['branch_id'] ?? null,
                                $preReg['current_term_id'] ?? null,
                                $preReg['guardian_phone'] ?? null,
                            ]
                        );
                        Db::execute('UPDATE pre_registered_students SET claimed_by_user_id = ?, claimed_at = NOW(3) WHERE id = ?', [$userId, $preReg['id']]);
                        return ['userId' => $userId, 'profileId' => $profileId];
                    });

                    AuditService::record($created['userId'], 'STUDENT_CLAIMED_PRE_REGISTERED', 'student_profile', $created['profileId'], ['studentIdNumber' => $preReg['student_id_number']]);
                    MailTemplatesService::sendWelcomeEmail($email, (string) $preReg['full_name'], 'Student', (string) $preReg['student_id_number'], true);

                    $tokens = self::issueTokenPair(['id' => $created['userId'], 'token_version' => 1], $req);
                    $authUser = AuthMiddleware::loadAuthUser($created['userId'], 1);
                    AuthMiddleware::setWebSessionCookie($tokens['accessToken'], $tokens['refreshToken']);
                    Response::ok(array_merge($tokens, ['user' => $authUser, 'autoVerified' => true]), 201);
                }

                // Path B: Standard student self-registration
                $b = $req->body;
                $fullName = trim((string) ($b['fullName'] ?? ''));
                $emailRaw = (string) ($b['email'] ?? '');
                $password = (string) ($b['password'] ?? '');
                $programId = trim((string) ($b['programId'] ?? ''));
                $departmentId = trim((string) ($b['departmentId'] ?? ''));
                $sessionId = trim((string) ($b['sessionId'] ?? ''));
                $sessionCode = trim((string) ($b['sessionCode'] ?? ''));
                $batchId = trim((string) ($b['batchId'] ?? ''));
                $sectionId = trim((string) ($b['sectionId'] ?? ''));
                $bloodGroup = strtoupper(trim((string) ($b['bloodGroup'] ?? '')));
                if ($bloodGroup !== '' && !in_array($bloodGroup, self::VALID_BLOOD_GROUPS, true)) {
                    $bloodGroup = '';
                }

                // Resolve or create academic session when a canonical code (e.g. 22-23..26-27) is sent
                if (!Validator::isUuid($sessionId) && $sessionCode !== '') {
                    $existingSes = Db::queryOne(
                        'SELECT id FROM academic_sessions WHERE code = ? OR code = ? OR name LIKE ? LIMIT 1',
                        [$sessionCode, '20' . $sessionCode, '%' . $sessionCode . '%']
                    );
                    if ($existingSes) {
                        $sessionId = (string) $existingSes['id'];
                    } else {
                        $inst = Db::queryOne('SELECT id FROM institutions WHERE is_active = 1 LIMIT 1');
                        if ($inst) {
                            $newSesId = Db::uuid();
                            Db::execute(
                                'INSERT INTO academic_sessions (id, institution_id, code, name, is_active) VALUES (?, ?, ?, ?, 1)',
                                [$newSesId, $inst['id'], $sessionCode, 'Session ' . $sessionCode]
                            );
                            $sessionId = $newSesId;
                        }
                    }
                }

                $pwError = SecurityMiddleware::validatePasswordStrength($password);
                if (
                    mb_strlen($fullName) < 2 || !Validator::isEmail($emailRaw) || $pwError !== null ||
                    strlen($rawStudentId) < 2 || !Validator::isUuid($programId) || !Validator::isUuid($departmentId) ||
                    !Validator::isUuid($sessionId)
                ) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(400, 'VALIDATION_ERROR', $pwError ?? 'Please check all required student registration fields');
                }

                // Auto-resolve or create default Batch & Section when omitted by simplified registration
                if (!Validator::isUuid($batchId)) {
                    $existingBatch = Db::queryOne(
                        'SELECT id FROM batches WHERE department_id = ? AND session_id = ? AND is_active = 1 ORDER BY code ASC LIMIT 1',
                        [$departmentId, $sessionId]
                    );
                    if ($existingBatch) {
                        $batchId = (string) $existingBatch['id'];
                    } else {
                        $deptRow = Db::queryOne('SELECT code FROM departments WHERE id = ?', [$departmentId]);
                        $sesRow = Db::queryOne('SELECT code FROM academic_sessions WHERE id = ?', [$sessionId]);
                        $dCode = preg_replace('/[^A-Za-z0-9]/', '', (string) ($deptRow['code'] ?? 'GEN')) ?: 'GEN';
                        $sCode = preg_replace('/[^0-9-]/', '', (string) ($sesRow['code'] ?? '25-26')) ?: '25-26';
                        $batchCode = substr(strtoupper($dCode) . '-' . $sCode, 0, 32);
                        $batchId = Db::uuid();
                        Db::execute(
                            'INSERT INTO batches (id, department_id, session_id, code, name, is_active) VALUES (?, ?, ?, ?, ?, 1)',
                            [$batchId, $departmentId, $sessionId, $batchCode, $batchCode]
                        );
                    }
                }
                if (!Validator::isUuid($sectionId)) {
                    $existingSec = Db::queryOne(
                        'SELECT id FROM sections WHERE batch_id = ? AND is_active = 1 ORDER BY code ASC LIMIT 1',
                        [$batchId]
                    );
                    if ($existingSec) {
                        $sectionId = (string) $existingSec['id'];
                    } else {
                        $sectionId = Db::uuid();
                        Db::execute(
                            'INSERT INTO sections (id, batch_id, code, name, is_active) VALUES (?, ?, ?, ?, 1)',
                            [$sectionId, $batchId, 'A', 'Section A']
                        );
                    }
                }

                $settings = AdminRoutes::loadPlatformSettings();
                if (($settings['allow_student_registration'] ?? 'true') === 'false') {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(403, 'REGISTRATION_CLOSED', 'Student self-registration is currently turned off by the Super Admin');
                }
                $requireId = ($settings['require_student_college_id'] ?? 'true') !== 'false';
                if ($requireId && !$req->uploadedFile) {
                    Response::fail(400, 'MISSING_COLLEGE_ID', 'Please upload a clear photo of your College ID card');
                }
                if ($req->uploadedFile && !StorageService::verifyUploadedFileMagicBytes((string) $req->uploadedFile['path'], (string) $req->uploadedFile['mimetype'])) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(400, 'INVALID_FILE_SIGNATURE', 'Uploaded file must be a valid JPG, PNG, WebP, or PDF');
                }

                // Optional student avatar photo for Digital ID Card (uploaded as 'avatar' alongside collegeIdImage)
                $avatarStorageKey = null;
                if (isset($req->files['avatar']) && is_array($req->files['avatar']) && ((int) ($req->files['avatar']['error'] ?? UPLOAD_ERR_NO_FILE)) === UPLOAD_ERR_OK) {
                    $avatarReq = clone $req;
                    $avatarReq->uploadedFile = null;
                    $uploadAvatar($avatarReq);
                    if ($avatarReq->uploadedFile) {
                        if (StorageService::verifyUploadedFileMagicBytes((string) $avatarReq->uploadedFile['path'], (string) $avatarReq->uploadedFile['mimetype'])) {
                            $avatarStorageKey = StorageService::toStorageKey((string) $avatarReq->uploadedFile['path']);
                        } else {
                            StorageService::removeFile($avatarReq->uploadedFile);
                        }
                    }
                }

                $email = strtolower(trim($emailRaw));
                if (Db::queryOne('SELECT id FROM users WHERE email = ?', [$email])) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(409, 'EMAIL_EXISTS', 'An account with this email already exists');
                }

                try {
                    $defaultBranch = Db::queryOne('SELECT id FROM branches WHERE is_active = 1 ORDER BY is_default DESC, created_at ASC LIMIT 1');
                } catch (Throwable) {
                    $defaultBranch = null;
                }
                $resolvedBranchId = (!empty($b['branchId']) ? (string) $b['branchId'] : null) ?: ($defaultBranch['id'] ?? null);
                $resolvedTermId = !empty($b['termId']) ? (string) $b['termId'] : null;
                $phone = !empty($b['phone']) ? trim((string) $b['phone']) : null;
                $passwordHash = SecurityMiddleware::hashPassword($password);
                $storageKey = $req->uploadedFile ? StorageService::toStorageKey((string) $req->uploadedFile['path']) : '';

                $created = Db::withTransaction(static function () use (
                    $email,
                    $phone,
                    $fullName,
                    $passwordHash,
                    $rawStudentId,
                    $programId,
                    $departmentId,
                    $sessionId,
                    $batchId,
                    $sectionId,
                    $resolvedBranchId,
                    $resolvedTermId,
                    $storageKey,
                    $bloodGroup,
                    $avatarStorageKey
                ): array {
                    $userId = Db::uuid();
                    $profileId = Db::uuid();
                    $verifId = Db::uuid();

                    Db::execute(
                        "INSERT INTO users (id, email, phone, full_name, password_hash, blood_group, avatar_storage_key, account_status, is_active)
                         VALUES (?, ?, ?, ?, ?, ?, ?, 'PENDING_VERIFICATION', 1)",
                        [$userId, $email, $phone, $fullName, $passwordHash, $bloodGroup !== '' ? $bloodGroup : null, $avatarStorageKey]
                    );
                    $studentRole = Db::queryOne('SELECT id FROM roles WHERE code = ?', ['STUDENT']);
                    if ($studentRole) {
                        Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$userId, $studentRole['id']]);
                    }
                    Db::execute(
                        'INSERT INTO student_profiles (id, user_id, student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id)
                         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                        [$profileId, $userId, $rawStudentId, $programId, $departmentId, $sessionId, $batchId, $sectionId, $resolvedBranchId, $resolvedTermId]
                    );
                    Db::execute(
                        "INSERT INTO verification_requests (id, student_profile_id, submitted_student_id, college_id_storage_key, status)
                         VALUES (?, ?, ?, ?, 'PENDING_VERIFICATION')",
                        [$verifId, $profileId, $rawStudentId, $storageKey]
                    );
                    return ['userId' => $userId, 'profileId' => $profileId, 'verifId' => $verifId];
                });

                AuditService::record($created['userId'], 'STUDENT_REGISTERED', 'student_profile', $created['profileId'], [
                    'studentIdNumber' => $rawStudentId,
                    'branchId' => $resolvedBranchId,
                ]);

                $verifyCode = self::generateSixDigitCode();
                try {
                    Db::execute(
                        "INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
                         VALUES (?, ?, 'EMAIL_VERIFY', ?, DATE_ADD(NOW(3), INTERVAL 30 MINUTE))",
                        [Db::uuid(), $created['userId'], self::hashCode($verifyCode)]
                    );
                } catch (Throwable) {
                }

                MailTemplatesService::sendWelcomeEmail($email, $fullName, 'Student', $rawStudentId, false, $verifyCode);

                $tokens = self::issueTokenPair(['id' => $created['userId'], 'token_version' => 1], $req);
                $authUser = AuthMiddleware::loadAuthUser($created['userId'], 1);
                AuthMiddleware::setWebSessionCookie($tokens['accessToken'], $tokens['refreshToken']);
                Response::ok(array_merge($tokens, ['user' => $authUser, 'verificationRequestId' => $created['verifId']]), 201);
            }
        );

        // ───────────────────── TEACHER SELF-REGISTRATION ─────────────────────
        $router->post('/api/v1/auth/register/teacher', SecurityMiddleware::registerLimiter(), static function (Request $req): void {
            $settings = AdminRoutes::loadPlatformSettings();
            if (($settings['allow_teacher_registration'] ?? 'true') === 'false') {
                Response::fail(403, 'REGISTRATION_CLOSED', 'Teacher self-registration is currently turned off by the Super Admin');
            }

            $b = $req->body;
            $fullName = trim((string) ($b['fullName'] ?? ''));
            $emailRaw = (string) ($b['email'] ?? '');
            $password = (string) ($b['password'] ?? '');
            $departmentId = (string) ($b['departmentId'] ?? '');
            $designation = trim((string) ($b['designation'] ?? 'Lecturer')) ?: 'Lecturer';
            $qualification = !empty($b['qualification']) ? trim((string) $b['qualification']) : null;
            $phone = !empty($b['phone']) ? trim((string) $b['phone']) : null;

            if (mb_strlen($fullName) < 2 || !Validator::isEmail($emailRaw) || SecurityMiddleware::validatePasswordStrength($password) !== null || !Validator::isUuid($departmentId)) {
                Response::fail(400, 'VALIDATION_ERROR', 'Please check all required teacher registration fields');
            }

            $email = strtolower(trim($emailRaw));
            if (Db::queryOne('SELECT id FROM users WHERE email = ?', [$email])) {
                Response::fail(409, 'EMAIL_EXISTS', 'An account with this email already exists');
            }

            $employeeCode = !empty($b['employeeCode'])
                ? strtoupper(trim((string) $b['employeeCode']))
                : ('SIMT-T-' . random_int(100000, 999999));

            if (Db::queryOne('SELECT id FROM teacher_profiles WHERE employee_code = ?', [$employeeCode])) {
                Response::fail(409, 'EMPLOYEE_CODE_EXISTS', 'This Teacher Unique ID is already registered');
            }

            try {
                $defaultBranch = Db::queryOne('SELECT id FROM branches WHERE is_active = 1 ORDER BY is_default DESC, created_at ASC LIMIT 1');
            } catch (Throwable) {
                $defaultBranch = null;
            }
            $resolvedBranchId = (!empty($b['branchId']) ? (string) $b['branchId'] : null) ?: ($defaultBranch['id'] ?? null);
            $needsApproval = ($settings['require_teacher_admin_approval'] ?? 'true') !== 'false';
            $accountStatus = $needsApproval ? 'PENDING_VERIFICATION' : 'VERIFIED';
            $passwordHash = SecurityMiddleware::hashPassword($password);

            $created = Db::withTransaction(static function () use (
                $email,
                $phone,
                $fullName,
                $passwordHash,
                $accountStatus,
                $departmentId,
                $resolvedBranchId,
                $employeeCode,
                $designation,
                $qualification,
                $needsApproval
            ): array {
                $userId = Db::uuid();
                $teacherId = Db::uuid();

                Db::execute(
                    'INSERT INTO users (id, email, phone, full_name, password_hash, account_status, is_active)
                     VALUES (?, ?, ?, ?, ?, ?, 1)',
                    [$userId, $email, $phone, $fullName, $passwordHash, $accountStatus]
                );
                $role = Db::queryOne('SELECT id FROM roles WHERE code = ?', ['TEACHER']);
                if ($role) {
                    Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$userId, $role['id']]);
                }
                Db::execute(
                    'INSERT INTO teacher_profiles (id, user_id, department_id, branch_id, employee_code, designation, qualification, is_active)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                    [$teacherId, $userId, $departmentId, $resolvedBranchId, $employeeCode, $designation, $qualification, $needsApproval ? 0 : 1]
                );

                if ($needsApproval) {
                    $admins = Db::query(
                        "SELECT DISTINCT ur.user_id FROM user_roles ur
                         JOIN roles r ON r.id = ur.role_id
                         WHERE r.code IN ('ADMIN', 'SUPER_ADMIN')"
                    );
                    foreach ($admins as $a) {
                        Db::execute(
                            "INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
                             VALUES (?, ?, 'GENERAL', 'TEACHER_APPROVAL', ?, ?, '/admin')",
                            [
                                Db::uuid(),
                                $a['user_id'],
                                'New Teacher Registration Pending',
                                "{$fullName} ({$employeeCode}) registered as {$designation} and is waiting for admin confirmation.",
                            ]
                        );
                    }
                }
                return ['userId' => $userId, 'teacherId' => $teacherId];
            });

            AuditService::record($created['userId'], 'TEACHER_SELF_REGISTERED', 'teacher_profile', $created['teacherId'], [
                'email' => $email,
                'employeeCode' => $employeeCode,
                'needsApproval' => $needsApproval,
            ]);

            $verifyCode = self::generateSixDigitCode();
            try {
                Db::execute(
                    "INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
                     VALUES (?, ?, 'EMAIL_VERIFY', ?, DATE_ADD(NOW(3), INTERVAL 30 MINUTE))",
                    [Db::uuid(), $created['userId'], self::hashCode($verifyCode)]
                );
            } catch (Throwable) {
            }

            MailTemplatesService::sendWelcomeEmail($email, $fullName, 'Teacher', $employeeCode, !$needsApproval, $verifyCode);

            if ($needsApproval) {
                try {
                    $adminRows = Db::query(
                        "SELECT DISTINCT u.email FROM users u
                         JOIN user_roles ur ON ur.user_id = u.id
                         JOIN roles r ON r.id = ur.role_id
                         WHERE r.code IN ('ADMIN', 'SUPER_ADMIN') AND u.is_active = 1"
                    );
                    $emails = array_values(array_filter(array_map(static fn(array $a) => (string) ($a['email'] ?? ''), $adminRows)));
                    if (!empty($emails)) {
                        MailTemplatesService::sendAdminPendingTeacherEmail($emails, $fullName, $email, $employeeCode, $designation);
                    }
                } catch (Throwable) {
                }
            }

            $tokens = self::issueTokenPair(['id' => $created['userId'], 'token_version' => 1], $req);
            $authUser = AuthMiddleware::loadAuthUser($created['userId'], 1);
            AuthMiddleware::setWebSessionCookie($tokens['accessToken'], $tokens['refreshToken']);
            Response::ok(array_merge($tokens, [
                'user' => $authUser,
                'teacherId' => $created['teacherId'],
                'employeeCode' => $employeeCode,
                'pendingApproval' => $needsApproval,
            ]), 201);
        });

        // ───────────────────── PASSWORD RECOVERY & EMAIL VERIFICATION ─────────────────────
        $router->post('/api/v1/auth/forgot-password', SecurityMiddleware::authRecoveryLimiter(), static function (Request $req): void {
            $emailRaw = (string) ($req->body['email'] ?? '');
            if (!Validator::isEmail($emailRaw)) {
                Response::fail(400, 'VALIDATION_ERROR', 'Please enter a valid email address');
            }
            $email = strtolower(trim($emailRaw));
            $guard = SecurityMiddleware::checkRecoveryRequestGuard($email);
            if (!$guard['allowed']) {
                Response::fail(429, (string) $guard['code'], (string) $guard['message'], [
                    'retryAfterSeconds' => $guard['retryAfterSeconds'],
                ]);
            }
            $recState = SecurityMiddleware::recordRecoveryRequest($email);

            $user = Db::queryOne('SELECT id, full_name, email, is_active FROM users WHERE email = ?', [$email]);
            if ($user && !empty($user['is_active'])) {
                $code = self::generateSixDigitCode();
                SecurityMiddleware::clearFailedOtp($email, 'PASSWORD_RESET');
                Db::execute("UPDATE security_tokens SET used_at = NOW(3) WHERE user_id = ? AND purpose = 'PASSWORD_RESET' AND used_at IS NULL", [$user['id']]);
                Db::execute(
                    "INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
                     VALUES (?, ?, 'PASSWORD_RESET', ?, DATE_ADD(NOW(3), INTERVAL 15 MINUTE))",
                    [Db::uuid(), $user['id'], self::hashCode($code)]
                );
                AuditService::record((string) $user['id'], 'PASSWORD_RESET_REQUESTED', 'user', (string) $user['id']);
                MailTemplatesService::sendPasswordResetCode((string) $user['email'], (string) $user['full_name'], $code, $req->ip);
            }

            Response::ok([
                'sent' => true,
                'cooldownSeconds' => !empty($recState['banned']) ? $recState['retryAfterSeconds'] : 30,
                'tempBanMinutes' => !empty($recState['banned']) ? $recState['banMinutes'] : null,
                'message' => !empty($recState['banned'])
                    ? "Reset code sent. Note: further requests are paused for {$recState['banMinutes']} minutes due to repeated attempts."
                    : 'If an active account exists for this email, a 6-digit reset code has been sent. You can request another code after 30 seconds.',
            ]);
        });

        $router->post('/api/v1/auth/reset-password', SecurityMiddleware::authRecoveryLimiter(), static function (Request $req): void {
            $emailRaw = (string) ($req->body['email'] ?? '');
            $code = (string) ($req->body['code'] ?? '');
            $newPassword = (string) ($req->body['newPassword'] ?? '');
            if (!Validator::isEmail($emailRaw) || strlen($code) < 6 || strlen($code) > 12 || strlen($newPassword) < 8) {
                Response::fail(400, 'VALIDATION_ERROR', 'Valid email, 6-digit code, and newPassword (min 8 chars) are required');
            }
            $email = strtolower(trim($emailRaw));
            if (SecurityMiddleware::checkOtpLockout($email, 'PASSWORD_RESET')) {
                Response::fail(429, 'OTP_LOCKED', 'Too many wrong reset codes. Please wait 15 minutes and request a new code.');
            }
            $pwErr = SecurityMiddleware::validatePasswordStrength($newPassword);
            if ($pwErr !== null) {
                Response::fail(400, 'WEAK_PASSWORD', $pwErr);
            }

            $user = Db::queryOne('SELECT id, full_name, email FROM users WHERE email = ? AND is_active = 1', [$email]);
            if (!$user) {
                SecurityMiddleware::recordFailedOtp($email, 'PASSWORD_RESET');
                Response::fail(400, 'INVALID_CODE', 'Invalid or expired reset code');
            }
            $tokenRow = Db::queryOne(
                "SELECT id FROM security_tokens
                 WHERE user_id = ? AND purpose = 'PASSWORD_RESET' AND code_hash = ? AND used_at IS NULL AND expires_at > NOW(3)
                 ORDER BY created_at DESC LIMIT 1",
                [$user['id'], self::hashCode($code)]
            );
            if (!$tokenRow) {
                SecurityMiddleware::recordFailedOtp($email, 'PASSWORD_RESET');
                Response::fail(400, 'INVALID_CODE', 'Invalid or expired reset code');
            }
            SecurityMiddleware::clearFailedOtp($email, 'PASSWORD_RESET');

            $newHash = SecurityMiddleware::hashPassword($newPassword);
            Db::withTransaction(static function () use ($tokenRow, $newHash, $user): void {
                Db::execute('UPDATE security_tokens SET used_at = NOW(3) WHERE id = ?', [$tokenRow['id']]);
                Db::execute('UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ?', [$newHash, $user['id']]);
                Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [$user['id']]);
            });
            AuthMiddleware::invalidateUserAuthCache((string) $user['id']);
            AuditService::record((string) $user['id'], 'PASSWORD_RESET_COMPLETED', 'user', (string) $user['id']);
            MailTemplatesService::sendPasswordChangedAlert((string) $user['email'], (string) $user['full_name'], $req->ip);
            Response::ok(['reset' => true, 'message' => 'Password reset successfully. Please sign in with your new password.']);
        });

        $router->post('/api/v1/auth/resend-verification', SecurityMiddleware::authRecoveryLimiter(), static function (Request $req): void {
            $emailRaw = (string) ($req->body['email'] ?? '');
            if (!Validator::isEmail($emailRaw)) {
                Response::fail(400, 'VALIDATION_ERROR', 'Valid email is required');
            }
            $email = strtolower(trim($emailRaw));
            $user = Db::queryOne('SELECT id, full_name, email, email_verified_at FROM users WHERE email = ?', [$email]);
            if ($user && empty($user['email_verified_at'])) {
                $code = self::generateSixDigitCode();
                SecurityMiddleware::clearFailedOtp($email, 'EMAIL_VERIFY');
                Db::execute("UPDATE security_tokens SET used_at = NOW(3) WHERE user_id = ? AND purpose = 'EMAIL_VERIFY' AND used_at IS NULL", [$user['id']]);
                Db::execute(
                    "INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
                     VALUES (?, ?, 'EMAIL_VERIFY', ?, DATE_ADD(NOW(3), INTERVAL 30 MINUTE))",
                    [Db::uuid(), $user['id'], self::hashCode($code)]
                );
                MailTemplatesService::sendEmailVerificationCode((string) $user['email'], (string) $user['full_name'], $code);
            }
            Response::ok(['sent' => true, 'message' => 'If this email is awaiting verification, a 6-digit verification code has been sent.']);
        });

        $router->post('/api/v1/auth/verify-email', SecurityMiddleware::authRecoveryLimiter(), static function (Request $req): void {
            $emailRaw = (string) ($req->body['email'] ?? '');
            $code = (string) ($req->body['code'] ?? '');
            if (!Validator::isEmail($emailRaw) || strlen($code) < 6 || strlen($code) > 12) {
                Response::fail(400, 'VALIDATION_ERROR', 'Valid email and 6-digit code are required');
            }
            $email = strtolower(trim($emailRaw));
            if (SecurityMiddleware::checkOtpLockout($email, 'EMAIL_VERIFY')) {
                Response::fail(429, 'OTP_LOCKED', 'Too many wrong verification codes. Please wait 15 minutes and request a new code.');
            }
            $user = Db::queryOne('SELECT id FROM users WHERE email = ?', [$email]);
            if (!$user) {
                SecurityMiddleware::recordFailedOtp($email, 'EMAIL_VERIFY');
                Response::fail(400, 'INVALID_CODE', 'Invalid or expired verification code');
            }
            $tokenRow = Db::queryOne(
                "SELECT id FROM security_tokens
                 WHERE user_id = ? AND purpose = 'EMAIL_VERIFY' AND code_hash = ? AND used_at IS NULL AND expires_at > NOW(3)
                 ORDER BY created_at DESC LIMIT 1",
                [$user['id'], self::hashCode($code)]
            );
            if (!$tokenRow) {
                SecurityMiddleware::recordFailedOtp($email, 'EMAIL_VERIFY');
                Response::fail(400, 'INVALID_CODE', 'Invalid or expired verification code');
            }
            SecurityMiddleware::clearFailedOtp($email, 'EMAIL_VERIFY');

            Db::withTransaction(static function () use ($tokenRow, $user): void {
                Db::execute('UPDATE security_tokens SET used_at = NOW(3) WHERE id = ?', [$tokenRow['id']]);
                Db::execute('UPDATE users SET email_verified_at = NOW(3) WHERE id = ?', [$user['id']]);
            });
            AuthMiddleware::invalidateUserAuthCache((string) $user['id']);
            AuditService::record((string) $user['id'], 'EMAIL_VERIFIED', 'user', (string) $user['id']);
            Response::ok(['verified' => true, 'message' => 'Your email address has been verified.']);
        });

        // ───────────────────── SESSIONS & SECURITY EVENTS ─────────────────────
        $router->get('/api/v1/auth/sessions', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $sessions = Db::query(
                'SELECT id, user_agent, ip_address, expires_at, revoked_at, created_at
                 FROM refresh_sessions
                 WHERE user_id = ? AND revoked_at IS NULL AND expires_at > NOW(3)
                 ORDER BY created_at DESC LIMIT 25',
                [$req->user['id']]
            );
            Response::ok(['sessions' => $sessions]);
        });

        $router->delete('/api/v1/auth/sessions/:id', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $id = $req->params['id'];
            Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE id = ? AND user_id = ?', [$id, $req->user['id']]);
            AuditService::record($req->user['id'], 'SESSION_REVOKED', 'refresh_session', $id);
            Response::ok(['revoked' => true, 'id' => $id]);
        });

        $router->post('/api/v1/auth/sessions/revoke-all', AuthMiddleware::requireAuth(), static function (Request $req): void {
            Db::withTransaction(static function () use ($req): void {
                Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [$req->user['id']]);
                Db::execute('UPDATE users SET token_version = token_version + 1 WHERE id = ?', [$req->user['id']]);
            });
            AuthMiddleware::invalidateUserAuthCache($req->user['id']);
            AuditService::record($req->user['id'], 'ALL_SESSIONS_REVOKED', 'user', $req->user['id']);
            MailTemplatesService::sendSessionsRevokedAlert((string) $req->user['email'], (string) $req->user['fullName']);
            Response::ok(['revokedAll' => true]);
        });

        $router->get('/api/v1/auth/security-events', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $events = Db::query(
                'SELECT id, action, entity_type, entity_id, created_at
                 FROM audit_logs
                 WHERE actor_user_id = ?
                 ORDER BY created_at DESC LIMIT 20',
                [$req->user['id']]
            );
            Response::ok(['events' => $events]);
        });

        // ───────────────────── ADMIN PASSWORD RESET & SUPER ADMIN IMPERSONATE ─────────────────────
        $router->post('/api/v1/admin/users/:userId/reset-password', AuthMiddleware::requireAuth(), static function (Request $req): void {
            $roles = $req->user['roles'] ?? [];
            $isSuperAdmin = in_array('SUPER_ADMIN', $roles, true);
            $isAdmin = $isSuperAdmin || in_array('ADMIN', $roles, true);
            if (!$isAdmin) {
                Response::fail(403, 'FORBIDDEN', 'Only administrators or Super Admin can change user passwords');
            }

            $newPassword = (string) ($req->body['newPassword'] ?? '');
            $pwErr = SecurityMiddleware::validatePasswordStrength($newPassword);
            if ($pwErr !== null) {
                Response::fail(400, 'WEAK_PASSWORD', $pwErr);
            }

            $target = Db::queryOne('SELECT id, email, full_name, token_version FROM users WHERE id = ?', [$req->params['userId']]);
            if (!$target) {
                Response::fail(404, 'NOT_FOUND', 'User account not found');
            }
            $targetRoles = Db::query('SELECT r.code FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = ?', [$target['id']]);
            $targetIsSuper = false;
            foreach ($targetRoles as $r) {
                if (($r['code'] ?? '') === 'SUPER_ADMIN') {
                    $targetIsSuper = true;
                    break;
                }
            }
            if ($targetIsSuper && !$isSuperAdmin) {
                Response::fail(403, 'FORBIDDEN', 'Only Super Admin can change a Super Admin password');
            }

            $hash = SecurityMiddleware::hashPassword($newPassword);
            Db::withTransaction(static function () use ($hash, $target): void {
                Db::execute('UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ?', [$hash, $target['id']]);
                Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [$target['id']]);
            });
            AuthMiddleware::invalidateUserAuthCache((string) $target['id']);
            AuditService::record($req->user['id'], 'ADMIN_USER_PASSWORD_CHANGED', 'user', (string) $target['id'], ['targetEmail' => $target['email']]);
            MailTemplatesService::sendPasswordChangedAlert((string) $target['email'], (string) $target['full_name'], $req->ip);
            Response::ok(['changed' => true, 'userId' => $target['id'], 'email' => $target['email']]);
        });

        $router->post(
            '/api/v1/admin/users/:userId/impersonate',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req): void {
                $target = Db::queryOne('SELECT id, email, full_name, token_version, is_active FROM users WHERE id = ?', [$req->params['userId']]);
                if (!$target || empty($target['is_active'])) {
                    Response::fail(404, 'NOT_FOUND', 'Active user account not found');
                }
                $tokens = self::issueTokenPair($target, $req);
                $authUser = AuthMiddleware::loadAuthUser((string) $target['id'], (int) $target['token_version']);
                AuthMiddleware::setWebSessionCookie($tokens['accessToken'], $tokens['refreshToken']);

                AuditService::record($req->user['id'], 'SUPER_ADMIN_AUTO_LOGIN', 'user', (string) $target['id'], [
                    'targetEmail' => $target['email'],
                    'targetRoles' => $authUser['roles'] ?? [],
                ]);

                $tRoles = $authUser['roles'] ?? [];
                $isTargetAdmin = in_array('SUPER_ADMIN', $tRoles, true) || in_array('ADMIN', $tRoles, true);
                Response::ok(array_merge($tokens, [
                    'user' => $authUser,
                    'redirectTo' => $isTargetAdmin ? '/admin' : '/portal',
                ]));
            }
        );
    }
}
