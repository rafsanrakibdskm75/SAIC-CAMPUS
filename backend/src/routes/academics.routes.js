import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { query, queryOne, withTransaction } from '../config/db.js';
import { invalidateUserAuthCache, requireAuth, requirePermissions } from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
import { cache } from '../services/cache.service.js';

export const academicsRouter = Router();

async function loadHierarchy(activeOnly) {
  const key = activeOnly ? 'academics:catalog' : 'academics:overview';
  const cached = cache.get(key);
  if (cached) return cached;

  const where = activeOnly ? 'WHERE is_active = 1' : '';
  const [institution, branches, programs, departments, sessions, terms, batches, sections, subjects, offerings] =
    await Promise.all([
      queryOne('SELECT * FROM institutions WHERE is_active = 1 LIMIT 1'),
      query(`SELECT * FROM branches ${where} ORDER BY is_default DESC, name ASC`).catch(() => []),
      query(`SELECT * FROM programs ${where} ORDER BY code ASC`),
      query(`SELECT * FROM departments ${where} ORDER BY code ASC`),
      query(`SELECT * FROM academic_sessions ${where} ORDER BY is_current DESC, code DESC`),
      query(`SELECT * FROM academic_terms ${where} ORDER BY sequence_order ASC`),
      query(`SELECT * FROM batches ${where} ORDER BY code ASC`),
      query(`SELECT * FROM sections ${where} ORDER BY code ASC`),
      query(`SELECT * FROM subjects ${where} ORDER BY code ASC`),
      query(
        `SELECT o.*, s.code AS subject_code, s.name AS subject_name, t.name AS term_name, sec.code AS section_code, sec.name AS section_name
         FROM subject_offerings o
         JOIN subjects s ON s.id = o.subject_id
         JOIN academic_terms t ON t.id = o.term_id
         JOIN sections sec ON sec.id = o.section_id
         ${activeOnly ? 'WHERE o.is_active = 1' : ''}
         ORDER BY o.created_at DESC`,
      ),
    ]);

  const result = { institution, branches, programs, departments, sessions, terms, batches, sections, subjects, offerings };
  cache.set(key, result, 60_000);
  return result;
}

academicsRouter.get(
  '/academics/catalog',
  asyncHandler(async (_req, res) => {
    return ok(res, await loadHierarchy(true));
  }),
);

academicsRouter.get(
  '/admin/academics/overview',
  requireAuth,
  requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
  asyncHandler(async (_req, res) => {
    return ok(res, await loadHierarchy(false));
  }),
);

