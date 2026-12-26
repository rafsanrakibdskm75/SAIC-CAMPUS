<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Services\AuditService;
use SaicCampus\Services\PushQueueService;
use SaicCampus\Services\StorageService;
use Throwable;

/**
 * Full-profile edit request workflow for Students & Teachers.
 *
 * Users submit requested changes to their profile; live user/student/teacher
 * tables remain unchanged until an Admin or Super Admin reviews and approves.
 */
final class ProfileRequestsRoutes
{
    private const VALID_BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

    private const FIELD_LABELS = [
        'fullName' => 'Full Name',
        'phone' => 'Phone Number',
        'bloodGroup' => 'Blood Group',
        'dateOfBirth' => 'Date of Birth',
        'address' => 'Address',
        'bio' => 'Bio',
        'guardianPhone' => 'Guardian Phone',
        'studentIdNumber' => 'Student ID / Board Roll',
        'programId' => 'Program',
        'departmentId' => 'Department',
        'sessionId' => 'Academic Session',
        'batchId' => 'Batch',
        'sectionId' => 'Section',
        'branchId' => 'Branch',
        'currentTermId' => 'Current Semester / Term',
        'designation' => 'Designation',
        'qualification' => 'Qualification',
        'employeeCode' => 'Employee Code',
    ];

    private static bool $tableEnsured = false;

