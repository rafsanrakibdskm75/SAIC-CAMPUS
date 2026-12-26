<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Core\Validator;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Middleware\SecurityMiddleware;
use SaicCampus\Services\AuditService;
use SaicCampus\Services\MailTemplatesService;
use SaicCampus\Services\SmtpService;
use SaicCampus\Services\StorageService;
use Throwable;

final class StudentsRoutes
{
    public static function register(Router $router): void
    {
        $uploadCollegeId = StorageService::uploadSingle('collegeIdImage', 'college-ids', 5 * 1024 * 1024);

        // Student verification status & resubmit
        $router->get(
            '/api/v1/verification/status',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $profile = Db::queryOne('SELECT * FROM student_profiles WHERE user_id = ?', [$req->user['id']]);
                if (!$profile) {
                    Response::fail(404, 'NOT_FOUND', 'Student profile not found');
                }
                $latest = Db::queryOne(
                    'SELECT * FROM verification_requests WHERE student_profile_id = ? ORDER BY created_at DESC LIMIT 1',
                    [$profile['id']]
                );
                if ($latest) {
                    $latest['collegeIdDownloadUrl'] = StorageService::createSignedDownloadUrl((string) $latest['college_id_storage_key']);
                }
                Response::ok([
                    'accountStatus' => $req->user['accountStatus'],
                    'studentIdNumber' => $profile['student_id_number'],
                    'verifiedStudentIdNumber' => $profile['verified_student_id_number'],
                    'latestRequest' => $latest,
                ]);
            }
        );

