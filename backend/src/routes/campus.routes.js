import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { query, queryOne, withTransaction } from '../config/db.js';
import {
  requireAuth,
  requirePermissions,
  requireVerifiedStudent,
} from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
import {
  sendExamResultsPublishedEmail,
  sendUrgentNoticeEmail,
} from '../services/mail-templates.service.js';
import {
  createSignedDownloadUrl,
  createUploadMiddleware,
  toStorageKey,
} from '../services/storage.service.js';

export const campusRouter = Router();
const uploadAttachment = createUploadMiddleware({ folder: 'attachments', maxBytes: 25 * 1024 * 1024 });

// ───────────────────── ROUTINE ─────────────────────
campusRouter.get(
  '/admin/routine',
  requireAuth,
  requirePermissions('ROUTINE_MANAGE'),
  asyncHandler(async (_req, res) => {
    const items = await query(
      `SELECT re.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code, u.full_name AS teacher_name
       FROM routine_entries re
       JOIN subject_offerings o ON o.id = re.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       JOIN sections sec ON sec.id = o.section_id
       LEFT JOIN teacher_profiles tp ON tp.id = re.teacher_profile_id
       LEFT JOIN users u ON u.id = tp.user_id
       ORDER BY FIELD(re.weekday,'SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY'), re.start_time`,
    );
    return ok(res, { items });
  }),
);