    public static function register(Router $router): void
    {
        $auth = AuthMiddleware::requireAuth();
        $admin = AuthMiddleware::requireAdminOrSuperAdmin();

        // ─── User: Get editable profile + current/latest profile update request ───
        $router->get('/api/v1/auth/me/profile-update-request', $auth, static function (Request $req): void {
            self::ensureTable();
            $userId = (string) $req->user['id'];
            $roleType = self::resolveRoleType($req->user);
            $currentProfile = self::loadFullEditableProfile($userId, $roleType);

            $pendingRow = Db::queryOne(
                "SELECT r.*, rev.full_name AS reviewer_name
                 FROM profile_update_requests r
                 LEFT JOIN users rev ON rev.id = r.reviewer_user_id
                 WHERE r.user_id = ? AND r.status = 'PENDING'
                 ORDER BY r.created_at DESC LIMIT 1",
                [$userId]
            );

            $latestRow = Db::queryOne(
                "SELECT r.*, rev.full_name AS reviewer_name
                 FROM profile_update_requests r
                 LEFT JOIN users rev ON rev.id = r.reviewer_user_id
                 WHERE r.user_id = ? AND r.status <> 'CANCELLED'
                 ORDER BY r.created_at DESC LIMIT 1",
                [$userId]
            );

            Response::ok([
                'roleType' => $roleType,
                'currentProfile' => $currentProfile,
                'pendingRequest' => $pendingRow ? self::formatRequestRow($pendingRow) : null,
                'latestRequest' => $latestRow ? self::formatRequestRow($latestRow) : null,
            ]);
        });

        // ─── User: Submit (or update existing pending) full profile edit request ───
        $router->post('/api/v1/auth/me/profile-update-request', $auth, static function (Request $req): void {
            self::ensureTable();
            $userId = (string) $req->user['id'];
            $roleType = self::resolveRoleType($req->user);

            if ($roleType === null) {
                Response::fail(403, 'FORBIDDEN', 'Only Student and Teacher accounts can submit profile update requests.');
            }

            $current = self::loadFullEditableProfile($userId, $roleType);
            $body = $req->body;

            $changes = self::validateAndExtractChanges($userId, $roleType, $current, $body);
            if (empty($changes)) {
                Response::fail(400, 'NO_CHANGES', 'No profile changes were detected. Edit at least one field before submitting.');
            }

            $reason = isset($body['reason']) ? mb_substr(trim((string) $body['reason']), 0, 500) : null;
            if ($reason === '') {
                $reason = null;
            }

            $snapshotJson = json_encode($current, JSON_UNESCAPED_UNICODE);
            $changesJson = json_encode($changes, JSON_UNESCAPED_UNICODE);

            $existing = Db::queryOne(
                "SELECT id FROM profile_update_requests WHERE user_id = ? AND status = 'PENDING' ORDER BY created_at DESC LIMIT 1",
                [$userId]
            );

            if ($existing) {
                $requestId = (string) $existing['id'];
                Db::execute(
                    'UPDATE profile_update_requests
                     SET current_snapshot_json = ?, requested_changes_json = ?, reason = ?, updated_at = NOW(3)
                     WHERE id = ?',
                    [$snapshotJson, $changesJson, $reason, $requestId]
                );
            } else {
                $requestId = Db::uuid();
                Db::execute(
                    "INSERT INTO profile_update_requests
                     (id, user_id, role_type, current_snapshot_json, requested_changes_json, reason, status)
                     VALUES (?, ?, ?, ?, ?, ?, 'PENDING')",
                    [$requestId, $userId, $roleType, $snapshotJson, $changesJson, $reason]
                );
            }

            AuditService::record(
                $userId,
                'PROFILE_UPDATE_REQUESTED',
                'profile_update_request',
                $requestId,
                ['roleType' => $roleType, 'fields' => array_keys($changes)]
            );

            $saved = Db::queryOne(
                'SELECT r.*, rev.full_name AS reviewer_name
                 FROM profile_update_requests r
                 LEFT JOIN users rev ON rev.id = r.reviewer_user_id
                 WHERE r.id = ?',
                [$requestId]
            );

            Response::ok([
                'request' => $saved ? self::formatRequestRow($saved) : null,
                'updatedExisting' => (bool) $existing,
                'message' => 'Profile update submitted for admin review. Your profile will update once approved.',
            ]);
        });

        // ─── User: Cancel own pending request ───
        $router->delete('/api/v1/auth/me/profile-update-request/:id', $auth, static function (Request $req): void {
            self::ensureTable();
            $id = (string) $req->params['id'];
            $userId = (string) $req->user['id'];

            $row = Db::queryOne(
                'SELECT id, user_id, status FROM profile_update_requests WHERE id = ?',
                [$id]
            );
            if (!$row || (string) $row['user_id'] !== $userId) {
                Response::fail(404, 'NOT_FOUND', 'Profile update request not found.');
            }
            if ((string) $row['status'] !== 'PENDING') {
                Response::fail(409, 'ALREADY_REVIEWED', 'Only pending requests can be cancelled.');
            }

            Db::execute(
                "UPDATE profile_update_requests SET status = 'CANCELLED', updated_at = NOW(3) WHERE id = ?",
                [$id]
            );
            AuditService::record($userId, 'PROFILE_UPDATE_CANCELLED', 'profile_update_request', $id);
            Response::ok(['cancelled' => true, 'id' => $id]);
        });

        // ─── Admin: List profile update requests with diff & status counts ───
        $router->get('/api/v1/admin/profile-update-requests', $auth, $admin, static function (Request $req): void {
            self::ensureTable();
            $status = strtoupper(trim((string) ($req->query['status'] ?? 'PENDING')));
            $allowedStatuses = ['PENDING', 'APPROVED', 'REJECTED', 'CANCELLED', 'ALL'];
            if (!in_array($status, $allowedStatuses, true)) {
                $status = 'PENDING';
            }

            $where = $status === 'ALL' ? '' : 'WHERE r.status = ?';
            $params = $status === 'ALL' ? [] : [$status];

            $rows = Db::query(
                "SELECT r.*,
                        u.full_name AS user_full_name, u.email AS user_email, u.phone AS user_phone,
                        u.avatar_storage_key AS user_avatar_key, u.account_status AS user_account_status,
                        sp.student_id_number, sp.verified_student_id_number,
                        tp.employee_code, tp.designation AS teacher_designation,
                        rev.full_name AS reviewer_name
                 FROM profile_update_requests r
                 JOIN users u ON u.id = r.user_id
                 LEFT JOIN student_profiles sp ON sp.user_id = u.id
                 LEFT JOIN teacher_profiles tp ON tp.user_id = u.id
                 LEFT JOIN users rev ON rev.id = r.reviewer_user_id
                 {$where}
                 ORDER BY CASE WHEN r.status = 'PENDING' THEN 0 ELSE 1 END, r.created_at DESC
                 LIMIT 200",
                $params
            );

            $countRows = Db::query(
                'SELECT status, COUNT(*) AS cnt FROM profile_update_requests GROUP BY status'
            );
            $counts = ['pending' => 0, 'approved' => 0, 'rejected' => 0, 'cancelled' => 0, 'total' => 0];
            foreach ($countRows as $cr) {
                $k = strtolower((string) $cr['status']);
                $c = (int) $cr['cnt'];
                if (array_key_exists($k, $counts)) {
                    $counts[$k] = $c;
                }
                $counts['total'] += $c;
            }

            $items = array_map(static function (array $row): array {
                $formatted = self::formatRequestRow($row);
                $uniqueId = ($row['verified_student_id_number'] ?? null)
                    ?: ($row['student_id_number'] ?? null)
                    ?: ($row['employee_code'] ?? null);
                $avatarKey = $row['user_avatar_key'] ?? null;
                $formatted['user'] = [
                    'id' => (string) $row['user_id'],
                    'fullName' => (string) ($row['user_full_name'] ?? ''),
                    'email' => (string) ($row['user_email'] ?? ''),
                    'phone' => $row['user_phone'] ?? null,
                    'uniqueId' => $uniqueId,
                    'accountStatus' => (string) ($row['user_account_status'] ?? ''),
                    'avatarUrl' => $avatarKey ? StorageService::createSignedDownloadUrl((string) $avatarKey) : null,
                ];
                return $formatted;
            }, $rows);

            Response::ok(['items' => $items, 'counts' => $counts]);
        });

        // ─── Admin: Approve request and apply changes to live profile ───
        $router->post('/api/v1/admin/profile-update-requests/:id/approve', $auth, $admin, static function (Request $req): void {
            self::ensureTable();
            $id = (string) $req->params['id'];
            $reviewerId = (string) $req->user['id'];
            $notes = isset($req->body['reviewNotes']) ? mb_substr(trim((string) $req->body['reviewNotes']), 0, 500) : null;
            if ($notes === '') {
                $notes = null;
            }

            $result = Db::withTransaction(static function () use ($id, $reviewerId, $notes): array {
                $row = Db::queryOne('SELECT * FROM profile_update_requests WHERE id = ? FOR UPDATE', [$id]);
                if (!$row) {
                    Response::fail(404, 'NOT_FOUND', 'Profile update request not found.');
                }
                if ((string) $row['status'] !== 'PENDING') {
                    Response::fail(409, 'ALREADY_REVIEWED', 'This profile update request has already been reviewed.');
                }

                $targetUserId = (string) $row['user_id'];
                $roleType = (string) $row['role_type'];
                $changes = json_decode((string) $row['requested_changes_json'], true);
                if (!is_array($changes) || empty($changes)) {
                    Response::fail(400, 'INVALID_REQUEST', 'No valid profile changes found in this request.');
                }

                self::applyApprovedChanges($targetUserId, $roleType, $changes);

                Db::execute(
                    "UPDATE profile_update_requests
                     SET status = 'APPROVED', reviewer_user_id = ?, review_notes = ?, reviewed_at = NOW(3), updated_at = NOW(3)
                     WHERE id = ?",
                    [$reviewerId, $notes, $id]
                );

                return [
                    'targetUserId' => $targetUserId,
                    'roleType' => $roleType,
                    'fields' => array_keys($changes),
                ];
            });

            AuthMiddleware::invalidateUserAuthCache($result['targetUserId']);

            self::notifyUser(
                $result['targetUserId'],
                $result['roleType'],
                'PROFILE_UPDATE_APPROVED',
                'Profile Update Approved',
                'Your requested profile changes have been approved by Administration and are now live.',
                $notes
            );

            AuditService::record(
                $reviewerId,
                'PROFILE_UPDATE_APPROVED',
                'profile_update_request',
                $id,
                ['targetUserId' => $result['targetUserId'], 'fields' => $result['fields'], 'reviewNotes' => $notes]
            );

            Response::ok(['approved' => true, 'id' => $id]);
        });

        // ─── Admin: Reject request with optional reason ───
        $router->post('/api/v1/admin/profile-update-requests/:id/reject', $auth, $admin, static function (Request $req): void {
            self::ensureTable();
            $id = (string) $req->params['id'];
            $reviewerId = (string) $req->user['id'];
            $notes = isset($req->body['reviewNotes']) ? mb_substr(trim((string) $req->body['reviewNotes']), 0, 500) : null;
            if ($notes === '') {
                $notes = null;
            }

            $result = Db::withTransaction(static function () use ($id, $reviewerId, $notes): array {
                $row = Db::queryOne('SELECT * FROM profile_update_requests WHERE id = ? FOR UPDATE', [$id]);
                if (!$row) {
                    Response::fail(404, 'NOT_FOUND', 'Profile update request not found.');
                }
                if ((string) $row['status'] !== 'PENDING') {
                    Response::fail(409, 'ALREADY_REVIEWED', 'This profile update request has already been reviewed.');
                }

                Db::execute(
                    "UPDATE profile_update_requests
                     SET status = 'REJECTED', reviewer_user_id = ?, review_notes = ?, reviewed_at = NOW(3), updated_at = NOW(3)
                     WHERE id = ?",
                    [$reviewerId, $notes, $id]
                );

                return [
                    'targetUserId' => (string) $row['user_id'],
                    'roleType' => (string) $row['role_type'],
                ];
            });

            $bodyText = $notes
                ? "Your profile update request was declined by Administration. Reason: {$notes}"
                : 'Your profile update request was declined by Administration. You may submit a corrected request anytime.';

            self::notifyUser(
                $result['targetUserId'],
                $result['roleType'],
                'PROFILE_UPDATE_REJECTED',
                'Profile Update Declined',
                $bodyText,
                $notes
            );

            AuditService::record(
                $reviewerId,
                'PROFILE_UPDATE_REJECTED',
                'profile_update_request',
                $id,
                ['targetUserId' => $result['targetUserId'], 'reviewNotes' => $notes]
            );

            Response::ok(['rejected' => true, 'id' => $id]);
        });
    }

