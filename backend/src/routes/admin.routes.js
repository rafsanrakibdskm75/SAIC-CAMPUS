import { Router } from 'express';
import { z } from 'zod';
import { query, queryOne } from '../config/db.js';
import { requireAuth, requirePermissions, requireSuperAdmin } from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
import { cache } from '../services/cache.service.js';
import { getSmtpStatus, sendEmail, verifySmtpConnection } from '../services/smtp.service.js';

export const adminRouter = Router();

const DEFAULT_SETTINGS = {
  institution_name: 'Saic Institute of Management and Technology (SIMT)',
  default_branch_code: 'MIRPUR-14',
  allow_student_registration: 'true',
  allow_teacher_registration: 'true',
  require_teacher_admin_approval: 'true',
  require_student_college_id: 'true',
};

export async function loadPlatformSettings() {
  const cached = cache.get('platform:settings');
  if (cached) return cached;
  const rows = await query('SELECT setting_key, setting_value FROM platform_settings').catch(() => []);
  const map = { ...DEFAULT_SETTINGS };
  for (const r of rows) {
    map[r.setting_key] = r.setting_value;
  }
  cache.set('platform:settings', map, 30_000);
  return map;
}

adminRouter.get(
  '/settings/public',
  asyncHandler(async (_req, res) => {
    const s = await loadPlatformSettings();
    return ok(res, {
      institutionName: s.institution_name,
      defaultBranchCode: s.default_branch_code,
      allowStudentRegistration: s.allow_student_registration !== 'false',
      allowTeacherRegistration: s.allow_teacher_registration !== 'false',
      requireTeacherAdminApproval: s.require_teacher_admin_approval !== 'false',
      requireStudentCollegeId: s.require_student_college_id !== 'false',
    });
  }),
);

adminRouter.get(
  '/admin/settings',
  requireAuth,
  requireSuperAdmin,
  asyncHandler(async (_req, res) => {
    const settings = await loadPlatformSettings();
    return ok(res, { settings });
  }),
);

adminRouter.put(
  '/admin/settings',
  requireAuth,
  requireSuperAdmin,
  asyncHandler(async (req, res) => {
    const body = req.body?.settings || req.body || {};
    const allowedKeys = Object.keys(DEFAULT_SETTINGS);
    const updatedKeys = [];
    for (const key of allowedKeys) {
      if (body[key] !== undefined && body[key] !== null) {
        const val = String(body[key]).trim();
        await query(
          `INSERT INTO platform_settings (setting_key, setting_value, updated_by_user_id)
           VALUES (?, ?, ?)
           ON DUPLICATE KEY UPDATE setting_value = VALUES(setting_value), updated_by_user_id = VALUES(updated_by_user_id)`,
          [key, val, req.user.id],
        );
        updatedKeys.push(key);
      }
    }
    cache.deleteByPrefix('platform:');
    await recordAudit({
      actorUserId: req.user.id,
      action: 'PLATFORM_SETTINGS_UPDATED',
      entityType: 'platform_settings',
      metadata: { updatedKeys },
    });
    return ok(res, { settings: await loadPlatformSettings(), updatedKeys });
  }),
);

adminRouter.get(
  '/admin/search',
  requireAuth,
  requirePermissions('STUDENT_MANAGE'),
  asyncHandler(async (req, res) => {
    const raw = String(req.query.q || '').trim();
    if (raw.length < 1) {
      return ok(res, { students: [], preRegistered: [], teachers: [] });
    }
    const like = `%${raw}%`;
    const [students, preRegistered, teachers] = await Promise.all([
      query(
        `SELECT sp.id, sp.student_id_number, sp.verified_student_id_number,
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
         LIMIT 25`,
        [raw, raw, like, like, like, like, raw],
      ),
      query(
        `SELECT prs.id, prs.student_id_number, prs.full_name, prs.phone, prs.claimed_by_user_id,
                d.code AS department_code, b.code AS batch_code, s.code AS section_code,
                br.name AS branch_name
         FROM pre_registered_students prs
         JOIN departments d ON d.id = prs.department_id
         JOIN batches b ON b.id = prs.batch_id
         JOIN sections s ON s.id = prs.section_id
         LEFT JOIN branches br ON br.id = prs.branch_id
         WHERE prs.student_id_number = ? OR prs.student_id_number LIKE ? OR prs.full_name LIKE ? OR prs.phone LIKE ?
         ORDER BY (prs.student_id_number = ?) DESC, prs.full_name ASC
         LIMIT 25`,
        [raw, like, like, like, raw],
      ),
      query(
        `SELECT tp.id, tp.employee_code, tp.designation, tp.is_guide_teacher,
                u.full_name, u.email, u.phone, u.account_status,
                d.code AS department_code, br.name AS branch_name
         FROM teacher_profiles tp
         JOIN users u ON u.id = tp.user_id
         JOIN departments d ON d.id = tp.department_id
         LEFT JOIN branches br ON br.id = tp.branch_id
         WHERE tp.employee_code = ? OR tp.employee_code LIKE ? OR u.full_name LIKE ? OR u.email LIKE ? OR u.phone LIKE ?
         ORDER BY (tp.employee_code = ?) DESC, u.full_name ASC
         LIMIT 25`,
        [raw, like, like, like, like, raw],
      ),
    ]);

    return ok(res, { query: raw, students, preRegistered, teachers });
  }),
);