campusRouter.post(
  '/admin/routine',
  requireAuth,
  requirePermissions('ROUTINE_MANAGE'),
  asyncHandler(async (req, res) => {
    const { subjectOfferingId, teacherProfileId, weekday, startTime, endTime, roomLabel, status } = req.body || {};
    if (!subjectOfferingId || !weekday || !startTime || !endTime) {
      return fail(res, 400, 'VALIDATION_ERROR', 'subjectOfferingId, weekday, startTime, endTime are required');
    }
    const id = randomUUID();
    await query(
      `INSERT INTO routine_entries (id, subject_offering_id, teacher_profile_id, weekday, start_time, end_time, room_label, status)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [id, subjectOfferingId, teacherProfileId || null, weekday, startTime, endTime, roomLabel || null, status || 'DRAFT'],
    );
    return ok(res, await queryOne('SELECT * FROM routine_entries WHERE id = ?', [id]), 201);
  }),
);

campusRouter.post(
  '/admin/routine/:id/:action',
  requireAuth,
  requirePermissions('ROUTINE_MANAGE'),
  asyncHandler(async (req, res) => {
    const status = req.params.action === 'publish' ? 'PUBLISHED' : req.params.action === 'archive' ? 'ARCHIVED' : null;
    if (!status) return fail(res, 400, 'INVALID_ACTION', 'Use publish or archive');
    await query('UPDATE routine_entries SET status = ? WHERE id = ?', [status, req.params.id]);
    return ok(res, { id: req.params.id, status });
  }),
);

campusRouter.get(
  '/students/me/routine',
  requireAuth,
  requireVerifiedStudent,
  asyncHandler(async (req, res) => {
    const sp = await queryOne('SELECT section_id FROM student_profiles WHERE user_id = ?', [req.user.id]);
    if (!sp) return ok(res, { items: [] });
    const items = await query(
      `SELECT re.*, s.code AS subject_code, s.name AS subject_name, u.full_name AS teacher_name
       FROM routine_entries re
       JOIN subject_offerings o ON o.id = re.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       LEFT JOIN teacher_profiles tp ON tp.id = re.teacher_profile_id
       LEFT JOIN users u ON u.id = tp.user_id
       WHERE o.section_id = ? AND re.status = 'PUBLISHED'
       ORDER BY FIELD(re.weekday,'SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY'), re.start_time`,
      [sp.section_id],
    );
    return ok(res, { items });
  }),
);

campusRouter.get(
  '/teachers/me/routine',
  requireAuth,
  asyncHandler(async (req, res) => {
    const tp = await queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [req.user.id]);
    if (!tp) return ok(res, { items: [] });
    const items = await query(
      `SELECT re.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code
       FROM routine_entries re
       JOIN subject_offerings o ON o.id = re.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       JOIN sections sec ON sec.id = o.section_id
       WHERE re.teacher_profile_id = ? AND re.status = 'PUBLISHED'
       ORDER BY FIELD(re.weekday,'SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY'), re.start_time`,
      [tp.id],
    );
    return ok(res, { items });
  }),
);

// ───────────────────── ATTENDANCE ─────────────────────
campusRouter.post(
  '/teachers/me/attendance/sessions',
  requireAuth,
  asyncHandler(async (req, res) => {
    const { subjectOfferingId, sessionDate, notes, records } = req.body || {};
    if (!subjectOfferingId || !sessionDate || !Array.isArray(records)) {
      return fail(res, 400, 'VALIDATION_ERROR', 'subjectOfferingId, sessionDate, and records[] are required');
    }
    const sessionId = randomUUID();
    await withTransaction(async (tx) => {
      await tx.query(
        'INSERT INTO attendance_sessions (id, subject_offering_id, teacher_user_id, session_date, notes) VALUES (?, ?, ?, ?, ?)',
        [sessionId, subjectOfferingId, req.user.id, sessionDate, notes || null],
      );
      for (const rec of records) {
        await tx.query(
          `INSERT INTO attendance_records (id, session_id, student_profile_id, status, remarks)
           VALUES (?, ?, ?, ?, ?)
           ON DUPLICATE KEY UPDATE status = VALUES(status), remarks = VALUES(remarks)`,
          [randomUUID(), sessionId, rec.studentProfileId, rec.status || 'PRESENT', rec.remarks || null],
        );
      }
    });
    return ok(res, { id: sessionId, count: records.length }, 201);
  }),
);

campusRouter.get(
  '/admin/attendance/sessions',
  requireAuth,
  requirePermissions('ATTENDANCE_MANAGE'),
  asyncHandler(async (_req, res) => {
    const items = await query(
      `SELECT a.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code, u.full_name AS teacher_name
       FROM attendance_sessions a
       JOIN subject_offerings o ON o.id = a.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       JOIN sections sec ON sec.id = o.section_id
       JOIN users u ON u.id = a.teacher_user_id
       ORDER BY a.session_date DESC LIMIT 100`,
    );
    return ok(res, { items });
  }),
);

campusRouter.get(
  '/attendance/sessions/:id',
  requireAuth,
  asyncHandler(async (req, res) => {
    const session = await queryOne('SELECT * FROM attendance_sessions WHERE id = ?', [req.params.id]);
    if (!session) return fail(res, 404, 'NOT_FOUND', 'Attendance session not found');
    const records = await query(
      `SELECT ar.*, sp.student_id_number, u.full_name
       FROM attendance_records ar
       JOIN student_profiles sp ON sp.id = ar.student_profile_id
       JOIN users u ON u.id = sp.user_id
       WHERE ar.session_id = ?`,
      [req.params.id],
    );
    return ok(res, { session, records });
  }),
);

campusRouter.patch(
  '/attendance/sessions/:id/correct',
  requireAuth,
  asyncHandler(async (req, res) => {
    const updates = Array.isArray(req.body?.records) ? req.body.records : [];
    for (const rec of updates) {
      await query(
        'UPDATE attendance_records SET status = ?, remarks = ? WHERE session_id = ? AND student_profile_id = ?',
        [rec.status, rec.remarks || null, req.params.id, rec.studentProfileId],
      );
    }
    await recordAudit({
      actorUserId: req.user.id,
      action: 'ATTENDANCE_CORRECTED',
      entityType: 'attendance_session',
      entityId: req.params.id,
    });
    return ok(res, { id: req.params.id, updated: updates.length });
  }),
);

campusRouter.get(
  '/students/me/attendance',
  requireAuth,
  requireVerifiedStudent,
  asyncHandler(async (req, res) => {
    const sp = await queryOne('SELECT id FROM student_profiles WHERE user_id = ?', [req.user.id]);
    if (!sp) return ok(res, { records: [] });
    const records = await query(
      `SELECT ar.status, ar.remarks, a.session_date, s.code AS subject_code, s.name AS subject_name
       FROM attendance_records ar
       JOIN attendance_sessions a ON a.id = ar.session_id
       JOIN subject_offerings o ON o.id = a.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       WHERE ar.student_profile_id = ?
       ORDER BY a.session_date DESC LIMIT 200`,
      [sp.id],
    );
    return ok(res, { records });
  }),
);

// ───────────────────── NOTICES ─────────────────────
campusRouter.get(
  '/admin/notices',
  requireAuth,
  requirePermissions('NOTICE_PUBLISH'),
  asyncHandler(async (_req, res) => {
    const items = await query(
      `SELECT n.*, u.full_name AS author_name FROM notices n
       JOIN users u ON u.id = n.created_by_user_id
       ORDER BY n.created_at DESC LIMIT 100`,
    );
    return ok(res, { items });
  }),
);

campusRouter.post(
  '/admin/notices',
  requireAuth,
  requirePermissions('NOTICE_PUBLISH'),
  uploadAttachment.single('file'),
  asyncHandler(async (req, res) => {
    const { title, body, priority, audienceType, targetRole, targetId, status } = req.body || {};
    if (!title || !body) return fail(res, 400, 'VALIDATION_ERROR', 'title and body are required');
    const id = randomUUID();
    const st = status || 'PUBLISHED';
    const key = req.file ? toStorageKey(req.file.path) : null;
    await query(
      `INSERT INTO notices (id, title, body, priority, status, audience_type, target_role, target_id, attachment_storage_key, attachment_name, created_by_user_id, published_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        id,
        title.trim(),
        body.trim(),
        priority || 'NORMAL',
        st,
        audienceType || 'INSTITUTION',
        targetRole || null,
        targetId || null,
        key,
        req.file?.originalname || null,
        req.user.id,
        st === 'PUBLISHED' ? new Date() : null,
      ],
    );
    await recordAudit({ actorUserId: req.user.id, action: 'NOTICE_CREATED', entityType: 'notice', entityId: id });
    if (st === 'PUBLISHED' && (priority === 'HIGH' || priority === 'URGENT')) {
      query(
        `SELECT u.email FROM users u
         LEFT JOIN notification_preferences np ON np.user_id = u.id AND np.category = 'NOTICE'
         WHERE u.is_active = 1 AND u.account_status = 'VERIFIED' AND COALESCE(np.email_enabled, 1) = 1
         LIMIT 200`,
      )
        .then((rows) => {
          const emails = rows.map((r) => r.email).filter(Boolean);
          if (emails.length) {
            return sendUrgentNoticeEmail({ to: emails, title: title.trim(), priority, body: body.trim() });
          }
        })
        .catch(() => {});
    }
    return ok(res, await queryOne('SELECT * FROM notices WHERE id = ?', [id]), 201);
  }),
);

