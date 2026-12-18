<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Cache;
use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Core\SecretBox;
use SaicCampus\Core\Validator;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Services\AuditService;
use SaicCampus\Services\SmtpService;
use Throwable;

final class AdminRoutes
{
    public const DEFAULT_SETTINGS = [
        'institution_name' => 'Saic Institute of Management and Technology (SIMT)',
        'default_branch_code' => 'MIRPUR-14',
        'allow_student_registration' => 'true',
        'allow_teacher_registration' => 'true',
        'require_teacher_admin_approval' => 'true',
        'require_student_college_id' => 'true',
        'special_settings_enabled' => 'true',
        'maintenance_mode' => 'false',
        'maintenance_message' => 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.',
        'maintenance_title' => 'Scheduled Maintenance',
        'maintenance_eta' => '',
        'maintenance_animation' => 'orbit',
        'maintenance_media' => '',
        'maintenance_media_type' => '',
    ];

    /**
     * @return array<string, string>
     */
    public static function loadPlatformSettings(): array
    {
        $cached = Cache::get('platform:settings');
        if (is_array($cached)) {
            return $cached;
        }
        $map = self::DEFAULT_SETTINGS;
        try {
            // Allowlist only. platform_settings also holds smtp_* rows
            // (including the SMTP password); those must never ride along
            // into the settings response or the settings cache file.
            $keys = array_keys(self::DEFAULT_SETTINGS);
            $placeholders = implode(',', array_fill(0, count($keys), '?'));
            $rows = Db::query(
                "SELECT setting_key, setting_value FROM platform_settings WHERE setting_key IN ({$placeholders})",
                $keys
            );
            foreach ($rows as $r) {
                $map[(string) $r['setting_key']] = (string) $r['setting_value'];
            }
        } catch (Throwable) {
            // fallback to defaults
        }
        Cache::set('platform:settings', $map, 30_000);
        return $map;
    }

    public static function register(Router $router): void
    {
        $router->get('/api/v1/settings/public', static function (Request $req): void {
            $s = self::loadPlatformSettings();
            Response::ok([
                'institutionName' => $s['institution_name'],
                'defaultBranchCode' => $s['default_branch_code'],
                'allowStudentRegistration' => $s['allow_student_registration'] !== 'false',
                'allowTeacherRegistration' => $s['allow_teacher_registration'] !== 'false',
                'requireTeacherAdminApproval' => $s['require_teacher_admin_approval'] !== 'false',
                'requireStudentCollegeId' => $s['require_student_college_id'] !== 'false',
                'specialSettingsEnabled' => ($s['special_settings_enabled'] ?? 'true') !== 'false',
                'maintenanceMode' => strtolower((string) ($s['maintenance_mode'] ?? 'false')) === 'true',
                'maintenanceMessage' => (string) ($s['maintenance_message'] ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.'),
                'maintenanceTitle' => (string) ($s['maintenance_title'] ?? 'Scheduled Maintenance'),
                'maintenanceEta' => (string) ($s['maintenance_eta'] ?? ''),
                'maintenanceAnimation' => (string) ($s['maintenance_animation'] ?? 'orbit'),
                'maintenanceMedia' => (string) ($s['maintenance_media'] ?? ''),
                'maintenanceMediaType' => (string) ($s['maintenance_media_type'] ?? ''),
            ]);
        });

        $router->get(
            '/api/v1/admin/settings',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            static function (Request $req): void {
                Response::ok(['settings' => self::loadPlatformSettings()]);
            }
        );

        $router->put(
            '/api/v1/admin/settings',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req): void {
                $body = is_array($req->body['settings'] ?? null) ? $req->body['settings'] : $req->body;
                $allowedKeys = array_keys(self::DEFAULT_SETTINGS);
                $updatedKeys = [];

                foreach ($allowedKeys as $key) {
                    if (array_key_exists($key, $body) && $body[$key] !== null) {
                        $val = is_bool($body[$key]) ? ($body[$key] ? 'true' : 'false') : trim((string) $body[$key]);
                        Db::execute(
                            'INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                             VALUES (?, ?, ?)
                             ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)',
                            [$key, $val, $req->user['id']]
                        );
                        $updatedKeys[] = $key;
                    }
                }

                Cache::deleteByPrefix('platform:');
                AuditService::record(
                    $req->user['id'],
                    'PLATFORM_SETTINGS_UPDATED',
                    'platform_settings',
                    null,
                    ['updatedKeys' => $updatedKeys]
                );
                Response::ok(['settings' => self::loadPlatformSettings(), 'updatedKeys' => $updatedKeys]);
            }
        );