    private static function ensureTable(): void
    {
        if (self::$tableEnsured) {
            return;
        }
        try {
            Db::pdo()->exec(
                "CREATE TABLE IF NOT EXISTS profile_update_requests (
                  id CHAR(36) PRIMARY KEY,
                  user_id CHAR(36) NOT NULL,
                  role_type ENUM('STUDENT','TEACHER') NOT NULL,
                  current_snapshot_json LONGTEXT NOT NULL,
                  requested_changes_json LONGTEXT NOT NULL,
                  reason VARCHAR(500) NULL,
                  status ENUM('PENDING','APPROVED','REJECTED','CANCELLED') NOT NULL DEFAULT 'PENDING',
                  reviewer_user_id CHAR(36) NULL,
                  review_notes TEXT NULL,
                  reviewed_at DATETIME(3) NULL,
                  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
                  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
                  INDEX idx_pur_user_status (user_id, status, created_at),
                  INDEX idx_pur_status_created (status, created_at),
                  CONSTRAINT fk_pur_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
                  CONSTRAINT fk_pur_reviewer FOREIGN KEY (reviewer_user_id) REFERENCES users(id) ON DELETE SET NULL
                ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci"
            );
            self::$tableEnsured = true;
        } catch (Throwable) {
            // Table likely already exists or DDL is restricted; subsequent queries will proceed normally.
            self::$tableEnsured = true;
        }
    }