const createHandlers = [
  {
    path: 'branches',
    table: 'branches',
    insert: async (body) => {
      const inst = await queryOne('SELECT id FROM institutions WHERE is_active = 1 LIMIT 1');
      const id = randomUUID();
      if (body.isDefault) {
        await query('UPDATE branches SET is_default = 0');
      }
      await query(
        'INSERT INTO branches (id, institution_id, code, name, address, is_default) VALUES (?, ?, ?, ?, ?, ?)',
        [
          id,
          body.institutionId || inst?.id,
          String(body.code).trim().toUpperCase(),
          String(body.name).trim(),
          body.address ? String(body.address).trim() : null,
          body.isDefault ? 1 : 0,
        ],
      );
      return id;
    },
  },
  {
    path: 'programs',
    table: 'programs',
    insert: async (body) => {
      const inst = await queryOne('SELECT id FROM institutions WHERE is_active = 1 LIMIT 1');
      const id = randomUUID();
      await query(
        'INSERT INTO programs (id, institution_id, code, name, degree_level, duration_terms) VALUES (?, ?, ?, ?, ?, ?)',
        [id, body.institutionId || inst?.id, String(body.code).toUpperCase(), body.name, body.degreeLevel || 'DIPLOMA', Number(body.durationTerms || 8)],
      );
      return id;
    },
  },
  {
    path: 'departments',
    table: 'departments',
    insert: async (body) => {
      const id = randomUUID();
      await query('INSERT INTO departments (id, program_id, code, name) VALUES (?, ?, ?, ?)', [
        id, body.programId, String(body.code).toUpperCase(), body.name,
      ]);
      return id;
    },
  },
  {
    path: 'sessions',
    table: 'academic_sessions',
    insert: async (body) => {
      const id = randomUUID();
      await query(
        'INSERT INTO academic_sessions (id, program_id, code, name, is_current) VALUES (?, ?, ?, ?, ?)',
        [id, body.programId, String(body.code).toUpperCase(), body.name, body.isCurrent ? 1 : 0],
      );
      return id;
    },
  },
  {
    path: 'terms',
    table: 'academic_terms',
    insert: async (body) => {
      const id = randomUUID();
      await query(
        'INSERT INTO academic_terms (id, session_id, name, sequence_order, is_current) VALUES (?, ?, ?, ?, ?)',
        [id, body.sessionId, body.name, Number(body.sequenceOrder || 1), body.isCurrent ? 1 : 0],
      );
      return id;
    },
  },
  {
    path: 'batches',
    table: 'batches',
    insert: async (body) => {
      const id = randomUUID();
      await query('INSERT INTO batches (id, department_id, session_id, code, name) VALUES (?, ?, ?, ?, ?)', [
        id, body.departmentId, body.sessionId, String(body.code).toUpperCase(), body.name,
      ]);
      return id;
    },
  },
  {
    path: 'sections',
    table: 'sections',
    insert: async (body) => {
      const id = randomUUID();
      await query('INSERT INTO sections (id, batch_id, code, name, shift) VALUES (?, ?, ?, ?, ?)', [
        id, body.batchId, String(body.code).toUpperCase(), body.name, body.shift || null,
      ]);
      return id;
    },
  },
  {
    path: 'subjects',
    table: 'subjects',
    insert: async (body) => {
      const id = randomUUID();
      await query('INSERT INTO subjects (id, department_id, code, name, credit_hours) VALUES (?, ?, ?, ?, ?)', [
        id, body.departmentId, String(body.code).toUpperCase(), body.name, Number(body.creditHours || 3),
      ]);
      return id;
    },
  },
  {
    path: 'offerings',
    table: 'subject_offerings',
    insert: async (body) => {
      const id = randomUUID();
      await query('INSERT INTO subject_offerings (id, subject_id, term_id, section_id) VALUES (?, ?, ?, ?)', [
        id, body.subjectId, body.termId, body.sectionId,
      ]);
      return id;
    },
  },
];

for (const cfg of createHandlers) {
  academicsRouter.post(
    `/admin/academics/${cfg.path}`,
    requireAuth,
    requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
    asyncHandler(async (req, res) => {
      try {
        const id = await cfg.insert(req.body || {});
        cache.deleteByPrefix('academics:');
        await recordAudit({
          actorUserId: req.user.id,
          action: `ACADEMIC_${cfg.path.toUpperCase()}_CREATED`,
          entityType: cfg.table,
          entityId: id,
        });
        const row = await queryOne(`SELECT * FROM ${cfg.table} WHERE id = ?`, [id]);
        return ok(res, row, 201);
      } catch (err) {
        if (err?.code === 'ER_DUP_ENTRY') {
          return fail(res, 409, 'DUPLICATE_ENTRY', `A ${cfg.path.slice(0, -1)} with this code or combination already exists`);
        }
        if (err?.code === 'ER_BAD_NULL_ERROR' || err?.code === 'ER_NO_REFERENCED_ROW_2') {
          return fail(res, 400, 'VALIDATION_ERROR', `Missing or invalid required fields for ${cfg.path}`);
        }
        throw err;
      }
    }),
  );

  academicsRouter.patch(
    `/admin/academics/${cfg.path}/:id`,
    requireAuth,
    requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
    asyncHandler(async (req, res) => {
      const { id } = req.params;
      if (typeof req.body?.isActive !== 'boolean') {
        return fail(res, 400, 'VALIDATION_ERROR', 'isActive boolean is required');
      }
      await query(`UPDATE ${cfg.table} SET is_active = ? WHERE id = ?`, [req.body.isActive ? 1 : 0, id]);
      cache.deleteByPrefix('academics:');
      const row = await queryOne(`SELECT * FROM ${cfg.table} WHERE id = ?`, [id]);
      return ok(res, row);
    }),
  );
}

