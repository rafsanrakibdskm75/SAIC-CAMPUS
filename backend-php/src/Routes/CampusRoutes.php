<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Services\AuditService;
use SaicCampus\Services\MailTemplatesService;
use SaicCampus\Services\PushQueueService;
use SaicCampus\Services\StorageService;
use Throwable;

final class CampusRoutes
{
    /** @param array<string, mixed> $user */
    private static function isAdmin(array $user): bool
    {
        return AuthMiddleware::isAdminOrHigher($user);
    }

    /** @param array<string, mixed> $user */
    private static function teacherProfileId(array $user): ?string
    {
        $row = Db::queryOne('SELECT id FROM teacher_profiles WHERE user_id = ? LIMIT 1', [$user['id']]);
        return $row ? (string) $row['id'] : null;
    }

    /** @param array<string, mixed> $user */
    private static function teacherOwnsOffering(array $user, string $offeringId): bool
    {
        if (self::isAdmin($user)) {
            return true;
        }
        $tpId = self::teacherProfileId($user);
        if ($tpId === null) {
            return false;
        }
        $assigned = Db::queryOne(
            'SELECT id FROM teacher_assignments WHERE teacher_profile_id = ? AND subject_offering_id = ? LIMIT 1',
            [$tpId, $offeringId]
        );
        return $assigned !== null;
    }

    /**
     * @param array<string, mixed> $user
     * @return array<int, string>
     */
    private static function teacherOfferingIds(array $user): array
    {
        $tpId = self::teacherProfileId($user);
        if ($tpId === null) {
            return [];
        }
        return array_column(
            Db::query('SELECT subject_offering_id AS id FROM teacher_assignments WHERE teacher_profile_id = ?', [$tpId]),
            'id'
        );
    }

    /**
     * @param array<string, mixed> $user
     * @return array<string, mixed>|null
     */
    private static function studentProfile(array $user): ?array
    {
        return Db::queryOne(
            'SELECT id, program_id, department_id, session_id, batch_id, section_id FROM student_profiles WHERE user_id = ? LIMIT 1',
            [$user['id']]
        );
    }

    /**
     * Resolve grade letter & grade point from database grading_scales.bands_json
     * (SRS §4.7 configurable Diploma vs BSc grading). Falls back to standard
     * scale only if no grading scale is attached.
     *
     * @return array{0:string,1:float}
     */
    public static function resolveGradeFromScale(?string $gradingScaleId, ?string $programId, float $marks, float $maxMarks): array
    {
        $pct = $maxMarks > 0 ? ($marks / $maxMarks) * 100.0 : 0.0;
        $scale = null;
        if ($gradingScaleId !== null && $gradingScaleId !== '') {
            $scale = Db::queryOne('SELECT bands_json FROM grading_scales WHERE id = ? LIMIT 1', [$gradingScaleId]);
        }
        if (!$scale && $programId !== null && $programId !== '') {
            $scale = Db::queryOne('SELECT bands_json FROM grading_scales WHERE program_id = ? ORDER BY created_at DESC LIMIT 1', [$programId]);
        }
        if ($scale && !empty($scale['bands_json'])) {
            $bands = json_decode((string) $scale['bands_json'], true);
            if (is_array($bands) && $bands !== []) {
                usort($bands, static fn(array $a, array $b): int => (float) ($b['minPercentage'] ?? $b['min'] ?? 0) <=> (float) ($a['minPercentage'] ?? $a['min'] ?? 0));
                foreach ($bands as $band) {
                    if (!is_array($band)) {
                        continue;
                    }
                    $min = (float) ($band['minPercentage'] ?? $band['min'] ?? 0);
                    if ($pct >= $min) {
                        $letter = (string) ($band['gradeLetter'] ?? $band['letter'] ?? 'F');
                        $point = (float) ($band['gradePoint'] ?? $band['gpa'] ?? $band['point'] ?? 0.0);
                        return [$letter, $point];
                    }
                }
            }
        }
        return match (true) {
            $pct >= 80 => ['A+', 4.00],
            $pct >= 75 => ['A', 3.75],
            $pct >= 70 => ['A-', 3.50],
            $pct >= 65 => ['B+', 3.25],
            $pct >= 60 => ['B', 3.00],
            $pct >= 55 => ['B-', 2.75],
            $pct >= 50 => ['C+', 2.50],
            $pct >= 45 => ['C', 2.25],
            $pct >= 40 => ['D', 2.00],
            default => ['F', 0.00],
        };
    }

