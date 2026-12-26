<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Core\Env;
use SaicCampus\Core\SecretBox;
use SaicCampus\Core\Validator;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Middleware\SecurityMiddleware;
use SaicCampus\Services\AuditService;

/**
 * Blueprint modules (Teacher / Admin / Super Admin) that the existing
 * backend did not cover yet: teacher dashboard in the blueprint shape,
 * leave, attendance corrections, marks components + submit/approve/publish,
 * fees, library, transport, rooms, holidays, promotion, reports, and the
 * superadmin campus/user/role/permission/security/backup surface.
 * Existing endpoints keep working; nothing here touches the mobile app.
 */
final class BlueprintRoutes
{
    /** @return array<string, mixed> */
    private static function body(Request $req): array
    {
        return $req->body;
    }

    /** @param array<string, mixed> $b */
    private static function str(array $b, string $key, string $default = ''): string
    {
        $v = $b[$key] ?? $default;
        return is_scalar($v) ? trim((string) $v) : $default;
    }

    /** @param array<string, mixed> $b */
    private static function num(array $b, string $key, float $default = 0.0): float
    {
        $v = $b[$key] ?? $default;
        return is_numeric($v) ? (float) $v : $default;
    }

    /**
     * @param array<string, mixed> $b
     * @param array<int, string> $fields
     */
    private static function requireFields(array $b, array $fields): void
    {
        foreach ($fields as $f) {
            if (self::str($b, $f) === '') {
                Response::fail(422, 'VALIDATION_ERROR', "Field '{$f}' is required");
            }
        }
    }

    /** @return array<string, mixed>|null */
    private static function teacherProfile(Request $req): ?array
    {
        return Db::queryOne('SELECT * FROM teacher_profiles WHERE user_id = ?', [$req->user['id']]);
    }

    private static function isAdmin(Request $req): bool
    {
        return AuthMiddleware::isAdminOrHigher($req->user);
    }

    /**
     * Offering ids the teacher is assigned to (all of them for admins).
     *
     * @return array<int, string>
     */
    private static function teacherOfferingIds(Request $req): array
    {
        if (self::isAdmin($req)) {
            return array_column(Db::query('SELECT id FROM subject_offerings WHERE is_active = 1'), 'id');
        }
        $tp = self::teacherProfile($req);
        if (!$tp) {
            return [];
        }
        return array_column(
            Db::query('SELECT subject_offering_id AS id FROM teacher_assignments WHERE teacher_profile_id = ?', [$tp['id']]),
            'id'
        );
    }

    /** @param array<int, mixed> $ids */
    private static function placeholders(array $ids): string
    {
        return $ids === [] ? "''" : implode(',', array_fill(0, count($ids), '?'));
    }

    private static function dhakaNow(): \DateTimeImmutable
    {
        return new \DateTimeImmutable('now', new \DateTimeZone('Asia/Dhaka'));
    }

    /** @return array{0:string,1:float} */
    private static function gradeFor(float $marks, float $max, ?string $gradingScaleId = null, ?string $programId = null): array
    {
        return CampusRoutes::resolveGradeFromScale($gradingScaleId, $programId, $marks, $max);
    }