        $router->post(
            '/api/v1/verification/resubmit',
            AuthMiddleware::requireAuth(),
            $uploadCollegeId,
            static function (Request $req): void {
                $profile = Db::queryOne('SELECT * FROM student_profiles WHERE user_id = ?', [$req->user['id']]);
                if (!$profile) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(404, 'NOT_FOUND', 'Student profile not found');
                }

                $newStudentId = trim((string) (($req->body['studentIdNumber'] ?? '') ?: $profile['student_id_number']));
                $storageKey = $req->uploadedFile ? StorageService::toStorageKey((string) $req->uploadedFile['path']) : null;
                $prev = Db::queryOne(
                    'SELECT college_id_storage_key FROM verification_requests WHERE student_profile_id = ? ORDER BY created_at DESC LIMIT 1',
                    [$profile['id']]
                );
                $finalKey = $storageKey ?: ($prev['college_id_storage_key'] ?? null);
                if (!$finalKey) {
                    Response::fail(400, 'MISSING_COLLEGE_ID', 'College ID image is required');
                }

                $reqId = Db::uuid();
                Db::withTransaction(static function () use ($newStudentId, $profile, $req, $reqId, $finalKey): void {
                    Db::execute('UPDATE student_profiles SET student_id_number = ? WHERE id = ?', [$newStudentId, $profile['id']]);
                    Db::execute("UPDATE users SET account_status = 'PENDING_VERIFICATION' WHERE id = ?", [$req->user['id']]);
                    Db::execute(
                        "INSERT INTO verification_requests (id, student_profile_id, submitted_student_id, college_id_storage_key, status)
                         VALUES (?, ?, ?, ?, 'PENDING_VERIFICATION')",
                        [$reqId, $profile['id'], $newStudentId, $finalKey]
                    );
                });
                AuthMiddleware::invalidateUserAuthCache($req->user['id']);
                Response::ok(['verificationRequestId' => $reqId, 'status' => 'PENDING_VERIFICATION'], 201);
            }
        );

        // Admin verification queue
        $router->get(
            '/api/v1/admin/verifications',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('STUDENT_VERIFY'),
            static function (Request $req): void {
                $status = !empty($req->query['status']) ? (string) $req->query['status'] : null;
                $whereSql = $status ? 'WHERE vr.status = ?' : '';
                $rows = Db::query(
                    "SELECT vr.*, sp.student_id_number, u.full_name, u.email, u.phone,
                            d.code AS department_code, d.name AS department_name, b.code AS batch_code, s.code AS section_code
                     FROM verification_requests vr
                     JOIN student_profiles sp ON sp.id = vr.student_profile_id
                     JOIN users u ON u.id = sp.user_id
                     JOIN departments d ON d.id = sp.department_id
                     JOIN batches b ON b.id = sp.batch_id
                     JOIN sections s ON s.id = sp.section_id
                     {$whereSql}
                     ORDER BY vr.created_at DESC
                     LIMIT 100",
                    $status ? [$status] : []
                );
                $items = array_map(static function (array $r): array {
                    $r['collegeIdDownloadUrl'] = StorageService::createSignedDownloadUrl((string) $r['college_id_storage_key']);
                    return $r;
                }, $rows);
                Response::ok(['items' => $items, 'total' => count($items)]);
            }
        );

        $router->post(
            '/api/v1/admin/verifications/:id/:action',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('STUDENT_VERIFY'),
            static function (Request $req): void {
                $id = $req->params['id'];
                $action = $req->params['action'];
                $notes = !empty($req->body['notes']) ? trim((string) $req->body['notes']) : null;

                $vr = Db::queryOne(
                    'SELECT vr.*, sp.user_id, u.email, u.full_name
                     FROM verification_requests vr
                     JOIN student_profiles sp ON sp.id = vr.student_profile_id
                     JOIN users u ON u.id = sp.user_id
                     WHERE vr.id = ?',
                    [$id]
                );
                if (!$vr) {
                    Response::fail(404, 'NOT_FOUND', 'Verification request not found');
                }

                $nextStatus = match ($action) {
                    'under-review' => 'UNDER_REVIEW',
                    'approve' => 'VERIFIED',
                    'reject' => 'REJECTED',
                    default => null,
                };
                if ($nextStatus === null) {
                    Response::fail(400, 'INVALID_ACTION', 'Action must be under-review, approve, or reject');
                }
                if (in_array((string) $vr['status'], ['VERIFIED', 'REJECTED'], true)) {
                    Response::fail(409, 'ALREADY_DECIDED', 'This verification is already ' . $vr['status']);
                }

                Db::withTransaction(static function () use ($nextStatus, $req, $notes, $id, $vr): void {
                    Db::execute(
                        'UPDATE verification_requests SET status = ?, reviewer_user_id = ?, review_notes = ?, reviewed_at = NOW(3) WHERE id = ?',
                        [$nextStatus, $req->user['id'], $notes, $id]
                    );
                    Db::execute('UPDATE users SET account_status = ? WHERE id = ?', [$nextStatus, $vr['user_id']]);
                    if ($nextStatus === 'VERIFIED') {
                        Db::execute(
                            'UPDATE student_profiles SET verified_student_id_number = ? WHERE id = ?',
                            [$vr['submitted_student_id'], $vr['student_profile_id']]
                        );
                    }
                });

                AuthMiddleware::invalidateUserAuthCache((string) $vr['user_id']);
                AuditService::record(
                    $req->user['id'],
                    "STUDENT_VERIFICATION_{$nextStatus}",
                    'verification_request',
                    $id,
                    ['notes' => $notes]
                );

                if ($nextStatus === 'VERIFIED' || $nextStatus === 'REJECTED') {
                    MailTemplatesService::sendAccountDecisionEmail(
                        (string) $vr['email'],
                        (string) $vr['full_name'],
                        'Student',
                        (string) $vr['submitted_student_id'],
                        $nextStatus === 'VERIFIED',
                        $notes ?? ''
                    );
                }

                Response::ok(['id' => $id, 'status' => $nextStatus]);
            }
        );

        // Admin Students Directory
        $router->get(
            '/api/v1/admin/students',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('STUDENT_MANAGE'),
            static function (Request $req): void {
                $search = !empty($req->query['search']) ? Validator::likeContains(trim((string) $req->query['search'])) : null;
                $limit = min(max(1, (int) ($req->query['limit'] ?? 50)), 200);
                $params = [];
                $whereSql = 'WHERE 1=1';

                if ($search !== null) {
                    $whereSql .= ' AND (u.full_name LIKE ? OR u.email LIKE ? OR sp.student_id_number LIKE ?)';
                    array_push($params, $search, $search, $search);
                }
                if (!empty($req->query['departmentId'])) {
                    $whereSql .= ' AND sp.department_id = ?';
                    $params[] = (string) $req->query['departmentId'];
                }

                $items = Db::query(
                    "SELECT sp.id, sp.student_id_number, sp.verified_student_id_number, sp.program_id, sp.department_id,
                            sp.session_id, sp.batch_id, sp.section_id,
                            u.id AS user_id, u.full_name, u.email, u.phone, u.account_status,
                            p.code AS program_code, d.code AS department_code, d.name AS department_name,
                            b.code AS batch_code, s.code AS section_code
                     FROM student_profiles sp
                     JOIN users u ON u.id = sp.user_id
                     JOIN programs p ON p.id = sp.program_id
                     JOIN departments d ON d.id = sp.department_id
                     JOIN batches b ON b.id = sp.batch_id
                     JOIN sections s ON s.id = sp.section_id
                     {$whereSql}
                     ORDER BY sp.created_at DESC
                     LIMIT ?",
                    array_merge($params, [$limit])
                );
                $countRow = Db::queryOne(
                    "SELECT COUNT(*) AS total FROM student_profiles sp JOIN users u ON u.id = sp.user_id {$whereSql}",
                    $params
                );
                Response::ok(['items' => $items, 'total' => (int) ($countRow['total'] ?? 0)]);
            }
        );

        $router->patch(
            '/api/v1/admin/students/:profileId/enrollment',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('STUDENT_MANAGE'),
            static function (Request $req): void {
                $profileId = $req->params['profileId'];
                Db::execute(
                    'UPDATE student_profiles
                     SET program_id = COALESCE(?, program_id),
                         department_id = COALESCE(?, department_id),
                         session_id = COALESCE(?, session_id),
                         batch_id = COALESCE(?, batch_id),
                         section_id = COALESCE(?, section_id)
                     WHERE id = ?',
                    [
                        ($req->body['programId'] ?? null) ?: null,
                        ($req->body['departmentId'] ?? null) ?: null,
                        ($req->body['sessionId'] ?? null) ?: null,
                        ($req->body['batchId'] ?? null) ?: null,
                        ($req->body['sectionId'] ?? null) ?: null,
                        $profileId,
                    ]
                );
                AuditService::record($req->user['id'], 'STUDENT_ENROLLMENT_UPDATED', 'student_profile', $profileId);
                Response::ok(Db::queryOne('SELECT * FROM student_profiles WHERE id = ?', [$profileId]));
            }
        );

        // Pre-registered students & provisioning (Admin + Guide Teacher)
        $router->get(
            ['/api/v1/admin/students/pre-registered', '/api/v1/teachers/me/students/pre-registered'],
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireStudentProvisionAccess(),
            static function (Request $req): void {
                $search = !empty($req->query['search']) ? Validator::likeContains(trim((string) $req->query['search'])) : null;
                $params = [];
                $whereSql = 'WHERE 1=1';

                if ($search !== null) {
                    $whereSql .= ' AND (prs.full_name LIKE ? OR prs.student_id_number LIKE ? OR prs.phone LIKE ?)';
                    array_push($params, $search, $search, $search);
                }
                if (!empty($req->query['departmentId'])) {
                    $whereSql .= ' AND prs.department_id = ?';
                    $params[] = (string) $req->query['departmentId'];
                }
                $isAdminActor = AuthMiddleware::isAdminOrHigher($req->user)
                    || in_array('STUDENT_MANAGE', $req->user['permissions'] ?? [], true);
                if (!$isAdminActor) {
                    $guideSectionId = (string) ($req->user['guideSectionId'] ?? '');
                    if ($guideSectionId === '') {
                        Response::ok(['items' => [], 'total' => 0]);
                    }
                    $whereSql .= ' AND prs.section_id = ?';
                    $params[] = $guideSectionId;
                } elseif (!empty($req->query['sectionId'])) {
                    $whereSql .= ' AND prs.section_id = ?';
                    $params[] = (string) $req->query['sectionId'];
                }
                if (($req->query['unclaimedOnly'] ?? '') === 'true') {
                    $whereSql .= ' AND prs.claimed_by_user_id IS NULL';
                }

                $items = Db::query(
                    "SELECT prs.*,
                            p.code AS program_code, p.name AS program_name,
                            d.code AS department_code, d.name AS department_name,
                            ses.code AS session_code, ses.name AS session_name,
                            b.code AS batch_code, b.name AS batch_name,
                            sec.code AS section_code, sec.name AS section_name,
                            creator.full_name AS created_by_name,
                            claimer.email AS claimed_email
                     FROM pre_registered_students prs
                     JOIN programs p ON p.id = prs.program_id
                     JOIN departments d ON d.id = prs.department_id
                     JOIN academic_sessions ses ON ses.id = prs.session_id
                     JOIN batches b ON b.id = prs.batch_id
                     JOIN sections sec ON sec.id = prs.section_id
                     LEFT JOIN users creator ON creator.id = prs.created_by_user_id
                     LEFT JOIN users claimer ON claimer.id = prs.claimed_by_user_id
                     {$whereSql}
                     ORDER BY prs.created_at DESC
                     LIMIT 200",
                    $params
                );
                Response::ok(['items' => $items, 'total' => count($items)]);
            }
        );

        $router->post(
            ['/api/v1/admin/students/pre-register', '/api/v1/teachers/me/students/pre-register'],
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireStudentProvisionAccess(),
            static function (Request $req): void {
                $b = $req->body;
                $studentIdNumber = trim((string) ($b['studentIdNumber'] ?? ''));
                $fullName = trim((string) ($b['fullName'] ?? ''));
                $phone = !empty($b['phone']) ? trim((string) $b['phone']) : null;
                $guardianPhone = !empty($b['guardianPhone']) ? trim((string) $b['guardianPhone']) : null;
                $programId = (string) ($b['programId'] ?? '');
                $departmentId = (string) ($b['departmentId'] ?? '');
                $sessionId = (string) ($b['sessionId'] ?? '');
                $batchId = (string) ($b['batchId'] ?? '');
                $sectionId = (string) ($b['sectionId'] ?? '');
                $branchId = !empty($b['branchId']) ? (string) $b['branchId'] : null;
                $termId = !empty($b['termId']) ? (string) $b['termId'] : null;
                $createAccount = !empty($b['createAccount']);
                $emailRaw = trim((string) ($b['email'] ?? ''));
                $password = (string) ($b['password'] ?? '');

                if (
                    strlen($studentIdNumber) < 2 || strlen($studentIdNumber) > 64 ||
                    strlen($fullName) < 2 || strlen($fullName) > 160 ||
                    !Validator::isUuid($programId) || !Validator::isUuid($departmentId) ||
                    !Validator::isUuid($sessionId) || !Validator::isUuid($batchId) || !Validator::isUuid($sectionId)
                ) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid student information fields');
                }

                $isAdminActor = AuthMiddleware::isAdminOrHigher($req->user)
                    || in_array('STUDENT_MANAGE', $req->user['permissions'] ?? [], true);
                if (!$isAdminActor) {
                    $guideSectionId = (string) ($req->user['guideSectionId'] ?? '');
                    if ($guideSectionId === '' || $sectionId !== $guideSectionId) {
                        Response::fail(403, 'FORBIDDEN', 'Guide Teachers can only pre-register students in their assigned guide section');
                    }
                }

                if ($createAccount && (!Validator::isEmail($emailRaw) || strlen($password) < 8)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Valid email and password (min 8 chars) are required to create a student account');
                }

                if (Db::queryOne('SELECT id FROM pre_registered_students WHERE student_id_number = ?', [$studentIdNumber])) {
                    Response::fail(409, 'STUDENT_ID_EXISTS', 'A student record with this College Student ID / Roll already exists');
                }
                if (Db::queryOne('SELECT id FROM student_profiles WHERE student_id_number = ? OR verified_student_id_number = ?', [$studentIdNumber, $studentIdNumber])) {
                    Response::fail(409, 'STUDENT_ID_EXISTS', 'A registered student account with this College Student ID / Roll already exists');
                }

                $email = $createAccount ? strtolower($emailRaw) : null;
                if ($email !== null && Db::queryOne('SELECT id FROM users WHERE email = ?', [$email])) {
                    Response::fail(409, 'EMAIL_EXISTS', 'A user account with this email already exists');
                }

                try {
                    $defaultBranch = Db::queryOne('SELECT id FROM branches WHERE is_active = 1 ORDER BY is_default DESC, created_at ASC LIMIT 1');
                } catch (Throwable) {
                    $defaultBranch = null;
                }
                $resolvedBranchId = $branchId ?: ($defaultBranch['id'] ?? null);
                $passwordHash = $createAccount ? SecurityMiddleware::hashPassword($password) : null;

                $result = Db::withTransaction(static function () use (
                    $createAccount,
                    $email,
                    $phone,
                    $fullName,
                    $passwordHash,
                    $studentIdNumber,
                    $programId,
                    $departmentId,
                    $sessionId,
                    $batchId,
                    $sectionId,
                    $resolvedBranchId,
                    $termId,
                    $guardianPhone,
                    $req
                ): array {
                    $preId = Db::uuid();
                    $userId = null;
                    $profileId = null;

                    if ($createAccount) {
                        $userId = Db::uuid();
                        $profileId = Db::uuid();
                        Db::execute(
                            "INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
                             VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
                            [$userId, $email, $phone, $fullName, $passwordHash]
                        );
                        $studentRole = Db::queryOne('SELECT id FROM roles WHERE code = ?', ['STUDENT']);
                        if ($studentRole) {
                            Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$userId, $studentRole['id']]);
                        }
                        Db::execute(
                            'INSERT INTO student_profiles
                               (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, guardian_phone)
                             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                            [$profileId, $userId, $studentIdNumber, $studentIdNumber, $programId, $departmentId, $sessionId, $batchId, $sectionId, $resolvedBranchId, $termId, $guardianPhone]
                        );
                    }

                    Db::execute(
                        'INSERT INTO pre_registered_students
                           (id, student_id_number, full_name, phone, guardian_phone, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, created_by_user_id, claimed_by_user_id, claimed_at)
                         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                        [$preId, $studentIdNumber, $fullName, $phone, $guardianPhone, $programId, $departmentId, $sessionId, $batchId, $sectionId, $resolvedBranchId, $termId, $req->user['id'], $userId, $userId ? Db::nowUtc() : null]
                    );

                    return ['preId' => $preId, 'userId' => $userId, 'profileId' => $profileId];
                });

                AuditService::record(
                    $req->user['id'],
                    $createAccount ? 'STUDENT_ACCOUNT_PROVISIONED' : 'STUDENT_PRE_REGISTERED',
                    'pre_registered_student',
                    $result['preId'],
                    ['studentIdNumber' => $studentIdNumber, 'createAccount' => $createAccount, 'email' => $email]
                );

                if ($createAccount && $email !== null) {
                    try {
                        SmtpService::sendEmail([
                            'to' => $email,
                            'subject' => 'Welcome to SAIC CAMPUS — Student Account Ready',
                            'body' => "Hello {$fullName},\n\nYour SAIC CAMPUS student account (ID: {$studentIdNumber}) has been created and verified by your institution.\nEmail: {$email}\n\nYou can now sign in on the SAIC CAMPUS website or mobile app and change your password anytime.",
                        ]);
                    } catch (Throwable) {
                    }
                }

                Response::ok([
                    'id' => $result['preId'],
                    'userId' => $result['userId'],
                    'profileId' => $result['profileId'],
                    'accountCreated' => $createAccount,
                ], 201);
            }
        );

        $router->post(
            ['/api/v1/admin/students/create-account', '/api/v1/teachers/me/students/create-account'],
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireStudentProvisionAccess(),
            static function (Request $req): void {
                $studentIdNumber = trim((string) ($req->body['studentIdNumber'] ?? ''));
                $email = strtolower(trim((string) ($req->body['email'] ?? '')));
                $password = (string) ($req->body['password'] ?? '');
                $phone = !empty($req->body['phone']) ? trim((string) $req->body['phone']) : null;

                if (strlen($studentIdNumber) < 2 || !Validator::isEmail($email) || strlen($password) < 8) {
                    Response::fail(400, 'VALIDATION_ERROR', 'studentIdNumber, valid email, and password (min 8 chars) are required');
                }

                $preReg = Db::queryOne('SELECT * FROM pre_registered_students WHERE student_id_number = ? LIMIT 1', [$studentIdNumber]);
                if (!$preReg) {
                    Response::fail(404, 'NOT_FOUND', 'Pre-registered student record not found for this College Student ID / Roll');
                }
                $isAdminActor = AuthMiddleware::isAdminOrHigher($req->user)
                    || in_array('STUDENT_MANAGE', $req->user['permissions'] ?? [], true);
                if (!$isAdminActor && (string) ($preReg['section_id'] ?? '') !== (string) ($req->user['guideSectionId'] ?? '')) {
                    Response::fail(403, 'FORBIDDEN', 'Guide Teachers can only activate students in their assigned guide section');
                }
                if (!empty($preReg['claimed_by_user_id'])) {
                    Response::fail(409, 'ALREADY_CLAIMED', 'This student already has an active account');
                }
                if (Db::queryOne('SELECT id FROM users WHERE email = ?', [$email])) {
                    Response::fail(409, 'EMAIL_EXISTS', 'A user account with this email already exists');
                }

                $passwordHash = SecurityMiddleware::hashPassword($password);
                $created = Db::withTransaction(static function () use ($email, $phone, $preReg, $passwordHash): array {
                    $userId = Db::uuid();
                    $profileId = Db::uuid();
                    Db::execute(
                        "INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
                         VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
                        [$userId, $email, $phone ?: ($preReg['phone'] ?? null), $preReg['full_name'], $passwordHash]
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
                    Db::execute(
                        'UPDATE pre_registered_students SET claimed_by_user_id = ?, claimed_at = NOW(3) WHERE id = ?',
                        [$userId, $preReg['id']]
                    );
                    return ['userId' => $userId, 'profileId' => $profileId];
                });

                AuditService::record(
                    $req->user['id'],
                    'STUDENT_ACCOUNT_CREATED_FROM_PREREG',
                    'student_profile',
                    $created['profileId'],
                    ['studentIdNumber' => $studentIdNumber, 'email' => $email]
                );

                try {
                    SmtpService::sendEmail([
                        'to' => $email,
                        'subject' => 'Welcome to SAIC CAMPUS — Student Account Ready',
                        'body' => "Hello {$preReg['full_name']},\n\nYour SAIC CAMPUS student account (ID: {$studentIdNumber}) has been activated by your Guide Teacher / Administrator.\nEmail: {$email}\n\nSign in anytime via the SAIC CAMPUS website or mobile app.",
                    ]);
                } catch (Throwable) {
                }

                Response::ok($created, 201);
            }
        );

        $router->delete(
            ['/api/v1/admin/students/pre-registered/:id', '/api/v1/teachers/me/students/pre-registered/:id'],
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireStudentProvisionAccess(),
            static function (Request $req): void {
                $id = $req->params['id'];
                $row = Db::queryOne('SELECT id, section_id, claimed_by_user_id FROM pre_registered_students WHERE id = ?', [$id]);
                if (!$row) {
                    Response::fail(404, 'NOT_FOUND', 'Pre-registered student record not found');
                }
                $isAdminActor = AuthMiddleware::isAdminOrHigher($req->user)
                    || in_array('STUDENT_MANAGE', $req->user['permissions'] ?? [], true);
                if (!$isAdminActor && (string) ($row['section_id'] ?? '') !== (string) ($req->user['guideSectionId'] ?? '')) {
                    Response::fail(403, 'FORBIDDEN', 'Guide Teachers can only remove students in their assigned guide section');
                }
                if (!empty($row['claimed_by_user_id'])) {
                    Response::fail(400, 'ALREADY_CLAIMED', 'Cannot delete a student record that already has a registered account');
                }
                Db::execute('DELETE FROM pre_registered_students WHERE id = ?', [$id]);
                Response::ok(['deleted' => true]);
            }
        );

        // Student self academic & teachers directory
        $router->get(
            '/api/v1/students/me/academic',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireVerifiedStudent(),
            static function (Request $req): void {
                $profile = Db::queryOne(
                    'SELECT sp.*, p.code AS program_code, p.name AS program_name,
                            d.code AS department_code, d.name AS department_name,
                            ses.code AS session_code, b.code AS batch_code, sec.code AS section_code
                     FROM student_profiles sp
                     JOIN programs p ON p.id = sp.program_id
                     JOIN departments d ON d.id = sp.department_id
                     JOIN academic_sessions ses ON ses.id = sp.session_id
                     JOIN batches b ON b.id = sp.batch_id
                     JOIN sections sec ON sec.id = sp.section_id
                     WHERE sp.user_id = ?',
                    [$req->user['id']]
                );
                if (!$profile) {
                    Response::fail(404, 'NOT_FOUND', 'Student profile not found');
                }
                Response::ok($profile);
            }
        );

        $router->get(
            '/api/v1/students/me/teachers',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireVerifiedStudent(),
            static function (Request $req): void {
                $search = !empty($req->query['search']) ? Validator::likeContains(trim((string) $req->query['search'])) : null;
                $params = [];
                $whereSql = "WHERE tp.is_active = 1 AND u.is_active = 1 AND u.account_status = 'VERIFIED'";
                if (!empty($req->query['departmentId'])) {
                    $whereSql .= ' AND tp.department_id = ?';
                    $params[] = (string) $req->query['departmentId'];
                }
                if ($search !== null) {
                    $whereSql .= ' AND (u.full_name LIKE ? OR tp.designation LIKE ? OR d.name LIKE ?)';
                    array_push($params, $search, $search, $search);
                }
                $items = Db::query(
                    "SELECT tp.id, tp.designation, tp.qualification, u.full_name, d.id AS department_id, d.code AS department_code, d.name AS department_name
                     FROM teacher_profiles tp
                     JOIN users u ON u.id = tp.user_id
                     JOIN departments d ON d.id = tp.department_id
                     {$whereSql}
                     ORDER BY u.full_name ASC",
                    $params
                );
                Response::ok(['items' => $items]);
            }
        );
    }
}