    /** @param array<string, mixed> $user */
    private static function resolveRoleType(array $user): ?string
    {
        $roles = $user['roles'] ?? [];
        if (in_array('TEACHER', $roles, true) || in_array('GUIDE_TEACHER', $roles, true)) {
            return 'TEACHER';
        }
        if (in_array('STUDENT', $roles, true)) {
            return 'STUDENT';
        }
        return null;
    }

    /** @return array<string, mixed> */
    private static function loadFullEditableProfile(string $userId, ?string $roleType): array
    {
        $u = Db::queryOne(
            'SELECT id, email, phone, full_name, address, bio, date_of_birth, blood_group, id_card_locked
             FROM users WHERE id = ?',
            [$userId]
        ) ?: [];

        $dob = $u['date_of_birth'] ?? null;
        $profile = [
            'fullName' => (string) ($u['full_name'] ?? ''),
            'email' => (string) ($u['email'] ?? ''),
            'phone' => $u['phone'] ?? null,
            'bloodGroup' => $u['blood_group'] ?? null,
            'dateOfBirth' => $dob ? substr((string) $dob, 0, 10) : null,
            'address' => $u['address'] ?? null,
            'bio' => $u['bio'] ?? null,
        ];

        if ($roleType === 'STUDENT') {
            $sp = Db::queryOne(
                'SELECT sp.student_id_number, sp.verified_student_id_number, sp.guardian_phone,
                        sp.program_id, sp.department_id, sp.session_id, sp.batch_id, sp.section_id,
                        sp.branch_id, sp.current_term_id
                 FROM student_profiles sp WHERE sp.user_id = ? LIMIT 1',
                [$userId]
            ) ?: [];
            $profile['studentIdNumber'] = ($sp['verified_student_id_number'] ?? null) ?: ($sp['student_id_number'] ?? null);
            $profile['guardianPhone'] = $sp['guardian_phone'] ?? null;
            $profile['programId'] = $sp['program_id'] ?? null;
            $profile['departmentId'] = $sp['department_id'] ?? null;
            $profile['sessionId'] = $sp['session_id'] ?? null;
            $profile['batchId'] = $sp['batch_id'] ?? null;
            $profile['sectionId'] = $sp['section_id'] ?? null;
            $profile['branchId'] = $sp['branch_id'] ?? null;
            $profile['currentTermId'] = $sp['current_term_id'] ?? null;
        } elseif ($roleType === 'TEACHER') {
            $tp = Db::queryOne(
                'SELECT tp.designation, tp.qualification, tp.employee_code, tp.department_id, tp.branch_id
                 FROM teacher_profiles tp WHERE tp.user_id = ? LIMIT 1',
                [$userId]
            ) ?: [];
            $profile['designation'] = $tp['designation'] ?? null;
            $profile['qualification'] = $tp['qualification'] ?? null;
            $profile['employeeCode'] = $tp['employee_code'] ?? null;
            $profile['departmentId'] = $tp['department_id'] ?? null;
            $profile['branchId'] = $tp['branch_id'] ?? null;
        }

        return $profile;
    }