campusRouter.post(
  '/admin/notices/:id/:action',
  requireAuth,
  requirePermissions('NOTICE_PUBLISH'),
  asyncHandler(async (req, res) => {
    const status = req.params.action === 'publish' ? 'PUBLISHED' : req.params.action === 'archive' ? 'ARCHIVED' : null;
    if (!status) return fail(res, 400, 'INVALID_ACTION', 'Use publish or archive');
    await query('UPDATE notices SET status = ?, published_at = IF(? = "PUBLISHED", NOW(3), published_at) WHERE id = ?', [
      status,
      status,
      req.params.id,
    ]);
    return ok(res, { id: req.params.id, status });
  }),
);

campusRouter.get(
  ['/students/me/notices', '/teachers/me/notices'],
  requireAuth,
  asyncHandler(async (_req, res) => {
    const items = await query(
      "SELECT * FROM notices WHERE status = 'PUBLISHED' ORDER BY published_at DESC, created_at DESC LIMIT 50",
    );
    return ok(res, { items });
  }),
);

campusRouter.get(
  '/notices/:id/download',
  requireAuth,
  asyncHandler(async (req, res) => {
    const notice = await queryOne('SELECT attachment_storage_key, attachment_name FROM notices WHERE id = ?', [
      req.params.id,
    ]);
    if (!notice?.attachment_storage_key) return fail(res, 404, 'NOT_FOUND', 'No attachment on this notice');
    return ok(res, { downloadUrl: createSignedDownloadUrl(notice.attachment_storage_key, notice.attachment_name || '') });
  }),
);