        $router->get(
            '/api/v1/admin/search',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('STUDENT_MANAGE'),
            static function (Request $req): void {
                $raw = trim((string) ($req->query['q'] ?? ''));
                if ($raw === '') {
                    Response::ok(['students' => [], 'preRegistered' => [], 'teachers' => []]);
                }
                $like = Validator::likeContains($raw);

                $students = Db::query(
                    'SELECT sp.id, sp.student_id_number, sp.verified_student_id_number,
                            u.full_name, u.email, u.phone, u.account_status,
                            d.code AS department_code, b.code AS batch_code, s.code AS section_code,
                            br.name AS branch_name
                     FROM student_profiles sp
                     JOIN users u ON u.id = sp.user_id
                     JOIN departments d ON d.id = sp.department_id
                     JOIN batches b ON b.id = sp.batch_id
                     JOIN sections s ON s.id = sp.section_id
                     LEFT JOIN branches br ON br.id = sp.branch_id
                     WHERE sp.student_id_number = ? OR sp.verified_student_id_number = ?
                        OR sp.student_id_number LIKE ? OR u.full_name LIKE ? OR u.email LIKE ? OR u.phone LIKE ?
                     ORDER BY (sp.student_id_number = ?) DESC, u.full_name ASC
                     LIMIT 25',
                    [$raw, $raw, $like, $like, $like, $like, $raw]
                );

                $preRegistered = Db::query(
                    'SELECT prs.id, prs.student_id_number, prs.full_name, prs.phone, prs.claimed_by_user_id,
                            d.code AS department_code, b.code AS batch_code, s.code AS section_code,
                            br.name AS branch_name
                     FROM pre_registered_students prs
                     JOIN departments d ON d.id = prs.department_id
                     JOIN batches b ON b.id = prs.batch_id
                     JOIN sections s ON s.id = prs.section_id
                     LEFT JOIN branches br ON br.id = prs.branch_id
                     WHERE prs.student_id_number = ? OR prs.student_id_number LIKE ? OR prs.full_name LIKE ? OR prs.phone LIKE ?
                     ORDER BY (prs.student_id_number = ?) DESC, prs.full_name ASC
                     LIMIT 25',
                    [$raw, $like, $like, $like, $raw]
                );

                $teachers = Db::query(
                    'SELECT tp.id, tp.employee_code, tp.designation, tp.is_guide_teacher,
                            u.full_name, u.email, u.phone, u.account_status,
                            d.code AS department_code, br.name AS branch_name
                     FROM teacher_profiles tp
                     JOIN users u ON u.id = tp.user_id
                     JOIN departments d ON d.id = tp.department_id
                     LEFT JOIN branches br ON br.id = tp.branch_id
                     WHERE tp.employee_code = ? OR tp.employee_code LIKE ? OR u.full_name LIKE ? OR u.email LIKE ? OR u.phone LIKE ?
                     ORDER BY (tp.employee_code = ?) DESC, u.full_name ASC
                     LIMIT 25',
                    [$raw, $like, $like, $like, $like, $raw]
                );

                Response::ok([
                    'query' => $raw,
                    'students' => $students,
                    'preRegistered' => $preRegistered,
                    'teachers' => $teachers,
                ]);
            }
        );

        $router->get(
            '/api/v1/admin/dashboard',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('AUDIT_READ'),
            static function (Request $req): void {
                $students = Db::queryOne('SELECT COUNT(*) AS total FROM student_profiles');
                $pendingVerifs = Db::queryOne("SELECT COUNT(*) AS total FROM verification_requests WHERE status IN ('PENDING_VERIFICATION','UNDER_REVIEW')");
                $teachers = Db::queryOne('SELECT COUNT(*) AS total FROM teacher_profiles WHERE is_active = 1');
                $departments = Db::queryOne('SELECT COUNT(*) AS total FROM departments WHERE is_active = 1');
                $notices = Db::queryOne("SELECT COUNT(*) AS total FROM notices WHERE status = 'PUBLISHED'");
                $recentAudit = Db::query(
                    'SELECT al.id, al.action, al.entity_type, al.entity_id, al.created_at, u.full_name AS actor_name
                     FROM audit_logs al LEFT JOIN users u ON u.id = al.actor_user_id
                     ORDER BY al.created_at DESC LIMIT 10'
                );
                $recentNotices = Db::query('SELECT id, title, priority, status, created_at FROM notices ORDER BY created_at DESC LIMIT 6');

                Response::ok([
                    'kpis' => [
                        'students' => (int) ($students['total'] ?? 0),
                        'pendingVerifications' => (int) ($pendingVerifs['total'] ?? 0),
                        'teachers' => (int) ($teachers['total'] ?? 0),
                        'departments' => (int) ($departments['total'] ?? 0),
                        'publishedNotices' => (int) ($notices['total'] ?? 0),
                    ],
                    'system' => [
                        'database' => 'connected',
                        'smtp' => \SaicCampus\Services\SmtpService::getStatus(),
                    ],
                    'recentAudit' => $recentAudit,
                    'recentNotices' => $recentNotices,
                ]);
            }
        );

        $router->get(
            '/api/v1/admin/audit-logs',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requirePermissions('AUDIT_READ'),
            static function (Request $req): void {
                $limit = min(max(1, (int) ($req->query['limit'] ?? 50)), 200);
                $items = Db::query(
                    'SELECT al.*, u.full_name AS actor_name, u.email AS actor_email
                     FROM audit_logs al LEFT JOIN users u ON u.id = al.actor_user_id
                     ORDER BY al.created_at DESC LIMIT ?',
                    [$limit]
                );
                Response::ok(['items' => $items]);
            }
        );