    /**
     * @param array<string, mixed> $current
     * @param array<string, mixed> $body
     * @return array<string, mixed>
     */
    private static function validateAndExtractChanges(string $userId, string $roleType, array $current, array $body): array
    {
        $changes = [];

        $normStr = static function (mixed $v, int $max): ?string {
            if ($v === null) {
                return null;
            }
            $s = trim((string) $v);
            if ($s === '') {
                return null;
            }
            return mb_substr($s, 0, $max);
        };

        $same = static function (?string $a, ?string $b): bool {
            return trim((string) ($a ?? '')) === trim((string) ($b ?? ''));
        };

        if (array_key_exists('fullName', $body)) {
            $val = $normStr($body['fullName'], 160);
            if ($val === null || mb_strlen($val) < 2) {
                Response::fail(400, 'VALIDATION_ERROR', 'Full name must be at least 2 characters.');
            }
            if (!$same($val, $current['fullName'] ?? null)) {
                $changes['fullName'] = $val;
            }
        }

        if (array_key_exists('phone', $body)) {
            $val = $normStr($body['phone'], 32);
            if ($val !== null && preg_match('/^\+?[0-9\-\s]{8,20}$/', $val) !== 1) {
                Response::fail(400, 'VALIDATION_ERROR', 'Please enter a valid phone number (8–15 digits).');
            }
            if (!$same($val, $current['phone'] ?? null)) {
                if ($val !== null) {
                    $dup = Db::queryOne('SELECT id FROM users WHERE phone = ? AND id <> ? LIMIT 1', [$val, $userId]);
                    if ($dup) {
                        Response::fail(409, 'DUPLICATE_PHONE', 'This phone number is already used by another account.');
                    }
                }
                $changes['phone'] = $val;
            }
        }

        if (array_key_exists('bloodGroup', $body)) {
            $raw = $normStr($body['bloodGroup'], 12);
            $val = $raw !== null ? strtoupper($raw) : null;
            if ($val !== null && !in_array($val, self::VALID_BLOOD_GROUPS, true)) {
                Response::fail(400, 'VALIDATION_ERROR', 'Invalid blood group. Choose A+, A-, B+, B-, AB+, AB-, O+, or O-.');
            }
            if (!$same($val, $current['bloodGroup'] ?? null)) {
                $changes['bloodGroup'] = $val;
            }
        }

        if (array_key_exists('dateOfBirth', $body)) {
            $val = $normStr($body['dateOfBirth'], 16);
            if ($val !== null && preg_match('/^\d{4}-\d{2}-\d{2}$/', $val) !== 1) {
                Response::fail(400, 'VALIDATION_ERROR', 'Date of birth must be in YYYY-MM-DD format.');
            }
            if (!$same($val, $current['dateOfBirth'] ?? null)) {
                $changes['dateOfBirth'] = $val;
            }
        }

        if (array_key_exists('address', $body)) {
            $val = $normStr($body['address'], 255);
            if (!$same($val, $current['address'] ?? null)) {
                $changes['address'] = $val;
            }
        }

        if (array_key_exists('bio', $body)) {
            $val = $normStr($body['bio'], 255);
            if (!$same($val, $current['bio'] ?? null)) {
                $changes['bio'] = $val;
            }
        }

        if ($roleType === 'STUDENT') {
            if (array_key_exists('guardianPhone', $body)) {
                $val = $normStr($body['guardianPhone'], 32);
                if ($val !== null && preg_match('/^\+?[0-9\-\s]{8,20}$/', $val) !== 1) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Please enter a valid guardian phone number.');
                }
                if (!$same($val, $current['guardianPhone'] ?? null)) {
                    $changes['guardianPhone'] = $val;
                }
            }

            if (array_key_exists('studentIdNumber', $body) || array_key_exists('boardRoll', $body)) {
                $raw = array_key_exists('studentIdNumber', $body) ? $body['studentIdNumber'] : $body['boardRoll'];
                $val = $normStr($raw, 64);
                if ($val !== null && mb_strlen($val) < 2) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Student ID / Board Roll must be at least 2 characters.');
                }
                if ($val !== null && !$same($val, $current['studentIdNumber'] ?? null)) {
                    $dup = Db::queryOne(
                        'SELECT id FROM student_profiles WHERE (student_id_number = ? OR verified_student_id_number = ?) AND user_id <> ? LIMIT 1',
                        [$val, $val, $userId]
                    );
                    if ($dup) {
                        Response::fail(409, 'DUPLICATE_STUDENT_ID', 'This Student ID / Roll is already assigned to another student.');
                    }
                    $changes['studentIdNumber'] = $val;
                }
            }

