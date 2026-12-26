<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use RuntimeException;
use SaicCampus\Core\Cache;
use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Services\AuditService;
use Throwable;

final class AcademicsRoutes
{
    /** @return array<string, mixed> */
    private static function loadHierarchy(bool $activeOnly): array
    {
        $key = $activeOnly ? 'academics:catalog' : 'academics:overview';
        $cached = Cache::get($key);
        if (is_array($cached)) {
            return $cached;
        }

        $where = $activeOnly ? 'WHERE is_active = 1' : '';
        $institution = Db::queryOne('SELECT * FROM institutions WHERE is_active = 1 LIMIT 1');
        try {
            $branches = Db::query("SELECT * FROM branches {$where} ORDER BY is_default DESC, name ASC");
        } catch (Throwable) {
            $branches = [];
        }
        $programs = Db::query("SELECT * FROM programs {$where} ORDER BY code ASC");
        $departments = Db::query("SELECT * FROM departments {$where} ORDER BY code ASC");
        $sessions = Db::query("SELECT * FROM academic_sessions {$where} ORDER BY is_current DESC, code DESC");
        $terms = Db::query("SELECT * FROM academic_terms {$where} ORDER BY sequence_order ASC");
        $batches = Db::query("SELECT * FROM batches {$where} ORDER BY code ASC");
        $sections = Db::query("SELECT * FROM sections {$where} ORDER BY code ASC");
        $subjects = Db::query("SELECT * FROM subjects {$where} ORDER BY code ASC");
        $offerWhere = $activeOnly ? 'WHERE o.is_active = 1' : '';
        $offerings = Db::query(
            "SELECT o.*, s.code AS subject_code, s.name AS subject_name, t.name AS term_name, sec.code AS section_code, sec.name AS section_name
             FROM subject_offerings o
             JOIN subjects s ON s.id = o.subject_id
             JOIN academic_terms t ON t.id = o.term_id
             JOIN sections sec ON sec.id = o.section_id
             {$offerWhere}
             ORDER BY o.created_at DESC"
        );

        $result = [
            'institution' => $institution,
            'branches' => $branches,
            'programs' => $programs,
            'departments' => $departments,
            'sessions' => $sessions,
            'terms' => $terms,
            'batches' => $batches,
            'sections' => $sections,
            'subjects' => $subjects,
            'offerings' => $offerings,
        ];
        Cache::set($key, $result, 60_000);
        return $result;
    }