    public static function register(Router $router): void
    {
        $auth = AuthMiddleware::requireAuth();
        $teacher = AuthMiddleware::requireTeacherOrAdmin();
        $super = AuthMiddleware::requireSuperAdmin();

        // ---------------------------------------------------------- Teacher
        $router->get('/api/v1/teacher/dashboard', $auth, $teacher, static function (Request $req): void {
            $offeringIds = self::teacherOfferingIds($req);
            $ph = self::placeholders($offeringIds);
            $dhaka = self::dhakaNow();
            $weekday = strtoupper($dhaka->format('l'));
            $todayDate = $dhaka->format('Y-m-d');
            $classes = count($offeringIds);
            $students = (int) (Db::queryOne(
                "SELECT COUNT(DISTINCT sp.id) AS c FROM student_profiles sp
                 JOIN subject_offerings so ON so.section_id = sp.section_id
                 WHERE so.id IN ({$ph})",
                $offeringIds
            )['c'] ?? 0);
            $todayClasses = (int) (Db::queryOne(
                "SELECT COUNT(*) AS c FROM routine_entries WHERE weekday = ? AND status = 'PUBLISHED' AND subject_offering_id IN ({$ph})",
                array_merge([$weekday], $offeringIds)
            )['c'] ?? 0);
            $todayAttendance = (int) (Db::queryOne(
                "SELECT COUNT(*) AS c FROM attendance_sessions WHERE session_date = ? AND subject_offering_id IN ({$ph})",
                array_merge([$todayDate], $offeringIds)
            )['c'] ?? 0);
            $upcomingExams = (int) (Db::queryOne(
                "SELECT COUNT(*) AS c FROM exams WHERE exam_date >= ? AND status != 'ARCHIVED' AND subject_offering_id IN ({$ph})",
                array_merge([$todayDate], $offeringIds)
            )['c'] ?? 0);
            $pendingMarks = (int) (Db::queryOne(
                "SELECT COUNT(*) AS c FROM exams WHERE status = 'DRAFT' AND subject_offering_id IN ({$ph})",
                $offeringIds
            )['c'] ?? 0);
            $pendingAssignments = (int) (Db::queryOne(
                'SELECT COUNT(*) AS c FROM assignment_submissions WHERE status = ? AND assignment_id IN (SELECT id FROM assignments WHERE created_by_user_id = ?)',
                ['SUBMITTED', $req->user['id']]
            )['c'] ?? 0);
            $notices = Db::query(
                "SELECT id, title, priority, created_at FROM notices WHERE status = 'PUBLISHED' ORDER BY created_at DESC LIMIT 5"
            );
            Response::ok([
                'total_classes' => $classes,
                'total_students' => $students,
                'today_classes' => $todayClasses,
                'today_attendance_sessions' => $todayAttendance,
                'pending_attendance' => max(0, $todayClasses - $todayAttendance),
                'upcoming_exams' => $upcomingExams,
                'pending_marks_submission' => $pendingMarks,
                'pending_assignments' => $pendingAssignments,
                'recent_notices' => $notices,
            ]);
        });

        $router->get('/api/v1/teacher/classes', $auth, $teacher, static function (Request $req): void {
            $ids = self::teacherOfferingIds($req);
            $ph = self::placeholders($ids);
            $rows = Db::query(
                "SELECT so.id AS offering_id, sub.code AS subject_code, sub.name AS subject_name,
                        sec.code AS section_code, sec.name AS section_name,
                        b.code AS batch_code, d.code AS department_code, d.name AS department_name,
                        t.name AS term_name
                 FROM subject_offerings so
                 JOIN subjects sub ON sub.id = so.subject_id
                 JOIN sections sec ON sec.id = so.section_id
                 JOIN batches b ON b.id = sec.batch_id
                 JOIN departments d ON d.id = b.department_id
                 JOIN academic_terms t ON t.id = so.term_id
                 WHERE so.id IN ({$ph}) ORDER BY d.code, b.code, sec.code, sub.code",
                $ids
            );
            Response::ok(['classes' => $rows]);
        });

        $router->get('/api/v1/teacher/students', $auth, $teacher, static function (Request $req): void {
            $ids = self::teacherOfferingIds($req);
            $ph = self::placeholders($ids);
            $search = trim((string) ($req->query['search'] ?? ''));
            $params = $ids;
            $where = '';
            if ($search !== '') {
                $where = ' AND (u.full_name LIKE ? OR sp.student_id_number LIKE ?)';
                $params[] = Validator::likeContains($search);
                $params[] = Validator::likeContains($search);
            }
            $rows = Db::query(
                "SELECT DISTINCT sp.id, sp.student_id_number, u.full_name, u.email, u.phone,
                        d.code AS department_code, b.code AS batch_code, sec.code AS section_code
                 FROM student_profiles sp
                 JOIN users u ON u.id = sp.user_id
                 JOIN departments d ON d.id = sp.department_id
                 JOIN batches b ON b.id = sp.batch_id
                 JOIN sections sec ON sec.id = sp.section_id
                 JOIN subject_offerings so ON so.section_id = sp.section_id
                 WHERE so.id IN ({$ph}){$where}
                 ORDER BY u.full_name LIMIT 500",
                $params
            );
            Response::ok(['students' => $rows]);
        });

        $router->get('/api/v1/teacher/students/:id', $auth, $teacher, static function (Request $req): void {
            $id = (string) $req->params['id'];
            $ids = self::teacherOfferingIds($req);
            $ph = self::placeholders($ids);
            $student = Db::queryOne(
                "SELECT DISTINCT sp.*, u.full_name, u.email, u.phone, u.date_of_birth, u.blood_group,
                        d.code AS department_code, d.name AS department_name,
                        b.code AS batch_code, sec.code AS section_code
                 FROM student_profiles sp
                 JOIN users u ON u.id = sp.user_id
                 JOIN departments d ON d.id = sp.department_id
                 JOIN batches b ON b.id = sp.batch_id
                 JOIN sections sec ON sec.id = sp.section_id
                 JOIN subject_offerings so ON so.section_id = sp.section_id
                 WHERE sp.id = ? AND so.id IN ({$ph})",
                array_merge([$id], $ids)
            );
            if (!$student) {
                Response::fail(404, 'NOT_FOUND', 'Student not found in your assigned classes');
            }
            $attendance = Db::queryOne(
                "SELECT COUNT(*) AS total, SUM(status = 'PRESENT') AS present, SUM(status = 'ABSENT') AS absent,
                        SUM(status = 'LATE') AS late
                 FROM attendance_records WHERE student_profile_id = ?",
                [$id]
            );
            $results = Db::query(
                "SELECT e.title, e.max_marks, e.status, em.marks_obtained, em.grade_letter, em.grade_point
                 FROM exam_marks em JOIN exams e ON e.id = em.exam_id
                 WHERE em.student_profile_id = ? ORDER BY e.exam_date DESC LIMIT 50",
                [$id]
            );
            Response::ok(['student' => $student, 'attendance' => $attendance, 'results' => $results]);
        });

        $router->get('/api/v1/teacher/routines', $auth, $teacher, static function (Request $req): void {
            $ids = self::teacherOfferingIds($req);
            $ph = self::placeholders($ids);
            $rows = Db::query(
                "SELECT re.*, sub.name AS subject_name, sub.code AS subject_code, sec.code AS section_code
                 FROM routine_entries re
                 JOIN subject_offerings so ON so.id = re.subject_offering_id
                 JOIN subjects sub ON sub.id = so.subject_id
                 JOIN sections sec ON sec.id = so.section_id
                 WHERE re.subject_offering_id IN ({$ph}) AND re.status = 'PUBLISHED'
                 ORDER BY FIELD(re.weekday,'SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY'), re.start_time",
                $ids
            );
            Response::ok(['routines' => $rows]);
        });

        $router->get('/api/v1/teacher/attendance/students', $auth, $teacher, static function (Request $req): void {
            $offeringId = trim((string) ($req->query['offeringId'] ?? $req->query['subjectOfferingId'] ?? ''));
            if ($offeringId === '' || !in_array($offeringId, self::teacherOfferingIds($req), true)) {
                Response::fail(422, 'VALIDATION_ERROR', 'A valid assigned offeringId is required');
            }
            $rows = Db::query(
                "SELECT sp.id, sp.student_id_number, u.full_name
                 FROM student_profiles sp
                 JOIN users u ON u.id = sp.user_id
                 JOIN subject_offerings so ON so.section_id = sp.section_id
                 WHERE so.id = ? ORDER BY u.full_name",
                [$offeringId]
            );
            Response::ok(['students' => $rows]);
        });

        $router->post('/api/v1/teacher/attendance', $auth, $teacher, static function (Request $req): void {
            $b = self::body($req);
            $offeringId = self::str($b, 'offeringId') ?: self::str($b, 'subjectOfferingId');
            $date = self::str($b, 'date') ?: self::dhakaNow()->format('Y-m-d');
            $records = is_array($b['records'] ?? null) ? $b['records'] : [];
            if ($offeringId === '' || !in_array($offeringId, self::teacherOfferingIds($req), true) || $records === []) {
                Response::fail(422, 'VALIDATION_ERROR', 'offeringId (assigned) and records[] are required');
            }
            $sessionId = Db::withTransaction(static function () use ($req, $offeringId, $date, $records, $b): string {
                $existing = Db::queryOne(
                    'SELECT id FROM attendance_sessions WHERE subject_offering_id = ? AND session_date = ?',
                    [$offeringId, $date]
                );
                $sessionId = $existing['id'] ?? Db::uuid();
                if (!$existing) {
                    Db::execute(
                        'INSERT INTO attendance_sessions (id, subject_offering_id, teacher_user_id, session_date, notes) VALUES (?, ?, ?, ?, ?)',
                        [$sessionId, $offeringId, $req->user['id'], $date, self::str($b, 'notes') ?: null]
                    );
                }
                foreach ($records as $r) {
                    if (!is_array($r)) {
                        continue;
                    }
                    $studentId = self::str($r, 'studentProfileId') ?: self::str($r, 'studentId');
                    $status = strtoupper(self::str($r, 'status', 'PRESENT'));
                    if ($status === 'LEAVE') {
                        $status = 'EXCUSED';
                    }
                    if ($studentId === '' || !in_array($status, ['PRESENT', 'ABSENT', 'LATE', 'EXCUSED'], true)) {
                        continue;
                    }
                    Db::execute(
                        'INSERT INTO attendance_records (id, session_id, student_profile_id, status, remarks)
                         VALUES (?, ?, ?, ?, ?)
                         ON DUPLICATE KEY UPDATE status = VALUES(status), remarks = VALUES(remarks)',
                        [Db::uuid(), $sessionId, $studentId, $status, self::str($r, 'remarks') ?: null]
                    );
                }
                return $sessionId;
            });
            AuditService::record($req->user['id'], 'ATTENDANCE_SUBMITTED', 'attendance_session', $sessionId);
            Response::ok(['sessionId' => $sessionId], 201);
        });

        $router->get('/api/v1/teacher/attendance/history', $auth, $teacher, static function (Request $req): void {
            $rows = Db::query(
                "SELECT s.id, s.session_date, sub.name AS subject_name, sec.code AS section_code,
                        COUNT(r.id) AS total, SUM(r.status='PRESENT') AS present, SUM(r.status='ABSENT') AS absent
                 FROM attendance_sessions s
                 JOIN subject_offerings so ON so.id = s.subject_offering_id
                 JOIN subjects sub ON sub.id = so.subject_id
                 JOIN sections sec ON sec.id = so.section_id
                 LEFT JOIN attendance_records r ON r.session_id = s.id
                 WHERE s.teacher_user_id = ?
                 GROUP BY s.id ORDER BY s.session_date DESC LIMIT 200",
                [$req->user['id']]
            );
            Response::ok(['sessions' => $rows]);
        });

        $router->post('/api/v1/teacher/attendance/correction-request', $auth, $teacher, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['attendanceRecordId', 'newStatus']);
            $record = Db::queryOne(
                'SELECT ar.*, s.subject_offering_id
                 FROM attendance_records ar
                 JOIN attendance_sessions s ON s.id = ar.session_id
                 WHERE ar.id = ?',
                [self::str($b, 'attendanceRecordId')]
            );
            if (!$record) {
                Response::fail(404, 'NOT_FOUND', 'Attendance record not found');
            }
            if (!self::isAdmin($req) && !in_array((string) $record['subject_offering_id'], self::teacherOfferingIds($req), true)) {
                Response::fail(403, 'FORBIDDEN', 'You are not assigned to this class offering');
            }
            $new = strtoupper(self::str($b, 'newStatus'));
            if (!in_array($new, ['PRESENT', 'ABSENT', 'LATE', 'EXCUSED', 'LEAVE'], true)) {
                Response::fail(422, 'VALIDATION_ERROR', 'newStatus must be PRESENT, ABSENT, LATE, LEAVE or EXCUSED');
            }
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO attendance_corrections (id, attendance_record_id, requested_by_user_id, old_status, new_status, reason)
                 VALUES (?, ?, ?, ?, ?, ?)',
                [$id, $record['id'], $req->user['id'], $record['status'], $new, self::str($b, 'reason') ?: null]
            );
            Response::ok(['id' => $id, 'status' => 'PENDING'], 201);
        });

        $router->get('/api/v1/teacher/exams', $auth, $teacher, static function (Request $req): void {
            $ids = self::teacherOfferingIds($req);
            $ph = self::placeholders($ids);
            $rows = Db::query(
                "SELECT e.*, sub.name AS subject_name, sec.code AS section_code
                 FROM exams e
                 JOIN subject_offerings so ON so.id = e.subject_offering_id
                 JOIN subjects sub ON sub.id = so.subject_id
                 JOIN sections sec ON sec.id = so.section_id
                 WHERE e.subject_offering_id IN ({$ph}) ORDER BY e.exam_date DESC LIMIT 200",
                $ids
            );
            Response::ok(['exams' => $rows]);
        });

        $router->post('/api/v1/teacher/marks', $auth, $teacher, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['examId']);
            $exam = Db::queryOne('SELECT * FROM exams WHERE id = ?', [self::str($b, 'examId')]);
            if (!$exam || !in_array($exam['subject_offering_id'], self::teacherOfferingIds($req), true)) {
                Response::fail(404, 'NOT_FOUND', 'Exam not found in your assigned classes');
            }
            if ($exam['status'] === 'PUBLISHED') {
                Response::fail(409, 'RESULT_PUBLISHED', 'Published results cannot be edited directly; request a correction');
            }
            $marks = is_array($b['marks'] ?? null) ? $b['marks'] : [];
            if ($marks === []) {
                Response::fail(422, 'VALIDATION_ERROR', 'marks[] is required');
            }
            $max = (float) $exam['max_marks'];
            $saved = Db::withTransaction(static function () use ($exam, $marks, $max): int {
                $count = 0;
                foreach ($marks as $m) {
                    if (!is_array($m)) {
                        continue;
                    }
                    $studentId = self::str($m, 'studentProfileId') ?: self::str($m, 'studentId');
                    if ($studentId === '') {
                        continue;
                    }
                    $hasComponents = isset($m['writtenMarks']) || isset($m['mcqMarks']) || isset($m['practicalMarks']) || isset($m['attendanceMarks']);
                    $total = $hasComponents
                        ? self::num($m, 'writtenMarks') + self::num($m, 'mcqMarks') + self::num($m, 'practicalMarks') + self::num($m, 'attendanceMarks')
                        : self::num($m, 'marksObtained');
                    $total = max(0.0, min($max, $total));
                    [$letter, $point] = self::gradeFor($total, $max);
                    $existing = Db::queryOne(
                        'SELECT id FROM exam_marks WHERE exam_id = ? AND student_profile_id = ?',
                        [$exam['id'], $studentId]
                    );
                    $markId = $existing['id'] ?? Db::uuid();
                    Db::execute(
                        'INSERT INTO exam_marks (id, exam_id, student_profile_id, marks_obtained, grade_letter, grade_point, remarks)
                         VALUES (?, ?, ?, ?, ?, ?, ?)
                         ON DUPLICATE KEY UPDATE marks_obtained = VALUES(marks_obtained), grade_letter = VALUES(grade_letter),
                           grade_point = VALUES(grade_point), remarks = VALUES(remarks)',
                        [$markId, $exam['id'], $studentId, $total, $letter, $point, self::str($m, 'remarks') ?: null]
                    );
                    if ($hasComponents) {
                        Db::execute(
                            'INSERT INTO exam_mark_components (exam_mark_id, written_marks, mcq_marks, practical_marks, attendance_marks)
                             VALUES (?, ?, ?, ?, ?)
                             ON DUPLICATE KEY UPDATE written_marks = VALUES(written_marks), mcq_marks = VALUES(mcq_marks),
                               practical_marks = VALUES(practical_marks), attendance_marks = VALUES(attendance_marks)',
                            [$markId, self::num($m, 'writtenMarks'), self::num($m, 'mcqMarks'), self::num($m, 'practicalMarks'), self::num($m, 'attendanceMarks')]
                        );
                    }
                    $count++;
                }
                return $count;
            });
            AuditService::record($req->user['id'], 'MARKS_SAVED', 'exam', $exam['id'], ['count' => $saved]);
            Response::ok(['saved' => $saved]);
        });

        $router->post('/api/v1/teacher/marks/submit', $auth, $teacher, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['examId']);
            $exam = Db::queryOne('SELECT * FROM exams WHERE id = ?', [self::str($b, 'examId')]);
            if (!$exam || !in_array($exam['subject_offering_id'], self::teacherOfferingIds($req), true)) {
                Response::fail(404, 'NOT_FOUND', 'Exam not found in your assigned classes');
            }
            Db::execute("UPDATE exams SET status = 'IN_REVIEW' WHERE id = ? AND status = 'DRAFT'", [$exam['id']]);
            AuditService::record($req->user['id'], 'MARKS_SUBMITTED', 'exam', $exam['id']);
            Response::ok(['examId' => $exam['id'], 'status' => 'IN_REVIEW']);
        });

        $router->get('/api/v1/teacher/assignments', $auth, $teacher, static function (Request $req): void {
            $rows = Db::query(
                'SELECT * FROM assignments WHERE created_by_user_id = ? ORDER BY created_at DESC LIMIT 200',
                [$req->user['id']]
            );
            Response::ok(['assignments' => $rows]);
        });

        $router->post('/api/v1/teacher/assignments', $auth, $teacher, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['title', 'subjectOfferingId']);
            if (!in_array(self::str($b, 'subjectOfferingId'), self::teacherOfferingIds($req), true)) {
                Response::fail(422, 'VALIDATION_ERROR', 'subjectOfferingId must be one of your assigned classes');
            }
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO assignments (id, subject_offering_id, title, instructions, due_at, max_marks, status, created_by_user_id)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                [
                    $id, self::str($b, 'subjectOfferingId'), self::str($b, 'title'),
                    self::str($b, 'description') ?: self::str($b, 'instructions'),
                    self::str($b, 'dueAt') ?: date('Y-m-d H:i:s', time() + 7 * 86400),
                    self::num($b, 'maxMarks', 100),
                    strtoupper(self::str($b, 'status', 'PUBLISHED')) === 'DRAFT' ? 'DRAFT' : 'PUBLISHED',
                    $req->user['id'],
                ]
            );
            Response::ok(['id' => $id], 201);
        });

        $router->get('/api/v1/teacher/profile', $auth, $teacher, static function (Request $req): void {
            $tp = Db::queryOne(
                'SELECT tp.*, d.name AS department_name, d.code AS department_code
                 FROM teacher_profiles tp JOIN departments d ON d.id = tp.department_id WHERE tp.user_id = ?',
                [$req->user['id']]
            );
            Response::ok(['user' => $req->user, 'teacherProfile' => $tp]);
        });

        $router->post('/api/v1/teacher/leave-requests', $auth, $teacher, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['fromDate', 'toDate']);
            if (self::str($b, 'toDate') < self::str($b, 'fromDate')) {
                Response::fail(422, 'VALIDATION_ERROR', 'toDate cannot be before fromDate');
            }
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO leave_requests (id, user_id, leave_type, from_date, to_date, reason) VALUES (?, ?, ?, ?, ?, ?)',
                [$id, $req->user['id'], strtoupper(self::str($b, 'leaveType', 'CASUAL')), self::str($b, 'fromDate'), self::str($b, 'toDate'), self::str($b, 'reason') ?: null]
            );
            Response::ok(['id' => $id, 'status' => 'PENDING'], 201);
        });

        $router->get('/api/v1/teacher/leave-requests', $auth, $teacher, static function (Request $req): void {
            $rows = Db::query('SELECT * FROM leave_requests WHERE user_id = ? ORDER BY created_at DESC LIMIT 100', [$req->user['id']]);
            Response::ok(['leaveRequests' => $rows]);
        });
        // ------------------------------------------------------------ Admin
        $feeManage = AuthMiddleware::requirePermissions('FEE_MANAGE');
        $libraryManage = AuthMiddleware::requirePermissions('LIBRARY_MANAGE');
        $transportManage = AuthMiddleware::requirePermissions('TRANSPORT_MANAGE');
        $leaveManage = AuthMiddleware::requirePermissions('LEAVE_MANAGE');
        $reportRead = AuthMiddleware::requirePermissions('REPORT_READ');
        $resultManage = AuthMiddleware::requirePermissions('RESULT_MANAGE');
        $academicManage = AuthMiddleware::requirePermissions('ACADEMIC_STRUCTURE_MANAGE');
        $studentManage = AuthMiddleware::requirePermissions('STUDENT_MANAGE');

        // Fees
        $router->get('/api/v1/admin/fees', $auth, $feeManage, static function (Request $req): void {
            $summary = Db::queryOne(
                "SELECT COUNT(*) AS invoices, COALESCE(SUM(total_amount - discount_amount - scholarship_amount + fine_amount),0) AS billed,
                        COALESCE(SUM(paid_amount),0) AS collected
                 FROM student_invoices WHERE status != 'CANCELLED'"
            );
            $invoices = Db::query(
                "SELECT i.*, u.full_name AS student_name, sp.student_id_number
                 FROM student_invoices i
                 JOIN student_profiles sp ON sp.id = i.student_profile_id
                 JOIN users u ON u.id = sp.user_id
                 ORDER BY i.created_at DESC LIMIT 200"
            );
            Response::ok(['summary' => $summary, 'invoices' => $invoices]);
        });

        $router->get('/api/v1/admin/fees/categories', $auth, $feeManage, static function (Request $req): void {
            Response::ok(['categories' => Db::query('SELECT * FROM fee_categories WHERE is_active = 1 ORDER BY name')]);
        });

        $router->post('/api/v1/admin/fees/categories', $auth, $feeManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['code', 'name']);
            $id = Db::uuid();
            Db::execute('INSERT INTO fee_categories (id, code, name) VALUES (?, ?, ?)',
                [$id, strtoupper(self::str($b, 'code')), self::str($b, 'name')]);
            Response::ok(['id' => $id], 201);
        });

        $router->post('/api/v1/admin/fees/structures', $auth, $feeManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['feeCategoryId', 'amount']);
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO fee_structures (id, fee_category_id, program_id, department_id, batch_id, amount, period)
                 VALUES (?, ?, ?, ?, ?, ?, ?)',
                [$id, self::str($b, 'feeCategoryId'), self::str($b, 'programId') ?: null,
                 self::str($b, 'departmentId') ?: null, self::str($b, 'batchId') ?: null,
                 self::num($b, 'amount'), self::str($b, 'period') ?: null]
            );
            Response::ok(['id' => $id], 201);
        });

        $router->post('/api/v1/admin/fees/invoices', $auth, $feeManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['studentProfileId', 'title']);
            $items = is_array($b['items'] ?? null) ? $b['items'] : [];
            $total = 0.0;
            foreach ($items as $item) {
                if (is_array($item)) {
                    $total += self::num($item, 'amount');
                }
            }
            if ($items === []) {
                $total = self::num($b, 'totalAmount');
            }
            if ($total <= 0) {
                Response::fail(422, 'VALIDATION_ERROR', 'Invoice total must be above zero');
            }
            $id = Db::uuid();
            $number = 'INV-' . date('Ymd') . '-' . strtoupper(substr(str_replace('-', '', $id), 0, 6));
            Db::withTransaction(static function () use ($req, $b, $items, $total, $id, $number): void {
                Db::execute(
                    'INSERT INTO student_invoices
                       (id, invoice_number, student_profile_id, title, total_amount, discount_amount, scholarship_amount, fine_amount, due_date, created_by_user_id)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [$id, $number, self::str($b, 'studentProfileId'), self::str($b, 'title'), $total,
                     self::num($b, 'discountAmount'), self::num($b, 'scholarshipAmount'), self::num($b, 'fineAmount'),
                     self::str($b, 'dueDate') ?: null, $req->user['id']]
                );
                foreach ($items as $item) {
                    if (!is_array($item)) {
                        continue;
                    }
                    Db::execute(
                        'INSERT INTO invoice_items (id, invoice_id, fee_category_id, description, amount) VALUES (?, ?, ?, ?, ?)',
                        [Db::uuid(), $id, self::str($item, 'feeCategoryId') ?: null,
                         self::str($item, 'description', 'Fee'), self::num($item, 'amount')]
                    );
                }
            });
            AuditService::record($req->user['id'], 'INVOICE_CREATED', 'student_invoice', $id, ['total' => $total]);
            Response::ok(['id' => $id, 'invoiceNumber' => $number, 'totalAmount' => $total], 201);
        });

        $router->post('/api/v1/admin/fees/payments', $auth, $feeManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['invoiceId', 'amount']);
            $amount = self::num($b, 'amount');
            if ($amount <= 0) {
                Response::fail(422, 'VALIDATION_ERROR', 'amount must be above zero');
            }
            $result = Db::withTransaction(static function () use ($req, $b, $amount): array {
                $invoice = Db::queryOne('SELECT * FROM student_invoices WHERE id = ? FOR UPDATE', [self::str($b, 'invoiceId')]);
                if (!$invoice || $invoice['status'] === 'CANCELLED') {
                    Response::fail(404, 'NOT_FOUND', 'Invoice not found');
                }
                $payable = (float) $invoice['total_amount'] - (float) $invoice['discount_amount']
                    - (float) $invoice['scholarship_amount'] + (float) $invoice['fine_amount'];
                $paid = (float) $invoice['paid_amount'] + $amount;
                if ($paid > $payable + 0.001) {
                    Response::fail(422, 'OVERPAYMENT', 'Payment is more than the amount due');
                }
                $paymentId = Db::uuid();
                $receipt = 'RCPT-' . date('Ymd') . '-' . strtoupper(substr(str_replace('-', '', $paymentId), 0, 6));
                Db::execute(
                    'INSERT INTO payments (id, invoice_id, receipt_number, amount, method, transaction_ref, received_by_user_id)
                     VALUES (?, ?, ?, ?, ?, ?, ?)',
                    [$paymentId, $invoice['id'], $receipt, $amount,
                     strtoupper(self::str($b, 'method', 'CASH')), self::str($b, 'transactionRef') ?: null, $req->user['id']]
                );
                $status = $paid >= $payable - 0.001 ? 'PAID' : 'PARTIAL';
                Db::execute('UPDATE student_invoices SET paid_amount = ?, status = ? WHERE id = ?', [$paid, $status, $invoice['id']]);
                return ['paymentId' => $paymentId, 'receiptNumber' => $receipt, 'paidAmount' => $paid,
                        'dueAmount' => round($payable - $paid, 2), 'status' => $status];
            });
            AuditService::record($req->user['id'], 'PAYMENT_RECORDED', 'payment', $result['paymentId'], ['amount' => $amount]);
            Response::ok($result, 201);
        });

        $router->post('/api/v1/admin/fees/refunds', $auth, $feeManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['paymentId', 'amount']);
            $amount = self::num($b, 'amount');
            $result = Db::withTransaction(static function () use ($req, $b, $amount): array {
                $payment = Db::queryOne('SELECT * FROM payments WHERE id = ? FOR UPDATE', [self::str($b, 'paymentId')]);
                if (!$payment || $amount <= 0 || $amount > (float) $payment['amount']) {
                    Response::fail(422, 'VALIDATION_ERROR', 'Refund amount must be within the payment amount');
                }
                $refundId = Db::uuid();
                Db::execute('INSERT INTO refunds (id, payment_id, amount, reason, created_by_user_id) VALUES (?, ?, ?, ?, ?)',
                    [$refundId, $payment['id'], $amount, self::str($b, 'reason') ?: null, $req->user['id']]);
                Db::execute("UPDATE payments SET status = 'REFUNDED' WHERE id = ?", [$payment['id']]);
                $invoice = Db::queryOne('SELECT * FROM student_invoices WHERE id = ? FOR UPDATE', [$payment['invoice_id']]);
                $paid = max(0.0, (float) $invoice['paid_amount'] - $amount);
                $payable = (float) $invoice['total_amount'] - (float) $invoice['discount_amount']
                    - (float) $invoice['scholarship_amount'] + (float) $invoice['fine_amount'];
                $status = $paid <= 0 ? 'UNPAID' : ($paid >= $payable - 0.001 ? 'PAID' : 'PARTIAL');
                Db::execute('UPDATE student_invoices SET paid_amount = ?, status = ? WHERE id = ?', [$paid, $status, $invoice['id']]);
                return ['refundId' => $refundId, 'invoiceStatus' => $status];
            });
            AuditService::record($req->user['id'], 'REFUND_RECORDED', 'refund', $result['refundId']);
            Response::ok($result, 201);
        });

        $router->get('/api/v1/admin/fees/reports', $auth, $feeManage, static function (Request $req): void {
            $daily = Db::query(
                "SELECT DATE(created_at) AS day, COALESCE(SUM(amount),0) AS collected
                 FROM payments WHERE status = 'VERIFIED' AND created_at >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)
                 GROUP BY DATE(created_at) ORDER BY day"
            );
            $monthly = Db::query(
                "SELECT DATE_FORMAT(created_at, '%Y-%m') AS month, COALESCE(SUM(amount),0) AS collected
                 FROM payments WHERE status = 'VERIFIED' GROUP BY month ORDER BY month DESC LIMIT 12"
            );
            $due = Db::queryOne(
                "SELECT COUNT(*) AS invoices,
                        COALESCE(SUM(total_amount - discount_amount - scholarship_amount + fine_amount - paid_amount),0) AS due_amount
                 FROM student_invoices WHERE status IN ('UNPAID','PARTIAL')"
            );
            Response::ok(['dailyCollection' => $daily, 'monthlyCollection' => $monthly, 'due' => $due]);
        });

        // Library
        $router->get('/api/v1/admin/library/books', $auth, $libraryManage, static function (Request $req): void {
            $search = trim((string) ($req->query['search'] ?? ''));
            $params = [];
            $where = 'WHERE b.is_active = 1';
            if ($search !== '') {
                $where .= ' AND (b.title LIKE ? OR b.author LIKE ? OR b.isbn LIKE ?)';
                $params = [Validator::likeContains($search), Validator::likeContains($search), Validator::likeContains($search)];
            }
            $rows = Db::query(
                "SELECT b.*, c.name AS category_name FROM books b
                 LEFT JOIN book_categories c ON c.id = b.category_id {$where} ORDER BY b.title LIMIT 500",
                $params
            );
            Response::ok(['books' => $rows]);
        });

        $router->post('/api/v1/admin/library/categories', $auth, $libraryManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['name']);
            $id = Db::uuid();
            Db::execute('INSERT INTO book_categories (id, name) VALUES (?, ?)', [$id, self::str($b, 'name')]);
            Response::ok(['id' => $id], 201);
        });

        $router->post('/api/v1/admin/library/books', $auth, $libraryManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['title']);
            $copies = max(0, (int) self::num($b, 'totalCopies', 1));
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO books (id, category_id, title, author, isbn, total_copies, available_copies) VALUES (?, ?, ?, ?, ?, ?, ?)',
                [$id, self::str($b, 'categoryId') ?: null, self::str($b, 'title'), self::str($b, 'author') ?: null,
                 self::str($b, 'isbn') ?: null, $copies, $copies]
            );
            Response::ok(['id' => $id], 201);
        });

        $router->put('/api/v1/admin/library/books/:id', $auth, $libraryManage, static function (Request $req): void {
            $b = self::body($req);
            $book = Db::queryOne('SELECT * FROM books WHERE id = ?', [(string) $req->params['id']]);
            if (!$book) {
                Response::fail(404, 'NOT_FOUND', 'Book not found');
            }
            $total = isset($b['totalCopies']) ? max(0, (int) self::num($b, 'totalCopies')) : (int) $book['total_copies'];
            $issued = (int) $book['total_copies'] - (int) $book['available_copies'];
            Db::execute(
                'UPDATE books SET title = ?, author = ?, isbn = ?, total_copies = ?, available_copies = ? WHERE id = ?',
                [self::str($b, 'title', $book['title']), self::str($b, 'author', (string) $book['author']) ?: null,
                 self::str($b, 'isbn', (string) $book['isbn']) ?: null, $total, max(0, $total - $issued), $book['id']]
            );
            Response::ok(['id' => $book['id']]);
        });

        $router->post('/api/v1/admin/library/issue', $auth, $libraryManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['bookId', 'userId']);
            $result = Db::withTransaction(static function () use ($b): array {
                $book = Db::queryOne('SELECT * FROM books WHERE id = ? AND is_active = 1 FOR UPDATE', [self::str($b, 'bookId')]);
                if (!$book || (int) $book['available_copies'] < 1) {
                    Response::fail(409, 'NO_COPIES', 'No copy of this book is available');
                }
                $id = Db::uuid();
                $due = self::str($b, 'dueDate') ?: date('Y-m-d', time() + 14 * 86400);
                Db::execute('INSERT INTO book_issues (id, book_id, user_id, due_date) VALUES (?, ?, ?, ?)',
                    [$id, $book['id'], self::str($b, 'userId'), $due]);
                Db::execute('UPDATE books SET available_copies = available_copies - 1 WHERE id = ?', [$book['id']]);
                return ['issueId' => $id, 'dueDate' => $due];
            });
            Response::ok($result, 201);
        });

        $router->post('/api/v1/admin/library/return', $auth, $libraryManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['issueId']);
            $result = Db::withTransaction(static function () use ($b): array {
                $issue = Db::queryOne('SELECT * FROM book_issues WHERE id = ? FOR UPDATE', [self::str($b, 'issueId')]);
                if (!$issue || $issue['status'] !== 'ISSUED') {
                    Response::fail(409, 'NOT_ISSUED', 'This issue is not open');
                }
                $lost = !empty($b['lost']);
                $lateDays = max(0, (int) floor((time() - strtotime((string) $issue['due_date'])) / 86400));
                $fine = $lost ? self::num($b, 'fineAmount', 500) : $lateDays * 10.0;
                Db::execute(
                    'UPDATE book_issues SET status = ?, returned_at = NOW(3), fine_amount = ? WHERE id = ?',
                    [$lost ? 'LOST' : 'RETURNED', $fine, $issue['id']]
                );
                if (!$lost) {
                    Db::execute('UPDATE books SET available_copies = LEAST(total_copies, available_copies + 1) WHERE id = ?', [$issue['book_id']]);
                } else {
                    Db::execute('UPDATE books SET total_copies = GREATEST(0, total_copies - 1) WHERE id = ?', [$issue['book_id']]);
                }
                return ['issueId' => $issue['id'], 'status' => $lost ? 'LOST' : 'RETURNED', 'fineAmount' => $fine];
            });
            Response::ok($result);
        });

        $router->get('/api/v1/admin/library/issues', $auth, $libraryManage, static function (Request $req): void {
            $rows = Db::query(
                "SELECT i.*, b.title AS book_title, u.full_name AS borrower_name
                 FROM book_issues i JOIN books b ON b.id = i.book_id JOIN users u ON u.id = i.user_id
                 ORDER BY i.issued_at DESC LIMIT 200"
            );
            Response::ok(['issues' => $rows]);
        });

        // Transport
        $transportTables = [
            'vehicles' => ['vehicles', ['registration_number' => 'registrationNumber', 'name' => 'name', 'capacity' => 'capacity']],
            'drivers' => ['drivers', ['full_name' => 'fullName', 'phone' => 'phone', 'license_number' => 'licenseNumber']],
            'routes' => ['transport_routes', ['name' => 'name', 'vehicle_id' => 'vehicleId', 'driver_id' => 'driverId', 'monthly_fee' => 'monthlyFee']],
        ];
        foreach ($transportTables as $segment => [$table, $fields]) {
            $router->get("/api/v1/admin/transport/{$segment}", $auth, $transportManage,
                static function (Request $req) use ($table, $segment): void {
                    Response::ok([$segment => Db::query("SELECT * FROM {$table} ORDER BY created_at DESC LIMIT 200")]);
                });
            $router->post("/api/v1/admin/transport/{$segment}", $auth, $transportManage,
                static function (Request $req) use ($table, $fields): void {
                    $b = self::body($req);
                    $cols = ['id'];
                    $vals = [Db::uuid()];
                    foreach ($fields as $col => $key) {
                        $v = $b[$key] ?? null;
                        $cols[] = $col;
                        $vals[] = is_scalar($v) && $v !== '' ? $v : null;
                    }
                    $ph = implode(',', array_fill(0, count($cols), '?'));
                    Db::execute("INSERT INTO {$table} (" . implode(',', $cols) . ") VALUES ({$ph})", $vals);
                    Response::ok(['id' => $vals[0]], 201);
                });
        }

        $router->post('/api/v1/admin/transport/pickup-points', $auth, $transportManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['routeId', 'name']);
            $id = Db::uuid();
            Db::execute('INSERT INTO pickup_points (id, route_id, name, pickup_time, sort_order) VALUES (?, ?, ?, ?, ?)',
                [$id, self::str($b, 'routeId'), self::str($b, 'name'), self::str($b, 'pickupTime') ?: null, (int) self::num($b, 'sortOrder')]);
            Response::ok(['id' => $id], 201);
        });

        $router->get('/api/v1/admin/transport/assignments', $auth, $transportManage, static function (Request $req): void {
            $rows = Db::query(
                "SELECT a.*, u.full_name AS student_name, r.name AS route_name, p.name AS pickup_point
                 FROM student_transport_assignments a
                 JOIN student_profiles sp ON sp.id = a.student_profile_id
                 JOIN users u ON u.id = sp.user_id
                 JOIN transport_routes r ON r.id = a.route_id
                 LEFT JOIN pickup_points p ON p.id = a.pickup_point_id
                 WHERE a.is_active = 1 ORDER BY u.full_name LIMIT 500"
            );
            Response::ok(['assignments' => $rows]);
        });

        $router->post('/api/v1/admin/transport/assignments', $auth, $transportManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['studentProfileId', 'routeId']);
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO student_transport_assignments (id, student_profile_id, route_id, pickup_point_id)
                 VALUES (?, ?, ?, ?) ON DUPLICATE KEY UPDATE pickup_point_id = VALUES(pickup_point_id), is_active = 1',
                [$id, self::str($b, 'studentProfileId'), self::str($b, 'routeId'), self::str($b, 'pickupPointId') ?: null]
            );
            Response::ok(['id' => $id], 201);
        });

        $router->post('/api/v1/admin/transport/maintenance', $auth, $transportManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['vehicleId', 'title', 'serviceDate']);
            $id = Db::uuid();
            Db::execute('INSERT INTO vehicle_maintenance (id, vehicle_id, title, cost, service_date, note) VALUES (?, ?, ?, ?, ?, ?)',
                [$id, self::str($b, 'vehicleId'), self::str($b, 'title'), self::num($b, 'cost'),
                 self::str($b, 'serviceDate'), self::str($b, 'note') ?: null]);
            Response::ok(['id' => $id], 201);
        });

        // Leave + attendance correction approval
        $router->get('/api/v1/admin/leave-requests', $auth, $leaveManage, static function (Request $req): void {
            $rows = Db::query(
                "SELECT l.*, u.full_name, u.email FROM leave_requests l JOIN users u ON u.id = l.user_id
                 ORDER BY l.created_at DESC LIMIT 200"
            );
            Response::ok(['leaveRequests' => $rows]);
        });

        $router->post('/api/v1/admin/leave-requests/:id/:action', $auth, $leaveManage, static function (Request $req): void {
            $action = strtolower((string) $req->params['action']);
            if (!in_array($action, ['approve', 'reject'], true)) {
                Response::fail(422, 'VALIDATION_ERROR', 'Action must be approve or reject');
            }
            $status = $action === 'approve' ? 'APPROVED' : 'REJECTED';
            $changed = Db::execute(
                "UPDATE leave_requests SET status = ?, reviewer_user_id = ?, review_note = ? WHERE id = ? AND status = 'PENDING'",
                [$status, $req->user['id'], self::str(self::body($req), 'note') ?: null, (string) $req->params['id']]
            );
            if ($changed === 0) {
                Response::fail(409, 'ALREADY_REVIEWED', 'This leave request was already reviewed');
            }
            AuditService::record($req->user['id'], 'LEAVE_' . $status, 'leave_request', (string) $req->params['id']);
            Response::ok(['status' => $status]);
        });

        $router->get('/api/v1/admin/attendance/corrections', $auth, $leaveManage, static function (Request $req): void {
            $rows = Db::query(
                "SELECT c.*, u.full_name AS requested_by_name, su.full_name AS student_name, s.session_date
                 FROM attendance_corrections c
                 JOIN users u ON u.id = c.requested_by_user_id
                 JOIN attendance_records r ON r.id = c.attendance_record_id
                 JOIN attendance_sessions s ON s.id = r.session_id
                 JOIN student_profiles sp ON sp.id = r.student_profile_id
                 JOIN users su ON su.id = sp.user_id
                 ORDER BY c.created_at DESC LIMIT 200"
            );
            Response::ok(['corrections' => $rows]);
        });

        $router->post('/api/v1/admin/attendance/corrections/:id/:action', $auth, $leaveManage, static function (Request $req): void {
            $action = strtolower((string) $req->params['action']);
            if (!in_array($action, ['approve', 'reject'], true)) {
                Response::fail(422, 'VALIDATION_ERROR', 'Action must be approve or reject');
            }
            $result = Db::withTransaction(static function () use ($req, $action): string {
                $correction = Db::queryOne('SELECT * FROM attendance_corrections WHERE id = ? FOR UPDATE', [(string) $req->params['id']]);
                if (!$correction || $correction['status'] !== 'PENDING') {
                    Response::fail(409, 'ALREADY_REVIEWED', 'This correction was already reviewed');
                }
                $status = $action === 'approve' ? 'APPROVED' : 'REJECTED';
                Db::execute('UPDATE attendance_corrections SET status = ?, reviewer_user_id = ? WHERE id = ?',
                    [$status, $req->user['id'], $correction['id']]);
                if ($action === 'approve') {
                    $new = $correction['new_status'] === 'LEAVE' ? 'EXCUSED' : $correction['new_status'];
                    Db::execute('UPDATE attendance_records SET status = ? WHERE id = ?', [$new, $correction['attendance_record_id']]);
                }
                return $status;
            });
            AuditService::record($req->user['id'], 'ATTENDANCE_CORRECTION_' . $result, 'attendance_correction', (string) $req->params['id']);
            Response::ok(['status' => $result]);
        });

        // Results approve / publish
        foreach (['approve' => 'IN_REVIEW', 'publish' => 'PUBLISHED'] as $action => $target) {
            $router->post("/api/v1/admin/results/{$action}", $auth, $resultManage,
                static function (Request $req) use ($action, $target): void {
                    $b = self::body($req);
                    self::requireFields($b, ['examId']);
                    $exam = Db::queryOne('SELECT * FROM exams WHERE id = ?', [self::str($b, 'examId')]);
                    if (!$exam) {
                        Response::fail(404, 'NOT_FOUND', 'Exam not found');
                    }
                    if ($action === 'publish' && $exam['status'] !== 'IN_REVIEW') {
                        Response::fail(409, 'NOT_SUBMITTED', 'Marks must be submitted and reviewed before publishing');
                    }
                    Db::execute('UPDATE exams SET status = ? WHERE id = ?', [$target, $exam['id']]);
                    AuditService::record($req->user['id'], 'RESULT_' . strtoupper($action) . 'D', 'exam', $exam['id']);
                    Response::ok(['examId' => $exam['id'], 'status' => $target]);
                });
        }

        // Academic extras: classes alias, rooms, holidays
        $router->get('/api/v1/admin/academic/classes', $auth, $academicManage, static function (Request $req): void {
            $rows = Db::query(
                "SELECT b.*, d.code AS department_code, d.name AS department_name
                 FROM batches b JOIN departments d ON d.id = b.department_id ORDER BY d.code, b.code"
            );
            Response::ok(['classes' => $rows]);
        });

        $router->post('/api/v1/admin/academic/classes', $auth, $academicManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['departmentId', 'sessionId', 'code', 'name']);
            $id = Db::uuid();
            Db::execute('INSERT INTO batches (id, department_id, session_id, code, name) VALUES (?, ?, ?, ?, ?)',
                [$id, self::str($b, 'departmentId'), self::str($b, 'sessionId'), self::str($b, 'code'), self::str($b, 'name')]);
            Response::ok(['id' => $id], 201);
        });

        $router->get('/api/v1/admin/academic/rooms', $auth, $academicManage, static function (Request $req): void {
            Response::ok(['rooms' => Db::query('SELECT * FROM rooms WHERE is_active = 1 ORDER BY code')]);
        });

        $router->post('/api/v1/admin/academic/rooms', $auth, $academicManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['code', 'name']);
            $id = Db::uuid();
            Db::execute('INSERT INTO rooms (id, branch_id, code, name, capacity) VALUES (?, ?, ?, ?, ?)',
                [$id, self::str($b, 'branchId') ?: null, self::str($b, 'code'), self::str($b, 'name'),
                 isset($b['capacity']) ? (int) self::num($b, 'capacity') : null]);
            Response::ok(['id' => $id], 201);
        });

        $router->get('/api/v1/admin/academic/holidays', $auth, $academicManage, static function (Request $req): void {
            Response::ok(['holidays' => Db::query('SELECT * FROM holidays ORDER BY holiday_date')]);
        });

        $router->post('/api/v1/admin/academic/holidays', $auth, $academicManage, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['title', 'date']);
            $id = Db::uuid();
            Db::execute('INSERT INTO holidays (id, title, holiday_date, description) VALUES (?, ?, ?, ?)',
                [$id, self::str($b, 'title'), self::str($b, 'date'), self::str($b, 'description') ?: null]);
            Response::ok(['id' => $id], 201);
        });

        // Student update + promotion (history kept, records never deleted)
        $router->put('/api/v1/admin/students/:id', $auth, $studentManage, static function (Request $req): void {
            $b = self::body($req);
            $student = Db::queryOne('SELECT * FROM student_profiles WHERE id = ?', [(string) $req->params['id']]);
            if (!$student) {
                Response::fail(404, 'NOT_FOUND', 'Student not found');
            }
            Db::withTransaction(static function () use ($b, $student): void {
                if (self::str($b, 'fullName') !== '' || self::str($b, 'phone') !== '' || self::str($b, 'address') !== '') {
                    Db::execute(
                        'UPDATE users SET full_name = COALESCE(NULLIF(?, \'\'), full_name),
                           phone = COALESCE(NULLIF(?, \'\'), phone), address = COALESCE(NULLIF(?, \'\'), address)
                         WHERE id = ?',
                        [self::str($b, 'fullName'), self::str($b, 'phone'), self::str($b, 'address'), $student['user_id']]
                    );
                }
                Db::execute(
                    'UPDATE student_profiles SET guardian_phone = COALESCE(NULLIF(?, \'\'), guardian_phone) WHERE id = ?',
                    [self::str($b, 'guardianPhone'), $student['id']]
                );
            });
            AuditService::record($req->user['id'], 'STUDENT_UPDATED', 'student_profile', $student['id']);
            Response::ok(['id' => $student['id']]);
        });

        $router->post('/api/v1/admin/students/:id/promote', $auth, $studentManage, static function (Request $req): void {
            $b = self::body($req);
            $student = Db::queryOne('SELECT * FROM student_profiles WHERE id = ?', [(string) $req->params['id']]);
            if (!$student) {
                Response::fail(404, 'NOT_FOUND', 'Student not found');
            }
            Db::withTransaction(static function () use ($req, $b, $student): void {
                Db::execute(
                    'INSERT INTO student_enrollments (id, student_profile_id, batch_id, section_id, term_id, roll_number, note, created_by_user_id)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                    [Db::uuid(), $student['id'], $student['batch_id'], $student['section_id'],
                     $student['current_term_id'], $student['student_id_number'], 'Before promotion', $req->user['id']]
                );
                Db::execute(
                    'UPDATE student_profiles SET
                       batch_id = COALESCE(NULLIF(?, \'\'), batch_id),
                       section_id = COALESCE(NULLIF(?, \'\'), section_id),
                       current_term_id = COALESCE(NULLIF(?, \'\'), current_term_id)
                     WHERE id = ?',
                    [self::str($b, 'batchId'), self::str($b, 'sectionId'), self::str($b, 'termId'), $student['id']]
                );
                Db::execute(
                    'INSERT INTO student_enrollments (id, student_profile_id, batch_id, section_id, term_id, roll_number, note, created_by_user_id)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                    [Db::uuid(), $student['id'],
                     self::str($b, 'batchId') ?: $student['batch_id'],
                     self::str($b, 'sectionId') ?: $student['section_id'],
                     self::str($b, 'termId') ?: $student['current_term_id'],
                     self::str($b, 'rollNumber') ?: $student['student_id_number'],
                     self::str($b, 'note', 'Promotion'), $req->user['id']]
                );
            });
            AuditService::record($req->user['id'], 'STUDENT_PROMOTED', 'student_profile', $student['id']);
            Response::ok(['id' => $student['id'], 'promoted' => true]);
        });

        // Reports
        $router->get('/api/v1/admin/reports', $auth, $reportRead, static function (Request $req): void {
            $type = strtolower(trim((string) ($req->query['type'] ?? 'summary')));
            $data = match ($type) {
                'students' => Db::query(
                    "SELECT d.code AS department, COUNT(*) AS students FROM student_profiles sp
                     JOIN departments d ON d.id = sp.department_id GROUP BY d.code ORDER BY d.code"),
                'teachers' => Db::query(
                    "SELECT d.code AS department, COUNT(*) AS teachers FROM teacher_profiles tp
                     JOIN departments d ON d.id = tp.department_id WHERE tp.is_active = 1 GROUP BY d.code ORDER BY d.code"),
                'attendance' => Db::query(
                    "SELECT s.session_date, COUNT(r.id) AS total, SUM(r.status='PRESENT') AS present, SUM(r.status='ABSENT') AS absent
                     FROM attendance_sessions s LEFT JOIN attendance_records r ON r.session_id = s.id
                     WHERE s.session_date >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)
                     GROUP BY s.session_date ORDER BY s.session_date"),
                'exams' => Db::query('SELECT status, COUNT(*) AS exams FROM exams GROUP BY status'),
                'fees' => Db::query(
                    "SELECT DATE_FORMAT(created_at, '%Y-%m') AS month, COALESCE(SUM(amount),0) AS collected
                     FROM payments WHERE status = 'VERIFIED' GROUP BY month ORDER BY month DESC LIMIT 12"),
                'due' => Db::query(
                    "SELECT i.invoice_number, u.full_name AS student_name,
                            (i.total_amount - i.discount_amount - i.scholarship_amount + i.fine_amount - i.paid_amount) AS due_amount
                     FROM student_invoices i JOIN student_profiles sp ON sp.id = i.student_profile_id
                     JOIN users u ON u.id = sp.user_id
                     WHERE i.status IN ('UNPAID','PARTIAL') ORDER BY due_amount DESC LIMIT 200"),
                'admissions' => Db::query(
                    "SELECT DATE_FORMAT(created_at, '%Y-%m') AS month, COUNT(*) AS students
                     FROM student_profiles GROUP BY month ORDER BY month DESC LIMIT 12"),
                default => [
                    'students' => (int) (Db::queryOne('SELECT COUNT(*) AS c FROM student_profiles')['c'] ?? 0),
                    'teachers' => (int) (Db::queryOne('SELECT COUNT(*) AS c FROM teacher_profiles WHERE is_active = 1')['c'] ?? 0),
                    'departments' => (int) (Db::queryOne('SELECT COUNT(*) AS c FROM departments WHERE is_active = 1')['c'] ?? 0),
                    'pendingLeave' => (int) (Db::queryOne("SELECT COUNT(*) AS c FROM leave_requests WHERE status = 'PENDING'")['c'] ?? 0),
                    'dueInvoices' => (int) (Db::queryOne("SELECT COUNT(*) AS c FROM student_invoices WHERE status IN ('UNPAID','PARTIAL')")['c'] ?? 0),
                ],
            };
            Response::ok(['type' => $type, 'report' => $data]);
        });

        // ------------------------------------------------------- Super Admin
        $router->get('/api/v1/superadmin/dashboard', $auth, $super, static function (Request $req): void {
            $count = static fn(string $sql): int => (int) (Db::queryOne($sql)['c'] ?? 0);
            Response::ok([
                'total_campuses' => $count('SELECT COUNT(*) AS c FROM branches'),
                'active_campuses' => $count("SELECT COUNT(*) AS c FROM branches b LEFT JOIN branch_settings s ON s.branch_id = b.id WHERE COALESCE(s.status,'ACTIVE') = 'ACTIVE'"),
                'suspended_campuses' => $count("SELECT COUNT(*) AS c FROM branch_settings WHERE status = 'SUSPENDED'"),
                'total_users' => $count('SELECT COUNT(*) AS c FROM users'),
                'total_students' => $count('SELECT COUNT(*) AS c FROM student_profiles'),
                'total_teachers' => $count('SELECT COUNT(*) AS c FROM teacher_profiles WHERE is_active = 1'),
                'active_sessions' => $count('SELECT COUNT(*) AS c FROM refresh_sessions WHERE revoked_at IS NULL AND expires_at > NOW(3)'),
                'recent_activities' => Db::query(
                    'SELECT al.action, al.entity_type, al.created_at, u.full_name AS actor_name
                     FROM audit_logs al LEFT JOIN users u ON u.id = al.actor_user_id
                     ORDER BY al.created_at DESC LIMIT 10'
                ),
            ]);
        });

        $router->get('/api/v1/superadmin/campuses', $auth, $super, static function (Request $req): void {
            $rows = Db::query(
                "SELECT b.*, COALESCE(s.status, 'ACTIVE') AS status, s.email, s.phone, s.campus_type, s.established_year
                 FROM branches b LEFT JOIN branch_settings s ON s.branch_id = b.id ORDER BY b.name"
            );
            Response::ok(['campuses' => $rows]);
        });

        $router->post('/api/v1/superadmin/campuses', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['code', 'name']);
            $institution = Db::queryOne('SELECT id FROM institutions ORDER BY created_at LIMIT 1');
            if (!$institution) {
                Response::fail(409, 'NO_INSTITUTION', 'Create the institution first');
            }
            $id = Db::uuid();
            Db::withTransaction(static function () use ($b, $institution, $id): void {
                Db::execute('INSERT INTO branches (id, institution_id, code, name, address, is_active) VALUES (?, ?, ?, ?, ?, 1)',
                    [$id, $institution['id'], strtoupper(self::str($b, 'code')), self::str($b, 'name'), self::str($b, 'address') ?: null]);
                Db::execute(
                    'INSERT INTO branch_settings (branch_id, status, email, phone, campus_type, established_year) VALUES (?, ?, ?, ?, ?, ?)',
                    [$id, strtoupper(self::str($b, 'status', 'ACTIVE')), self::str($b, 'email') ?: null,
                     self::str($b, 'phone') ?: null, self::str($b, 'campusType') ?: null,
                     isset($b['establishedYear']) ? (int) self::num($b, 'establishedYear') : null]
                );
            });
            AuditService::record($req->user['id'], 'CAMPUS_CREATED', 'branch', $id);
            Response::ok(['id' => $id], 201);
        });

        $router->put('/api/v1/superadmin/campuses/:id', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            $branch = Db::queryOne('SELECT * FROM branches WHERE id = ?', [(string) $req->params['id']]);
            if (!$branch) {
                Response::fail(404, 'NOT_FOUND', 'Campus not found');
            }
            $status = strtoupper(self::str($b, 'status', 'ACTIVE'));
            if (!in_array($status, ['PENDING', 'ACTIVE', 'SUSPENDED', 'INACTIVE', 'ARCHIVED'], true)) {
                Response::fail(422, 'VALIDATION_ERROR', 'Invalid campus status');
            }
            Db::withTransaction(static function () use ($b, $branch, $status): void {
                Db::execute('UPDATE branches SET name = ?, address = ?, is_active = ? WHERE id = ?',
                    [self::str($b, 'name', $branch['name']), self::str($b, 'address', (string) $branch['address']) ?: null,
                     $status === 'ACTIVE' ? 1 : 0, $branch['id']]);
                Db::execute(
                    'INSERT INTO branch_settings (branch_id, status, email, phone, campus_type, established_year)
                     VALUES (?, ?, ?, ?, ?, ?)
                     ON DUPLICATE KEY UPDATE status = VALUES(status), email = VALUES(email), phone = VALUES(phone),
                       campus_type = VALUES(campus_type), established_year = VALUES(established_year)',
                    [$branch['id'], $status, self::str($b, 'email') ?: null, self::str($b, 'phone') ?: null,
                     self::str($b, 'campusType') ?: null,
                     isset($b['establishedYear']) ? (int) self::num($b, 'establishedYear') : null]
                );
            });
            AuditService::record($req->user['id'], 'CAMPUS_UPDATED', 'branch', $branch['id'], ['status' => $status]);
            Response::ok(['id' => $branch['id'], 'status' => $status]);
        });

        $router->get('/api/v1/superadmin/users', $auth, $super, static function (Request $req): void {
            $search = trim((string) ($req->query['search'] ?? ''));
            $params = [];
            $where = 'WHERE 1=1';
            if ($search !== '') {
                $where .= ' AND (u.full_name LIKE ? OR u.email LIKE ?)';
                $params = [Validator::likeContains($search), Validator::likeContains($search)];
            }
            $rows = Db::query(
                "SELECT u.id, u.email, u.phone, u.full_name, u.account_status, u.is_active, u.last_login_at, u.created_at,
                        GROUP_CONCAT(r.code) AS roles
                 FROM users u
                 LEFT JOIN user_roles ur ON ur.user_id = u.id
                 LEFT JOIN roles r ON r.id = ur.role_id
                 {$where} GROUP BY u.id ORDER BY u.created_at DESC LIMIT 500",
                $params
            );
            Response::ok(['users' => $rows]);
        });

        $router->post('/api/v1/superadmin/users', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['email', 'fullName', 'password', 'role']);
            if (strlen(self::str($b, 'password')) < 8) {
                Response::fail(422, 'VALIDATION_ERROR', 'Password must be at least 8 characters');
            }
            $role = Db::queryOne('SELECT id FROM roles WHERE code = ?', [strtoupper(self::str($b, 'role'))]);
            if (!$role) {
                Response::fail(422, 'VALIDATION_ERROR', 'Unknown role');
            }
            $id = Db::uuid();
            Db::withTransaction(static function () use ($b, $role, $id): void {
                Db::execute(
                    "INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
                     VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
                    [$id, strtolower(self::str($b, 'email')), self::str($b, 'phone') ?: null, self::str($b, 'fullName'),
                     SecurityMiddleware::hashPassword(self::str($b, 'password'))]
                );
                Db::execute('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [$id, $role['id']]);
            });
            AuditService::record($req->user['id'], 'USER_CREATED', 'user', $id, ['role' => strtoupper(self::str($b, 'role'))]);
            Response::ok(['id' => $id], 201);
        });

        $router->post('/api/v1/superadmin/users/:id/:action', $auth, $super, static function (Request $req): void {
            $action = strtolower((string) $req->params['action']);
            $userId = (string) $req->params['id'];
            $user = Db::queryOne('SELECT id FROM users WHERE id = ?', [$userId]);
            if (!$user) {
                Response::fail(404, 'NOT_FOUND', 'User not found');
            }
            if ($action === 'activate') {
                Db::execute('UPDATE users SET is_active = 1 WHERE id = ?', [$userId]);
            } elseif ($action === 'deactivate' || $action === 'lock') {
                Db::execute('UPDATE users SET is_active = 0, token_version = token_version + 1 WHERE id = ?', [$userId]);
                Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [$userId]);
            } elseif ($action === 'unlock') {
                Db::execute('UPDATE users SET is_active = 1 WHERE id = ?', [$userId]);
            } elseif ($action === 'force-logout' || $action === 'revoke-sessions') {
                Db::execute('UPDATE users SET token_version = token_version + 1 WHERE id = ?', [$userId]);
                Db::execute('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [$userId]);
            } else {
                Response::fail(422, 'VALIDATION_ERROR', 'Action must be activate, deactivate, lock, unlock or force-logout');
            }
            AuthMiddleware::invalidateUserAuthCache($userId);
            AuditService::record($req->user['id'], 'USER_' . strtoupper(str_replace('-', '_', $action)), 'user', $userId);
            Response::ok(['id' => $userId, 'action' => $action]);
        });

        $router->get('/api/v1/superadmin/roles', $auth, $super, static function (Request $req): void {
            $roles = Db::query('SELECT * FROM roles ORDER BY code');
            foreach ($roles as &$role) {
                $role['permissions'] = array_column(Db::query(
                    'SELECT p.code FROM permissions p JOIN role_permissions rp ON rp.permission_id = p.id WHERE rp.role_id = ? ORDER BY p.code',
                    [$role['id']]
                ), 'code');
            }
            Response::ok(['roles' => $roles]);
        });

        $router->post('/api/v1/superadmin/roles', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['code', 'name']);
            $id = Db::uuid();
            Db::withTransaction(static function () use ($b, $id): void {
                Db::execute('INSERT INTO roles (id, code, name) VALUES (?, ?, ?)',
                    [$id, strtoupper(self::str($b, 'code')), self::str($b, 'name')]);
                foreach (is_array($b['permissions'] ?? null) ? $b['permissions'] : [] as $code) {
                    $perm = Db::queryOne('SELECT id FROM permissions WHERE code = ?', [strtoupper((string) $code)]);
                    if ($perm) {
                        Db::execute('INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?)', [$id, $perm['id']]);
                    }
                }
            });
            Response::ok(['id' => $id], 201);
        });

        $router->post('/api/v1/superadmin/roles/:id/permissions', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            $role = Db::queryOne('SELECT id FROM roles WHERE id = ?', [(string) $req->params['id']]);
            if (!$role) {
                Response::fail(404, 'NOT_FOUND', 'Role not found');
            }
            Db::withTransaction(static function () use ($b, $role): void {
                if (!empty($b['replace'])) {
                    Db::execute('DELETE FROM role_permissions WHERE role_id = ?', [$role['id']]);
                }
                foreach (is_array($b['permissions'] ?? null) ? $b['permissions'] : [] as $code) {
                    $perm = Db::queryOne('SELECT id FROM permissions WHERE code = ?', [strtoupper((string) $code)]);
                    if ($perm) {
                        Db::execute('INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?)', [$role['id'], $perm['id']]);
                    }
                }
            });
            AuditService::record($req->user['id'], 'ROLE_PERMISSIONS_UPDATED', 'role', $role['id']);
            Response::ok(['id' => $role['id']]);
        });

        $router->get('/api/v1/superadmin/permissions', $auth, $super, static function (Request $req): void {
            Response::ok(['permissions' => Db::query('SELECT * FROM permissions ORDER BY code')]);
        });

        $router->post('/api/v1/superadmin/permissions', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            self::requireFields($b, ['code']);
            $id = Db::uuid();
            Db::execute('INSERT INTO permissions (id, code, description) VALUES (?, ?, ?)',
                [$id, strtoupper(self::str($b, 'code')), self::str($b, 'description') ?: null]);
            Response::ok(['id' => $id], 201);
        });

        $router->get('/api/v1/superadmin/security/logs', $auth, $super, static function (Request $req): void {
            $attempts = [];
            try {
                $attempts = Db::query('SELECT * FROM login_attempts ORDER BY created_at DESC LIMIT 100');
            } catch (\Throwable) {
            }
            $sessions = Db::query(
                "SELECT s.id, s.user_id, u.full_name, u.email, s.created_at, s.expires_at
                 FROM refresh_sessions s JOIN users u ON u.id = s.user_id
                 WHERE s.revoked_at IS NULL AND s.expires_at > NOW(3) ORDER BY s.created_at DESC LIMIT 100"
            );
            Response::ok(['loginAttempts' => $attempts, 'activeSessions' => $sessions]);
        });

        $router->get('/api/v1/superadmin/audit-logs', $auth, $super, static function (Request $req): void {
            $limit = min(max(1, (int) ($req->query['limit'] ?? 100)), 500);
            $rows = Db::query(
                'SELECT al.*, u.full_name AS actor_name, u.email AS actor_email
                 FROM audit_logs al LEFT JOIN users u ON u.id = al.actor_user_id
                 ORDER BY al.created_at DESC LIMIT ?',
                [$limit]
            );
            Response::ok(['auditLogs' => $rows]);
        });

        $router->get('/api/v1/superadmin/system/health', $auth, $super, static function (Request $req): void {
            $db = Db::checkHealth();
            $tables = (int) (Db::queryOne(
                'SELECT COUNT(*) AS c FROM information_schema.tables WHERE table_schema = DATABASE()'
            )['c'] ?? 0);
            $backups = Db::query('SELECT * FROM backup_logs ORDER BY created_at DESC LIMIT 10');
            Response::ok([
                'database' => $db['ok'] ? 'connected' : 'disconnected',
                'tables' => $tables,
                'phpVersion' => PHP_VERSION,
                'recentBackups' => $backups,
            ]);
        });

        $router->post('/api/v1/superadmin/database/backup', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            // Sensitive action: the caller must confirm with their password.
            $me = Db::queryOne('SELECT password_hash FROM users WHERE id = ?', [$req->user['id']]);
            if (!$me || !password_verify(self::str($b, 'password'), (string) $me['password_hash'])) {
                Response::fail(403, 'REAUTH_REQUIRED', 'Enter your password to create a backup');
            }
            $dir = dirname(__DIR__, 2) . '/storage/backups';
            if (!is_dir($dir)) {
                mkdir($dir, 0770, true);
            }
            $fileName = 'backup-' . date('Ymd-His') . '-' . bin2hex(random_bytes(4)) . '.sql.enc';
            $path = $dir . '/' . $fileName;
            $tmpPath = $path . '.tmp';
            $tables = array_column(Db::query(
                'SELECT table_name AS name FROM information_schema.tables WHERE table_schema = DATABASE() ORDER BY table_name'
            ), 'name');
            $out = fopen($tmpPath, 'wb');
            if ($out === false) {
                Response::fail(500, 'BACKUP_FAILED', 'Could not create the backup file');
            }
            $pdo = Db::pdo();
            fwrite($out, "-- SAIC CAMPUS backup " . date('c') . "\nSET FOREIGN_KEY_CHECKS=0;\n");
            foreach ($tables as $table) {
                $create = Db::queryOne("SHOW CREATE TABLE `{$table}`");
                $createSql = $create['Create Table'] ?? $create['Create View'] ?? null;
                if ($createSql) {
                    fwrite($out, "\nDROP TABLE IF EXISTS `{$table}`;\n{$createSql};\n");
                }
                $stmt = $pdo->query("SELECT * FROM `{$table}`");
                if ($stmt !== false) {
                    while (($row = $stmt->fetch(\PDO::FETCH_NUM)) !== false) {
                        $values = array_map(
                            static fn($v): string => $v === null ? 'NULL' : $pdo->quote((string) $v),
                            $row
                        );
                        fwrite($out, "INSERT INTO `{$table}` VALUES (" . implode(',', $values) . ");\n");
                    }
                }
            }
            fwrite($out, "SET FOREIGN_KEY_CHECKS=1;\n");
            fclose($out);
            // Encrypt at rest (AES-256-GCM). Decrypt offline with
            // database/decrypt-backup.php using the dedicated backup key.
            // Never reuse JWT_ACCESS_SECRET here: rotating the token secret
            // must not make existing backups permanently unreadable.
            $plain = (string) file_get_contents($tmpPath);
            @unlink($tmpPath);
            $keyMaterial = Env::requireSecret('BACKUP_ENCRYPTION_KEY');
            file_put_contents($path, SecretBox::encrypt($plain, $keyMaterial));
            @chmod($path, 0600);
            $size = (int) filesize($path);
            Db::execute('INSERT INTO backup_logs (id, requested_by_user_id, file_name, size_bytes) VALUES (?, ?, ?, ?)',
                [Db::uuid(), $req->user['id'], $fileName, $size]);
            AuditService::record($req->user['id'], 'DATABASE_BACKUP_CREATED', 'backup', $fileName, ['sizeBytes' => $size]);
            Response::ok(['fileName' => $fileName, 'sizeBytes' => $size], 201);
        });

        // Database Schema Inspector, SQL File Checker, Safe Auto-Sync & Table Analyzer (SUPER_ADMIN only)
        $router->get('/api/v1/superadmin/database/inspect', $auth, $super, static function (Request $req): void {
            Response::ok(\SaicCampus\Services\DatabaseSchemaService::inspect());
        });

        $router->post('/api/v1/superadmin/database/sync', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            $table = self::str($b, 'table') ?: null;
            $sqlFile = self::str($b, 'sqlFile') ?: null;
            $result = \SaicCampus\Services\DatabaseSchemaService::sync($table, $sqlFile);
            AuditService::record(
                $req->user['id'],
                'DATABASE_SCHEMA_SYNC',
                'database',
                $table ?? ($sqlFile ?? 'all'),
                [
                    'createdTables' => $result['createdTables'] ?? [],
                    'addedColumns' => $result['addedColumns'] ?? [],
                    'errorCount' => count($result['errors'] ?? []),
                ]
            );
            if (!($result['ok'] ?? false) && empty($result['createdTables']) && empty($result['addedColumns']) && !empty($result['error'])) {
                Response::fail(400, 'SCHEMA_SYNC_REJECTED', (string) $result['error']);
            }
            Response::ok($result);
        });

        $router->post('/api/v1/superadmin/database/analyze', $auth, $super, static function (Request $req): void {
            $b = self::body($req);
            $table = self::str($b, 'table') ?: null;
            $report = \SaicCampus\Services\DatabaseSchemaService::analyzeTables($table);
            AuditService::record(
                $req->user['id'],
                'DATABASE_TABLES_ANALYZED',
                'database',
                $table ?? 'all',
                [
                    'analyzedCount' => $report['analyzedCount'],
                    'okCount' => $report['okCount'],
                    'warningCount' => $report['warningCount'],
                ]
            );
            Response::ok($report);
        });

        // -------------------------------------------------- Verified Student Services (Phase 5)
        $requireVerifiedStudentProfile = static function (Request $req): array {
            if (($req->user['accountStatus'] ?? '') !== 'VERIFIED') {
                Response::fail(403, 'ACCOUNT_NOT_VERIFIED', 'Your student account must be verified to access campus services');
            }
            $profile = Db::queryOne('SELECT * FROM student_profiles WHERE user_id = ?', [$req->user['id']]);
            if (!$profile) {
                Response::fail(403, 'STUDENT_PROFILE_REQUIRED', 'Student profile not found');
            }
            return $profile;
        };

        $router->get('/api/v1/students/me/fees', $auth, static function (Request $req) use ($requireVerifiedStudentProfile): void {
            $profile = $requireVerifiedStudentProfile($req);
            $invoices = Db::query(
                'SELECT id, invoice_number, title, total_amount, discount_amount, scholarship_amount,
                        fine_amount, paid_amount, status, due_date, created_at
                 FROM student_invoices
                 WHERE student_profile_id = ?
                 ORDER BY created_at DESC LIMIT 100',
                [$profile['id']]
            );

            $invoiceIds = array_column($invoices, 'id');
            $itemsByInv = [];
            $paymentsByInv = [];
            if ($invoiceIds !== []) {
                $ph = self::placeholders($invoiceIds);
                $items = Db::query(
                    "SELECT ii.id, ii.invoice_id, ii.description, ii.amount, fc.name AS category_name
                     FROM invoice_items ii
                     LEFT JOIN fee_categories fc ON fc.id = ii.fee_category_id
                     WHERE ii.invoice_id IN ({$ph})",
                    $invoiceIds
                );
                foreach ($items as $it) {
                    $itemsByInv[(string) $it['invoice_id']][] = [
                        'id' => $it['id'],
                        'description' => $it['description'],
                        'categoryName' => $it['category_name'],
                        'amount' => (float) $it['amount'],
                    ];
                }
                $payments = Db::query(
                    "SELECT id, invoice_id, receipt_number, amount, method, transaction_ref, status, created_at
                     FROM payments
                     WHERE invoice_id IN ({$ph})
                     ORDER BY created_at DESC",
                    $invoiceIds
                );
                foreach ($payments as $p) {
                    $paymentsByInv[(string) $p['invoice_id']][] = [
                        'id' => $p['id'],
                        'receiptNumber' => $p['receipt_number'],
                        'amount' => (float) $p['amount'],
                        'method' => $p['method'],
                        'transactionRef' => $p['transaction_ref'],
                        'status' => $p['status'],
                        'createdAt' => $p['created_at'],
                    ];
                }
            }

            $totalBilled = 0.0;
            $totalPaid = 0.0;
            $totalDiscount = 0.0;
            $totalScholarship = 0.0;
            $totalFine = 0.0;
            $totalDue = 0.0;
            $unpaidCount = 0;

            $formatted = [];
            foreach ($invoices as $inv) {
                $total = (float) $inv['total_amount'];
                $discount = (float) $inv['discount_amount'];
                $scholarship = (float) $inv['scholarship_amount'];
                $fine = (float) $inv['fine_amount'];
                $paid = (float) $inv['paid_amount'];
                $net = max(0.0, $total - $discount - $scholarship + $fine);
                $due = $inv['status'] === 'CANCELLED' ? 0.0 : max(0.0, $net - $paid);

                if ($inv['status'] !== 'CANCELLED') {
                    $totalBilled += $total;
                    $totalDiscount += $discount;
                    $totalScholarship += $scholarship;
                    $totalFine += $fine;
                    $totalPaid += $paid;
                    $totalDue += $due;
                    if ($due > 0.009) {
                        $unpaidCount++;
                    }
                }

                $formatted[] = [
                    'id' => $inv['id'],
                    'invoiceNumber' => $inv['invoice_number'],
                    'title' => $inv['title'],
                    'totalAmount' => $total,
                    'discountAmount' => $discount,
                    'scholarshipAmount' => $scholarship,
                    'fineAmount' => $fine,
                    'netAmount' => $net,
                    'paidAmount' => $paid,
                    'dueAmount' => $due,
                    'status' => $inv['status'],
                    'dueDate' => $inv['due_date'],
                    'createdAt' => $inv['created_at'],
                    'items' => $itemsByInv[(string) $inv['id']] ?? [],
                    'payments' => $paymentsByInv[(string) $inv['id']] ?? [],
                ];
            }

            Response::ok([
                'summary' => [
                    'totalBilled' => round($totalBilled, 2),
                    'totalPaid' => round($totalPaid, 2),
                    'totalDiscount' => round($totalDiscount, 2),
                    'totalScholarship' => round($totalScholarship, 2),
                    'totalFine' => round($totalFine, 2),
                    'totalDue' => round($totalDue, 2),
                    'unpaidCount' => $unpaidCount,
                ],
                'invoices' => $formatted,
            ]);
        });

        $router->get('/api/v1/students/me/library', $auth, static function (Request $req) use ($requireVerifiedStudentProfile): void {
            $requireVerifiedStudentProfile($req);
            $today = self::dhakaNow()->format('Y-m-d');
            $loans = Db::query(
                "SELECT bi.id, bi.book_id, bi.issued_at, bi.due_date, bi.returned_at, bi.fine_amount, bi.status,
                        b.title AS book_title, b.author AS book_author, b.isbn AS book_isbn, bc.name AS category_name
                 FROM book_issues bi
                 JOIN books b ON b.id = bi.book_id
                 LEFT JOIN book_categories bc ON bc.id = b.category_id
                 WHERE bi.user_id = ?
                 ORDER BY bi.issued_at DESC LIMIT 100",
                [$req->user['id']]
            );

            $search = trim((string) ($req->query['search'] ?? ''));
            $catalogParams = [];
            $catalogWhere = 'WHERE b.is_active = 1';
            if ($search !== '') {
                $catalogWhere .= ' AND (b.title LIKE ? OR b.author LIKE ? OR b.isbn LIKE ?)';
                $like = Validator::likeContains($search);
                $catalogParams = [$like, $like, $like];
            }
            $catalog = Db::query(
                "SELECT b.id, b.title, b.author, b.isbn, b.total_copies, b.available_copies, bc.name AS category_name
                 FROM books b
                 LEFT JOIN book_categories bc ON bc.id = b.category_id
                 {$catalogWhere}
                 ORDER BY b.title ASC LIMIT 100",
                $catalogParams
            );

            $activeLoans = 0;
            $overdueCount = 0;
            $returnedCount = 0;
            $totalFine = 0.0;
            $formattedLoans = [];
            foreach ($loans as $l) {
                $status = (string) $l['status'];
                $dueDate = (string) ($l['due_date'] ?? '');
                $isOverdue = $status === 'ISSUED' && $dueDate !== '' && $dueDate < $today;
                if ($status === 'ISSUED') {
                    $activeLoans++;
                    if ($isOverdue) {
                        $overdueCount++;
                    }
                } elseif ($status === 'RETURNED') {
                    $returnedCount++;
                }
                $fine = (float) ($l['fine_amount'] ?? 0);
                $totalFine += $fine;
                $formattedLoans[] = [
                    'id' => $l['id'],
                    'bookId' => $l['book_id'],
                    'title' => $l['book_title'],
                    'author' => $l['book_author'],
                    'isbn' => $l['book_isbn'],
                    'categoryName' => $l['category_name'],
                    'issuedAt' => $l['issued_at'],
                    'dueDate' => $dueDate,
                    'returnedAt' => $l['returned_at'],
                    'fineAmount' => $fine,
                    'status' => $status,
                    'isOverdue' => $isOverdue,
                ];
            }

            $formattedCatalog = array_map(static fn(array $b): array => [
                'id' => $b['id'],
                'title' => $b['title'],
                'author' => $b['author'],
                'isbn' => $b['isbn'],
                'categoryName' => $b['category_name'],
                'totalCopies' => (int) $b['total_copies'],
                'availableCopies' => (int) $b['available_copies'],
            ], $catalog);

            Response::ok([
                'summary' => [
                    'activeLoans' => $activeLoans,
                    'overdueCount' => $overdueCount,
                    'returnedCount' => $returnedCount,
                    'totalFine' => round($totalFine, 2),
                ],
                'loans' => $formattedLoans,
                'catalog' => $formattedCatalog,
            ]);
        });

        $router->get('/api/v1/students/me/transport', $auth, static function (Request $req) use ($requireVerifiedStudentProfile): void {
            $profile = $requireVerifiedStudentProfile($req);
            $assignmentRow = Db::queryOne(
                "SELECT sta.id, sta.route_id, sta.pickup_point_id, sta.created_at,
                        tr.name AS route_name, tr.monthly_fee,
                        v.name AS vehicle_name, v.registration_number, v.capacity,
                        d.full_name AS driver_name, d.phone AS driver_phone,
                        pp.name AS pickup_point_name, pp.pickup_time
                 FROM student_transport_assignments sta
                 JOIN transport_routes tr ON tr.id = sta.route_id
                 LEFT JOIN vehicles v ON v.id = tr.vehicle_id
                 LEFT JOIN drivers d ON d.id = tr.driver_id
                 LEFT JOIN pickup_points pp ON pp.id = sta.pickup_point_id
                 WHERE sta.student_profile_id = ? AND sta.is_active = 1
                 ORDER BY sta.created_at DESC LIMIT 1",
                [$profile['id']]
            );

            $routes = Db::query(
                "SELECT tr.id, tr.name, tr.monthly_fee,
                        v.name AS vehicle_name, v.registration_number, v.capacity,
                        d.full_name AS driver_name, d.phone AS driver_phone
                 FROM transport_routes tr
                 LEFT JOIN vehicles v ON v.id = tr.vehicle_id
                 LEFT JOIN drivers d ON d.id = tr.driver_id
                 WHERE tr.is_active = 1
                 ORDER BY tr.name ASC LIMIT 100"
            );

            $routeIds = array_column($routes, 'id');
            $stopsByRoute = [];
            if ($routeIds !== []) {
                $ph = self::placeholders($routeIds);
                $stops = Db::query(
                    "SELECT id, route_id, name, pickup_time, sort_order
                     FROM pickup_points
                     WHERE route_id IN ({$ph})
                     ORDER BY sort_order ASC, name ASC",
                    $routeIds
                );
                foreach ($stops as $st) {
                    $stopsByRoute[(string) $st['route_id']][] = [
                        'id' => $st['id'],
                        'name' => $st['name'],
                        'pickupTime' => $st['pickup_time'],
                        'sortOrder' => (int) $st['sort_order'],
                    ];
                }
            }

            $assignment = $assignmentRow ? [
                'id' => $assignmentRow['id'],
                'routeId' => $assignmentRow['route_id'],
                'routeName' => $assignmentRow['route_name'],
                'monthlyFee' => (float) $assignmentRow['monthly_fee'],
                'vehicleName' => $assignmentRow['vehicle_name'],
                'registrationNumber' => $assignmentRow['registration_number'],
                'capacity' => $assignmentRow['capacity'] !== null ? (int) $assignmentRow['capacity'] : null,
                'driverName' => $assignmentRow['driver_name'],
                'driverPhone' => $assignmentRow['driver_phone'],
                'pickupPointName' => $assignmentRow['pickup_point_name'],
                'pickupTime' => $assignmentRow['pickup_time'],
                'pickupPoints' => $stopsByRoute[(string) $assignmentRow['route_id']] ?? [],
            ] : null;

            $formattedRoutes = array_map(static fn(array $r): array => [
                'id' => $r['id'],
                'name' => $r['name'],
                'monthlyFee' => (float) $r['monthly_fee'],
                'vehicleName' => $r['vehicle_name'],
                'registrationNumber' => $r['registration_number'],
                'capacity' => $r['capacity'] !== null ? (int) $r['capacity'] : null,
                'driverName' => $r['driver_name'],
                'driverPhone' => $r['driver_phone'],
                'pickupPoints' => $stopsByRoute[(string) $r['id']] ?? [],
            ], $routes);

            Response::ok([
                'assignment' => $assignment,
                'routes' => $formattedRoutes,
            ]);
        });

        $router->get('/api/v1/students/me/requests', $auth, static function (Request $req) use ($requireVerifiedStudentProfile): void {
            $requireVerifiedStudentProfile($req);
            $leaves = Db::query(
                'SELECT id, leave_type, from_date, to_date, reason, status, review_note, created_at, updated_at
                 FROM leave_requests
                 WHERE user_id = ?
                 ORDER BY created_at DESC LIMIT 100',
                [$req->user['id']]
            );
            $corrections = Db::query(
                "SELECT ac.id, ac.old_status, ac.new_status, ac.reason, ac.status, ac.created_at,
                        s.session_date, sub.code AS subject_code, sub.name AS subject_name
                 FROM attendance_corrections ac
                 JOIN attendance_records ar ON ar.id = ac.attendance_record_id
                 JOIN attendance_sessions s ON s.id = ar.session_id
                 JOIN subject_offerings so ON so.id = s.subject_offering_id
                 JOIN subjects sub ON sub.id = so.subject_id
                 WHERE ac.requested_by_user_id = ?
                 ORDER BY ac.created_at DESC LIMIT 50",
                [$req->user['id']]
            );
            Response::ok([
                'leaveRequests' => array_map(static fn(array $r): array => [
                    'id' => $r['id'],
                    'leaveType' => $r['leave_type'],
                    'fromDate' => $r['from_date'],
                    'toDate' => $r['to_date'],
                    'reason' => $r['reason'],
                    'status' => $r['status'],
                    'reviewNote' => $r['review_note'],
                    'createdAt' => $r['created_at'],
                ], $leaves),
                'attendanceCorrections' => array_map(static fn(array $c): array => [
                    'id' => $c['id'],
                    'oldStatus' => $c['old_status'],
                    'newStatus' => $c['new_status'],
                    'reason' => $c['reason'],
                    'status' => $c['status'],
                    'sessionDate' => $c['session_date'],
                    'subjectCode' => $c['subject_code'],
                    'subjectName' => $c['subject_name'],
                    'createdAt' => $c['created_at'],
                ], $corrections),
            ]);
        });

        $router->post('/api/v1/students/me/requests/leave', $auth, static function (Request $req) use ($requireVerifiedStudentProfile): void {
            $requireVerifiedStudentProfile($req);
            $b = self::body($req);
            self::requireFields($b, ['fromDate', 'toDate', 'reason']);
            $leaveType = strtoupper(self::str($b, 'leaveType', 'CASUAL'));
            if (!in_array($leaveType, ['SICK', 'CASUAL', 'EMERGENCY', 'ACADEMIC'], true)) {
                Response::fail(422, 'VALIDATION_ERROR', 'leaveType must be SICK, CASUAL, EMERGENCY, or ACADEMIC');
            }
            $fromDate = self::str($b, 'fromDate');
            $toDate = self::str($b, 'toDate');
            if (!preg_match('/^\d{4}-\d{2}-\d{2}$/', $fromDate) || !preg_match('/^\d{4}-\d{2}-\d{2}$/', $toDate)) {
                Response::fail(422, 'VALIDATION_ERROR', 'fromDate and toDate must be YYYY-MM-DD');
            }
            if ($toDate < $fromDate) {
                Response::fail(422, 'VALIDATION_ERROR', 'toDate cannot be earlier than fromDate');
            }
            $reason = mb_substr(self::str($b, 'reason'), 0, 1000);
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO leave_requests (id, user_id, leave_type, from_date, to_date, reason, status)
                 VALUES (?, ?, ?, ?, ?, ?, \'PENDING\')',
                [$id, $req->user['id'], $leaveType, $fromDate, $toDate, $reason]
            );
            AuditService::record($req->user['id'], 'STUDENT_LEAVE_REQUESTED', 'leave_request', $id);
            Response::ok([
                'id' => $id,
                'leaveType' => $leaveType,
                'fromDate' => $fromDate,
                'toDate' => $toDate,
                'reason' => $reason,
                'status' => 'PENDING',
                'createdAt' => Db::isoUtc(),
            ], 201);
        });

        $router->delete('/api/v1/students/me/requests/leave/:id', $auth, static function (Request $req) use ($requireVerifiedStudentProfile): void {
            $requireVerifiedStudentProfile($req);
            $id = (string) $req->params['id'];
            $existing = Db::queryOne(
                'SELECT id, status FROM leave_requests WHERE id = ? AND user_id = ?',
                [$id, $req->user['id']]
            );
            if (!$existing) {
                Response::fail(404, 'NOT_FOUND', 'Leave request not found');
            }
            if ($existing['status'] !== 'PENDING') {
                Response::fail(409, 'ALREADY_REVIEWED', 'Only pending leave requests can be cancelled');
            }
            Db::execute('DELETE FROM leave_requests WHERE id = ? AND user_id = ? AND status = \'PENDING\'', [$id, $req->user['id']]);
            AuditService::record($req->user['id'], 'STUDENT_LEAVE_CANCELLED', 'leave_request', $id);
            Response::ok(['deleted' => true, 'id' => $id]);
        });

    }
}