            $refChecks = [
                'programId' => 'programs',
                'departmentId' => 'departments',
                'sessionId' => 'academic_sessions',
                'batchId' => 'batches',
                'sectionId' => 'sections',
                'branchId' => 'branches',
                'currentTermId' => 'academic_terms',
            ];
            foreach ($refChecks as $key => $table) {
                if (array_key_exists($key, $body)) {
                    $val = $normStr($body[$key], 36);
                    if (!$same($val, $current[$key] ?? null)) {
                        if ($val !== null) {
                            $exists = Db::queryOne("SELECT id FROM {$table} WHERE id = ? LIMIT 1", [$val]);
                            if (!$exists) {
                                Response::fail(400, 'VALIDATION_ERROR', "Selected {$key} does not exist.");
                            }
                        } elseif (in_array($key, ['programId', 'departmentId', 'sessionId', 'batchId', 'sectionId'], true)) {
                            continue;
                        }
                        $changes[$key] = $val;
                    }
                }
            }
        } elseif ($roleType === 'TEACHER') {
            if (array_key_exists('designation', $body)) {
                $val = $normStr($body['designation'], 120);
                if ($val === null || mb_strlen($val) < 2) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Designation must be at least 2 characters.');
                }
                if (!$same($val, $current['designation'] ?? null)) {
                    $changes['designation'] = $val;
                }
            }

            if (array_key_exists('qualification', $body)) {
                $val = $normStr($body['qualification'], 160);
                if (!$same($val, $current['qualification'] ?? null)) {
                    $changes['qualification'] = $val;
                }
            }

            if (array_key_exists('employeeCode', $body)) {
                $val = $normStr($body['employeeCode'], 64);
                if (!$same($val, $current['employeeCode'] ?? null)) {
                    if ($val !== null) {
                        $dup = Db::queryOne(
                            'SELECT id FROM teacher_profiles WHERE employee_code = ? AND user_id <> ? LIMIT 1',
                            [$val, $userId]
                        );
                        if ($dup) {
                            Response::fail(409, 'DUPLICATE_EMPLOYEE_CODE', 'This Employee Code is already assigned to another teacher.');
                        }
                    }
                    $changes['employeeCode'] = $val;
                }
            }

            foreach (['departmentId' => 'departments', 'branchId' => 'branches'] as $key => $table) {
                if (array_key_exists($key, $body)) {
                    $val = $normStr($body[$key], 36);
                    if (!$same($val, $current[$key] ?? null)) {
                        if ($val !== null) {
                            $exists = Db::queryOne("SELECT id FROM {$table} WHERE id = ? LIMIT 1", [$val]);
                            if (!$exists) {
                                Response::fail(400, 'VALIDATION_ERROR', "Selected {$key} does not exist.");
                            }
                        } elseif ($key === 'departmentId') {
                            continue;
                        }
                        $changes[$key] = $val;
                    }
                }
            }
        }

        return $changes;
    }

    /** @param array<string, mixed> $changes */
    private static function applyApprovedChanges(string $userId, string $roleType, array $changes): void
    {
        $userMap = [
            'fullName' => 'full_name',
            'phone' => 'phone',
            'bloodGroup' => 'blood_group',
            'dateOfBirth' => 'date_of_birth',
            'address' => 'address',
            'bio' => 'bio',
        ];

        $userSets = [];
        $userParams = [];
        foreach ($userMap as $field => $col) {
            if (array_key_exists($field, $changes)) {
                if ($field === 'phone' && $changes[$field] !== null) {
                    $dup = Db::queryOne('SELECT id FROM users WHERE phone = ? AND id <> ? LIMIT 1', [$changes[$field], $userId]);
                    if ($dup) {
                        Response::fail(409, 'DUPLICATE_PHONE', 'Cannot approve: requested phone number is already in use by another account.');
                    }
                }
                $userSets[] = "{$col} = ?";
                $userParams[] = $changes[$field];
            }
        }
        if (!empty($userSets)) {
            $userParams[] = $userId;
            Db::execute('UPDATE users SET ' . implode(', ', $userSets) . ' WHERE id = ?', $userParams);
        }

        if ($roleType === 'STUDENT') {
            $spMap = [
                'guardianPhone' => 'guardian_phone',
                'programId' => 'program_id',
                'departmentId' => 'department_id',
                'sessionId' => 'session_id',
                'batchId' => 'batch_id',
                'sectionId' => 'section_id',
                'branchId' => 'branch_id',
                'currentTermId' => 'current_term_id',
            ];
            $spSets = [];
            $spParams = [];

            if (array_key_exists('studentIdNumber', $changes) && $changes['studentIdNumber'] !== null) {
                $newRoll = (string) $changes['studentIdNumber'];
                $dup = Db::queryOne(
                    'SELECT id FROM student_profiles WHERE (student_id_number = ? OR verified_student_id_number = ?) AND user_id <> ? LIMIT 1',
                    [$newRoll, $newRoll, $userId]
                );
                if ($dup) {
                    Response::fail(409, 'DUPLICATE_STUDENT_ID', 'Cannot approve: requested Student ID / Roll is already assigned to another student.');
                }
                $spSets[] = 'student_id_number = ?';
                $spParams[] = $newRoll;

                $existingSp = Db::queryOne('SELECT verified_student_id_number FROM student_profiles WHERE user_id = ? LIMIT 1', [$userId]);
                if ($existingSp && !empty($existingSp['verified_student_id_number'])) {
                    $spSets[] = 'verified_student_id_number = ?';
                    $spParams[] = $newRoll;
                }
            }

            foreach ($spMap as $field => $col) {
                if (array_key_exists($field, $changes)) {
                    $spSets[] = "{$col} = ?";
                    $spParams[] = $changes[$field];
                }
            }

            if (!empty($spSets)) {
                $spParams[] = $userId;
                Db::execute('UPDATE student_profiles SET ' . implode(', ', $spSets) . ' WHERE user_id = ?', $spParams);
            }
        } elseif ($roleType === 'TEACHER') {
            $tpMap = [
                'designation' => 'designation',
                'qualification' => 'qualification',
                'employeeCode' => 'employee_code',
                'departmentId' => 'department_id',
                'branchId' => 'branch_id',
            ];
            $tpSets = [];
            $tpParams = [];

            foreach ($tpMap as $field => $col) {
                if (array_key_exists($field, $changes)) {
                    if ($field === 'employeeCode' && $changes[$field] !== null) {
                        $dup = Db::queryOne(
                            'SELECT id FROM teacher_profiles WHERE employee_code = ? AND user_id <> ? LIMIT 1',
                            [$changes[$field], $userId]
                        );
                        if ($dup) {
                            Response::fail(409, 'DUPLICATE_EMPLOYEE_CODE', 'Cannot approve: requested Employee Code is already assigned to another teacher.');
                        }
                    }
                    $tpSets[] = "{$col} = ?";
                    $tpParams[] = $changes[$field];
                }
            }

            if (!empty($tpSets)) {
                $tpParams[] = $userId;
                Db::execute('UPDATE teacher_profiles SET ' . implode(', ', $tpSets) . ' WHERE user_id = ?', $tpParams);
            }
        }
    }

    /**
     * @param array<string, mixed> $row
     * @return array<string, mixed>
     */
    private static function formatRequestRow(array $row): array
    {
        $snapshot = json_decode((string) ($row['current_snapshot_json'] ?? '{}'), true);
        $changes = json_decode((string) ($row['requested_changes_json'] ?? '{}'), true);
        if (!is_array($snapshot)) {
            $snapshot = [];
        }
        if (!is_array($changes)) {
            $changes = [];
        }

        return [
            'id' => (string) $row['id'],
            'userId' => (string) $row['user_id'],
            'roleType' => (string) $row['role_type'],
            'status' => (string) $row['status'],
            'reason' => $row['reason'] ?? null,
            'reviewNotes' => $row['review_notes'] ?? null,
            'reviewerName' => $row['reviewer_name'] ?? null,
            'reviewedAt' => $row['reviewed_at'] ?? null,
            'createdAt' => (string) $row['created_at'],
            'updatedAt' => (string) $row['updated_at'],
            'requestedChanges' => $changes,
            'diff' => self::buildHumanReadableDiff($snapshot, $changes),
        ];
    }

    /**
     * @param array<string, mixed> $snapshot
     * @param array<string, mixed> $changes
     * @return array<int, array<string, string|null>>
     */
    private static function buildHumanReadableDiff(array $snapshot, array $changes): array
    {
        $refTables = [
            'programId' => 'programs',
            'departmentId' => 'departments',
            'sessionId' => 'academic_sessions',
            'batchId' => 'batches',
            'sectionId' => 'sections',
            'branchId' => 'branches',
            'currentTermId' => 'academic_terms',
        ];

        $resolveLabel = static function (string $field, mixed $value) use ($refTables): ?string {
            if ($value === null || trim((string) $value) === '') {
                return null;
            }
            $strVal = (string) $value;
            if (!isset($refTables[$field])) {
                return $strVal;
            }
            $table = $refTables[$field];
            try {
                $cols = $table === 'academic_terms' ? 'name' : 'name, code';
                $r = Db::queryOne("SELECT {$cols} FROM {$table} WHERE id = ? LIMIT 1", [$strVal]);
                if (!$r) {
                    return $strVal;
                }
                $name = (string) ($r['name'] ?? $strVal);
                $code = isset($r['code']) && $r['code'] !== '' ? (string) $r['code'] : '';
                return $code !== '' ? "{$code} — {$name}" : $name;
            } catch (Throwable) {
                return $strVal;
            }
        };

        $diff = [];
        foreach ($changes as $field => $newVal) {
            $oldVal = $snapshot[$field] ?? null;
            $diff[] = [
                'field' => (string) $field,
                'label' => self::FIELD_LABELS[$field] ?? (string) $field,
                'oldValue' => $resolveLabel((string) $field, $oldVal),
                'newValue' => $resolveLabel((string) $field, $newVal),
            ];
        }
        return $diff;
    }

    private static function notifyUser(
        string $userId,
        string $roleType,
        string $type,
        string $title,
        string $body,
        ?string $notes = null
    ): void {
        try {
            $notifId = Db::uuid();
            $deepLink = $roleType === 'TEACHER' ? '/teacher/profile' : '/student/profile';
            Db::execute(
                'INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
                 VALUES (?, ?, ?, ?, ?, ?, ?)',
                [$notifId, $userId, 'ACCOUNT', $type, $title, $body, $deepLink]
            );
            PushQueueService::enqueue($userId, 'ACCOUNT', $title, $body, $deepLink, $notifId, [
                'type' => $type,
                'reviewNotes' => $notes ?? '',
            ]);
        } catch (Throwable $e) {
            error_log('[profile-requests] notification failed: ' . $e->getMessage());
        }
    }
}