adminRouter.get(
  '/admin/dashboard',
  requireAuth,
  requirePermissions('AUDIT_READ'),
  asyncHandler(async (_req, res) => {
    const [students, pendingVerifs, teachers, departments, notices, recentAudit, recentNotices] =
      await Promise.all([
        queryOne('SELECT COUNT(*) AS total FROM student_profiles'),
        queryOne("SELECT COUNT(*) AS total FROM verification_requests WHERE status IN ('PENDING_VERIFICATION','UNDER_REVIEW')"),
        queryOne('SELECT COUNT(*) AS total FROM teacher_profiles WHERE is_active = 1'),
        queryOne('SELECT COUNT(*) AS total FROM departments WHERE is_active = 1'),
        queryOne("SELECT COUNT(*) AS total FROM notices WHERE status = 'PUBLISHED'"),
        query(
          `SELECT al.id, al.action, al.entity_type, al.entity_id, al.created_at, u.full_name AS actor_name
           FROM audit_logs al LEFT JOIN users u ON u.id = al.actor_user_id
           ORDER BY al.created_at DESC LIMIT 10`,
        ),
        query('SELECT id, title, priority, status, created_at FROM notices ORDER BY created_at DESC LIMIT 6'),
      ]);

    return ok(res, {
      kpis: {
        students: Number(students?.total || 0),
        pendingVerifications: Number(pendingVerifs?.total || 0),
        teachers: Number(teachers?.total || 0),
        departments: Number(departments?.total || 0),
        publishedNotices: Number(notices?.total || 0),
      },
      recentAudit,
      recentNotices,
    });
  }),
);

adminRouter.get(
  '/admin/audit-logs',
  requireAuth,
  requirePermissions('AUDIT_READ'),
  asyncHandler(async (req, res) => {
    const limit = Math.min(Number(req.query.limit || 50), 200);
    const items = await query(
      `SELECT al.*, u.full_name AS actor_name, u.email AS actor_email
       FROM audit_logs al LEFT JOIN users u ON u.id = al.actor_user_id
       ORDER BY al.created_at DESC LIMIT ?`,
      [limit],
    );
    return ok(res, { items });
  }),
);

adminRouter.get(
  '/admin/smtp/status',
  requireAuth,
  requireSuperAdmin,
  asyncHandler(async (_req, res) => {
    const status = getSmtpStatus();
    const check = await verifySmtpConnection();
    return ok(res, { ...status, connectionOk: check.ok, connectionMessage: check.message });
  }),
);

const emailListSchema = z
  .string()
  .trim()
  .min(3)
  .refine(
    (val) =>
      val
        .split(',')
        .map((e) => e.trim())
        .filter(Boolean)
        .every((e) => z.string().email().safeParse(e).success),
    'Must be one or more valid comma-separated email addresses',
  );

adminRouter.post(
  '/admin/smtp/test',
  requireAuth,
  requireSuperAdmin,
  asyncHandler(async (req, res) => {
    const parsed = z
      .object({
        to: emailListSchema,
        subject: z.string().trim().max(200).optional(),
        body: z.string().max(20000).optional(),
        messageType: z.enum(['template', 'html', 'text']).default('template'),
        fromName: z.string().trim().max(100).optional(),
        replyTo: z.string().email().optional().or(z.literal('')),
        cc: emailListSchema.optional().or(z.literal('')),
      })
      .safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Invalid email parameters', parsed.error.flatten().fieldErrors);
    }
    const d = parsed.data;
    const result = await sendEmail({
      to: d.to,
      cc: d.cc || undefined,
      replyTo: d.replyTo || undefined,
      fromName: d.fromName || undefined,
      messageType: d.messageType,
      subject: d.subject || 'SAIC CAMPUS — SMTP Test Email',
      body:
        d.body ||
        `This is a live SMTP verification email from SAIC CAMPUS Admin Portal.\n\nTimestamp (UTC): ${new Date().toISOString()}`,
    });
    return ok(res, result);
  }),
);

adminRouter.post(
  '/admin/smtp/send',
  requireAuth,
  requireSuperAdmin,
  asyncHandler(async (req, res) => {
    const parsed = z
      .object({
        to: emailListSchema,
        cc: emailListSchema.optional().or(z.literal('')),
        bcc: emailListSchema.optional().or(z.literal('')),
        replyTo: z.string().email().optional().or(z.literal('')),
        fromName: z.string().trim().max(100).optional(),
        messageType: z.enum(['template', 'html', 'text']).default('template'),
        subject: z.string().trim().min(1).max(200),
        body: z.string().min(1).max(50000),
      })
      .safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Invalid custom email payload', parsed.error.flatten().fieldErrors);
    }

    const d = parsed.data;
    const result = await sendEmail({
      to: d.to,
      cc: d.cc || undefined,
      bcc: d.bcc || undefined,
      replyTo: d.replyTo || undefined,
      fromName: d.fromName || undefined,
      messageType: d.messageType,
      subject: d.subject,
      body: d.body,
    });

    await recordAudit({
      actorUserId: req.user.id,
      action: 'SMTP_CUSTOM_EMAIL_SENT',
      entityType: 'smtp',
      metadata: { to: d.to, subject: d.subject, messageType: d.messageType, sent: result.sent },
    });

    return ok(res, result);
  }),
);