// ───────────────────── CLASSES & GUIDE TEACHER MANAGEMENT (ADMIN + SUPER ADMIN) ─────────────────────
academicsRouter.get(
  '/admin/classes',
  requireAuth,
  requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
  asyncHandler(async (_req, res) => {
    const items = await query(
      `SELECT sec.id, sec.batch_id, sec.code, sec.name, sec.shift, sec.is_active, sec.created_at,
              b.code AS batch_code, b.name AS batch_name,
              d.id AS department_id, d.code AS department_code, d.name AS department_name,
              ses.code AS session_code,
              p.code AS program_code,
              gt.id AS guide_teacher_profile_id,
              gt.employee_code AS guide_teacher_code,
              gu.id AS guide_teacher_user_id,
              gu.full_name AS guide_teacher_name,
              gu.email AS guide_teacher_email,
              (SELECT COUNT(*) FROM student_profiles sp WHERE sp.section_id = sec.id) AS student_count,
              (SELECT COUNT(*) FROM subject_offerings o WHERE o.section_id = sec.id AND o.is_active = 1) AS offering_count
       FROM sections sec
       JOIN batches b ON b.id = sec.batch_id
       JOIN departments d ON d.id = b.department_id
       JOIN academic_sessions ses ON ses.id = b.session_id
       JOIN programs p ON p.id = d.program_id
       LEFT JOIN teacher_profiles gt ON gt.guide_section_id = sec.id AND gt.is_guide_teacher = 1
       LEFT JOIN users gu ON gu.id = gt.user_id
       ORDER BY d.code ASC, b.code ASC, sec.code ASC`,
    );
    return ok(res, { items, total: items.length });
  }),
);

academicsRouter.post(
  '/admin/classes',
  requireAuth,
  requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
  asyncHandler(async (req, res) => {
    const { batchId, code, name, shift, guideTeacherProfileId } = req.body || {};
    if (!batchId || !code || !name) {
      return fail(res, 400, 'VALIDATION_ERROR', 'batchId, code, and name are required to create a class');
    }
    const id = randomUUID();
    await withTransaction(async (tx) => {
      await tx.query('INSERT INTO sections (id, batch_id, code, name, shift) VALUES (?, ?, ?, ?, ?)', [
        id,
        batchId,
        String(code).trim().toUpperCase(),
        String(name).trim(),
        shift ? String(shift).trim() : null,
      ]);
      if (guideTeacherProfileId) {
        const tp = await tx.queryOne('SELECT user_id FROM teacher_profiles WHERE id = ?', [guideTeacherProfileId]);
        if (tp) {
          await tx.query('UPDATE teacher_profiles SET is_guide_teacher = 1, guide_section_id = ? WHERE id = ?', [
            id,
            guideTeacherProfileId,
          ]);
          invalidateUserAuthCache(tp.user_id);
        }
      }
    });
    cache.deleteByPrefix('academics:');
    await recordAudit({
      actorUserId: req.user.id,
      action: 'CLASS_CREATED',
      entityType: 'section',
      entityId: id,
      metadata: { code, name, shift, guideTeacherProfileId: guideTeacherProfileId || null },
    });
    return ok(res, await queryOne('SELECT * FROM sections WHERE id = ?', [id]), 201);
  }),
);

academicsRouter.patch(
  '/admin/classes/:sectionId',
  requireAuth,
  requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
  asyncHandler(async (req, res) => {
    const { sectionId } = req.params;
    const { code, name, shift, isActive } = req.body || {};
    const updates = [];
    const params = [];
    if (code) {
      updates.push('code = ?');
      params.push(String(code).trim().toUpperCase());
    }
    if (name) {
      updates.push('name = ?');
      params.push(String(name).trim());
    }
    if (shift !== undefined) {
      updates.push('shift = ?');
      params.push(shift ? String(shift).trim() : null);
    }
    if (typeof isActive === 'boolean') {
      updates.push('is_active = ?');
      params.push(isActive ? 1 : 0);
    }
    if (!updates.length) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Provide code, name, shift, or isActive to update');
    }
    await query(`UPDATE sections SET ${updates.join(', ')} WHERE id = ?`, [...params, sectionId]);
    cache.deleteByPrefix('academics:');
    await recordAudit({
      actorUserId: req.user.id,
      action: 'CLASS_UPDATED',
      entityType: 'section',
      entityId: sectionId,
    });
    return ok(res, await queryOne('SELECT * FROM sections WHERE id = ?', [sectionId]));
  }),
);