    public static function register(Router $router): void
    {
        $uploadAttachment = StorageService::uploadSingle('file', 'attachments', 25 * 1024 * 1024);

        // ───────────────────── ROUTINE ─────────────────────
        $router->get(
            '/api/v1/admin/routine',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ROUTINE_MANAGE'),
            static function (Request $req): void {
                $items = Db::query(
                    "SELECT re.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code, u.full_name AS teacher_name
                     FROM routine_entries re
                     JOIN subject_offerings o ON o.id = re.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     JOIN sections sec ON sec.id = o.section_id
                     LEFT JOIN teacher_profiles tp ON tp.id = re.teacher_profile_id
                     LEFT JOIN users u ON u.id = tp.user_id
                     ORDER BY FIELD(re.weekday,'SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY'), re.start_time"
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->post(
            '/api/v1/admin/routine',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ROUTINE_MANAGE'),
            static function (Request $req): void {
                $b = $req->body;
                if (empty($b['subjectOfferingId']) || empty($b['weekday']) || empty($b['startTime']) || empty($b['endTime'])) {
                    Response::fail(400, 'VALIDATION_ERROR', 'subjectOfferingId, weekday, startTime, endTime are required');
                }
                $id = Db::uuid();
                Db::execute(
                    'INSERT INTO routine_entries (id, subject_offering_id, teacher_profile_id, weekday, start_time, end_time, room_label, status)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                    [
                        $id,
                        $b['subjectOfferingId'],
                        ($b['teacherProfileId'] ?? null) ?: null,
                        $b['weekday'],
                        $b['startTime'],
                        $b['endTime'],
                        ($b['roomLabel'] ?? null) ?: null,
                        ($b['status'] ?? null) ?: 'DRAFT',
                    ]
                );
                Response::ok(Db::queryOne('SELECT * FROM routine_entries WHERE id = ?', [$id]), 201);
            }
        );

        $router->post(
            '/api/v1/admin/routine/:id/:action',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ROUTINE_MANAGE'),
            static function (Request $req): void {
                $status = match ($req->params['action']) {
                    'publish' => 'PUBLISHED',
                    'archive' => 'ARCHIVED',
                    default => null,
                };
                if ($status === null) {
                    Response::fail(400, 'INVALID_ACTION', 'Use publish or archive');
                }
                Db::execute('UPDATE routine_entries SET status = ? WHERE id = ?', [$status, $req->params['id']]);
                Response::ok(['id' => $req->params['id'], 'status' => $status]);
            }
        );

        $router->get(
            '/api/v1/students/me/routine',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireVerifiedStudent(),
            static function (Request $req): void {
                $sp = Db::queryOne('SELECT section_id FROM student_profiles WHERE user_id = ?', [$req->user['id']]);
                if (!$sp) {
                    Response::ok(['items' => []]);
                }
                $items = Db::query(
                    "SELECT re.*, s.code AS subject_code, s.name AS subject_name, u.full_name AS teacher_name
                     FROM routine_entries re
                     JOIN subject_offerings o ON o.id = re.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     LEFT JOIN teacher_profiles tp ON tp.id = re.teacher_profile_id
                     LEFT JOIN users u ON u.id = tp.user_id
                     WHERE o.section_id = ? AND re.status = 'PUBLISHED'
                     ORDER BY FIELD(re.weekday,'SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY'), re.start_time",
                    [$sp['section_id']]
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->get(
            '/api/v1/teachers/me/routine',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $tp = Db::queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [$req->user['id']]);
                if (!$tp) {
                    Response::ok(['items' => []]);
                }
                $items = Db::query(
                    "SELECT re.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code
                     FROM routine_entries re
                     JOIN subject_offerings o ON o.id = re.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     JOIN sections sec ON sec.id = o.section_id
                     WHERE re.teacher_profile_id = ? AND re.status = 'PUBLISHED'
                     ORDER BY FIELD(re.weekday,'SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY'), re.start_time",
                    [$tp['id']]
                );
                Response::ok(['items' => $items]);
            }
        );

        // ───────────────────── ATTENDANCE ─────────────────────
        $router->post(
            '/api/v1/teachers/me/attendance/sessions',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $offeringId = (string) ($req->body['subjectOfferingId'] ?? '');
                $sessionDate = (string) ($req->body['sessionDate'] ?? '');
                $notes = !empty($req->body['notes']) ? (string) $req->body['notes'] : null;
                $records = $req->body['records'] ?? null;

                if ($offeringId === '' || $sessionDate === '' || !is_array($records)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'subjectOfferingId, sessionDate, and records[] are required');
                }
                if (!self::teacherOwnsOffering($req->user, $offeringId)) {
                    Response::fail(403, 'FORBIDDEN', 'You are not assigned to this subject offering');
                }
                $sessionId = Db::uuid();
                Db::withTransaction(static function () use ($sessionId, $offeringId, $req, $sessionDate, $notes, $records): void {
                    Db::execute(
                        'INSERT INTO attendance_sessions (id, subject_offering_id, teacher_user_id, session_date, notes) VALUES (?, ?, ?, ?, ?)',
                        [$sessionId, $offeringId, $req->user['id'], $sessionDate, $notes]
                    );
                    foreach ($records as $rec) {
                        if (!is_array($rec) || empty($rec['studentProfileId'])) {
                            continue;
                        }
                        Db::execute(
                            'INSERT INTO attendance_records (id, session_id, student_profile_id, status, remarks)
                             VALUES (?, ?, ?, ?, ?)
                             ON DUPLICATE KEY UPDATE status = VALUES(status), remarks = VALUES(remarks)',
                            [Db::uuid(), $sessionId, $rec['studentProfileId'], ($rec['status'] ?? null) ?: 'PRESENT', ($rec['remarks'] ?? null) ?: null]
                        );
                    }
                });
                Response::ok(['id' => $sessionId, 'count' => count($records)], 201);
            }
        );

        $router->get(
            '/api/v1/admin/attendance/sessions',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('ATTENDANCE_MANAGE'),
            static function (Request $req): void {
                $items = Db::query(
                    'SELECT a.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code, u.full_name AS teacher_name
                     FROM attendance_sessions a
                     JOIN subject_offerings o ON o.id = a.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     JOIN sections sec ON sec.id = o.section_id
                     JOIN users u ON u.id = a.teacher_user_id
                     ORDER BY a.session_date DESC LIMIT 100'
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->get(
            '/api/v1/attendance/sessions/:id',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $session = Db::queryOne('SELECT * FROM attendance_sessions WHERE id = ?', [$req->params['id']]);
                if (!$session) {
                    Response::fail(404, 'NOT_FOUND', 'Attendance session not found');
                }
                if (
                    !self::isAdmin($req->user)
                    && (string) $session['teacher_user_id'] !== (string) $req->user['id']
                    && !self::teacherOwnsOffering($req->user, (string) $session['subject_offering_id'])
                ) {
                    Response::fail(403, 'FORBIDDEN', 'You do not have access to this attendance session');
                }
                $records = Db::query(
                    'SELECT ar.*, sp.student_id_number, u.full_name
                     FROM attendance_records ar
                     JOIN student_profiles sp ON sp.id = ar.student_profile_id
                     JOIN users u ON u.id = sp.user_id
                     WHERE ar.session_id = ?',
                    [$req->params['id']]
                );
                Response::ok(['session' => $session, 'records' => $records]);
            }
        );

        $router->patch(
            '/api/v1/attendance/sessions/:id/correct',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $session = Db::queryOne('SELECT * FROM attendance_sessions WHERE id = ?', [$req->params['id']]);
                if (!$session) {
                    Response::fail(404, 'NOT_FOUND', 'Attendance session not found');
                }
                if (
                    !self::isAdmin($req->user)
                    && (string) $session['teacher_user_id'] !== (string) $req->user['id']
                    && !self::teacherOwnsOffering($req->user, (string) $session['subject_offering_id'])
                ) {
                    Response::fail(403, 'FORBIDDEN', 'You are not authorized to correct this attendance session');
                }
                $updates = is_array($req->body['records'] ?? null) ? $req->body['records'] : [];
                foreach ($updates as $rec) {
                    if (!is_array($rec) || empty($rec['studentProfileId'])) {
                        continue;
                    }
                    $st = strtoupper(trim((string) ($rec['status'] ?? 'PRESENT')));
                    if (!in_array($st, ['PRESENT', 'ABSENT', 'LATE', 'EXCUSED'], true)) {
                        continue;
                    }
                    Db::execute(
                        'UPDATE attendance_records SET status = ?, remarks = ? WHERE session_id = ? AND student_profile_id = ?',
                        [$st, ($rec['remarks'] ?? null) ?: null, $req->params['id'], $rec['studentProfileId']]
                    );
                }
                AuditService::record($req->user['id'], 'ATTENDANCE_CORRECTED', 'attendance_session', $req->params['id']);
                Response::ok(['id' => $req->params['id'], 'updated' => count($updates)]);
            }
        );

        $router->get(
            '/api/v1/students/me/attendance',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireVerifiedStudent(),
            static function (Request $req): void {
                $sp = Db::queryOne('SELECT id FROM student_profiles WHERE user_id = ?', [$req->user['id']]);
                if (!$sp) {
                    Response::ok(['records' => []]);
                }
                $records = Db::query(
                    'SELECT ar.status, ar.remarks, a.session_date, s.code AS subject_code, s.name AS subject_name
                     FROM attendance_records ar
                     JOIN attendance_sessions a ON a.id = ar.session_id
                     JOIN subject_offerings o ON o.id = a.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     WHERE ar.student_profile_id = ?
                     ORDER BY a.session_date DESC LIMIT 200',
                    [$sp['id']]
                );
                Response::ok(['records' => $records]);
            }
        );

        // ───────────────────── NOTICES ─────────────────────
        $router->get(
            '/api/v1/admin/notices',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('NOTICE_PUBLISH'),
            static function (Request $req): void {
                $items = Db::query(
                    'SELECT n.*, u.full_name AS author_name FROM notices n
                     JOIN users u ON u.id = n.created_by_user_id
                     ORDER BY n.created_at DESC LIMIT 100'
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->post(
            '/api/v1/admin/notices',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('NOTICE_PUBLISH'),
            $uploadAttachment,
            static function (Request $req): void {
                $title = trim((string) ($req->body['title'] ?? ''));
                $body = trim((string) ($req->body['body'] ?? ''));
                if ($title === '' || $body === '') {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(400, 'VALIDATION_ERROR', 'title and body are required');
                }
                $id = Db::uuid();
                $priority = (string) (($req->body['priority'] ?? null) ?: 'NORMAL');
                $st = (string) (($req->body['status'] ?? null) ?: 'PUBLISHED');
                $audienceType = (string) (($req->body['audienceType'] ?? null) ?: 'INSTITUTION');
                $key = $req->uploadedFile ? StorageService::toStorageKey((string) $req->uploadedFile['path']) : null;

                Db::execute(
                    'INSERT INTO notices (id, title, body, priority, status, audience_type, target_role, target_id, attachment_storage_key, attachment_name, created_by_user_id, published_at)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [
                        $id,
                        $title,
                        $body,
                        $priority,
                        $st,
                        $audienceType,
                        ($req->body['targetRole'] ?? null) ?: null,
                        ($req->body['targetId'] ?? null) ?: null,
                        $key,
                        $req->uploadedFile['originalname'] ?? null,
                        $req->user['id'],
                        $st === 'PUBLISHED' ? Db::nowUtc() : null,
                    ]
                );
                AuditService::record($req->user['id'], 'NOTICE_CREATED', 'notice', $id);

                if ($st === 'PUBLISHED') {
                    // Fan out in-app notifications to all active verified users
                    try {
                        $recipients = Db::query(
                            "SELECT u.id FROM users u
                             LEFT JOIN notification_preferences np ON np.user_id = u.id AND np.category = 'NOTICE'
                             WHERE u.is_active = 1 AND u.account_status = 'VERIFIED' AND COALESCE(np.in_app_enabled, 1) = 1
                             LIMIT 500"
                        );
                        $excerpt = mb_substr($body, 0, 240);
                        foreach ($recipients as $rcpt) {
                            $notifId = Db::uuid();
                            Db::execute(
                                'INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
                                 VALUES (?, ?, ?, ?, ?, ?, ?)',
                                [$notifId, $rcpt['id'], 'NOTICE', $priority, $title, $excerpt, '/student/notices']
                            );
                            PushQueueService::enqueue(
                                (string) $rcpt['id'],
                                'NOTICE',
                                $title,
                                $excerpt,
                                '/student/notices',
                                $notifId
                            );
                        }
                    } catch (Throwable) {
                    }
                }

                if ($st === 'PUBLISHED' && ($priority === 'HIGH' || $priority === 'URGENT')) {
                    try {
                        $rows = Db::query(
                            "SELECT u.email FROM users u
                             LEFT JOIN notification_preferences np ON np.user_id = u.id AND np.category = 'NOTICE'
                             WHERE u.is_active = 1 AND u.account_status = 'VERIFIED' AND COALESCE(np.email_enabled, 1) = 1
                             LIMIT 200"
                        );
                        $emails = array_values(array_filter(array_map(static fn(array $r) => (string) ($r['email'] ?? ''), $rows)));
                        if (!empty($emails)) {
                            MailTemplatesService::sendUrgentNoticeEmail($emails, $title, $priority, $body);
                        }
                    } catch (Throwable) {
                    }
                }
                Response::ok(Db::queryOne('SELECT * FROM notices WHERE id = ?', [$id]), 201);
            }
        );

        $router->post(
            '/api/v1/admin/notices/:id/:action',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('NOTICE_PUBLISH'),
            static function (Request $req): void {
                $status = match ($req->params['action']) {
                    'publish', 'activate' => 'PUBLISHED',
                    'archive', 'deactivate' => 'ARCHIVED',
                    'draft' => 'DRAFT',
                    default => null,
                };
                if ($status === null) {
                    Response::fail(400, 'INVALID_ACTION', 'Use publish, deactivate, archive, or draft');
                }
                Db::execute(
                    'UPDATE notices SET status = ?, published_at = IF(? = "PUBLISHED", COALESCE(published_at, NOW(3)), published_at) WHERE id = ?',
                    [$status, $status, $req->params['id']]
                );
                if ($status === 'PUBLISHED') {
                    try {
                        $notice = Db::queryOne('SELECT title, body, priority FROM notices WHERE id = ?', [$req->params['id']]);
                        if ($notice) {
                            $recipients = Db::query(
                                "SELECT u.id FROM users u
                                 LEFT JOIN notification_preferences np ON np.user_id = u.id AND np.category = 'NOTICE'
                                 WHERE u.is_active = 1 AND u.account_status = 'VERIFIED' AND COALESCE(np.in_app_enabled, 1) = 1
                                 LIMIT 500"
                            );
                            $excerpt = mb_substr((string) ($notice['body'] ?? ''), 0, 240);
                            foreach ($recipients as $rcpt) {
                                Db::execute(
                                    'INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
                                     VALUES (?, ?, ?, ?, ?, ?, ?)',
                                    [Db::uuid(), $rcpt['id'], 'NOTICE', (string) ($notice['priority'] ?? 'NORMAL'), (string) ($notice['title'] ?? 'New Notice'), $excerpt, '/student/notices']
                                );
                            }
                        }
                    } catch (Throwable) {
                    }
                }
                AuditService::record($req->user['id'], 'NOTICE_' . strtoupper($req->params['action']), 'notice', $req->params['id'], ['status' => $status]);
                Response::ok(['id' => $req->params['id'], 'status' => $status]);
            }
        );

        $router->patch(
            '/api/v1/admin/notices/:id',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('NOTICE_PUBLISH'),
            static function (Request $req): void {
                $id = $req->params['id'];
                $existing = Db::queryOne('SELECT id FROM notices WHERE id = ?', [$id]);
                if (!$existing) {
                    Response::fail(404, 'NOT_FOUND', 'Notice not found');
                }
                $updates = [];
                $params = [];
                if (array_key_exists('title', $req->body) && trim((string) $req->body['title']) !== '') {
                    $updates[] = 'title = ?';
                    $params[] = trim((string) $req->body['title']);
                }
                if (array_key_exists('body', $req->body) && trim((string) $req->body['body']) !== '') {
                    $updates[] = 'body = ?';
                    $params[] = trim((string) $req->body['body']);
                }
                if (!empty($req->body['priority']) && in_array($req->body['priority'], ['LOW', 'NORMAL', 'HIGH', 'URGENT'], true)) {
                    $updates[] = 'priority = ?';
                    $params[] = $req->body['priority'];
                }
                if (!empty($req->body['audienceType']) && in_array($req->body['audienceType'], ['INSTITUTION', 'ROLE', 'PROGRAM', 'DEPARTMENT', 'SESSION', 'BATCH', 'SECTION'], true)) {
                    $updates[] = 'audience_type = ?';
                    $params[] = $req->body['audienceType'];
                }
                if (!empty($req->body['status']) && in_array($req->body['status'], ['DRAFT', 'PUBLISHED', 'ARCHIVED'], true)) {
                    $updates[] = 'status = ?';
                    $params[] = $req->body['status'];
                    if ($req->body['status'] === 'PUBLISHED') {
                        $updates[] = 'published_at = COALESCE(published_at, NOW(3))';
                    }
                }
                if (empty($updates)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Provide title, body, priority, audienceType, or status to update');
                }
                $params[] = $id;
                Db::execute('UPDATE notices SET ' . implode(', ', $updates) . ' WHERE id = ?', $params);
                AuditService::record($req->user['id'], 'NOTICE_UPDATED', 'notice', $id);
                Response::ok(Db::queryOne('SELECT * FROM notices WHERE id = ?', [$id]));
            }
        );

        $router->delete(
            '/api/v1/admin/notices/:id',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('NOTICE_PUBLISH'),
            static function (Request $req): void {
                $id = $req->params['id'];
                $existing = Db::queryOne('SELECT id, title FROM notices WHERE id = ?', [$id]);
                if (!$existing) {
                    Response::fail(404, 'NOT_FOUND', 'Notice not found');
                }
                Db::execute('DELETE FROM notices WHERE id = ?', [$id]);
                AuditService::record($req->user['id'], 'NOTICE_DELETED', 'notice', $id, ['title' => $existing['title']]);
                Response::ok(['deleted' => true, 'id' => $id]);
            }
        );

        $router->get(
            ['/api/v1/students/me/notices', '/api/v1/teachers/me/notices'],
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $isAdmin = self::isAdmin($req->user);
                if (!$isAdmin && ($req->user['accountStatus'] ?? '') !== 'VERIFIED') {
                    Response::fail(403, 'ACCOUNT_NOT_VERIFIED', 'Your account must be verified to view campus notices');
                }
                $roles = is_array($req->user['roles'] ?? null) ? $req->user['roles'] : [];
                $sp = self::studentProfile($req->user);
                $tp = Db::queryOne('SELECT department_id FROM teacher_profiles WHERE user_id = ? LIMIT 1', [$req->user['id']]);
                $rows = Db::query(
                    "SELECT * FROM notices WHERE status = 'PUBLISHED' ORDER BY published_at DESC, created_at DESC LIMIT 100"
                );
                $items = array_values(array_filter($rows, static function (array $n) use ($isAdmin, $roles, $sp, $tp): bool {
                    if ($isAdmin) {
                        return true;
                    }
                    $aud = strtoupper((string) ($n['audience_type'] ?? 'INSTITUTION'));
                    if ($aud === 'INSTITUTION' || $aud === '') {
                        return true;
                    }
                    if ($aud === 'ROLE') {
                        $tr = strtoupper((string) ($n['target_role'] ?? ''));
                        return $tr === '' || in_array($tr, $roles, true);
                    }
                    $tid = (string) ($n['target_id'] ?? '');
                    if ($tid === '') {
                        return true;
                    }
                    if ($aud === 'DEPARTMENT') {
                        return ($sp && (string) ($sp['department_id'] ?? '') === $tid)
                            || ($tp && (string) ($tp['department_id'] ?? '') === $tid);
                    }
                    if (!$sp) {
                        return false;
                    }
                    return match ($aud) {
                        'PROGRAM' => (string) ($sp['program_id'] ?? '') === $tid,
                        'SESSION' => (string) ($sp['session_id'] ?? '') === $tid,
                        'BATCH' => (string) ($sp['batch_id'] ?? '') === $tid,
                        'SECTION' => (string) ($sp['section_id'] ?? '') === $tid,
                        default => true,
                    };
                }));
                Response::ok(['items' => array_slice($items, 0, 50)]);
            }
        );

        $router->get(
            '/api/v1/notices/:id/download',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $notice = Db::queryOne('SELECT status, attachment_storage_key, attachment_name FROM notices WHERE id = ?', [$req->params['id']]);
                if (!$notice || empty($notice['attachment_storage_key'])) {
                    Response::fail(404, 'NOT_FOUND', 'No attachment on this notice');
                }
                if (!self::isAdmin($req->user) && (string) ($notice['status'] ?? '') !== 'PUBLISHED') {
                    Response::fail(403, 'FORBIDDEN', 'This notice attachment is not published');
                }
                Response::ok([
                    'downloadUrl' => StorageService::createSignedDownloadUrl(
                        (string) $notice['attachment_storage_key'],
                        (string) ($notice['attachment_name'] ?? ''),
                        (string) $req->user['id']
                    ),
                ]);
            }
        );

        // ───────────────────── MATERIALS & ASSIGNMENTS ─────────────────────
        $router->post(
            '/api/v1/teachers/me/materials',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            $uploadAttachment,
            static function (Request $req): void {
                $offeringId = (string) ($req->body['subjectOfferingId'] ?? '');
                $title = trim((string) ($req->body['title'] ?? ''));
                if ($offeringId === '' || $title === '' || !$req->uploadedFile) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(400, 'VALIDATION_ERROR', 'subjectOfferingId, title, and file are required');
                }
                if (!self::teacherOwnsOffering($req->user, $offeringId)) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(403, 'FORBIDDEN', 'You are not assigned to this subject offering');
                }
                $id = Db::uuid();
                Db::execute(
                    'INSERT INTO study_materials (id, subject_offering_id, uploaded_by_user_id, title, description, file_storage_key, file_name, status)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
                    [
                        $id,
                        $offeringId,
                        $req->user['id'],
                        $title,
                        ($req->body['description'] ?? null) ?: null,
                        StorageService::toStorageKey((string) $req->uploadedFile['path']),
                        $req->uploadedFile['originalname'],
                        ($req->body['status'] ?? null) ?: 'PUBLISHED',
                    ]
                );
                Response::ok(Db::queryOne('SELECT * FROM study_materials WHERE id = ?', [$id]), 201);
            }
        );

        $router->get(
            ['/api/v1/students/me/materials', '/api/v1/teachers/me/materials', '/api/v1/admin/materials'],
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $offeringId = !empty($req->query['subjectOfferingId']) ? (string) $req->query['subjectOfferingId'] : null;
                $where = [];
                $params = [];

                if ($req->path === '/api/v1/admin/materials') {
                    if (!self::isAdmin($req->user)) {
                        Response::fail(403, 'FORBIDDEN', 'Administrator access required');
                    }
                } elseif ($req->path === '/api/v1/teachers/me/materials') {
                    if (!self::isAdmin($req->user)) {
                        $ids = self::teacherOfferingIds($req->user);
                        if ($ids === []) {
                            Response::ok(['items' => []]);
                        }
                        $ph = implode(',', array_fill(0, count($ids), '?'));
                        $where[] = "(m.subject_offering_id IN ({$ph}) OR m.uploaded_by_user_id = ?)";
                        $params = array_merge($params, $ids, [$req->user['id']]);
                    }
                } else {
                    if (($req->user['accountStatus'] ?? '') !== 'VERIFIED' && !self::isAdmin($req->user)) {
                        Response::fail(403, 'STUDENT_NOT_VERIFIED', 'Your student account must be verified first');
                    }
                    $sp = self::studentProfile($req->user);
                    if (!$sp) {
                        Response::ok(['items' => []]);
                    }
                    $where[] = "o.section_id = ? AND m.status = 'PUBLISHED'";
                    $params[] = $sp['section_id'];
                }

                if ($offeringId !== null) {
                    $where[] = 'm.subject_offering_id = ?';
                    $params[] = $offeringId;
                }
                $whereSql = $where !== [] ? 'WHERE ' . implode(' AND ', $where) : '';
                $items = Db::query(
                    "SELECT m.*, s.code AS subject_code, s.name AS subject_name
                     FROM study_materials m
                     JOIN subject_offerings o ON o.id = m.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     {$whereSql}
                     ORDER BY m.created_at DESC LIMIT 100",
                    $params
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->patch(
            '/api/v1/teachers/me/materials/:id/status',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $status = strtoupper(trim((string) ($req->body['status'] ?? '')));
                if (!in_array($status, ['DRAFT', 'PUBLISHED', 'ARCHIVED'], true)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'status must be DRAFT, PUBLISHED, or ARCHIVED');
                }
                $material = Db::queryOne('SELECT subject_offering_id, uploaded_by_user_id FROM study_materials WHERE id = ?', [$req->params['id']]);
                if (!$material) {
                    Response::fail(404, 'NOT_FOUND', 'Material not found');
                }
                if (
                    !self::isAdmin($req->user)
                    && (string) $material['uploaded_by_user_id'] !== (string) $req->user['id']
                    && !self::teacherOwnsOffering($req->user, (string) $material['subject_offering_id'])
                ) {
                    Response::fail(403, 'FORBIDDEN', 'You cannot modify this study material');
                }
                Db::execute('UPDATE study_materials SET status = ? WHERE id = ?', [$status, $req->params['id']]);
                Response::ok(['id' => $req->params['id'], 'status' => $status]);
            }
        );

        $router->get(
            '/api/v1/materials/:id/download',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $m = Db::queryOne(
                    'SELECT m.file_storage_key, m.file_name, m.status, m.subject_offering_id, m.uploaded_by_user_id, o.section_id
                     FROM study_materials m
                     JOIN subject_offerings o ON o.id = m.subject_offering_id
                     WHERE m.id = ?',
                    [$req->params['id']]
                );
                if (!$m) {
                    Response::fail(404, 'NOT_FOUND', 'Material not found');
                }
                if (!self::isAdmin($req->user)) {
                    $isOwnerTeacher = (string) $m['uploaded_by_user_id'] === (string) $req->user['id']
                        || self::teacherOwnsOffering($req->user, (string) $m['subject_offering_id']);
                    if (!$isOwnerTeacher) {
                        $sp = self::studentProfile($req->user);
                        if (
                            ($req->user['accountStatus'] ?? '') !== 'VERIFIED'
                            || !$sp
                            || (string) $sp['section_id'] !== (string) $m['section_id']
                            || (string) $m['status'] !== 'PUBLISHED'
                        ) {
                            Response::fail(403, 'FORBIDDEN', 'You do not have access to this study material');
                        }
                    }
                }
                Response::ok([
                    'downloadUrl' => StorageService::createSignedDownloadUrl(
                        (string) $m['file_storage_key'],
                        (string) $m['file_name'],
                        (string) $req->user['id']
                    ),
                ]);
            }
        );