// ───────────────────── MATERIALS & ASSIGNMENTS ─────────────────────
campusRouter.post(
  '/teachers/me/materials',
  requireAuth,
  uploadAttachment.single('file'),
  asyncHandler(async (req, res) => {
    const { subjectOfferingId, title, description, status } = req.body || {};
    if (!subjectOfferingId || !title || !req.file) {
      return fail(res, 400, 'VALIDATION_ERROR', 'subjectOfferingId, title, and file are required');
    }
    const id = randomUUID();
    await query(
      `INSERT INTO study_materials (id, subject_offering_id, uploaded_by_user_id, title, description, file_storage_key, file_name, status)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      [id, subjectOfferingId, req.user.id, title.trim(), description || null, toStorageKey(req.file.path), req.file.originalname, status || 'PUBLISHED'],
    );
    return ok(res, await queryOne('SELECT * FROM study_materials WHERE id = ?', [id]), 201);
  }),
);

campusRouter.get(
  ['/students/me/materials', '/teachers/me/materials', '/admin/materials'],
  requireAuth,
  asyncHandler(async (req, res) => {
    const offeringId = req.query.subjectOfferingId ? String(req.query.subjectOfferingId) : null;
    const items = await query(
      `SELECT m.*, s.code AS subject_code, s.name AS subject_name
       FROM study_materials m
       JOIN subject_offerings o ON o.id = m.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       ${offeringId ? 'WHERE m.subject_offering_id = ?' : ''}
       ORDER BY m.created_at DESC LIMIT 100`,
      offeringId ? [offeringId] : [],
    );
    return ok(res, { items });
  }),
);

campusRouter.get(
  '/materials/:id/download',
  requireAuth,
  asyncHandler(async (req, res) => {
    const m = await queryOne('SELECT file_storage_key, file_name FROM study_materials WHERE id = ?', [req.params.id]);
    if (!m) return fail(res, 404, 'NOT_FOUND', 'Material not found');
    return ok(res, { downloadUrl: createSignedDownloadUrl(m.file_storage_key, m.file_name) });
  }),
);

campusRouter.post(
  '/teachers/me/assignments',
  requireAuth,
  uploadAttachment.single('file'),
  asyncHandler(async (req, res) => {
    const { subjectOfferingId, title, instructions, dueAtUtc, maxMarks, status } = req.body || {};
    if (!subjectOfferingId || !title || !dueAtUtc) {
      return fail(res, 400, 'VALIDATION_ERROR', 'subjectOfferingId, title, and dueAtUtc are required');
    }
    const id = randomUUID();
    await query(
      `INSERT INTO assignments (id, subject_offering_id, created_by_user_id, title, instructions, due_at, max_marks, attachment_storage_key, status)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [id, subjectOfferingId, req.user.id, title.trim(), instructions || '', new Date(dueAtUtc), Number(maxMarks || 100), req.file ? toStorageKey(req.file.path) : null, status || 'PUBLISHED'],
    );
    return ok(res, await queryOne('SELECT * FROM assignments WHERE id = ?', [id]), 201);
  }),
);