academicsRouter.put(
  '/admin/classes/:sectionId/guide-teacher',
  requireAuth,
  requirePermissions('TEACHER_MANAGE'),
  asyncHandler(async (req, res) => {
    const { sectionId } = req.params;
    const teacherProfileId = req.body?.teacherProfileId ? String(req.body.teacherProfileId).trim() : null;

    const sec = await queryOne('SELECT id, code, name FROM sections WHERE id = ?', [sectionId]);
    if (!sec) return fail(res, 404, 'NOT_FOUND', 'Class / section not found');

    const affectedUserIds = new Set();
    await withTransaction(async (tx) => {
      // Remove any previous guide teacher from this section
      const prevTeachers = await tx.query(
        'SELECT id, user_id FROM teacher_profiles WHERE guide_section_id = ?',
        [sectionId],
      );
      for (const prev of prevTeachers) {
        affectedUserIds.add(prev.user_id);
        await tx.query('UPDATE teacher_profiles SET guide_section_id = NULL, is_guide_teacher = 0 WHERE id = ?', [
          prev.id,
        ]);
      }

      // Assign or switch to the new guide teacher (if provided)
      if (teacherProfileId) {
        const nextTp = await tx.queryOne('SELECT id, user_id FROM teacher_profiles WHERE id = ?', [teacherProfileId]);
        if (!nextTp) {
          throw Object.assign(new Error('Selected teacher not found'), { status: 404, code: 'NOT_FOUND' });
        }
        affectedUserIds.add(nextTp.user_id);
        await tx.query('UPDATE teacher_profiles SET is_guide_teacher = 1, guide_section_id = ? WHERE id = ?', [
          sectionId,
          teacherProfileId,
        ]);
      }
    });

    for (const uid of affectedUserIds) {
      invalidateUserAuthCache(uid);
    }

    await recordAudit({
      actorUserId: req.user.id,
      action: teacherProfileId ? 'CLASS_GUIDE_TEACHER_ASSIGNED' : 'CLASS_GUIDE_TEACHER_REMOVED',
      entityType: 'section',
      entityId: sectionId,
      metadata: { teacherProfileId },
    });

    return ok(res, { sectionId, teacherProfileId, removed: !teacherProfileId });
  }),
);

academicsRouter.get(
  '/admin/classes/:sectionId/details',
  requireAuth,
  requirePermissions('ACADEMIC_STRUCTURE_MANAGE'),
  asyncHandler(async (req, res) => {
    const { sectionId } = req.params;
    const [cls, students, offerings] = await Promise.all([
      queryOne(
        `SELECT sec.*, b.code AS batch_code, d.code AS department_code, d.name AS department_name,
                gt.id AS guide_teacher_profile_id, gu.full_name AS guide_teacher_name, gt.employee_code AS guide_teacher_code
         FROM sections sec
         JOIN batches b ON b.id = sec.batch_id
         JOIN departments d ON d.id = b.department_id
         LEFT JOIN teacher_profiles gt ON gt.guide_section_id = sec.id AND gt.is_guide_teacher = 1
         LEFT JOIN users gu ON gu.id = gt.user_id
         WHERE sec.id = ?`,
        [sectionId],
      ),
      query(
        `SELECT sp.id, sp.student_id_number, u.id AS user_id, u.full_name, u.email, u.phone, u.account_status
         FROM student_profiles sp
         JOIN users u ON u.id = sp.user_id
         WHERE sp.section_id = ?
         ORDER BY sp.student_id_number ASC`,
        [sectionId],
      ),
      query(
        `SELECT o.id, s.code AS subject_code, s.name AS subject_name, t.name AS term_name,
                GROUP_CONCAT(u.full_name SEPARATOR ', ') AS teachers
         FROM subject_offerings o
         JOIN subjects s ON s.id = o.subject_id
         JOIN academic_terms t ON t.id = o.term_id
         LEFT JOIN teacher_assignments ta ON ta.subject_offering_id = o.id
         LEFT JOIN teacher_profiles tp ON tp.id = ta.teacher_profile_id
         LEFT JOIN users u ON u.id = tp.user_id
         WHERE o.section_id = ?
         GROUP BY o.id, s.code, s.name, t.name`,
        [sectionId],
      ),
    ]);
    if (!cls) return fail(res, 404, 'NOT_FOUND', 'Class not found');
    return ok(res, { cls, students, offerings });
  }),
);