        $router->get(
            '/api/v1/admin/smtp/status',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req): void {
                $status = SmtpService::getStatus();
                $check = SmtpService::verifyConnection();
                Response::ok(array_merge($status, [
                    'connectionOk' => $check['ok'],
                    'connectionMessage' => $check['message'],
                ]));
            }
        );

        $router->put(
            '/api/v1/admin/smtp/config',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req): void {
                $b = $req->body;
                $driver = strtolower(trim((string) ($b['driver'] ?? 'smtp')));
                if (!in_array($driver, ['smtp', 'mail', 'console', 'disabled'], true)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'driver must be smtp, mail, console, or disabled');
                }
                $pairs = [
                    'smtp_driver' => $driver,
                    'smtp_host' => trim((string) ($b['host'] ?? '')),
                    'smtp_port' => (string) max(1, (int) ($b['port'] ?? 587)),
                    'smtp_secure' => !empty($b['secure']) ? 'true' : 'false',
                    'smtp_user' => trim((string) ($b['user'] ?? '')),
                    'smtp_from' => trim((string) ($b['from'] ?? 'noreply@saiccampus.edu.bd')),
                    'smtp_from_name' => trim((string) ($b['fromName'] ?? 'SAIC CAMPUS')),
                ];
                if (isset($b['pass']) && (string) $b['pass'] !== '') {
                    // Encrypted at rest; a database leak alone no longer
                    // hands over the mailbox password.
                    $pairs['smtp_pass'] = SecretBox::encrypt((string) $b['pass'], SmtpService::encryptionKey());
                }
                foreach ($pairs as $k => $v) {
                    Db::execute(
                        'INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                         VALUES (?, ?, ?)
                         ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)',
                        [$k, $v, $req->user['id']]
                    );
                }
                Cache::deleteByPrefix('platform:');
                AuditService::record($req->user['id'], 'SMTP_CONFIG_UPDATED', 'smtp', null, ['driver' => $driver, 'host' => $pairs['smtp_host']]);
                $status = SmtpService::getStatus();
                $check = SmtpService::verifyConnection();
                Response::ok(array_merge($status, [
                    'connectionOk' => $check['ok'],
                    'connectionMessage' => $check['message'],
                ]));
            }
        );

        $router->post(
            '/api/v1/admin/smtp/test',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req): void {
                $to = trim((string) ($req->body['to'] ?? ''));
                if (!Validator::isEmailList($to)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid email parameters', ['to' => ['Must be one or more valid comma-separated email addresses']]);
                }
                $cc = trim((string) ($req->body['cc'] ?? ''));
                if ($cc !== '' && !Validator::isEmailList($cc)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid cc email list');
                }
                $replyTo = trim((string) ($req->body['replyTo'] ?? ''));
                if ($replyTo !== '' && !Validator::isEmail($replyTo)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid replyTo email');
                }
                $msgType = (string) ($req->body['messageType'] ?? 'template');
                if (!in_array($msgType, ['template', 'html', 'text'], true)) {
                    $msgType = 'template';
                }

                $result = SmtpService::sendEmail([
                    'to' => $to,
                    'cc' => $cc !== '' ? $cc : null,
                    'replyTo' => $replyTo !== '' ? $replyTo : null,
                    'fromName' => trim((string) ($req->body['fromName'] ?? '')) ?: null,
                    'messageType' => $msgType,
                    'subject' => trim((string) ($req->body['subject'] ?? '')) ?: 'SAIC CAMPUS — SMTP Test Email',
                    'body' => (string) ($req->body['body'] ?? '') ?: ("This is a live SMTP verification email from SAIC CAMPUS Admin Portal.\n\nTimestamp (UTC): " . Db::isoUtc()),
                ]);
                Response::ok($result);
            }
        );

        $router->post(
            '/api/v1/admin/smtp/send',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req): void {
                $to = trim((string) ($req->body['to'] ?? ''));
                $subject = trim((string) ($req->body['subject'] ?? ''));
                $body = (string) ($req->body['body'] ?? '');
                if (!Validator::isEmailList($to) || $subject === '' || $body === '') {
                    Response::fail(400, 'VALIDATION_ERROR', 'Invalid custom email payload');
                }
                $cc = trim((string) ($req->body['cc'] ?? ''));
                $bcc = trim((string) ($req->body['bcc'] ?? ''));
                $replyTo = trim((string) ($req->body['replyTo'] ?? ''));
                $msgType = (string) ($req->body['messageType'] ?? 'template');
                if (!in_array($msgType, ['template', 'html', 'text'], true)) {
                    $msgType = 'template';
                }

                $result = SmtpService::sendEmail([
                    'to' => $to,
                    'cc' => $cc !== '' ? $cc : null,
                    'bcc' => $bcc !== '' ? $bcc : null,
                    'replyTo' => $replyTo !== '' ? $replyTo : null,
                    'fromName' => trim((string) ($req->body['fromName'] ?? '')) ?: null,
                    'messageType' => $msgType,
                    'subject' => $subject,
                    'body' => $body,
                ]);

                AuditService::record(
                    $req->user['id'],
                    'SMTP_CUSTOM_EMAIL_SENT',
                    'smtp',
                    null,
                    ['to' => $to, 'subject' => $subject, 'messageType' => $msgType, 'sent' => $result['sent']]
                );
                Response::ok($result);
            }
        );

        // ───────────────────── EMAIL TEMPLATES MANAGER (SUPER ADMIN) ─────────────────────
        $ensureTemplatesTable = static function (): void {
            Db::pdo()->exec("
                CREATE TABLE IF NOT EXISTS email_templates (
                  id CHAR(36) PRIMARY KEY,
                  slug VARCHAR(80) NOT NULL UNIQUE,
                  name VARCHAR(160) NOT NULL,
                  category VARCHAR(64) NOT NULL DEFAULT 'GENERAL',
                  subject VARCHAR(255) NOT NULL,
                  body TEXT NOT NULL,
                  message_type ENUM('template','html','text') NOT NULL DEFAULT 'template',
                  is_system TINYINT(1) NOT NULL DEFAULT 0,
                  is_active TINYINT(1) NOT NULL DEFAULT 1,
                  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
                  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)
                ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
            ");
            $countRow = Db::queryOne('SELECT COUNT(*) AS total FROM email_templates');
            if ((int) ($countRow['total'] ?? 0) === 0) {
                $defaults = [
                    ['welcome_student', 'Welcome & Registration Received', 'ONBOARDING', 'Welcome to SAIC CAMPUS, {{fullName}}', "Hi {{fullName}},\n\nWelcome to SAIC CAMPUS at Saic Institute of Management and Technology (SIMT). Your {{roleLabel}} account (ID: {{uniqueId}}) has been created.", 'template', 1],
                    ['email_verification_otp', 'Email Verification 6-Digit OTP', 'SECURITY', 'SAIC CAMPUS: Your email verification code is {{code}}', "Hi {{fullName}},\n\nEnter the 6-digit verification code {{code}} on SAIC CAMPUS to verify your email address. Expires in 30 minutes.", 'template', 1],
                    ['password_reset_otp', 'Password Reset 6-Digit Code', 'SECURITY', 'SAIC CAMPUS: Password reset code ({{code}})', "Hi {{fullName}},\n\nUse the 6-digit code {{code}} to reset your SAIC CAMPUS password. This code expires in 15 minutes.", 'template', 1],
                    ['password_changed_alert', 'Password Changed Security Alert', 'SECURITY', 'SAIC CAMPUS Security Alert: Your password was changed', "Hi {{fullName}},\n\nYour SAIC CAMPUS password was just updated and all previous sessions were signed out.", 'template', 1],
                    ['account_lockout_alert', 'Account Temporary Lockout Alert', 'SECURITY', 'SAIC CAMPUS Security Alert: Temporary account lockout', "Hi {{fullName}},\n\nYour account was temporarily locked for 15 minutes after 5 consecutive failed login attempts.", 'template', 1],
                    ['sessions_revoked_alert', 'All Sessions Signed Out Alert', 'SECURITY', 'SAIC CAMPUS Security: All active sessions signed out', "Hi {{fullName}},\n\nAll active web and mobile sessions for your SAIC CAMPUS account were signed out.", 'template', 1],
                    ['account_decision', 'Account Verification Approved / Rejected', 'VERIFICATION', 'SAIC CAMPUS: Update on your {{roleLabel}} registration', "Hi {{fullName}},\n\nYour {{roleLabel}} account (ID: {{uniqueId}}) verification status has been updated to: {{status}}.", 'template', 1],
                    ['admin_pending_teacher', 'Admin Alert: New Teacher Pending Approval', 'ADMIN', 'SAIC CAMPUS Admin Action: Confirm teacher {{teacherName}}', "A new teacher {{teacherName}} ({{employeeCode}}, {{designation}}) registered and is waiting for admin confirmation.", 'template', 1],
                    ['exam_results_published', 'Exam Results Published Notification', 'ACADEMICS', 'SAIC CAMPUS: Results published for {{examTitle}}', "Hi {{fullName}},\n\nYour results for {{examTitle}} ({{subjectCode}} - {{subjectName}}) are now published on SAIC CAMPUS.", 'template', 1],
                    ['urgent_notice', 'High / Urgent Institutional Notice', 'NOTICE', 'SAIC CAMPUS Notice ({{priority}}): {{title}}', "{{body}}\n\nSign in to SAIC CAMPUS to view full notice details and attachments.", 'template', 1],
                ];
                foreach ($defaults as [$slug, $name, $cat, $subj, $body, $type, $isSys]) {
                    Db::execute(
                        'INSERT IGNORE INTO email_templates (id, slug, name, category, subject, body, message_type, is_system, is_active) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1)',
                        [Db::uuid(), $slug, $name, $cat, $subj, $body, $type, $isSys]
                    );
                }
            }
        };

        $router->get(
            '/api/v1/admin/mail-templates',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req) use ($ensureTemplatesTable): void {
                $ensureTemplatesTable();
                $items = Db::query('SELECT * FROM email_templates ORDER BY is_system DESC, category ASC, name ASC');
                Response::ok(['items' => $items, 'total' => count($items)]);
            }
        );

        $router->post(
            '/api/v1/admin/mail-templates',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req) use ($ensureTemplatesTable): void {
                $ensureTemplatesTable();
                $name = trim((string) ($req->body['name'] ?? ''));
                $subject = trim((string) ($req->body['subject'] ?? ''));
                $body = (string) ($req->body['body'] ?? '');
                $category = strtoupper(trim((string) ($req->body['category'] ?? 'GENERAL'))) ?: 'GENERAL';
                $messageType = (string) ($req->body['messageType'] ?? 'template');
                if (!in_array($messageType, ['template', 'html', 'text'], true)) {
                    $messageType = 'template';
                }
                if ($name === '' || $subject === '' || trim($body) === '') {
                    Response::fail(400, 'VALIDATION_ERROR', 'name, subject, and body are required');
                }
                $slugRaw = trim((string) ($req->body['slug'] ?? ''));
                $slug = $slugRaw !== ''
                    ? strtolower(preg_replace('/[^a-zA-Z0-9_-]+/', '_', $slugRaw) ?? '')
                    : strtolower(preg_replace('/[^a-zA-Z0-9]+/', '_', $name) ?? 'tpl') . '_' . substr(Db::uuid(), 0, 6);

                $id = Db::uuid();
                try {
                    Db::execute(
                        'INSERT INTO email_templates (id, slug, name, category, subject, body, message_type, is_system, is_active)
                         VALUES (?, ?, ?, ?, ?, ?, ?, 0, 1)',
                        [$id, $slug, $name, $category, $subject, $body, $messageType]
                    );
                } catch (Throwable $e) {
                    if (Db::isDuplicateError($e)) {
                        Response::fail(409, 'DUPLICATE_SLUG', 'A template with this slug already exists');
                    }
                    throw $e;
                }
                AuditService::record($req->user['id'], 'MAIL_TEMPLATE_CREATED', 'email_template', $id, ['slug' => $slug, 'name' => $name]);
                Response::ok(Db::queryOne('SELECT * FROM email_templates WHERE id = ?', [$id]), 201);
            }
        );

        $router->put(
            '/api/v1/admin/mail-templates/:id',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req) use ($ensureTemplatesTable): void {
                $ensureTemplatesTable();
                $id = $req->params['id'];
                $existing = Db::queryOne('SELECT * FROM email_templates WHERE id = ?', [$id]);
                if (!$existing) {
                    Response::fail(404, 'NOT_FOUND', 'Email template not found');
                }
                $name = trim((string) ($req->body['name'] ?? $existing['name']));
                $category = strtoupper(trim((string) ($req->body['category'] ?? $existing['category'])));
                $subject = trim((string) ($req->body['subject'] ?? $existing['subject']));
                $body = (string) ($req->body['body'] ?? $existing['body']);
                $messageType = (string) ($req->body['messageType'] ?? $existing['message_type']);
                if (!in_array($messageType, ['template', 'html', 'text'], true)) {
                    $messageType = (string) $existing['message_type'];
                }
                $isActive = array_key_exists('isActive', $req->body) ? (!empty($req->body['isActive']) ? 1 : 0) : (int) $existing['is_active'];

                Db::execute(
                    'UPDATE email_templates SET name = ?, category = ?, subject = ?, body = ?, message_type = ?, is_active = ? WHERE id = ?',
                    [$name, $category, $subject, $body, $messageType, $isActive, $id]
                );
                AuditService::record($req->user['id'], 'MAIL_TEMPLATE_UPDATED', 'email_template', $id, ['name' => $name]);
                Response::ok(Db::queryOne('SELECT * FROM email_templates WHERE id = ?', [$id]));
            }
        );

        $router->delete(
            '/api/v1/admin/mail-templates/:id',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req) use ($ensureTemplatesTable): void {
                $ensureTemplatesTable();
                $id = $req->params['id'];
                $existing = Db::queryOne('SELECT id, name FROM email_templates WHERE id = ?', [$id]);
                if (!$existing) {
                    Response::fail(404, 'NOT_FOUND', 'Email template not found');
                }
                Db::execute('DELETE FROM email_templates WHERE id = ?', [$id]);
                AuditService::record($req->user['id'], 'MAIL_TEMPLATE_DELETED', 'email_template', $id, ['name' => $existing['name']]);
                Response::ok(['deleted' => true, 'id' => $id]);
            }
        );

        // ───────────────────── ROLE-SCOPED SPECIAL SETTINGS & STUDENT-TEACHER ASSIGNMENTS ─────────────────────
        $ensureTsaTable = static function (): void {
            Db::pdo()->exec("
                CREATE TABLE IF NOT EXISTS teacher_student_assignments (
                  id CHAR(36) PRIMARY KEY,
                  teacher_profile_id CHAR(36) NOT NULL,
                  student_profile_id CHAR(36) NOT NULL,
                  assigned_by_user_id CHAR(36) NULL,
                  assignment_type ENUM('ADMIN_ASSIGNED','GUIDE_LINKED') NOT NULL DEFAULT 'ADMIN_ASSIGNED',
                  notes VARCHAR(255) NULL,
                  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
                  UNIQUE KEY uq_tsa_teacher_student (teacher_profile_id, student_profile_id),
                  INDEX idx_tsa_teacher (teacher_profile_id),
                  INDEX idx_tsa_student (student_profile_id)
                ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
            ");
        };

        // Strictly role-scoped Special Settings — each role ONLY receives its own settings
        $router->get(
            '/api/v1/special-settings/me',
            AuthMiddleware::requireAuth(),
            static function (Request $req) use ($ensureTsaTable): void {
                $settings = self::loadPlatformSettings();
                $enabled = ($settings['special_settings_enabled'] ?? 'true') !== 'false';
                $roles = $req->user['roles'] ?? [];
                $isSuper = in_array('SUPER_ADMIN', $roles, true);
                $isAdmin = in_array('ADMIN', $roles, true);
                $isTeacher = in_array('TEACHER', $roles, true);

                if ($isSuper) {
                    $ensureTsaTable();
                    $tsaCount = Db::queryOne('SELECT COUNT(*) AS total FROM teacher_student_assignments');
                    Response::ok([
                        'roleScope' => 'SUPER_ADMIN',
                        'specialSettingsEnabled' => $enabled,
                        'canRemoveSpecialSettings' => true,
                        'details' => [
                            'institutionName' => $settings['institution_name'],
                            'defaultBranchCode' => $settings['default_branch_code'],
                            'allowStudentRegistration' => $settings['allow_student_registration'] !== 'false',
                            'allowTeacherRegistration' => $settings['allow_teacher_registration'] !== 'false',
                            'requireTeacherAdminApproval' => $settings['require_teacher_admin_approval'] !== 'false',
                            'requireStudentCollegeId' => $settings['require_student_college_id'] !== 'false',
                            'maintenanceMode' => strtolower((string) ($settings['maintenance_mode'] ?? 'false')) === 'true',
                            'maintenanceMessage' => (string) ($settings['maintenance_message'] ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.'),
                            'maintenanceTitle' => (string) ($settings['maintenance_title'] ?? 'Scheduled Maintenance'),
                            'maintenanceEta' => (string) ($settings['maintenance_eta'] ?? ''),
                            'maintenanceAnimation' => (string) ($settings['maintenance_animation'] ?? 'orbit'),
                            'maintenanceMedia' => (string) ($settings['maintenance_media'] ?? ''),
                            'maintenanceMediaType' => (string) ($settings['maintenance_media_type'] ?? ''),
                            'maintenanceTitle' => (string) ($settings['maintenance_title'] ?? 'Scheduled Maintenance'),
                            'maintenanceEta' => (string) ($settings['maintenance_eta'] ?? ''),
                            'maintenanceAnimation' => (string) ($settings['maintenance_animation'] ?? 'orbit'),
                            'maintenanceMedia' => (string) ($settings['maintenance_media'] ?? ''),
                            'maintenanceMediaType' => (string) ($settings['maintenance_media_type'] ?? ''),
                            'assignedStudentLinksCount' => (int) ($tsaCount['total'] ?? 0),
                            'capabilities' => [
                                'Assign / Reassign Students to Specific Teachers',
                                'Remove or Restore Special Settings Module',
                                'Manage Global Platform Settings, SMTP & Email Templates',
                                'Super Admin Auto-Login & Password/ID Card Overrides',
                            ],
                        ],
                    ]);
                }

                if ($isAdmin) {
                    $ensureTsaTable();
                    $tsaCount = Db::queryOne('SELECT COUNT(*) AS total FROM teacher_student_assignments');
                    Response::ok([
                        'roleScope' => 'ADMIN',
                        'specialSettingsEnabled' => $enabled,
                        'canRemoveSpecialSettings' => false,
                        'details' => [
                            'institutionName' => $settings['institution_name'],
                            'defaultBranchCode' => $settings['default_branch_code'],
                            'maintenanceMode' => strtolower((string) ($settings['maintenance_mode'] ?? 'false')) === 'true',
                            'maintenanceMessage' => (string) ($settings['maintenance_message'] ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.'),
                            'assignedStudentLinksCount' => (int) ($tsaCount['total'] ?? 0),
                            'capabilities' => [
                                'Assign / Unassign Students to Specific Teachers',
                                'Approve Student Verifications & Teacher Applications',
                                'Manage Classes, Guide Teachers, Academics & Notices',
                            ],
                        ],
                    ]);
                }

                if ($isTeacher) {
                    $ensureTsaTable();
                    $tp = Db::queryOne(
                        'SELECT tp.id, tp.employee_code, tp.designation, tp.qualification, tp.is_guide_teacher,
                                d.code AS department_code, d.name AS department_name,
                                br.name AS branch_name, sec.code AS guide_section_code, sec.name AS guide_section_name
                         FROM teacher_profiles tp
                         JOIN departments d ON d.id = tp.department_id
                         LEFT JOIN branches br ON br.id = tp.branch_id
                         LEFT JOIN sections sec ON sec.id = tp.guide_section_id
                         WHERE tp.user_id = ? LIMIT 1',
                        [$req->user['id']]
                    );
                    $assignedCount = 0;
                    if ($tp) {
                        $c = Db::queryOne('SELECT COUNT(*) AS total FROM teacher_student_assignments WHERE teacher_profile_id = ?', [$tp['id']]);
                        $assignedCount = (int) ($c['total'] ?? 0);
                    }
                    Response::ok([
                        'roleScope' => 'TEACHER',
                        'specialSettingsEnabled' => $enabled,
                        'isGuideTeacher' => (bool) ($tp['is_guide_teacher'] ?? false),
                        'details' => [
                            'employeeCode' => $tp['employee_code'] ?? null,
                            'designation' => $tp['designation'] ?? 'Faculty',
                            'department' => $tp ? ($tp['department_code'] . ' — ' . $tp['department_name']) : null,
                            'branch' => $tp['branch_name'] ?? 'Mirpur-14',
                            'guideSection' => !empty($tp['guide_section_code']) ? ($tp['guide_section_code'] . ' — ' . $tp['guide_section_name']) : null,
                            'assignedStudentsCount' => $assignedCount,
                            'canSelfLinkStudents' => (bool) ($tp['is_guide_teacher'] ?? false),
                        ],
                    ]);
                }

                // Students NEVER receive Admin/SuperAdmin/Teacher special settings
                Response::ok([
                    'roleScope' => 'STUDENT',
                    'specialSettingsEnabled' => false,
                    'details' => null,
                ]);
            }
        );

        // Super Admin: Remove or Restore Special Settings module
        $router->put(
            '/api/v1/admin/special-settings/visibility',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireSuperAdmin(),
            static function (Request $req): void {
                $enabled = !empty($req->body['enabled']);
                Db::execute(
                    "INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                     VALUES ('special_settings_enabled', ?, ?)
                     ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)",
                    [$enabled ? 'true' : 'false', $req->user['id']]
                );
                Cache::deleteByPrefix('platform:');
                AuditService::record(
                    $req->user['id'],
                    $enabled ? 'SPECIAL_SETTINGS_RESTORED' : 'SPECIAL_SETTINGS_REMOVED',
                    'platform_settings',
                    null,
                    ['special_settings_enabled' => $enabled]
                );
                Response::ok(['specialSettingsEnabled' => $enabled]);
            }
        );

        // Admin & Super Admin: Activate or Deactivate Maintenance Mode (affects Website & Mobile App)
        $router->put(
            '/api/v1/admin/maintenance',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            static function (Request $req): void {
                $enabled = !empty($req->body['enabled']);
                $message = trim((string) ($req->body['message'] ?? ''));
                if ($message === '') {
                    $message = 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.';
                }
                $title = mb_substr(trim((string) ($req->body['title'] ?? '')), 0, 120) ?: 'Scheduled Maintenance';
                $eta = mb_substr(trim((string) ($req->body['eta'] ?? '')), 0, 120);
                $animation = (string) ($req->body['animation'] ?? 'orbit');
                if (!in_array($animation, ['orbit', 'pulse', 'wave', 'none'], true)) {
                    $animation = 'orbit';
                }
                foreach (['maintenance_title' => $title, 'maintenance_eta' => $eta, 'maintenance_animation' => $animation] as $k => $v) {
                    Db::execute(
                        "INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                         VALUES (?, ?, ?)
                         ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)",
                        [$k, $v, $req->user['id']]
                    );
                }
                Db::execute(
                    "INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                     VALUES ('maintenance_mode', ?, ?)
                     ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)",
                    [$enabled ? 'true' : 'false', $req->user['id']]
                );
                Db::execute(
                    "INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                     VALUES ('maintenance_message', ?, ?)
                     ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)",
                    [$message, $req->user['id']]
                );
                Cache::deleteByPrefix('platform:');
                AuditService::record(
                    $req->user['id'],
                    $enabled ? 'MAINTENANCE_MODE_ENABLED' : 'MAINTENANCE_MODE_DISABLED',
                    'platform_settings',
                    null,
                    ['maintenance_mode' => $enabled, 'maintenance_message' => $message]
                );
                Response::ok(['maintenanceMode' => $enabled, 'maintenanceMessage' => $message, 'maintenanceTitle' => $title, 'maintenanceEta' => $eta, 'maintenanceAnimation' => $animation]);
            }
        );

        // Admin & Super Admin: upload animation/image/video shown on the
        // maintenance screen (website + mobile read it from public settings).
        $router->post(
            '/api/v1/admin/maintenance/media',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            static function (Request $req): void {
                $file = $_FILES['media'] ?? null;
                if (!is_array($file) || ($file['error'] ?? UPLOAD_ERR_NO_FILE) !== UPLOAD_ERR_OK || empty($file['tmp_name'])) {
                    Response::fail(400, 'NO_FILE', 'Choose an image, GIF or video file first');
                }
                if ((int) $file['size'] > 10 * 1024 * 1024) {
                    Response::fail(400, 'FILE_TOO_LARGE', 'Maintenance media must be 10 MB or smaller');
                }
                $mime = (string) (mime_content_type((string) $file['tmp_name']) ?: '');
                $allowed = [
                    'image/png' => 'png', 'image/jpeg' => 'jpg', 'image/webp' => 'webp',
                    'image/gif' => 'gif', 'video/mp4' => 'mp4', 'video/webm' => 'webm',
                ];
                if (!isset($allowed[$mime]) || !\SaicCampus\Services\StorageService::verifyUploadedFileMagicBytes((string) $file['tmp_name'], $mime)) {
                    Response::fail(400, 'INVALID_FILE', 'Only PNG, JPG, WebP, GIF, MP4 or WebM files are allowed');
                }
                $dir = \SaicCampus\Core\Env::publicDir() . '/assets/maintenance';
                if (!is_dir($dir)) {
                    mkdir($dir, 0775, true);
                }
                $settings = self::loadPlatformSettings();
                $old = (string) ($settings['maintenance_media'] ?? '');
                $name = 'maint-' . bin2hex(random_bytes(8)) . '.' . $allowed[$mime];
                if (!move_uploaded_file((string) $file['tmp_name'], $dir . '/' . $name)) {
                    Response::fail(500, 'UPLOAD_FAILED', 'Could not save the maintenance media');
                }
                @chmod($dir . '/' . $name, 0644);
                $mediaPath = '/assets/maintenance/' . $name;
                $mediaType = str_starts_with($mime, 'video/') ? 'video' : 'image';
                foreach (['maintenance_media' => $mediaPath, 'maintenance_media_type' => $mediaType] as $k => $v) {
                    Db::execute(
                        "INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                         VALUES (?, ?, ?)
                         ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)",
                        [$k, $v, $req->user['id']]
                    );
                }
                if ($old !== '' && str_starts_with($old, '/assets/maintenance/')) {
                    @unlink(\SaicCampus\Core\Env::publicDir() . $old);
                }
                Cache::deleteByPrefix('platform:');
                AuditService::record($req->user['id'], 'MAINTENANCE_MEDIA_UPLOADED', 'platform_settings', null, ['media' => $mediaPath, 'type' => $mediaType]);
                Response::ok(['maintenanceMedia' => $mediaPath, 'maintenanceMediaType' => $mediaType], 201);
            }
        );

        $router->delete(
            '/api/v1/admin/maintenance/media',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            static function (Request $req): void {
                $settings = self::loadPlatformSettings();
                $old = (string) ($settings['maintenance_media'] ?? '');
                if ($old !== '' && str_starts_with($old, '/assets/maintenance/')) {
                    @unlink(\SaicCampus\Core\Env::publicDir() . $old);
                }
                foreach (['maintenance_media', 'maintenance_media_type'] as $k) {
                    Db::execute(
                        "INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
                         VALUES (?, '', ?)
                         ON DUPLICATE KEY UPDATE setting_value = '', updated_by_user_id = VALUES(updated_by_user_id)",
                        [$k, $req->user['id']]
                    );
                }
                Cache::deleteByPrefix('platform:');
                AuditService::record($req->user['id'], 'MAINTENANCE_MEDIA_REMOVED', 'platform_settings', null, []);
                Response::ok(['maintenanceMedia' => '', 'maintenanceMediaType' => '']);
            }
        );

        // Admin & Super Admin: List all Student-to-Teacher assignments
        $router->get(
            '/api/v1/admin/student-teacher-assignments',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            AuthMiddleware::requirePermissions('STUDENT_MANAGE'),
            static function (Request $req) use ($ensureTsaTable): void {
                $ensureTsaTable();
                $items = Db::query(
                    'SELECT tsa.id, tsa.teacher_profile_id, tsa.student_profile_id, tsa.assignment_type, tsa.notes, tsa.created_at,
                            sp.student_id_number, su.full_name AS student_name, su.email AS student_email,
                            sd.code AS student_department_code,
                            tp.employee_code AS teacher_code, tp.designation AS teacher_designation, tp.is_guide_teacher,
                            tu.full_name AS teacher_name, tu.email AS teacher_email,
                            au.full_name AS assigned_by_name
                     FROM teacher_student_assignments tsa
                     JOIN student_profiles sp ON sp.id = tsa.student_profile_id
                     JOIN users su ON su.id = sp.user_id
                     JOIN departments sd ON sd.id = sp.department_id
                     JOIN teacher_profiles tp ON tp.id = tsa.teacher_profile_id
                     JOIN users tu ON tu.id = tp.user_id
                     LEFT JOIN users au ON au.id = tsa.assigned_by_user_id
                     ORDER BY tsa.created_at DESC
                     LIMIT 250'
                );
                Response::ok(['items' => $items, 'total' => count($items)]);
            }
        );

        // Admin & Super Admin: Assign a Student to a specific Teacher
        $router->post(
            '/api/v1/admin/student-teacher-assignments',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            AuthMiddleware::requirePermissions('STUDENT_MANAGE'),
            static function (Request $req) use ($ensureTsaTable): void {
                $ensureTsaTable();
                $teacherProfileId = trim((string) ($req->body['teacherProfileId'] ?? ''));
                $studentProfileId = trim((string) ($req->body['studentProfileId'] ?? ''));
                $studentIdNumber = trim((string) ($req->body['studentIdNumber'] ?? ''));
                $notes = !empty($req->body['notes']) ? mb_substr(trim((string) $req->body['notes']), 0, 255) : null;

                if (!Validator::isUuid($teacherProfileId)) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Valid teacherProfileId is required');
                }
                $tp = Db::queryOne('SELECT id FROM teacher_profiles WHERE id = ?', [$teacherProfileId]);
                if (!$tp) {
                    Response::fail(404, 'NOT_FOUND', 'Teacher profile not found');
                }

                if ($studentProfileId === '' && $studentIdNumber !== '') {
                    $spByRoll = Db::queryOne(
                        'SELECT id FROM student_profiles WHERE student_id_number = ? OR verified_student_id_number = ? LIMIT 1',
                        [$studentIdNumber, $studentIdNumber]
                    );
                    if ($spByRoll) {
                        $studentProfileId = (string) $spByRoll['id'];
                    }
                }
                if (!Validator::isUuid($studentProfileId)) {
                    Response::fail(404, 'NOT_FOUND', 'Student not found. Select a student or enter a valid Student ID.');
                }

                $id = Db::uuid();
                Db::execute(
                    "INSERT INTO teacher_student_assignments (id, teacher_profile_id, student_profile_id, assigned_by_user_id, assignment_type, notes)
                     VALUES (?, ?, ?, ?, 'ADMIN_ASSIGNED', ?)
                     ON DUPLICATE KEY UPDATE notes = VALUES(notes), assigned_by_user_id = VALUES(assigned_by_user_id)",
                    [$id, $teacherProfileId, $studentProfileId, $req->user['id'], $notes]
                );
                AuditService::record($req->user['id'], 'STUDENT_ASSIGNED_TO_TEACHER', 'teacher_student_assignment', $id, [
                    'teacherProfileId' => $teacherProfileId,
                    'studentProfileId' => $studentProfileId,
                ]);
                Response::ok(['assigned' => true, 'teacherProfileId' => $teacherProfileId, 'studentProfileId' => $studentProfileId], 201);
            }
        );

        // Admin & Super Admin: Remove Student-to-Teacher assignment
        $router->delete(
            '/api/v1/admin/student-teacher-assignments/:id',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            AuthMiddleware::requirePermissions('STUDENT_MANAGE'),
            static function (Request $req) use ($ensureTsaTable): void {
                $ensureTsaTable();
                $id = $req->params['id'];
                Db::execute('DELETE FROM teacher_student_assignments WHERE id = ?', [$id]);
                AuditService::record($req->user['id'], 'STUDENT_UNASSIGNED_FROM_TEACHER', 'teacher_student_assignment', $id);
                Response::ok(['deleted' => true, 'id' => $id]);
            }
        );

        // Teacher: View students assigned to me
        $router->get(
            '/api/v1/teachers/me/assigned-students',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireTeacherOrAdmin(),
            static function (Request $req) use ($ensureTsaTable): void {
                $ensureTsaTable();
                $tp = Db::queryOne('SELECT id, is_guide_teacher FROM teacher_profiles WHERE user_id = ? LIMIT 1', [$req->user['id']]);
                if (!$tp) {
                    Response::ok(['items' => [], 'isGuideTeacher' => false]);
                }
                $items = Db::query(
                    'SELECT tsa.id, tsa.assignment_type, tsa.notes, tsa.created_at,
                            sp.id AS student_profile_id, sp.student_id_number, sp.verified_student_id_number,
                            u.id AS user_id, u.full_name, u.email, u.phone, u.account_status,
                            d.code AS department_code, b.code AS batch_code, sec.code AS section_code
                     FROM teacher_student_assignments tsa
                     JOIN student_profiles sp ON sp.id = tsa.student_profile_id
                     JOIN users u ON u.id = sp.user_id
                     JOIN departments d ON d.id = sp.department_id
                     JOIN batches b ON b.id = sp.batch_id
                     JOIN sections sec ON sec.id = sp.section_id
                     WHERE tsa.teacher_profile_id = ?
                     ORDER BY tsa.created_at DESC',
                    [$tp['id']]
                );
                Response::ok(['items' => $items, 'total' => count($items), 'isGuideTeacher' => (bool) $tp['is_guide_teacher']]);
            }
        );

        // Guide Teacher: Self-Link / Assign a Student by Student ID under themselves
        $router->post(
            '/api/v1/teachers/me/assigned-students/link',
            AuthMiddleware::requireAuth(),
            static function (Request $req) use ($ensureTsaTable): void {
                $ensureTsaTable();
                $roles = $req->user['roles'] ?? [];
                $isGuide = in_array('TEACHER', $roles, true)
                    && ($req->user['accountStatus'] ?? '') === 'VERIFIED'
                    && !empty($req->user['isGuideTeacher']);
                if (!$isGuide) {
                    Response::fail(403, 'FORBIDDEN', 'Only verified Guide Teachers can self-link students by Student ID');
                }
                $tp = Db::queryOne('SELECT id FROM teacher_profiles WHERE user_id = ? LIMIT 1', [$req->user['id']]);
                if (!$tp) {
                    Response::fail(404, 'NOT_FOUND', 'Teacher profile not found');
                }
                $studentIdNumber = trim((string) ($req->body['studentIdNumber'] ?? ''));
                $notes = !empty($req->body['notes']) ? mb_substr(trim((string) $req->body['notes']), 0, 255) : null;
                if (strlen($studentIdNumber) < 2) {
                    Response::fail(400, 'VALIDATION_ERROR', 'Valid Student ID / Roll number is required');
                }
                $sp = Db::queryOne(
                    'SELECT sp.id, sp.student_id_number, u.full_name
                     FROM student_profiles sp
                     JOIN users u ON u.id = sp.user_id
                     WHERE sp.student_id_number = ? OR sp.verified_student_id_number = ?
                     LIMIT 1',
                    [$studentIdNumber, $studentIdNumber]
                );
                if (!$sp) {
                    Response::fail(404, 'NOT_FOUND', "No registered student found with Student ID '{$studentIdNumber}'");
                }
                $id = Db::uuid();
                Db::execute(
                    "INSERT INTO teacher_student_assignments (id, teacher_profile_id, student_profile_id, assigned_by_user_id, assignment_type, notes)
                     VALUES (?, ?, ?, ?, 'GUIDE_LINKED', ?)
                     ON DUPLICATE KEY UPDATE notes = VALUES(notes)",
                    [$id, $tp['id'], $sp['id'], $req->user['id'], $notes]
                );
                AuditService::record($req->user['id'], 'GUIDE_TEACHER_LINKED_STUDENT', 'teacher_student_assignment', $id, [
                    'studentIdNumber' => $sp['student_id_number'],
                    'studentName' => $sp['full_name'],
                ]);
                Response::ok([
                    'linked' => true,
                    'studentIdNumber' => $sp['student_id_number'],
                    'studentName' => $sp['full_name'],
                ], 201);
            }
        );

        // Guide Teacher: Unlink a student from themselves
        $router->delete(
            '/api/v1/teachers/me/assigned-students/:id',
            AuthMiddleware::requireAuth(),
            static function (Request $req) use ($ensureTsaTable): void {
                $ensureTsaTable();
                $roles = $req->user['roles'] ?? [];
                $isGuide = in_array('TEACHER', $roles, true)
                    && ($req->user['accountStatus'] ?? '') === 'VERIFIED'
                    && !empty($req->user['isGuideTeacher']);
                if (!$isGuide) {
                    Response::fail(403, 'FORBIDDEN', 'Only verified Guide Teachers can unlink students');
                }
                $tp = Db::queryOne('SELECT id FROM teacher_profiles WHERE user_id = ? LIMIT 1', [$req->user['id']]);
                if (!$tp) {
                    Response::fail(404, 'NOT_FOUND', 'Teacher profile not found');
                }
                Db::execute(
                    'DELETE FROM teacher_student_assignments WHERE id = ? AND teacher_profile_id = ?',
                    [$req->params['id'], $tp['id']]
                );
                AuditService::record($req->user['id'], 'GUIDE_TEACHER_UNLINKED_STUDENT', 'teacher_student_assignment', $req->params['id']);
                Response::ok(['unlinked' => true, 'id' => $req->params['id']]);
            }
        );
    }
}
