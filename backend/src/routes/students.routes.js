import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { z } from 'zod';
import { query, queryOne, withTransaction } from '../config/db.js';
import {
  invalidateUserAuthCache,
  requireAuth,
  requirePermissions,
  requireStudentProvisionAccess,
  requireVerifiedStudent,
} from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
import { sendAccountDecisionEmail } from '../services/mail-templates.service.js';
import { sendEmail } from '../services/smtp.service.js';
import {
  createSignedDownloadUrl,
  createUploadMiddleware,
  toStorageKey,
} from '../services/storage.service.js';

export const studentsRouter = Router();
const uploadCollegeId = createUploadMiddleware({ folder: 'college-ids', maxBytes: 5 * 1024 * 1024 });

// Student verification status & resubmit
studentsRouter.get(
  '/verification/status',
  requireAuth,
  asyncHandler(async (req, res) => {
    const profile = await queryOne('SELECT * FROM student_profiles WHERE user_id = ?', [req.user.id]);
    if (!profile) return fail(res, 404, 'NOT_FOUND', 'Student profile not found');
    const latest = await queryOne(
      'SELECT * FROM verification_requests WHERE student_profile_id = ? ORDER BY created_at DESC LIMIT 1',
      [profile.id],
    );
    return ok(res, {
      accountStatus: req.user.accountStatus,
      studentIdNumber: profile.student_id_number,
      verifiedStudentIdNumber: profile.verified_student_id_number,
      latestRequest: latest
        ? {
            ...latest,
            collegeIdDownloadUrl: createSignedDownloadUrl(latest.college_id_storage_key),
          }
        : null,
    });
  }),
);

studentsRouter.post(
  '/verification/resubmit',
  requireAuth,
  uploadCollegeId.single('collegeIdImage'),
  asyncHandler(async (req, res) => {
    const profile = await queryOne('SELECT * FROM student_profiles WHERE user_id = ?', [req.user.id]);
    if (!profile) return fail(res, 404, 'NOT_FOUND', 'Student profile not found');

    const newStudentId = String(req.body?.studentIdNumber || profile.student_id_number).trim();
    const storageKey = req.file ? toStorageKey(req.file.path) : null;
    const prev = await queryOne(
      'SELECT college_id_storage_key FROM verification_requests WHERE student_profile_id = ? ORDER BY created_at DESC LIMIT 1',
      [profile.id],
    );
    const finalKey = storageKey || prev?.college_id_storage_key;
    if (!finalKey) return fail(res, 400, 'MISSING_COLLEGE_ID', 'College ID image is required');

    const reqId = randomUUID();
    await withTransaction(async (tx) => {
      await tx.query('UPDATE student_profiles SET student_id_number = ? WHERE id = ?', [newStudentId, profile.id]);
      await tx.query("UPDATE users SET account_status = 'PENDING_VERIFICATION' WHERE id = ?", [req.user.id]);
      await tx.query(
        `INSERT INTO verification_requests (id, student_profile_id, submitted_student_id, college_id_storage_key, status)
         VALUES (?, ?, ?, ?, 'PENDING_VERIFICATION')`,
        [reqId, profile.id, newStudentId, finalKey],
      );
    });
    invalidateUserAuthCache(req.user.id);
    return ok(res, { verificationRequestId: reqId, status: 'PENDING_VERIFICATION' }, 201);
  }),
);

// Admin verification queue
studentsRouter.get(
  '/admin/verifications',
  requireAuth,
  requirePermissions('STUDENT_VERIFY'),
  asyncHandler(async (req, res) => {
    const status = req.query.status ? String(req.query.status) : null;
    const rows = await query(
      `SELECT vr.*, sp.student_id_number, u.full_name, u.email, u.phone,
              d.code AS department_code, d.name AS department_name, b.code AS batch_code, s.code AS section_code
       FROM verification_requests vr
       JOIN student_profiles sp ON sp.id = vr.student_profile_id
       JOIN users u ON u.id = sp.user_id
       JOIN departments d ON d.id = sp.department_id
       JOIN batches b ON b.id = sp.batch_id
       JOIN sections s ON s.id = sp.section_id
       ${status ? 'WHERE vr.status = ?' : ''}
       ORDER BY vr.created_at DESC
       LIMIT 100`,
      status ? [status] : [],
    );

    const items = rows.map((r) => ({
      ...r,
      collegeIdDownloadUrl: createSignedDownloadUrl(r.college_id_storage_key),
    }));
    return ok(res, { items, total: items.length });
  }),
);

