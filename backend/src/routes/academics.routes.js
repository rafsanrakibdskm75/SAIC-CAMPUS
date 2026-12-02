import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { query, queryOne } from '../config/db.js';
import { requireAuth, requirePermissions } from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { recordAudit } from '../services/audit.service.js';
import { cache } from '../services/cache.service.js';

export const academicsRouter = Router();

async function loadHierarchy(activeOnly) {
  const key = activeOnly ? 'academics:catalog' : 'academics:overview';
  const cached = cache.get(key);
  if (cached) return cached;

  const where = activeOnly ? 'WHERE is_active = 1' : '';
  const [institution, programs, departments, sessions, terms, batches, sections, subjects, offerings] =
    await Promise.all([
      queryOne('SELECT * FROM institutions WHERE is_active = 1 LIMIT 1'),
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

  const result = { institution, programs, departments, sessions, terms, batches, sections, subjects, offerings };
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