    public static function register(Router $router): void
    {
        $router->get('/api/v1/academics/catalog', static function (Request $req): void {
            Response::ok(self::loadHierarchy(true));
        });

        $router->get(
            '/api/v1/admin/academics/overview',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
            static function (Request $req): void {
                Response::ok(self::loadHierarchy(false));
            }
        );

        $entities = [
            'branches' => [
                'table' => 'branches',
                'insert' => static function (array $body): string {
                    $inst = Db::queryOne('SELECT id FROM institutions WHERE is_active = 1 LIMIT 1');
                    $id = Db::uuid();
                    if (!empty($body['isDefault'])) {
                        Db::execute('UPDATE branches SET is_default = 0');
                    }
                    Db::execute(
                        'INSERT INTO branches (id, institution_id, code, name, address, is_default) VALUES (?, ?, ?, ?, ?, ?)',
                        [
                            $id,
                            ($body['institutionId'] ?? null) ?: ($inst['id'] ?? null),
                            strtoupper(trim((string) ($body['code'] ?? ''))),
                            trim((string) ($body['name'] ?? '')),
                            !empty($body['address']) ? trim((string) $body['address']) : null,
                            !empty($body['isDefault']) ? 1 : 0,
                        ]
                    );
                    return $id;
                },
            ],
            'programs' => [
                'table' => 'programs',
                'insert' => static function (array $body): string {
                    $inst = Db::queryOne('SELECT id FROM institutions WHERE is_active = 1 LIMIT 1');
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO programs (id, institution_id, code, name, degree_level, duration_terms) VALUES (?, ?, ?, ?, ?, ?)',
                        [
                            $id,
                            ($body['institutionId'] ?? null) ?: ($inst['id'] ?? null),
                            strtoupper(trim((string) ($body['code'] ?? ''))),
                            (string) ($body['name'] ?? ''),
                            (string) ($body['degreeLevel'] ?? 'DIPLOMA'),
                            (int) ($body['durationTerms'] ?? 8),
                        ]
                    );
                    return $id;
                },
            ],
            'departments' => [
                'table' => 'departments',
                'insert' => static function (array $body): string {
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO departments (id, program_id, code, name) VALUES (?, ?, ?, ?)',
                        [$id, $body['programId'] ?? null, strtoupper(trim((string) ($body['code'] ?? ''))), (string) ($body['name'] ?? '')]
                    );
                    return $id;
                },
            ],
            'sessions' => [
                'table' => 'academic_sessions',
                'insert' => static function (array $body): string {
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO academic_sessions (id, program_id, code, name, is_current) VALUES (?, ?, ?, ?, ?)',
                        [$id, $body['programId'] ?? null, strtoupper(trim((string) ($body['code'] ?? ''))), (string) ($body['name'] ?? ''), !empty($body['isCurrent']) ? 1 : 0]
                    );
                    return $id;
                },
            ],
            'terms' => [
                'table' => 'academic_terms',
                'insert' => static function (array $body): string {
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO academic_terms (id, session_id, name, sequence_order, is_current) VALUES (?, ?, ?, ?, ?)',
                        [$id, $body['sessionId'] ?? null, (string) ($body['name'] ?? ''), (int) ($body['sequenceOrder'] ?? 1), !empty($body['isCurrent']) ? 1 : 0]
                    );
                    return $id;
                },
            ],
            'batches' => [
                'table' => 'batches',
                'insert' => static function (array $body): string {
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO batches (id, department_id, session_id, code, name) VALUES (?, ?, ?, ?, ?)',
                        [$id, $body['departmentId'] ?? null, $body['sessionId'] ?? null, strtoupper(trim((string) ($body['code'] ?? ''))), (string) ($body['name'] ?? '')]
                    );
                    return $id;
                },
            ],
            'sections' => [
                'table' => 'sections',
                'insert' => static function (array $body): string {
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO sections (id, batch_id, code, name, shift) VALUES (?, ?, ?, ?, ?)',
                        [$id, $body['batchId'] ?? null, strtoupper(trim((string) ($body['code'] ?? ''))), (string) ($body['name'] ?? ''), ($body['shift'] ?? null) ?: null]
                    );
                    return $id;
                },
            ],
            'subjects' => [
                'table' => 'subjects',
                'insert' => static function (array $body): string {
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO subjects (id, department_id, code, name, credit_hours) VALUES (?, ?, ?, ?, ?)',
                        [$id, $body['departmentId'] ?? null, strtoupper(trim((string) ($body['code'] ?? ''))), (string) ($body['name'] ?? ''), (float) ($body['creditHours'] ?? 3)]
                    );
                    return $id;
                },
            ],
            'offerings' => [
                'table' => 'subject_offerings',
                'insert' => static function (array $body): string {
                    $id = Db::uuid();
                    Db::execute(
                        'INSERT INTO subject_offerings (id, subject_id, term_id, section_id) VALUES (?, ?, ?, ?)',
                        [$id, $body['subjectId'] ?? null, $body['termId'] ?? null, $body['sectionId'] ?? null]
                    );
                    return $id;
                },
            ],
        ];

        foreach ($entities as $path => $cfg) {
            $table = $cfg['table'];
            $insertFn = $cfg['insert'];

            $router->post(
                "/api/v1/admin/academics/{$path}",
                AuthMiddleware::requireAuth(),
                AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
                static function (Request $req) use ($path, $table, $insertFn): void {
                    try {
                        $id = $insertFn($req->body);
                        Cache::deleteByPrefix('academics:');
                        AuditService::record(
                            $req->user['id'],
                            'ACADEMIC_' . strtoupper($path) . '_CREATED',
                            $table,
                            $id
                        );
                        $row = Db::queryOne("SELECT * FROM {$table} WHERE id = ?", [$id]);
                        Response::ok($row, 201);
                    } catch (Throwable $e) {
                        if (Db::isDuplicateError($e)) {
                            $singular = rtrim($path, 's');
                            Response::fail(409, 'DUPLICATE_ENTRY', "A {$singular} with this code or combination already exists");
                        }
                        if (Db::isConstraintError($e)) {
                            Response::fail(400, 'VALIDATION_ERROR', "Missing or invalid required fields for {$path}");
                        }
                        throw $e;
                    }
                }
            );

            $router->patch(
                "/api/v1/admin/academics/{$path}/:id",
                AuthMiddleware::requireAuth(),
                AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
                static function (Request $req) use ($table): void {
                    $id = $req->params['id'];
                    if (!isset($req->body['isActive']) || !is_bool($req->body['isActive'])) {
                        Response::fail(400, 'VALIDATION_ERROR', 'isActive boolean is required');
                    }
                    Db::execute("UPDATE {$table} SET is_active = ? WHERE id = ?", [$req->body['isActive'] ? 1 : 0, $id]);
                    Cache::deleteByPrefix('academics:');
                    $row = Db::queryOne("SELECT * FROM {$table} WHERE id = ?", [$id]);
                    Response::ok($row);
                }
            );
        }

        // Classes & Guide Teacher Management
        $router->get(
            '/api/v1/admin/classes',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
            static function (Request $req): void {
                $items = Db::query(
                    'SELECT sec.id, sec.batch_id, sec.code, sec.name, sec.shift, sec.is_active, sec.created_at,
                            b.code AS batch_code, b.name AS batch_name,
                            d.id AS department_id, d.code AS department_code, d.name AS department_name,
                            ses.code AS session_code,
                            p.code AS program_code,
                            gt.id AS guide_teacher_profile_id,
                            gt.employee_code AS guide_teacher_code,
                            gu.id AS guide_teacher_user_id,
                            gu.full_name AS guide_teacher_name,
                            gu.email AS guide_teacher_email,
                            (SELECT COUNT(*) FROM student_profiles sp WHERE sp.section_id = sec.id) AS student_count,
                            (SELECT COUNT(*) FROM subject_offerings o WHERE o.section_id = sec.id AND o.is_active = 1) AS offering_count
                     FROM sections sec
                     JOIN batches b ON b.id = sec.batch_id
                     JOIN departments d ON d.id = b.department_id
                     JOIN academic_sessions ses ON ses.id = b.session_id
                     JOIN programs p ON p.id = d.program_id
                     LEFT JOIN teacher_profiles gt ON gt.guide_section_id = sec.id AND gt.is_guide_teacher = 1
                     LEFT JOIN users gu ON gu.id = gt.user_id
                     ORDER BY d.code ASC, b.code ASC, sec.code ASC'
                );
                Response::ok(['items' => $items, 'total' => count($items)]);
            }
        );

        $router->post(
            '/api/v1/admin/classes',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
            static function (Request $req): void {
                $batchId = (string) ($req->body['batchId'] ?? '');
                $code = trim((string) ($req->body['code'] ?? ''));
                $name = trim((string) ($req->body['name'] ?? ''));
                $shift = isset($req->body['shift']) ? trim((string) $req->body['shift']) : null;
                $guideTeacherProfileId = !empty($req->body['guideTeacherProfileId']) ? (string) $req->body['guideTeacherProfileId'] : null;

                if ($batchId === '' || $code === '' || $name === '') {
                    Response::fail(400, 'VALIDATION_ERROR', 'batchId, code, and name are required to create a class');
                }
                $id = Db::uuid();
                Db::withTransaction(static function () use ($id, $batchId, $code, $name, $shift, $guideTeacherProfileId): void {
                    Db::execute(
                        'INSERT INTO sections (id, batch_id, code, name, shift) VALUES (?, ?, ?, ?, ?)',
                        [$id, $batchId, strtoupper($code), $name, $shift ?: null]
                    );
                    if ($guideTeacherProfileId !== null) {
                        $tp = Db::queryOne('SELECT user_id FROM teacher_profiles WHERE id = ?', [$guideTeacherProfileId]);
                        if ($tp) {
                            Db::execute(
                                'UPDATE teacher_profiles SET is_guide_teacher = 1, guide_section_id = ? WHERE id = ?',
                                [$id, $guideTeacherProfileId]
                            );
                            AuthMiddleware::invalidateUserAuthCache((string) $tp['user_id']);
                        }
                    }
                });
                Cache::deleteByPrefix('academics:');
                AuditService::record(
                    $req->user['id'],
                    'CLASS_CREATED',
                    'section',
                    $id,
                    ['code' => $code, 'name' => $name, 'shift' => $shift, 'guideTeacherProfileId' => $guideTeacherProfileId]
                );
                Response::ok(Db::queryOne('SELECT * FROM sections WHERE id = ?', [$id]), 201);
            }
        );

        $router->patch(
            '/api/v1/admin/classes/:sectionId',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
            static function (Request $req): void {
                $sectionId = $req->params['sectionId'];
                $updates = [];
                $params = [];

                if (!empty($req->body['code'])) {
                    $updates[] = 'code = ?';
                    $params[] = strtoupper(trim((string) $req->body['code']));
                }
                if (!empty($req->body['name'])) {
                    $updates[] = 'name = ?';
                    $params[] = trim((string) $req->body['name']);
                }
                if (array_key_exists('shift', $req->body)) {
                    $updates[] = 'shift = ?';
                    $params[] = !empty($req->body['shift']) ? trim((string) $req->body['shift']) : null;
                }
                if (isset($req->body['isActive']) && is_bool($req->body['isActive'])) {
                    $updates[] = 'is_active = ?';
                    $params[] = $req->body['isActive'] ? 1 : 0;
                }
                if (empty($updates)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Provide code, name, shift, or isActive to update');
                }
                $params[] = $sectionId;
                Db::execute('UPDATE sections SET ' . implode(', ', $updates) . ' WHERE id = ?', $params);
                Cache::deleteByPrefix('academics:');
                AuditService::record($req->user['id'], 'CLASS_UPDATED', 'section', $sectionId);
                Response::ok(Db::queryOne('SELECT * FROM sections WHERE id = ?', [$sectionId]));
            }
        );

        $router->put(
            '/api/v1/admin/classes/:sectionId/guide-teacher',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('TEACHER_MANAGE'),
            static function (Request $req): void {
                $sectionId = $req->params['sectionId'];
                $teacherProfileId = !empty($req->body['teacherProfileId']) ? trim((string) $req->body['teacherProfileId']) : null;

                $sec = Db::queryOne('SELECT id, code, name FROM sections WHERE id = ?', [$sectionId]);
                if (!$sec) {
                    Response::fail(404, 'NOT_FOUND', 'Class / section not found');
                }

                $affectedUserIds = [];
                try {
                    Db::withTransaction(static function () use ($sectionId, $teacherProfileId, &$affectedUserIds): void {
                        $prevTeachers = Db::query('SELECT id, user_id FROM teacher_profiles WHERE guide_section_id = ?', [$sectionId]);
                        foreach ($prevTeachers as $prev) {
                            $affectedUserIds[(string) $prev['user_id']] = true;
                            Db::execute('UPDATE teacher_profiles SET guide_section_id = NULL, is_guide_teacher = 0 WHERE id = ?', [$prev['id']]);
                        }
                        if ($teacherProfileId !== null) {
                            $nextTp = Db::queryOne('SELECT id, user_id FROM teacher_profiles WHERE id = ?', [$teacherProfileId]);
                            if (!$nextTp) {
                                throw new RuntimeException('Selected teacher not found', 404);
                            }
                            $affectedUserIds[(string) $nextTp['user_id']] = true;
                            Db::execute(
                                'UPDATE teacher_profiles SET is_guide_teacher = 1, guide_section_id = ? WHERE id = ?',
                                [$sectionId, $teacherProfileId]
                            );
                        }
                    });
                } catch (RuntimeException $e) {
                    if ($e->getCode() === 404) {
                        Response::fail(404, 'NOT_FOUND', $e->getMessage());
                    }
                    throw $e;
                }

                foreach (array_keys($affectedUserIds) as $uid) {
                    AuthMiddleware::invalidateUserAuthCache($uid);
                }

                AuditService::record(
                    $req->user['id'],
                    $teacherProfileId ? 'CLASS_GUIDE_TEACHER_ASSIGNED' : 'CLASS_GUIDE_TEACHER_REMOVED',
                    'section',
                    $sectionId,
                    ['teacherProfileId' => $teacherProfileId]
                );
                Response::ok(['sectionId' => $sectionId, 'teacherProfileId' => $teacherProfileId, 'removed' => $teacherProfileId === null]);
            }
        );

        $router->get(
            '/api/v1/admin/classes/:sectionId/details',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
            static function (Request $req): void {
                $sectionId = $req->params['sectionId'];
                $cls = Db::queryOne(
                    'SELECT sec.*, b.code AS batch_code, d.code AS department_code, d.name AS department_name,
                            gt.id AS guide_teacher_profile_id, gu.full_name AS guide_teacher_name, gt.employee_code AS guide_teacher_code
                     FROM sections sec
                     JOIN batches b ON b.id = sec.batch_id
                     JOIN departments d ON d.id = b.department_id
                     LEFT JOIN teacher_profiles gt ON gt.guide_section_id = sec.id AND gt.is_guide_teacher = 1
                     LEFT JOIN users gu ON gu.id = gt.user_id
                     WHERE sec.id = ?',
                    [$sectionId]
                );
                if (!$cls) {
                    Response::fail(404, 'NOT_FOUND', 'Class not found');
                }
                $students = Db::query(
                    'SELECT sp.id, sp.student_id_number, u.id AS user_id, u.full_name, u.email, u.phone, u.account_status
                     FROM student_profiles sp
                     JOIN users u ON u.id = sp.user_id
                     WHERE sp.section_id = ?
                     ORDER BY sp.student_id_number ASC',
                    [$sectionId]
                );
                $offerings = Db::query(
                    'SELECT o.id, s.code AS subject_code, s.name AS subject_name, t.name AS term_name,
                            GROUP_CONCAT(u.full_name SEPARATOR \', \') AS teachers
                     FROM subject_offerings o
                     JOIN subjects s ON s.id = o.subject_id
                     JOIN academic_terms t ON t.id = o.term_id
                     LEFT JOIN teacher_assignments ta ON ta.subject_offering_id = o.id
                     LEFT JOIN teacher_profiles tp ON tp.id = ta.teacher_profile_id
                     LEFT JOIN users u ON u.id = tp.user_id
                     WHERE o.section_id = ?
                     GROUP BY o.id, s.code, s.name, t.name',
                    [$sectionId]
                );
                Response::ok(['cls' => $cls, 'students' => $students, 'offerings' => $offerings]);
            }
        );
    }
}