studentsRouter.post(
  '/admin/verifications/:id/:action',
  requireAuth,
  requirePermissions('STUDENT_VERIFY'),
  asyncHandler(async (req, res) => {
    const { id, action } = req.params;
    const notes = req.body?.notes ? String(req.body.notes).trim() : null;
    const vr = await queryOne(
      `SELECT vr.*, sp.user_id, u.email, u.full_name
       FROM verification_requests vr
       JOIN student_profiles sp ON sp.id = vr.student_profile_id
       JOIN users u ON u.id = sp.user_id
       WHERE vr.id = ?`,
      [id],
    );
    if (!vr) return fail(res, 404, 'NOT_FOUND', 'Verification request not found');

    let nextStatus = null;
    if (action === 'under-review') nextStatus = 'UNDER_REVIEW';
    else if (action === 'approve') nextStatus = 'VERIFIED';
    else if (action === 'reject') nextStatus = 'REJECTED';
    else return fail(res, 400, 'INVALID_ACTION', 'Action must be under-review, approve, or reject');

    await withTransaction(async (tx) => {
      await tx.query(
        'UPDATE verification_requests SET status = ?, reviewer_user_id = ?, review_notes = ?, reviewed_at = NOW(3) WHERE id = ?',
        [nextStatus, req.user.id, notes, id],
      );
      await tx.query('UPDATE users SET account_status = ? WHERE id = ?', [nextStatus, vr.user_id]);
      if (nextStatus === 'VERIFIED') {
        await tx.query('UPDATE student_profiles SET verified_student_id_number = ? WHERE id = ?', [
          vr.submitted_student_id,
          vr.student_profile_id,
        ]);
      }
    });

    invalidateUserAuthCache(vr.user_id);
    await recordAudit({
      actorUserId: req.user.id,
      action: `STUDENT_VERIFICATION_${nextStatus}`,
      entityType: 'verification_request',
      entityId: id,
      metadata: { notes },
    });

    if (nextStatus === 'VERIFIED' || nextStatus === 'REJECTED') {
      void sendAccountDecisionEmail({
        to: vr.email,
        fullName: vr.full_name,
        roleLabel: 'Student',
        uniqueId: vr.submitted_student_id,
        approved: nextStatus === 'VERIFIED',
        notes: notes || '',
      }).catch(() => {});
    }

    return ok(res, { id, status: nextStatus });
  }),
);

// Admin Students Directory
studentsRouter.get(
  '/admin/students',
  requireAuth,
  requirePermissions('STUDENT_MANAGE'),
  asyncHandler(async (req, res) => {
    const search = req.query.search ? `%${String(req.query.search).trim()}%` : null;
    const limit = Math.min(Number(req.query.limit || 50), 200);
    const params = [];
    let whereSql = 'WHERE 1=1';
    if (search) {
      whereSql += ' AND (u.full_name LIKE ? OR u.email LIKE ? OR sp.student_id_number LIKE ?)';
      params.push(search, search, search);
    }
    if (req.query.departmentId) {
      whereSql += ' AND sp.department_id = ?';
      params.push(String(req.query.departmentId));
    }

    const [items, countRow] = await Promise.all([
      query(
        `SELECT sp.id, sp.student_id_number, sp.verified_student_id_number, sp.program_id, sp.department_id,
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
         ${whereSql}
         ORDER BY sp.created_at DESC
         LIMIT ?`,
        [...params, limit],
      ),
      queryOne(`SELECT COUNT(*) AS total FROM student_profiles sp JOIN users u ON u.id = sp.user_id ${whereSql}`, params),
    ]);

    return ok(res, { items, total: Number(countRow?.total || 0) });
  }),
);