        $router->post(
            '/api/v1/teachers/me/assignments',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            $uploadAttachment,
            static function (Request $req): void {
                $offeringId = (string) ($req->body['subjectOfferingId'] ?? '');
                $title = trim((string) ($req->body['title'] ?? ''));
                $dueAtUtc = (string) ($req->body['dueAtUtc'] ?? '');
                if ($offeringId === '' || $title === '' || $dueAtUtc === '') {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(400, 'VALIDATION_ERROR', 'subjectOfferingId, title, and dueAtUtc are required');
                }
                if (!self::teacherOwnsOffering($req->user, $offeringId)) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(403, 'FORBIDDEN', 'You are not assigned to this subject offering');
                }
                $ts = strtotime($dueAtUtc);
                $dueFormatted = $ts !== false ? gmdate('Y-m-d H:i:s.000', $ts) : Db::nowUtc();
                $id = Db::uuid();
                Db::execute(
                    'INSERT INTO assignments (id, subject_offering_id, created_by_user_id, title, instructions, due_at, max_marks, attachment_storage_key, status)
                     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
                    [
                        $id,
                        $offeringId,
                        $req->user['id'],
                        $title,
                        (string) ($req->body['instructions'] ?? ''),
                        $dueFormatted,
                        (float) ($req->body['maxMarks'] ?? 100),
                        $req->uploadedFile ? StorageService::toStorageKey((string) $req->uploadedFile['path']) : null,
                        ($req->body['status'] ?? null) ?: 'PUBLISHED',
                    ]
                );
                Response::ok(Db::queryOne('SELECT * FROM assignments WHERE id = ?', [$id]), 201);
            }
        );

        $router->get(
            ['/api/v1/students/me/assignments', '/api/v1/teachers/me/assignments/list', '/api/v1/admin/assignments'],
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $where = [];
                $params = [];
                if ($req->path === '/api/v1/admin/assignments') {
                    if (!self::isAdmin($req->user)) {
                        Response::fail(403, 'FORBIDDEN', 'Administrator access required');
                    }
                } elseif ($req->path === '/api/v1/teachers/me/assignments/list') {
                    if (!self::isAdmin($req->user)) {
                        $ids = self::teacherOfferingIds($req->user);
                        if ($ids === []) {
                            Response::ok(['items' => []]);
                        }
                        $ph = implode(',', array_fill(0, count($ids), '?'));
                        $where[] = "(a.subject_offering_id IN ({$ph}) OR a.created_by_user_id = ?)";
                        $params = array_merge($params, $ids, [$req->user['id']]);
                    }
                } else {
                    if (($req->user['accountStatus'] ?? '') !== 'VERIFIED' && !self::isAdmin($req->user)) {
                        Response::fail(403, 'STUDENT_NOT_VERIFIED', 'Your student account must be verified first');
                    }
                    $sp = self::studentProfile($req->user);
                    if (!$sp) {
                        Response::ok(['items' => []]);
                    }
                    $where[] = "o.section_id = ? AND a.status = 'PUBLISHED'";
                    $params[] = $sp['section_id'];
                }
                $whereSql = $where !== [] ? 'WHERE ' . implode(' AND ', $where) : '';
                $items = Db::query(
                    "SELECT a.*, s.code AS subject_code, s.name AS subject_name,
                            (SELECT COUNT(*) FROM assignment_submissions sub WHERE sub.assignment_id = a.id) AS submission_count
                     FROM assignments a
                     JOIN subject_offerings o ON o.id = a.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     {$whereSql}
                     ORDER BY a.due_at DESC LIMIT 100",
                    $params
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->post(
            '/api/v1/students/me/assignments/:id/submit',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireVerifiedStudent(),
            $uploadAttachment,
            static function (Request $req): void {
                $sp = self::studentProfile($req->user);
                if (!$sp) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(404, 'NOT_FOUND', 'Student profile not found');
                }
                $assignment = Db::queryOne(
                    'SELECT a.id, a.status, o.section_id
                     FROM assignments a
                     JOIN subject_offerings o ON o.id = a.subject_offering_id
                     WHERE a.id = ?',
                    [$req->params['id']]
                );
                if (!$assignment || (string) $assignment['status'] !== 'PUBLISHED' || (string) $assignment['section_id'] !== (string) $sp['section_id']) {
                    StorageService::removeFile($req->uploadedFile);
                    Response::fail(403, 'FORBIDDEN', 'This assignment is not open for your section');
                }
                Db::execute(
                    "INSERT INTO assignment_submissions (id, assignment_id, student_profile_id, text_content, file_storage_key, file_name, status)
                     VALUES (?, ?, ?, ?, ?, ?, 'SUBMITTED')
                     ON DUPLICATE KEY UPDATE text_content = VALUES(text_content), file_storage_key = COALESCE(VALUES(file_storage_key), file_storage_key), submitted_at = NOW(3)",
                    [
                        Db::uuid(),
                        $req->params['id'],
                        $sp['id'],
                        ($req->body['textContent'] ?? null) ?: null,
                        $req->uploadedFile ? StorageService::toStorageKey((string) $req->uploadedFile['path']) : null,
                        $req->uploadedFile['originalname'] ?? null,
                    ]
                );
                Response::ok(['assignmentId' => $req->params['id'], 'status' => 'SUBMITTED'], 201);
            }
        );

        $router->post(
            '/api/v1/teachers/me/assignments/:id/:action',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $status = match ($req->params['action']) {
                    'publish' => 'PUBLISHED',
                    'archive' => 'ARCHIVED',
                    default => null,
                };
                if ($status === null) {
                    Response::fail(400, 'INVALID_ACTION', 'Use publish or archive');
                }
                $a = Db::queryOne('SELECT subject_offering_id, created_by_user_id FROM assignments WHERE id = ?', [$req->params['id']]);
                if (!$a) {
                    Response::fail(404, 'NOT_FOUND', 'Assignment not found');
                }
                if (
                    !self::isAdmin($req->user)
                    && (string) $a['created_by_user_id'] !== (string) $req->user['id']
                    && !self::teacherOwnsOffering($req->user, (string) $a['subject_offering_id'])
                ) {
                    Response::fail(403, 'FORBIDDEN', 'You are not authorized to modify this assignment');
                }
                Db::execute('UPDATE assignments SET status = ? WHERE id = ?', [$status, $req->params['id']]);
                Response::ok(['id' => $req->params['id'], 'status' => $status]);
            }
        );

        $router->get(
            '/api/v1/teachers/me/assignments/:id/submissions',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $a = Db::queryOne('SELECT subject_offering_id, created_by_user_id FROM assignments WHERE id = ?', [$req->params['id']]);
                if (!$a) {
                    Response::fail(404, 'NOT_FOUND', 'Assignment not found');
                }
                if (
                    !self::isAdmin($req->user)
                    && (string) $a['created_by_user_id'] !== (string) $req->user['id']
                    && !self::teacherOwnsOffering($req->user, (string) $a['subject_offering_id'])
                ) {
                    Response::fail(403, 'FORBIDDEN', 'You are not authorized to view these submissions');
                }
                $items = Db::query(
                    'SELECT sub.*, sp.student_id_number, u.full_name, u.email
                     FROM assignment_submissions sub
                     JOIN student_profiles sp ON sp.id = sub.student_profile_id
                     JOIN users u ON u.id = sp.user_id
                     WHERE sub.assignment_id = ?
                     ORDER BY sub.submitted_at DESC',
                    [$req->params['id']]
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->post(
            '/api/v1/teachers/me/submissions/:id/grade',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                if (!isset($req->body['marksAwarded']) || !is_numeric($req->body['marksAwarded'])) {
                    Response::fail(400, 'VALIDATION_ERROR', 'marksAwarded number is required');
                }
                $sub = Db::queryOne(
                    'SELECT sub.id, a.subject_offering_id, a.created_by_user_id, a.max_marks
                     FROM assignment_submissions sub
                     JOIN assignments a ON a.id = sub.assignment_id
                     WHERE sub.id = ?',
                    [$req->params['id']]
                );
                if (!$sub) {
                    Response::fail(404, 'NOT_FOUND', 'Submission not found');
                }
                if (
                    !self::isAdmin($req->user)
                    && (string) $sub['created_by_user_id'] !== (string) $req->user['id']
                    && !self::teacherOwnsOffering($req->user, (string) $sub['subject_offering_id'])
                ) {
                    Response::fail(403, 'FORBIDDEN', 'You are not authorized to grade this submission');
                }
                $marks = (float) $req->body['marksAwarded'];
                $maxMarks = (float) ($sub['max_marks'] ?? 100);
                if ($marks < 0 || $marks > $maxMarks) {
                    Response::fail(400, 'VALIDATION_ERROR', "marksAwarded must be between 0 and {$maxMarks}");
                }
                $feedback = !empty($req->body['feedback']) ? trim((string) $req->body['feedback']) : null;
                Db::execute(
                    "UPDATE assignment_submissions SET marks_awarded = ?, feedback = ?, status = 'GRADED', graded_at = NOW(3) WHERE id = ?",
                    [$marks, $feedback, $req->params['id']]
                );
                Response::ok(['id' => $req->params['id'], 'status' => 'GRADED', 'marksAwarded' => $marks]);
            }
        );

        $router->post(
            '/api/v1/teachers/me/submissions/:id/review',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $status = strtoupper(trim((string) ($req->body['status'] ?? 'REVIEWED')));
                if (!in_array($status, ['SUBMITTED', 'LATE', 'REVIEWED', 'GRADED'], true)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid submission status');
                }
                $sub = Db::queryOne(
                    'SELECT sub.id, a.subject_offering_id, a.created_by_user_id
                     FROM assignment_submissions sub
                     JOIN assignments a ON a.id = sub.assignment_id
                     WHERE sub.id = ?',
                    [$req->params['id']]
                );
                if (!$sub) {
                    Response::fail(404, 'NOT_FOUND', 'Submission not found');
                }
                if (
                    !self::isAdmin($req->user)
                    && (string) $sub['created_by_user_id'] !== (string) $req->user['id']
                    && !self::teacherOwnsOffering($req->user, (string) $sub['subject_offering_id'])
                ) {
                    Response::fail(403, 'FORBIDDEN', 'You are not authorized to review this submission');
                }
                $feedback = !empty($req->body['feedback']) ? trim((string) $req->body['feedback']) : null;
                Db::execute(
                    'UPDATE assignment_submissions SET status = ?, feedback = COALESCE(?, feedback) WHERE id = ?',
                    [$status, $feedback, $req->params['id']]
                );
                Response::ok(['id' => $req->params['id'], 'status' => $status]);
            }
        );

        $router->get(
            '/api/v1/assignments/submissions/:id/download',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $sub = Db::queryOne(
                    'SELECT sub.file_storage_key, sub.file_name, sp.user_id AS student_user_id, a.subject_offering_id, a.created_by_user_id
                     FROM assignment_submissions sub
                     JOIN student_profiles sp ON sp.id = sub.student_profile_id
                     JOIN assignments a ON a.id = sub.assignment_id
                     WHERE sub.id = ?',
                    [$req->params['id']]
                );
                if (!$sub || empty($sub['file_storage_key'])) {
                    Response::fail(404, 'NOT_FOUND', 'No attachment on this submission');
                }
                $isOwn = (string) $sub['student_user_id'] === (string) $req->user['id'];
                $isTeacher = (string) $sub['created_by_user_id'] === (string) $req->user['id']
                    || self::teacherOwnsOffering($req->user, (string) $sub['subject_offering_id']);
                if (!$isOwn && !$isTeacher && !self::isAdmin($req->user)) {
                    Response::fail(403, 'FORBIDDEN', 'You do not have permission to download this submission');
                }
                Response::ok([
                    'downloadUrl' => StorageService::createSignedDownloadUrl(
                        (string) $sub['file_storage_key'],
                        (string) ($sub['file_name'] ?? ''),
                        (string) $req->user['id']
                    ),
                ]);
            }
        );

        // ───────────────────── EXAMS & RESULTS ─────────────────────
        $router->get(
            '/api/v1/admin/grading-scales',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('RESULT_MANAGE'),
            static function (Request $req): void {
                Response::ok(['items' => Db::query('SELECT * FROM grading_scales ORDER BY created_at DESC')]);
            }
        );

        $router->post(
            '/api/v1/admin/grading-scales',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('RESULT_MANAGE'),
            static function (Request $req): void {
                $name = trim((string) ($req->body['name'] ?? ''));
                $bands = $req->body['bands'] ?? null;
                if ($name === '' || !is_array($bands)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'name and bands[] are required');
                }
                $id = Db::uuid();
                Db::execute(
                    'INSERT INTO grading_scales (id, program_id, name, bands_json) VALUES (?, ?, ?, ?)',
                    [$id, ($req->body['programId'] ?? null) ?: null, $name, json_encode($bands, JSON_UNESCAPED_UNICODE)]
                );
                Response::ok(Db::queryOne('SELECT * FROM grading_scales WHERE id = ?', [$id]), 201);
            }
        );

        $router->get(
            ['/api/v1/admin/exams', '/api/v1/teachers/me/exams', '/api/v1/students/me/exams'],
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $where = [];
                $params = [];
                if ($req->path === '/api/v1/admin/exams') {
                    if (!self::isAdmin($req->user)) {
                        Response::fail(403, 'FORBIDDEN', 'Administrator access required');
                    }
                } elseif ($req->path === '/api/v1/teachers/me/exams') {
                    if (!self::isAdmin($req->user)) {
                        $ids = self::teacherOfferingIds($req->user);
                        if ($ids === []) {
                            Response::ok(['items' => []]);
                        }
                        $ph = implode(',', array_fill(0, count($ids), '?'));
                        $where[] = "e.subject_offering_id IN ({$ph})";
                        $params = $ids;
                    }
                } else {
                    if (($req->user['accountStatus'] ?? '') !== 'VERIFIED' && !self::isAdmin($req->user)) {
                        Response::fail(403, 'STUDENT_NOT_VERIFIED', 'Your student account must be verified first');
                    }
                    $sp = self::studentProfile($req->user);
                    if (!$sp) {
                        Response::ok(['items' => []]);
                    }
                    $where[] = "o.section_id = ? AND e.status != 'ARCHIVED'";
                    $params[] = $sp['section_id'];
                }
                $whereSql = $where !== [] ? 'WHERE ' . implode(' AND ', $where) : '';
                $items = Db::query(
                    "SELECT e.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code
                     FROM exams e
                     JOIN subject_offerings o ON o.id = e.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     JOIN sections sec ON sec.id = o.section_id
                     {$whereSql}
                     ORDER BY e.created_at DESC LIMIT 100",
                    $params
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->post(
            '/api/v1/admin/exams',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('RESULT_MANAGE'),
            static function (Request $req): void {
                $offeringId = (string) ($req->body['subjectOfferingId'] ?? '');
                $title = trim((string) ($req->body['title'] ?? ''));
                if ($offeringId === '' || $title === '') {
                    Response::fail(400, 'VALIDATION_ERROR', 'subjectOfferingId and title are required');
                }
                $id = Db::uuid();
                Db::execute(
                    'INSERT INTO exams (id, subject_offering_id, grading_scale_id, title, exam_date, max_marks) VALUES (?, ?, ?, ?, ?, ?)',
                    [
                        $id,
                        $offeringId,
                        ($req->body['gradingScaleId'] ?? null) ?: null,
                        $title,
                        ($req->body['examDate'] ?? null) ?: null,
                        (float) ($req->body['maxMarks'] ?? 100),
                    ]
                );
                Response::ok(Db::queryOne('SELECT * FROM exams WHERE id = ?', [$id]), 201);
            }
        );

        $router->post(
            '/api/v1/admin/exams/:id/:action',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('RESULT_MANAGE'),
            static function (Request $req): void {
                $status = match ($req->params['action']) {
                    'review' => 'IN_REVIEW',
                    'publish' => 'PUBLISHED',
                    'archive' => 'ARCHIVED',
                    default => null,
                };
                if ($status === null) {
                    Response::fail(400, 'INVALID_ACTION', 'Use review, publish, or archive');
                }
                Db::execute('UPDATE exams SET status = ? WHERE id = ?', [$status, $req->params['id']]);

                if ($status === 'PUBLISHED') {
                    try {
                        $examInfo = Db::queryOne(
                            'SELECT e.title, s.code AS subject_code, s.name AS subject_name
                             FROM exams e
                             JOIN subject_offerings o ON o.id = e.subject_offering_id
                             JOIN subjects s ON s.id = o.subject_id
                             WHERE e.id = ?',
                            [$req->params['id']]
                        );
                        $students = Db::query(
                            "SELECT DISTINCT u.email, u.full_name
                             FROM exam_marks em
                             JOIN student_profiles sp ON sp.id = em.student_profile_id
                             JOIN users u ON u.id = sp.user_id
                             LEFT JOIN notification_preferences np ON np.user_id = u.id AND np.category = 'RESULT'
                             WHERE em.exam_id = ? AND u.is_active = 1 AND COALESCE(np.email_enabled, 1) = 1",
                            [$req->params['id']]
                        );
                        if ($examInfo && !empty($students)) {
                            foreach ($students as $st) {
                                MailTemplatesService::sendExamResultsPublishedEmail(
                                    (string) $st['email'],
                                    (string) $st['full_name'],
                                    (string) $examInfo['title'],
                                    (string) $examInfo['subject_code'],
                                    (string) $examInfo['subject_name']
                                );
                            }
                        }
                    } catch (Throwable) {
                    }
                }
                Response::ok(['id' => $req->params['id'], 'status' => $status]);
            }
        );

        $router->get(
            '/api/v1/exams/:id',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $exam = Db::queryOne(
                    'SELECT e.*, s.code AS subject_code, s.name AS subject_name, sec.id AS section_id, sec.code AS section_code, sec.name AS section_name
                     FROM exams e
                     JOIN subject_offerings o ON o.id = e.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     JOIN sections sec ON sec.id = o.section_id
                     WHERE e.id = ?',
                    [$req->params['id']]
                );
                if (!$exam) {
                    Response::fail(404, 'NOT_FOUND', 'Exam not found');
                }
                if (!self::teacherOwnsOffering($req->user, (string) $exam['subject_offering_id'])) {
                    Response::fail(403, 'FORBIDDEN', 'You are not authorized to view marks for this exam');
                }
                $marks = Db::query(
                    'SELECT em.*, sp.student_id_number, u.full_name
                     FROM exam_marks em
                     JOIN student_profiles sp ON sp.id = em.student_profile_id
                     JOIN users u ON u.id = sp.user_id
                     WHERE em.exam_id = ?
                     ORDER BY sp.student_id_number ASC',
                    [$req->params['id']]
                );
                $exam['marks'] = $marks;
                Response::ok($exam);
            }
        );

        $router->post(
            '/api/v1/exams/:id/marks',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req): void {
                $exam = Db::queryOne(
                    'SELECT e.id, e.subject_offering_id, e.grading_scale_id, e.max_marks, e.status, b.department_id, d.program_id
                     FROM exams e
                     JOIN subject_offerings o ON o.id = e.subject_offering_id
                     JOIN sections sec ON sec.id = o.section_id
                     JOIN batches b ON b.id = sec.batch_id
                     JOIN departments d ON d.id = b.department_id
                     WHERE e.id = ?',
                    [$req->params['id']]
                );
                if (!$exam) {
                    Response::fail(404, 'NOT_FOUND', 'Exam not found');
                }
                if (!self::teacherOwnsOffering($req->user, (string) $exam['subject_offering_id'])) {
                    Response::fail(403, 'FORBIDDEN', 'You are not assigned to enter marks for this exam');
                }
                if (!self::isAdmin($req->user) && in_array((string) $exam['status'], ['PUBLISHED', 'ARCHIVED'], true)) {
                    Response::fail(409, 'EXAM_LOCKED', 'Published or archived exam marks cannot be edited');
                }
                $maxMarks = (float) ($exam['max_marks'] ?? 100);
                $marks = is_array($req->body['marks'] ?? null) ? $req->body['marks'] : [];
                $saved = 0;
                foreach ($marks as $m) {
                    if (!is_array($m) || empty($m['studentProfileId'])) {
                        continue;
                    }
                    $val = (float) ($m['marksObtained'] ?? 0);
                    if ($val < 0 || $val > $maxMarks) {
                        Response::fail(400, 'VALIDATION_ERROR', "marksObtained ({$val}) must be between 0 and {$maxMarks}");
                    }
                    [$calcLetter, $calcPoint] = self::resolveGradeFromScale(
                        !empty($exam['grading_scale_id']) ? (string) $exam['grading_scale_id'] : null,
                        !empty($exam['program_id']) ? (string) $exam['program_id'] : null,
                        $val,
                        $maxMarks
                    );
                    $letter = self::isAdmin($req->user) && !empty($m['gradeLetter']) ? (string) $m['gradeLetter'] : $calcLetter;
                    $point = self::isAdmin($req->user) && isset($m['gradePoint']) ? (float) $m['gradePoint'] : $calcPoint;
                    Db::execute(
                        'INSERT INTO exam_marks (id, exam_id, student_profile_id, marks_obtained, grade_letter, grade_point, remarks)
                         VALUES (?, ?, ?, ?, ?, ?, ?)
                         ON DUPLICATE KEY UPDATE marks_obtained = VALUES(marks_obtained), grade_letter = VALUES(grade_letter), grade_point = VALUES(grade_point), remarks = VALUES(remarks)',
                        [
                            Db::uuid(),
                            $req->params['id'],
                            $m['studentProfileId'],
                            $val,
                            $letter,
                            $point,
                            ($m['remarks'] ?? null) ?: null,
                        ]
                    );
                    $saved++;
                }
                AuditService::record($req->user['id'], 'EXAM_MARKS_SAVED', 'exam', $req->params['id'], ['saved' => $saved]);
                Response::ok(['examId' => $req->params['id'], 'saved' => $saved]);
            }
        );

        $router->get(
            '/api/v1/students/me/results',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireVerifiedStudent(),
            static function (Request $req): void {
                $sp = Db::queryOne('SELECT id FROM student_profiles WHERE user_id = ?', [$req->user['id']]);
                if (!$sp) {
                    Response::ok(['results' => []]);
                }
                $rows = Db::query(
                    "SELECT em.id AS exam_mark_id, em.exam_id, em.marks_obtained, em.grade_letter, em.grade_point, em.remarks,
                            e.title AS exam_title, e.max_marks, e.exam_date,
                            s.code AS subject_code, s.name AS subject_name,
                            t.name AS term_name,
                            emc.written_marks, emc.mcq_marks, emc.practical_marks, emc.attendance_marks
                     FROM exam_marks em
                     JOIN exams e ON e.id = em.exam_id
                     JOIN subject_offerings o ON o.id = e.subject_offering_id
                     JOIN subjects s ON s.id = o.subject_id
                     LEFT JOIN academic_terms t ON t.id = o.term_id
                     LEFT JOIN exam_mark_components emc ON emc.exam_mark_id = em.id
                     WHERE em.student_profile_id = ? AND e.status = 'PUBLISHED'
                     ORDER BY e.exam_date DESC",
                    [$sp['id']]
                );

                $results = [];
                foreach ($rows as $row) {
                    $maxMarks = isset($row['max_marks']) ? (float) $row['max_marks'] : 0.0;
                    $obtained = $row['marks_obtained'] !== null ? (float) $row['marks_obtained'] : null;
                    $percentage = ($obtained !== null && $maxMarks > 0)
                        ? round(($obtained / $maxMarks) * 100, 2)
                        : null;

                    $components = [];
                    foreach ([
                        'written_marks' => 'Written',
                        'mcq_marks' => 'MCQ',
                        'practical_marks' => 'Practical',
                        'attendance_marks' => 'Attendance',
                    ] as $col => $label) {
                        if ($row[$col] !== null) {
                            $components[] = [
                                'name' => $label,
                                'marksObtained' => (float) $row[$col],
                                'maxMarks' => null,
                            ];
                        }
                    }

                    $results[] = [
                        'exam_id' => $row['exam_id'],
                        'exam_title' => $row['exam_title'],
                        'subject_code' => $row['subject_code'],
                        'subject_name' => $row['subject_name'],
                        'term_name' => $row['term_name'] ?? '',
                        'marks_obtained' => $obtained,
                        'max_marks' => $maxMarks,
                        'percentage' => $percentage,
                        'grade_letter' => $row['grade_letter'],
                        'grade_point' => $row['grade_point'] !== null ? (float) $row['grade_point'] : null,
                        'gradingConfigured' => $row['grade_letter'] !== null || $row['grade_point'] !== null,
                        'remarks' => $row['remarks'],
                        'exam_date' => $row['exam_date'],
                        'components' => $components,
                    ];
                }

                Response::ok(['results' => $results]);
            }
        );
    }
}