campusRouter.get(
  ['/students/me/assignments', '/teachers/me/assignments/list', '/admin/assignments'],
  requireAuth,
  asyncHandler(async (_req, res) => {
    const items = await query(
      `SELECT a.*, s.code AS subject_code, s.name AS subject_name,
              (SELECT COUNT(*) FROM assignment_submissions sub WHERE sub.assignment_id = a.id) AS submission_count
       FROM assignments a
       JOIN subject_offerings o ON o.id = a.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       ORDER BY a.due_at DESC LIMIT 100`,
    );
    return ok(res, { items });
  }),
);

campusRouter.post(
  '/students/me/assignments/:id/submit',
  requireAuth,
  requireVerifiedStudent,
  uploadAttachment.single('file'),
  asyncHandler(async (req, res) => {
    const sp = await queryOne('SELECT id FROM student_profiles WHERE user_id = ?', [req.user.id]);
    if (!sp) return fail(res, 404, 'NOT_FOUND', 'Student profile not found');
    const id = randomUUID();
    await query(
      `INSERT INTO assignment_submissions (id, assignment_id, student_profile_id, text_content, file_storage_key, file_name, status)
       VALUES (?, ?, ?, ?, ?, ?, 'SUBMITTED')
       ON DUPLICATE KEY UPDATE text_content = VALUES(text_content), file_storage_key = COALESCE(VALUES(file_storage_key), file_storage_key), submitted_at = NOW(3)`,
      [id, req.params.id, sp.id, req.body?.textContent || null, req.file ? toStorageKey(req.file.path) : null, req.file?.originalname || null],
    );
    return ok(res, { assignmentId: req.params.id, status: 'SUBMITTED' }, 201);
  }),
);

// ───────────────────── EXAMS & RESULTS ─────────────────────
campusRouter.get(
  '/admin/grading-scales',
  requireAuth,
  requirePermissions('RESULT_MANAGE'),
  asyncHandler(async (_req, res) => {
    return ok(res, { items: await query('SELECT * FROM grading_scales ORDER BY created_at DESC') });
  }),
);

campusRouter.post(
  '/admin/grading-scales',
  requireAuth,
  requirePermissions('RESULT_MANAGE'),
  asyncHandler(async (req, res) => {
    const { programId, name, bands } = req.body || {};
    if (!name || !Array.isArray(bands)) return fail(res, 400, 'VALIDATION_ERROR', 'name and bands[] are required');
    const id = randomUUID();
    await query('INSERT INTO grading_scales (id, program_id, name, bands_json) VALUES (?, ?, ?, ?)', [
      id, programId || null, name.trim(), JSON.stringify(bands),
    ]);
    return ok(res, await queryOne('SELECT * FROM grading_scales WHERE id = ?', [id]), 201);
  }),
);

campusRouter.get(
  ['/admin/exams', '/teachers/me/exams', '/students/me/exams'],
  requireAuth,
  asyncHandler(async (_req, res) => {
    const items = await query(
      `SELECT e.*, s.code AS subject_code, s.name AS subject_name, sec.code AS section_code
       FROM exams e
       JOIN subject_offerings o ON o.id = e.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       JOIN sections sec ON sec.id = o.section_id
       ORDER BY e.created_at DESC LIMIT 100`,
    );
    return ok(res, { items });
  }),
);

campusRouter.post(
  '/admin/exams',
  requireAuth,
  requirePermissions('RESULT_MANAGE'),
  asyncHandler(async (req, res) => {
    const { subjectOfferingId, gradingScaleId, title, examDate, maxMarks } = req.body || {};
    if (!subjectOfferingId || !title) return fail(res, 400, 'VALIDATION_ERROR', 'subjectOfferingId and title are required');
    const id = randomUUID();
    await query(
      'INSERT INTO exams (id, subject_offering_id, grading_scale_id, title, exam_date, max_marks) VALUES (?, ?, ?, ?, ?, ?)',
      [id, subjectOfferingId, gradingScaleId || null, title.trim(), examDate || null, Number(maxMarks || 100)],
    );
    return ok(res, await queryOne('SELECT * FROM exams WHERE id = ?', [id]), 201);
  }),
);

