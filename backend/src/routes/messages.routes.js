import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { z } from 'zod';
import { query, queryOne } from '../config/db.js';
import { requireAuth } from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';

export const messagesRouter = Router();

// Easy API index for both Flutter Mobile App and Website clients
messagesRouter.get(
  '/docs',
  asyncHandler(async (_req, res) => {
    return ok(res, {
      name: 'SAIC CAMPUS Unified REST API',
      version: 'v1',
      basePath: '/api/v1',
      auth: 'Bearer JWT Access Token + Refresh Token (and HttpOnly Cookie on Web)',
      groups: {
        auth: [
          'POST /auth/login',
          'POST /auth/refresh',
          'POST /auth/logout',
          'GET /auth/me',
          'PATCH /auth/me/profile',
          'POST /auth/me/change-password',
          'GET /auth/student-lookup?studentIdNumber=...',
          'POST /auth/register/student',
          'POST /auth/register/teacher',
          'POST /auth/forgot-password',
          'POST /auth/reset-password',
          'POST /auth/resend-verification',
          'POST /auth/verify-email',
        ],
        academics: [
          'GET /academics/catalog',
          'GET /settings/public',
          'GET /admin/academics/overview',
          'POST /admin/academics/{branches,programs,departments,sessions,terms,batches,sections,subjects,offerings}',
        ],
        communication: [
          'GET /messages/contacts?q=...',
          'GET /messages/inbox',
          'GET /messages/thread/:peerUserId',
          'POST /messages/send',
          'GET /messages/unread-count',
          'GET /notifications',
          'PUT /notifications/preferences',
        ],
        campus: [
          'GET /students/me/academic',
          'GET /students/me/routine | /teachers/me/routine',
          'GET /students/me/attendance | POST /teachers/me/attendance/sessions',
          'GET /students/me/materials | POST /teachers/me/materials',
          'GET /students/me/assignments | POST /teachers/me/assignments',
          'GET /students/me/results | POST /exams/:id/marks',
          'GET /students/me/notices | POST /admin/notices',
          'GET /admin/search?q=...',
        ],
      },
    });
  }),
);

messagesRouter.get(
  '/messages/unread-count',
  requireAuth,
  asyncHandler(async (req, res) => {
    const row = await queryOne(
      'SELECT COUNT(*) AS total FROM campus_messages WHERE recipient_user_id = ? AND is_read = 0',
      [req.user.id],
    ).catch(() => ({ total: 0 }));
    return ok(res, { unreadCount: Number(row?.total || 0) });
  }),
);

messagesRouter.get(
  '/messages/contacts',
  requireAuth,
  asyncHandler(async (req, res) => {
    const q = String(req.query.q || '').trim();
    const like = `%${q}%`;
    const isStudentOnly =
      req.user.roles.includes('STUDENT') &&
      !req.user.roles.includes('TEACHER') &&
      !req.user.roles.includes('ADMIN') &&
      !req.user.roles.includes('SUPER_ADMIN');

    const params = [req.user.id, req.user.id];
    let roleFilter = '';
    if (isStudentOnly) {
      roleFilter = "AND r.code IN ('TEACHER', 'ADMIN', 'SUPER_ADMIN')";
    }
    let searchFilter = '';
    if (q) {
      searchFilter =
        'AND (u.full_name LIKE ? OR u.email LIKE ? OR sp.student_id_number LIKE ? OR tp.employee_code LIKE ?)';
      params.push(like, like, like, like);
    }

    const items = await query(
      `SELECT u.id AS user_id, u.full_name, u.email,
              MAX(r.code) AS primary_role,
              MAX(sp.student_id_number) AS student_id_number,
              MAX(tp.employee_code) AS employee_code,
              MAX(tp.designation) AS designation,
              MAX(tp.is_guide_teacher) AS is_guide_teacher,
              (SELECT COUNT(*) FROM campus_messages cm
               WHERE cm.sender_user_id = u.id AND cm.recipient_user_id = ? AND cm.is_read = 0) AS unread_count
       FROM users u
       JOIN user_roles ur ON ur.user_id = u.id
       JOIN roles r ON r.id = ur.role_id
       LEFT JOIN student_profiles sp ON sp.user_id = u.id
       LEFT JOIN teacher_profiles tp ON tp.user_id = u.id
       WHERE u.id <> ? AND u.is_active = 1 AND u.account_status = 'VERIFIED'
         ${roleFilter}
         ${searchFilter}
       GROUP BY u.id, u.full_name, u.email
       ORDER BY unread_count DESC, u.full_name ASC
       LIMIT 60`,
      params,
    );

    const contacts = items.map((c) => ({
      userId: c.user_id,
      fullName: c.full_name,
      email: c.email,
      role: c.primary_role,
      uniqueId: c.student_id_number || c.employee_code || '',
      subtitle: c.is_guide_teacher
        ? `Guide Teacher · ${c.designation || 'Faculty'}`
        : c.designation || c.primary_role,
      unreadCount: Number(c.unread_count || 0),
    }));

    return ok(res, { contacts });
  }),
);

