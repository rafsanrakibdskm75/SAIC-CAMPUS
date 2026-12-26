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
use Throwable;

final class TeachersRoutes
{
    public static function register(Router $router): void
    {
        $router->get(
            '/api/v1/admin/teachers',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('TEACHER_MANAGE'),
            static function (Request $req): void {
                $search = trim((string) ($req->query['search'] ?? ''));
                $status = trim((string) ($req->query['status'] ?? ''));
                $params = [];
                $whereSql = 'WHERE 1=1';

                if ($search !== '') {
                    $like = Validator::likeContains($search);
                    $whereSql .= ' AND (tp.employee_code = ? OR tp.employee_code LIKE ? OR u.full_name LIKE ? OR u.email LIKE ? OR u.phone LIKE ?)';
                    array_push($params, $search, $like, $like, $like, $like);
                }
                if ($status !== '') {
                    $whereSql .= ' AND u.account_status = ?';
                    $params[] = $status;
                }

                $items = Db::query(
                    "SELECT tp.*, u.full_name, u.email, u.phone, u.account_status,
                            d.code AS department_code, d.name AS department_name,
                            br.code AS branch_code, br.name AS branch_name,
                            gs.code AS guide_section_code, gs.name AS guide_section_name,
                            (SELECT COUNT(*) FROM teacher_assignments ta WHERE ta.teacher_profile_id = tp.id) AS assigned_count,
                            (SELECT GROUP_CONCAT(ta.subject_offering_id) FROM teacher_assignments ta WHERE ta.teacher_profile_id = tp.id) AS assigned_offering_ids
                     FROM teacher_profiles tp
                     JOIN users u ON u.id = tp.user_id
                     JOIN departments d ON d.id = tp.department_id
                     LEFT JOIN branches br ON br.id = tp.branch_id
                     LEFT JOIN sections gs ON gs.id = tp.guide_section_id
                     {$whereSql}
                     ORDER BY (u.account_status = 'PENDING_VERIFICATION') DESC, u.full_name ASC",
                    $params
                );
                Response::ok(['items' => $items, 'total' => count($items)]);
            }
        );

        $router->post(
            '/api/v1/admin/teachers/:id/:action',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('TEACHER_MANAGE'),
            static function (Request $req): void {
                $id = $req->params['id'];
                $action = $req->params['action'];
                if ($action !== 'approve' && $action !== 'reject') {
                    Response::fail(400, 'INVALID_ACTION', 'Use approve or reject');
                }
                $notes = !empty($req->body['notes']) ? trim((string) $req->body['notes']) : null;
                $tp = Db::queryOne(
                    'SELECT tp.id, tp.user_id, tp.employee_code, u.full_name, u.email
                     FROM teacher_profiles tp
                     JOIN users u ON u.id = tp.user_id
                     WHERE tp.id = ?',
                    [$id]
                );
                if (!$tp) {
                    Response::fail(404, 'NOT_FOUND', 'Teacher profile not found');
                }

                $approved = $action === 'approve';
                $nextStatus = $approved ? 'VERIFIED' : 'REJECTED';

                Db::withTransaction(static function () use ($nextStatus, $approved, $tp, $id, $notes): void {
                    Db::execute('UPDATE users SET account_status = ? WHERE id = ?', [$nextStatus, $tp['user_id']]);
                    Db::execute('UPDATE teacher_profiles SET is_active = ? WHERE id = ?', [$approved ? 1 : 0, $id]);
                    Db::execute(
                        "INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
                         VALUES (?, ?, 'GENERAL', ?, ?, ?, '/portal')",
                        [
                            Db::uuid(),
                            $tp['user_id'],
                            $approved ? 'TEACHER_APPROVED' : 'TEACHER_REJECTED',
                            $approved ? 'Your teacher account is confirmed' : 'Update on your teacher registration',
                            $approved
                                ? 'An administrator has confirmed your teacher account. You now have full access to your classes, attendance, and materials.'
                                : 'Your teacher registration was not approved.' . ($notes ? " Note: {$notes}" : ' Please contact the campus office for help.'),
                        ]
                    );
                });

                AuthMiddleware::invalidateUserAuthCache((string) $tp['user_id']);
                AuditService::record(
                    $req->user['id'],
                    $approved ? 'TEACHER_APPROVED' : 'TEACHER_REJECTED',
                    'teacher_profile',
                    $id,
                    ['notes' => $notes]
                );

                MailTemplatesService::sendAccountDecisionEmail(
                    (string) $tp['email'],
                    (string) $tp['full_name'],
                    'Teacher',
                    ($tp['employee_code'] ?? null) ?: 'Assigned',
                    $approved,
                    $notes ?? ''
                );

                Response::ok(['id' => $id, 'status' => $nextStatus]);
            }
        );

        $router->post(
            '/api/v1/admin/teachers',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('TEACHER_MANAGE'),
            static function (Request $req): void {
                $fullName = trim((string) ($req->body['fullName'] ?? ''));
                $email = strtolower(trim((string) ($req->body['email'] ?? '')));
                $password = (string) ($req->body['password'] ?? '');
                $departmentId = (string) ($req->body['departmentId'] ?? '');
                $phone = !empty($req->body['phone']) ? trim((string) $req->body['phone']) : null;
                $employeeCode = !empty($req->body['employeeCode']) ? trim((string) $req->body['employeeCode']) : null;
                $designation = trim((string) ($req->body['designation'] ?? 'Lecturer')) ?: 'Lecturer';
                $qualification = !empty($req->body['qualification']) ? trim((string) $req->body['qualification']) : null;
                $isGuideTeacher = !empty($req->body['isGuideTeacher']);
                $guideSectionId = !empty($req->body['guideSectionId']) ? (string) $req->body['guideSectionId'] : null;

                if (strlen($fullName) < 2 || !Validator::isEmail($email) || strlen($password) < 8 || !Validator::isUuid($departmentId)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid teacher payload');
                }
                if ($guideSectionId !== null && !Validator::isUuid($guideSectionId)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid guideSectionId');
                }

                $exists = Db::queryOne('SELECT id FROM users WHERE email = ?', [$email]);
                if ($exists) {
                    Response::fail(409, 'EMAIL_EXISTS', 'A user with this email already exists');
                }

                $passwordHash = SecurityMiddleware::hashPassword($password);
                $created = Db::withTransaction(static function () use (
                    $email,
                    $phone,
                    $fullName,
                    $passwordHash,
                    $departmentId,
                    $employeeCode,
                    $designation,
                    $qualification,
                    $isGuideTeacher,
                    $guideSectionId
                ): array {
                    $userId = Db::uuid();
                    $teacherId = Db::uuid();
                    Db::execute(
                        "INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
                         VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
                        [$userId, $email, $phone, $fullName, $passwordHash]
                    );
                    $role = Db::queryOne('SELECT id FROM roles WHERE code = ?', ['TEACHER']);
                    if ($role) {
                        Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$userId, $role['id']]);
                    }
                    Db::execute(
                        'INSERT INTO teacher_profiles (id, user_id, department_id, employee_code, designation, qualification, is_guide_teacher, guide_section_id)
                         VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                        [$teacherId, $userId, $departmentId, $employeeCode, $designation, $qualification, $isGuideTeacher ? 1 : 0, $guideSectionId]
                    );
                    return ['userId' => $userId, 'teacherId' => $teacherId];
                });

                AuditService::record(
                    $req->user['id'],
                    'TEACHER_PROVISIONED',
                    'teacher_profile',
                    $created['teacherId'],
                    ['email' => $email, 'isGuideTeacher' => $isGuideTeacher]
                );

                try {
                    SmtpService::sendEmail([
                        'to' => $email,
                        'subject' => 'Welcome to SAIC CAMPUS — Faculty Account Ready',
                        'body' => "Hello {$fullName},\n\nYour SAIC CAMPUS faculty account has been created.\nEmail: {$email}\nDesignation: {$designation}\n\nPlease sign in via the SAIC CAMPUS Mobile App or Portal and change your password.",
                    ]);
                } catch (Throwable) {
                }

                Response::ok($created, 201);
            }
        );

        $router->patch(
            '/api/v1/admin/teachers/:id/guide-teacher',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('TEACHER_MANAGE'),
            static function (Request $req): void {
                $id = $req->params['id'];
                $tp = Db::queryOne('SELECT id, user_id FROM teacher_profiles WHERE id = ?', [$id]);
                if (!$tp) {
                    Response::fail(404, 'NOT_FOUND', 'Teacher profile not found');
                }

                $isGuideTeacher = !empty($req->body['isGuideTeacher']);
                $guideSectionId = !empty($req->body['guideSectionId']) ? trim((string) $req->body['guideSectionId']) : null;

                Db::execute(
                    'UPDATE teacher_profiles SET is_guide_teacher = ?, guide_section_id = ? WHERE id = ?',
                    [$isGuideTeacher ? 1 : 0, $isGuideTeacher ? $guideSectionId : null, $id]
                );
                AuthMiddleware::invalidateUserAuthCache((string) $tp['user_id']);

                AuditService::record(
                    $req->user['id'],
                    'TEACHER_GUIDE_STATUS_UPDATED',
                    'teacher_profile',
                    $id,
                    ['isGuideTeacher' => $isGuideTeacher, 'guideSectionId' => $guideSectionId]
                );
                Response::ok(['id' => $id, 'isGuideTeacher' => $isGuideTeacher, 'guideSectionId' => $isGuideTeacher ? $guideSectionId : null]);
            }
        );

        $router->put(
            '/api/v1/admin/teachers/:id/assignments',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('TEACHER_MANAGE'),
            static function (Request $req): void {
                $id = $req->params['id'];
                $offeringIds = is_array($req->body['subjectOfferingIds'] ?? null) ? $req->body['subjectOfferingIds'] : [];

                Db::withTransaction(static function () use ($id, $offeringIds): void {
                    Db::execute('DELETE FROM teacher_assignments WHERE teacher_profile_id = ?', [$id]);
                    foreach ($offeringIds as $offeringId) {
                        Db::execute(
                            'INSERT IGNORE INTO teacher_assignments (id, teacher_profile_id, subject_offering_id) VALUES (?, ?, ?)',
                            [Db::uuid(), $id, (string) $offeringId]
                        );
                    }
                });
                Response::ok(['teacherProfileId' => $id, 'assignedCount' => count($offeringIds)]);
            }
        );

        $router->put(
            '/api/v1/admin/teachers/:id/permissions',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('TEACHER_MANAGE'),
            static function (Request $req): void {
                $id = $req->params['id'];
                $tp = Db::queryOne('SELECT user_id FROM teacher_profiles WHERE id = ?', [$id]);
                if (!$tp) {
                    Response::fail(404, 'NOT_FOUND', 'Teacher profile not found');
                }
                $codes = is_array($req->body['permissions'] ?? null) ? $req->body['permissions'] : [];

                Db::withTransaction(static function () use ($tp, $codes): void {
                    Db::execute('DELETE FROM user_permissions WHERE user_id = ?', [$tp['user_id']]);
                    foreach ($codes as $code) {
                        $perm = Db::queryOne('SELECT id FROM permissions WHERE code = ?', [(string) $code]);
                        if ($perm) {
                            Db::execute(
                                'INSERT IGNORE INTO user_permissions (user_id, permission_id) VALUES (?, ?)',
                                [$tp['user_id'], $perm['id']]
                            );
                        }
                    }
                });
                AuthMiddleware::invalidateUserAuthCache((string) $tp['user_id']);
                Response::ok(['teacherProfileId' => $id, 'permissions' => $codes]);
            }
        );

        $router->get(
            '/api/v1/teachers/me/assignments',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $tp = Db::queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [$req->user['id']]);
                if (!$tp) {
                    Response::ok(['items' => []]);
                }
                $items = Db::query(
                    'SELECT ta.id, o.id AS subject_offering_id, s.code AS subject_code, s.name AS subject_name,
                            sec.id AS section_id, sec.code AS section_code, sec.name AS section_name, t.name AS term_name
                     FROM teacher_assignments ta
                     JOIN subject_offerings o ON o.id = ta.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     JOIN sections sec ON sec.id = o.section_id
                     JOIN academic_terms t ON t.id = o.term_id
                     WHERE ta.teacher_profile_id = ?',
                    [$tp['id']]
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->get(
            '/api/v1/teachers/me/classes/:sectionId',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $sectionId = $req->params['sectionId'];
                if (!AuthMiddleware::isAdminOrHigher($req->user)) {
                    $tp = Db::queryOne('SELECT id, is_guide_teacher, guide_section_id FROM teacher_profiles WHERE user_id = ? LIMIT 1', [$req->user['id']]);
                    $isGuide = $tp && !empty($tp['is_guide_teacher']) && (string) ($tp['guide_section_id'] ?? '') === $sectionId;
                    $hasOffering = $tp && Db::queryOne(
                        'SELECT ta.id FROM teacher_assignments ta
                         JOIN subject_offerings o ON o.id = ta.subject_offering_id
                         WHERE ta.teacher_profile_id = ? AND o.section_id = ? LIMIT 1',
                        [$tp['id'], $sectionId]
                    ) !== null;
                    if (!$isGuide && !$hasOffering) {
                        Response::fail(403, 'FORBIDDEN', 'You are not assigned to this section');
                    }
                }
                $students = Db::query(
                    "SELECT sp.id AS student_profile_id, sp.student_id_number, sp.verified_student_id_number, u.full_name, u.email
                     FROM student_profiles sp
                     JOIN users u ON u.id = sp.user_id
                     WHERE sp.section_id = ? AND u.account_status = 'VERIFIED'
                     ORDER BY sp.student_id_number ASC",
                    [$sectionId]
                );
                Response::ok(['sectionId' => $sectionId, 'students' => $students]);
            }
        );
    }
}