studentsRouter.patch(
  '/admin/students/:profileId/enrollment',
  requireAuth,
  requirePermissions('STUDENT_MANAGE'),
  asyncHandler(async (req, res) => {
    const { profileId } = req.params;
    const { programId, departmentId, sessionId, batchId, sectionId } = req.body || {};
    await query(
      `UPDATE student_profiles
       SET program_id = COALESCE(?, program_id),
           department_id = COALESCE(?, department_id),
           session_id = COALESCE(?, session_id),
           batch_id = COALESCE(?, batch_id),
           section_id = COALESCE(?, section_id)
       WHERE id = ?`,
      [programId || null, departmentId || null, sessionId || null, batchId || null, sectionId || null, profileId],
    );
    await recordAudit({
      actorUserId: req.user.id,
      action: 'STUDENT_ENROLLMENT_UPDATED',
      entityType: 'student_profile',
      entityId: profileId,
    });
    const updated = await queryOne('SELECT * FROM student_profiles WHERE id = ?', [profileId]);
    return ok(res, updated);
  }),
);

// ───────────────────── PRE-REGISTERED STUDENTS & ACCOUNT CREATION (ADMIN + GUIDE TEACHER) ─────────────────────
const preRegisterSchema = z.object({
  studentIdNumber: z.string().trim().min(2).max(64),
  fullName: z.string().trim().min(2).max(160),
  phone: z.string().trim().optional().nullable(),
  guardianPhone: z.string().trim().optional().nullable(),
  programId: z.string().uuid(),
  departmentId: z.string().uuid(),
  sessionId: z.string().uuid(),
  batchId: z.string().uuid(),
  sectionId: z.string().uuid(),
  branchId: z.string().uuid().optional().nullable().or(z.literal('')),
  termId: z.string().uuid().optional().nullable().or(z.literal('')),
  createAccount: z.boolean().optional().default(false),
  email: z.string().email().optional().or(z.literal('')),
  password: z.string().min(8).optional().or(z.literal('')),
});

studentsRouter.get(
  ['/admin/students/pre-registered', '/teachers/me/students/pre-registered'],
  requireAuth,
  requireStudentProvisionAccess,
  asyncHandler(async (req, res) => {
    const search = req.query.search ? `%${String(req.query.search).trim()}%` : null;
    const params = [];
    let whereSql = 'WHERE 1=1';
    if (search) {
      whereSql += ' AND (prs.full_name LIKE ? OR prs.student_id_number LIKE ? OR prs.phone LIKE ?)';
      params.push(search, search, search);
    }
    if (req.query.departmentId) {
      whereSql += ' AND prs.department_id = ?';
      params.push(String(req.query.departmentId));
    }
    if (req.query.sectionId) {
      whereSql += ' AND prs.section_id = ?';
      params.push(String(req.query.sectionId));
    }
    if (req.query.unclaimedOnly === 'true') {
      whereSql += ' AND prs.claimed_by_user_id IS NULL';
    }

    const items = await query(
      `SELECT prs.*,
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
       ${whereSql}
       ORDER BY prs.created_at DESC
       LIMIT 200`,
      params,
    );

    return ok(res, { items, total: items.length });
  }),
);

