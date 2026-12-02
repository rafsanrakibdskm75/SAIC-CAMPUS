import { Router } from 'express';
import { z } from 'zod';
import { query, queryOne } from '../config/db.js';
import { requireAuth, requirePermissions } from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
import { getSmtpStatus, sendEmail, verifySmtpConnection } from '../services/smtp.service.js';

export const adminRouter = Router();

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
  requirePermissions('SMTP_MANAGE'),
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
  requirePermissions('SMTP_MANAGE'),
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
  requirePermissions('SMTP_MANAGE'),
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