campusRouter.post(
  '/admin/exams/:id/:action',
  requireAuth,
  requirePermissions('RESULT_MANAGE'),
  asyncHandler(async (req, res) => {
    const map = { review: 'IN_REVIEW', publish: 'PUBLISHED', archive: 'ARCHIVED' };
    const status = map[req.params.action];
    if (!status) return fail(res, 400, 'INVALID_ACTION', 'Use review, publish, or archive');
    await query('UPDATE exams SET status = ? WHERE id = ?', [status, req.params.id]);
    if (status === 'PUBLISHED') {
      Promise.all([
        queryOne(
          `SELECT e.title, s.code AS subject_code, s.name AS subject_name
           FROM exams e
           JOIN subject_offerings o ON o.id = e.subject_offering_id
           JOIN subjects s ON s.id = o.subject_id
           WHERE e.id = ?`,
          [req.params.id],
        ),
        query(
          `SELECT DISTINCT u.email, u.full_name
           FROM exam_marks em
           JOIN student_profiles sp ON sp.id = em.student_profile_id
           JOIN users u ON u.id = sp.user_id
           LEFT JOIN notification_preferences np ON np.user_id = u.id AND np.category = 'RESULT'
           WHERE em.exam_id = ? AND u.is_active = 1 AND COALESCE(np.email_enabled, 1) = 1`,
          [req.params.id],
        ),
      ])
        .then(([examInfo, students]) => {
          if (!examInfo || !students.length) return;
          for (const st of students) {
            void sendExamResultsPublishedEmail({
              to: st.email,
              fullName: st.full_name,
              examTitle: examInfo.title,
              subjectCode: examInfo.subject_code,
              subjectName: examInfo.subject_name,
            }).catch(() => {});
          }
        })
        .catch(() => {});
    }
    return ok(res, { id: req.params.id, status });
  }),
);

campusRouter.post(
  '/exams/:id/marks',
  requireAuth,
  asyncHandler(async (req, res) => {
    const marks = Array.isArray(req.body?.marks) ? req.body.marks : [];
    for (const m of marks) {
      await query(
        `INSERT INTO exam_marks (id, exam_id, student_profile_id, marks_obtained, grade_letter, grade_point, remarks)
         VALUES (?, ?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE marks_obtained = VALUES(marks_obtained), grade_letter = VALUES(grade_letter), grade_point = VALUES(grade_point), remarks = VALUES(remarks)`,
        [randomUUID(), req.params.id, m.studentProfileId, Number(m.marksObtained), m.gradeLetter || null, m.gradePoint ?? null, m.remarks || null],
      );
    }
    return ok(res, { examId: req.params.id, saved: marks.length });
  }),
);

campusRouter.get(
  '/students/me/results',
  requireAuth,
  requireVerifiedStudent,
  asyncHandler(async (req, res) => {
    const sp = await queryOne('SELECT id FROM student_profiles WHERE user_id = ?', [req.user.id]);
    if (!sp) return ok(res, { results: [] });
    const results = await query(
      `SELECT em.marks_obtained, em.grade_letter, em.grade_point, em.remarks,
              e.title AS exam_title, e.max_marks, e.exam_date, s.code AS subject_code, s.name AS subject_name
       FROM exam_marks em
       JOIN exams e ON e.id = em.exam_id
       JOIN subject_offerings o ON o.id = e.subject_offering_id
       JOIN subjects s ON s.id = o.subject_id
       WHERE em.student_profile_id = ? AND e.status = 'PUBLISHED'
       ORDER BY e.exam_date DESC`,
      [sp.id],
    );
    return ok(res, { results });
  }),
);