studentsRouter.post(
  ['/admin/students/pre-register', '/teachers/me/students/pre-register'],
  requireAuth,
  requireStudentProvisionAccess,
  asyncHandler(async (req, res) => {
    const parsed = preRegisterSchema.safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Invalid student information fields', parsed.error.flatten().fieldErrors);
    }
    const d = parsed.data;

    if (d.createAccount && (!d.email || !d.password || d.password.length < 8)) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Valid email and password (min 8 chars) are required to create a student account');
    }

    const existingPre = await queryOne(
      'SELECT id, claimed_by_user_id FROM pre_registered_students WHERE student_id_number = ?',
      [d.studentIdNumber],
    );
    if (existingPre) {
      return fail(res, 409, 'STUDENT_ID_EXISTS', 'A student record with this College Student ID / Roll already exists');
    }

    const existingProfile = await queryOne(
      'SELECT id FROM student_profiles WHERE student_id_number = ? OR verified_student_id_number = ?',
      [d.studentIdNumber, d.studentIdNumber],
    );
    if (existingProfile) {
      return fail(res, 409, 'STUDENT_ID_EXISTS', 'A registered student account with this College Student ID / Roll already exists');
    }

    const email = d.createAccount ? d.email.trim().toLowerCase() : null;
    if (email) {
      const existingEmail = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
      if (existingEmail) {
        return fail(res, 409, 'EMAIL_EXISTS', 'A user account with this email already exists');
      }
    }

    const defaultBranch = await queryOne('SELECT id FROM branches WHERE is_active = 1 ORDER BY is_default DESC, created_at ASC LIMIT 1').catch(() => null);
    const resolvedBranchId = d.branchId || defaultBranch?.id || null;
    const resolvedTermId = d.termId || null;
    const passwordHash = d.createAccount ? await bcrypt.hash(d.password, 10) : null;

    const result = await withTransaction(async (tx) => {
      const preId = randomUUID();
      let userId = null;
      let profileId = null;

      if (d.createAccount) {
        userId = randomUUID();
        profileId = randomUUID();
        await tx.query(
          `INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
           VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)`,
          [userId, email, d.phone || null, d.fullName, passwordHash],
        );
        const studentRole = await tx.queryOne('SELECT id FROM roles WHERE code = ?', ['STUDENT']);
        if (studentRole) {
          await tx.query('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [userId, studentRole.id]);
        }
        await tx.query(
          `INSERT INTO student_profiles
             (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, guardian_phone)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            profileId,
            userId,
            d.studentIdNumber,
            d.studentIdNumber,
            d.programId,
            d.departmentId,
            d.sessionId,
            d.batchId,
            d.sectionId,
            resolvedBranchId,
            resolvedTermId,
            d.guardianPhone || null,
          ],
        );
      }

      await tx.query(
        `INSERT INTO pre_registered_students
           (id, student_id_number, full_name, phone, guardian_phone, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, created_by_user_id, claimed_by_user_id, claimed_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        [
          preId,
          d.studentIdNumber,
          d.fullName,
          d.phone || null,
          d.guardianPhone || null,
          d.programId,
          d.departmentId,
          d.sessionId,
          d.batchId,
          d.sectionId,
          resolvedBranchId,
          resolvedTermId,
          req.user.id,
          userId,
          userId ? new Date() : null,
        ],
      );

      return { preId, userId, profileId };
    });

    await recordAudit({
      actorUserId: req.user.id,
      action: d.createAccount ? 'STUDENT_ACCOUNT_PROVISIONED' : 'STUDENT_PRE_REGISTERED',
      entityType: 'pre_registered_student',
      entityId: result.preId,
      metadata: { studentIdNumber: d.studentIdNumber, createAccount: d.createAccount, email },
    });

    if (d.createAccount && email) {
      void sendEmail({
        to: email,
        subject: 'Welcome to SAIC CAMPUS — Student Account Ready',
        body: `Hello ${d.fullName},\n\nYour SAIC CAMPUS student account (ID: ${d.studentIdNumber}) has been created and verified by your institution.\nEmail: ${email}\n\nYou can now sign in on the SAIC CAMPUS website or mobile app and change your password anytime.`,
      }).catch(() => {});
    }

    return ok(res, { id: result.preId, userId: result.userId, profileId: result.profileId, accountCreated: d.createAccount }, 201);
  }),
);

studentsRouter.post(
  ['/admin/students/create-account', '/teachers/me/students/create-account'],
  requireAuth,
  requireStudentProvisionAccess,
  asyncHandler(async (req, res) => {
    const schema = z.object({
      studentIdNumber: z.string().trim().min(2).max(64),
      email: z.string().email(),
      password: z.string().min(8),
      phone: z.string().trim().optional().nullable(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'studentIdNumber, valid email, and password (min 8 chars) are required', parsed.error.flatten().fieldErrors);
    }
    const { studentIdNumber, password, phone } = parsed.data;
    const email = parsed.data.email.trim().toLowerCase();

    const preReg = await queryOne(
      'SELECT * FROM pre_registered_students WHERE student_id_number = ? LIMIT 1',
      [studentIdNumber],
    );
    if (!preReg) {
      return fail(res, 404, 'NOT_FOUND', 'Pre-registered student record not found for this College Student ID / Roll');
    }
    if (preReg.claimed_by_user_id) {
      return fail(res, 409, 'ALREADY_CLAIMED', 'This student already has an active account');
    }

    const existingEmail = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (existingEmail) {
      return fail(res, 409, 'EMAIL_EXISTS', 'A user account with this email already exists');
    }

    const passwordHash = await bcrypt.hash(password, 10);
    const created = await withTransaction(async (tx) => {
      const userId = randomUUID();
      const profileId = randomUUID();
      await tx.query(
        `INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
         VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)`,
        [userId, email, phone || preReg.phone || null, preReg.full_name, passwordHash],
      );
      const studentRole = await tx.queryOne('SELECT id FROM roles WHERE code = ?', ['STUDENT']);
      if (studentRole) {
        await tx.query('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [userId, studentRole.id]);
      }
      await tx.query(
        `INSERT INTO student_profiles
           (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, batch_id, section_id, guardian_phone)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        [
          profileId,
          userId,
          preReg.student_id_number,
          preReg.student_id_number,
          preReg.program_id,
          preReg.department_id,
          preReg.session_id,
          preReg.batch_id,
          preReg.section_id,
          preReg.guardian_phone || null,
        ],
      );
      await tx.query(
        'UPDATE pre_registered_students SET claimed_by_user_id = ?, claimed_at = NOW(3) WHERE id = ?',
        [userId, preReg.id],
      );
      return { userId, profileId };
    });

    await recordAudit({
      actorUserId: req.user.id,
      action: 'STUDENT_ACCOUNT_CREATED_FROM_PREREG',
      entityType: 'student_profile',
      entityId: created.profileId,
      metadata: { studentIdNumber, email },
    });

    void sendEmail({
      to: email,
      subject: 'Welcome to SAIC CAMPUS — Student Account Ready',
      body: `Hello ${preReg.full_name},\n\nYour SAIC CAMPUS student account (ID: ${studentIdNumber}) has been activated by your Guide Teacher / Administrator.\nEmail: ${email}\n\nSign in anytime via the SAIC CAMPUS website or mobile app.`,
    }).catch(() => {});

    return ok(res, created, 201);
  }),
);

studentsRouter.delete(
  ['/admin/students/pre-registered/:id', '/teachers/me/students/pre-registered/:id'],
  requireAuth,
  requireStudentProvisionAccess,
  asyncHandler(async (req, res) => {
    const row = await queryOne('SELECT id, claimed_by_user_id FROM pre_registered_students WHERE id = ?', [req.params.id]);
    if (!row) return fail(res, 404, 'NOT_FOUND', 'Pre-registered student record not found');
    if (row.claimed_by_user_id) {
      return fail(res, 400, 'ALREADY_CLAIMED', 'Cannot delete a student record that already has a registered account');
    }
    await query('DELETE FROM pre_registered_students WHERE id = ?', [req.params.id]);
    return ok(res, { deleted: true });
  }),
);

// Student self academic & teachers directory
studentsRouter.get(
  '/students/me/academic',
  requireAuth,
  requireVerifiedStudent,
  asyncHandler(async (req, res) => {
    const profile = await queryOne(
      `SELECT sp.*, p.code AS program_code, p.name AS program_name,
              d.code AS department_code, d.name AS department_name,
              ses.code AS session_code, b.code AS batch_code, sec.code AS section_code
       FROM student_profiles sp
       JOIN programs p ON p.id = sp.program_id
       JOIN departments d ON d.id = sp.department_id
       JOIN academic_sessions ses ON ses.id = sp.session_id
       JOIN batches b ON b.id = sp.batch_id
       JOIN sections sec ON sec.id = sp.section_id
       WHERE sp.user_id = ?`,
      [req.user.id],
    );
    if (!profile) return fail(res, 404, 'NOT_FOUND', 'Student profile not found');
    return ok(res, profile);
  }),
);

studentsRouter.get(
  '/students/me/teachers',
  requireAuth,
  requireVerifiedStudent,
  asyncHandler(async (req, res) => {
    const search = req.query.search ? `%${String(req.query.search).trim()}%` : null;
    const params = [];
    let whereSql = "WHERE tp.is_active = 1 AND u.is_active = 1 AND u.account_status = 'VERIFIED'";
    if (req.query.departmentId) {
      whereSql += ' AND tp.department_id = ?';
      params.push(String(req.query.departmentId));
    }
    if (search) {
      whereSql += ' AND (u.full_name LIKE ? OR tp.designation LIKE ? OR d.name LIKE ?)';
      params.push(search, search, search);
    }
    const items = await query(
      `SELECT tp.id, tp.designation, tp.qualification, u.full_name, d.id AS department_id, d.code AS department_code, d.name AS department_name
       FROM teacher_profiles tp
       JOIN users u ON u.id = tp.user_id
       JOIN departments d ON d.id = tp.department_id
       ${whereSql}
       ORDER BY u.full_name ASC`,
      params,
    );
    return ok(res, { items });
  }),
);
