import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { query, queryOne, withTransaction } from '../config/db.js';
import {
  invalidateUserAuthCache,
  requireAuth,
  requirePermissions,
  requireVerifiedStudent,
} from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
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
      void sendEmail({
        to: vr.email,
        subject: `SAIC CAMPUS — Student Verification ${nextStatus === 'VERIFIED' ? 'Approved' : 'Update'}`,
        body:
          nextStatus === 'VERIFIED'
            ? `Hello ${vr.full_name},\n\nYour SAIC CAMPUS student account (ID: ${vr.submitted_student_id}) has been verified! You can now sign in and access your routine, attendance, materials, and results.`
            : `Hello ${vr.full_name},\n\nYour student verification request was rejected.\nReason: ${notes || 'Please re-upload a clear College ID image and resubmit.'}`,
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