messagesRouter.get(
  '/messages/inbox',
  requireAuth,
  asyncHandler(async (req, res) => {
    const uid = req.user.id;
    const rows = await query(
      `SELECT cm.id, cm.sender_user_id, cm.recipient_user_id, cm.body, cm.is_read, cm.created_at,
              CASE WHEN cm.sender_user_id = ? THEN cm.recipient_user_id ELSE cm.sender_user_id END AS peer_id,
              u.full_name AS peer_name, u.email AS peer_email
       FROM campus_messages cm
       JOIN users u ON u.id = (CASE WHEN cm.sender_user_id = ? THEN cm.recipient_user_id ELSE cm.sender_user_id END)
       WHERE cm.sender_user_id = ? OR cm.recipient_user_id = ?
       ORDER BY cm.created_at DESC
       LIMIT 200`,
      [uid, uid, uid, uid],
    );

    const byPeer = new Map();
    for (const r of rows) {
      if (!byPeer.has(r.peer_id)) {
        byPeer.set(r.peer_id, {
          peerUserId: r.peer_id,
          peerName: r.peer_name,
          peerEmail: r.peer_email,
          lastMessage: r.body,
          lastMessageAt: r.created_at,
          unreadCount: 0,
        });
      }
      if (r.recipient_user_id === uid && !r.is_read) {
        byPeer.get(r.peer_id).unreadCount += 1;
      }
    }

    return ok(res, { threads: [...byPeer.values()] });
  }),
);

messagesRouter.get(
  '/messages/thread/:peerUserId',
  requireAuth,
  asyncHandler(async (req, res) => {
    const uid = req.user.id;
    const peerId = req.params.peerUserId;
    const peer = await queryOne('SELECT id, full_name, email FROM users WHERE id = ? AND is_active = 1', [peerId]);
    if (!peer) return fail(res, 404, 'NOT_FOUND', 'Recipient not found');

    await query(
      'UPDATE campus_messages SET is_read = 1, read_at = NOW(3) WHERE sender_user_id = ? AND recipient_user_id = ? AND is_read = 0',
      [peerId, uid],
    );

    const messages = await query(
      `SELECT id, sender_user_id, recipient_user_id, body, is_read, created_at
       FROM campus_messages
       WHERE (sender_user_id = ? AND recipient_user_id = ?)
          OR (sender_user_id = ? AND recipient_user_id = ?)
       ORDER BY created_at ASC
       LIMIT 100`,
      [uid, peerId, peerId, uid],
    );

    return ok(res, {
      peer: { userId: peer.id, fullName: peer.full_name, email: peer.email },
      messages: messages.map((m) => ({
        id: m.id,
        senderUserId: m.sender_user_id,
        recipientUserId: m.recipient_user_id,
        isMine: m.sender_user_id === uid,
        body: m.body,
        isRead: Boolean(m.is_read),
        createdAt: m.created_at,
      })),
    });
  }),
);

messagesRouter.post(
  '/messages/send',
  requireAuth,
  asyncHandler(async (req, res) => {
    const parsed = z
      .object({
        recipientUserId: z.string().uuid(),
        body: z.string().trim().min(1).max(2000),
      })
      .safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'recipientUserId and a message body are required');
    }
    const { recipientUserId, body } = parsed.data;
    if (recipientUserId === req.user.id) {
      return fail(res, 400, 'VALIDATION_ERROR', 'You cannot message yourself');
    }
    const recipient = await queryOne('SELECT id, full_name FROM users WHERE id = ? AND is_active = 1', [
      recipientUserId,
    ]);
    if (!recipient) return fail(res, 404, 'NOT_FOUND', 'Recipient not found');

    const id = randomUUID();
    await query(
      'INSERT INTO campus_messages (id, sender_user_id, recipient_user_id, body) VALUES (?, ?, ?, ?)',
      [id, req.user.id, recipientUserId, body],
    );

    // Create an instant in-app notification so both Mobile & Website notify the recipient
    await query(
      `INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
       VALUES (?, ?, 'GENERAL', 'DIRECT_MESSAGE', ?, ?, '/portal')`,
      [randomUUID(), recipientUserId, `Message from ${req.user.fullName}`, body.slice(0, 180)],
    ).catch(() => {});

    return ok(
      res,
      {
        id,
        senderUserId: req.user.id,
        recipientUserId,
        isMine: true,
        body,
        isRead: false,
        createdAt: new Date().toISOString(),
      },
      201,
    );
  }),
);
