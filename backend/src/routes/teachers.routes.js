import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { z } from 'zod';
import { query, queryOne, withTransaction } from '../config/db.js';
import { invalidateUserAuthCache, requireAuth, requirePermissions } from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
import { sendEmail } from '../services/smtp.service.js';

export const teachersRouter = Router();

teachersRouter.get(
  '/admin/teachers',
  requireAuth,
  requirePermissions('TEACHER_MANAGE'),
  asyncHandler(async (_req, res) => {
    const items = await query(
      `SELECT tp.*, u.full_name, u.email, u.phone, u.account_status,
              d.code AS department_code, d.name AS department_name
       FROM teacher_profiles tp
       JOIN users u ON u.id = tp.user_id
       JOIN departments d ON d.id = tp.department_id
       ORDER BY u.full_name ASC`,
    );
    return ok(res, { items, total: items.length });
  }),
);

teachersRouter.post(
  '/admin/teachers',
  requireAuth,
  requirePermissions('TEACHER_MANAGE'),
  asyncHandler(async (req, res) => {
    const schema = z.object({
      fullName: z.string().min(2),
      email: z.string().email(),
      phone: z.string().optional(),
      password: z.string().min(8),
      departmentId: z.string().uuid(),
      employeeCode: z.string().optional(),
      designation: z.string().default('Lecturer'),
      qualification: z.string().optional(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Invalid teacher payload', parsed.error.flatten().fieldErrors);
    }

    const d = parsed.data;
    const email = d.email.trim().toLowerCase();
    const exists = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (exists) return fail(res, 409, 'EMAIL_EXISTS', 'A user with this email already exists');

    const passwordHash = await bcrypt.hash(d.password, 10);
    const created = await withTransaction(async (tx) => {
      const userId = randomUUID();
      const teacherId = randomUUID();
      await tx.query(
        `INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
         VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)`,
        [userId, email, d.phone?.trim() || null, d.fullName.trim(), passwordHash],
      );
      const role = await tx.queryOne('SELECT id FROM roles WHERE code = ?', ['TEACHER']);
      if (role) {
        await tx.query('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [userId, role.id]);
      }
      await tx.query(
        `INSERT INTO teacher_profiles (id, user_id, department_id, employee_code, designation, qualification)
         VALUES (?, ?, ?, ?, ?, ?)`,
        [teacherId, userId, d.departmentId, d.employeeCode?.trim() || null, d.designation, d.qualification?.trim() || null],
      );
      return { userId, teacherId };
    });

    await recordAudit({
      actorUserId: req.user.id,
      action: 'TEACHER_PROVISIONED',
      entityType: 'teacher_profile',
      entityId: created.teacherId,
      metadata: { email },
    });

    void sendEmail({
      to: email,
      subject: 'Welcome to SAIC CAMPUS — Faculty Account Ready',
      body: `Hello ${d.fullName},\n\nYour SAIC CAMPUS faculty account has been created.\nEmail: ${email}\nDesignation: ${d.designation}\n\nPlease sign in via the SAIC CAMPUS Mobile App or Portal and change your password.`,
    }).catch(() => {});

    return ok(res, created, 201);
  }),
);

teachersRouter.put(
  '/admin/teachers/:id/assignments',
  requireAuth,
  requirePermissions('TEACHER_MANAGE'),
  asyncHandler(async (req, res) => {
    const { id } = req.params;
    const offeringIds = Array.isArray(req.body?.subjectOfferingIds) ? req.body.subjectOfferingIds : [];
    await withTransaction(async (tx) => {
      await tx.query('DELETE FROM teacher_assignments WHERE teacher_profile_id = ?', [id]);
      if (offeringIds.length > 0) {
        for (const offeringId of offeringIds) {
          await tx.query(
            'INSERT IGNORE INTO teacher_assignments (id, teacher_profile_id, subject_offering_id) VALUES (?, ?, ?)',
            [randomUUID(), id, offeringId],
          );
        }
      }
    });
    return ok(res, { teacherProfileId: id, assignedCount: offeringIds.length });
  }),
);

teachersRouter.put(
  '/admin/teachers/:id/permissions',
  requireAuth,
  requirePermissions('TEACHER_MANAGE'),
  asyncHandler(async (req, res) => {
    const { id } = req.params;
    const tp = await queryOne('SELECT user_id FROM teacher_profiles WHERE id = ?', [id]);
    if (!tp) return fail(res, 404, 'NOT_FOUND', 'Teacher profile not found');

    const codes = Array.isArray(req.body?.permissions) ? req.body.permissions : [];
    await withTransaction(async (tx) => {
      await tx.query('DELETE FROM user_permissions WHERE user_id = ?', [tp.user_id]);
      for (const code of codes) {
        const perm = await tx.queryOne('SELECT id FROM permissions WHERE code = ?', [code]);
        if (perm) {
          await tx.query('INSERT IGNORE INTO user_permissions (user_id, permission_id) VALUES (?, ?)', [
            tp.user_id,
            perm.id,
          ]);
        }
      }
    });
    invalidateUserAuthCache(tp.user_id);
    return ok(res, { teacherProfileId: id, permissions: codes });
  }),
);

teachersRouter.get(
  '/teachers/me/assignments',
  requireAuth,
  asyncHandler(async (req, res) => {
    const tp = await queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [req.user.id]);
    if (!tp) return ok(res, { items: [] });
    const items = await query(
      `SELECT ta.id, o.id AS subject_offering_id, s.code AS subject_code, s.name AS subject_name,
              sec.id AS section_id, sec.code AS section_code, sec.name AS section_name, t.name AS term_name
       FROM teacher_assignments ta
       JOIN subject_offerings o ON o.id = ta.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       JOIN sections sec ON sec.id = o.section_id
       JOIN academic_terms t ON t.id = o.term_id
       WHERE ta.teacher_profile_id = ?`,
      [tp.id],
    );
    return ok(res, { items });
  }),
);

teachersRouter.get(
  '/teachers/me/classes/:sectionId',
  requireAuth,
  asyncHandler(async (req, res) => {
    const students = await query(
      `SELECT sp.id AS student_profile_id, sp.student_id_number, sp.verified_student_id_number, u.full_name, u.email
       FROM student_profiles sp
       JOIN users u ON u.id = sp.user_id
       WHERE sp.section_id = ? AND u.account_status = 'VERIFIED'
       ORDER BY sp.student_id_number ASC`,
      [req.params.sectionId],
    );
    return ok(res, { sectionId: req.params.sectionId, students });
  }),
);
