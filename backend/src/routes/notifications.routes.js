import { randomUUID } from 'node:crypto';
import { Router } from 'express';
import { query, queryOne } from '../config/db.js';
import { requireAuth } from '../middleware/auth.middleware.js';
import { asyncHandler, ok } from '../middleware/response.js';

export const notificationsRouter = Router();

notificationsRouter.get(
  '/notifications',
  requireAuth,
  asyncHandler(async (req, res) => {
    const limit = Math.min(Number(req.query.limit || 25), 100);
    const unreadOnly = req.query.unreadOnly === 'true';
    const items = await query(
      `SELECT * FROM notifications WHERE recipient_user_id = ? ${unreadOnly ? 'AND is_read = 0' : ''}
       ORDER BY created_at DESC LIMIT ?`,
      [req.user.id, limit],
    );
    return ok(res, { items });
  }),
);

notificationsRouter.get(
  '/notifications/unread-count',
  requireAuth,
  asyncHandler(async (req, res) => {
    const row = await queryOne(
      'SELECT COUNT(*) AS count FROM notifications WHERE recipient_user_id = ? AND is_read = 0',
      [req.user.id],
    );
    return ok(res, { unreadCount: Number(row?.count || 0) });
  }),
);

notificationsRouter.patch(
  '/notifications/:id/read',
  requireAuth,
  asyncHandler(async (req, res) => {
    await query(
      'UPDATE notifications SET is_read = 1, read_at = NOW(3) WHERE id = ? AND recipient_user_id = ?',
      [req.params.id, req.user.id],
    );
    return ok(res, { id: req.params.id, isRead: true });
  }),
);

notificationsRouter.post(
  '/notifications/read-all',
  requireAuth,
  asyncHandler(async (req, res) => {
    await query('UPDATE notifications SET is_read = 1, read_at = NOW(3) WHERE recipient_user_id = ? AND is_read = 0', [
      req.user.id,
    ]);
    return ok(res, { updated: true });
  }),
);

notificationsRouter.get(
  '/notifications/preferences',
  requireAuth,
  asyncHandler(async (req, res) => {
    const items = await query('SELECT * FROM notification_preferences WHERE user_id = ?', [req.user.id]);
    return ok(res, { preferences: items });
  }),
);

notificationsRouter.put(
  '/notifications/preferences',
  requireAuth,
  asyncHandler(async (req, res) => {
    const prefs = Array.isArray(req.body?.preferences) ? req.body.preferences : [];
    for (const p of prefs) {
      await query(
        `INSERT INTO notification_preferences (id, user_id, category, in_app_enabled, push_enabled, email_enabled)
         VALUES (?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE in_app_enabled = VALUES(in_app_enabled), push_enabled = VALUES(push_enabled), email_enabled = VALUES(email_enabled)`,
        [randomUUID(), req.user.id, p.category, p.inAppEnabled ? 1 : 0, p.pushEnabled ? 1 : 0, p.emailEnabled ? 1 : 0],
      );
    }
    return ok(res, { saved: prefs.length });
  }),
);

notificationsRouter.post(
  '/notifications/devices',
  requireAuth,
  asyncHandler(async (req, res) => {
    const { platform, token, deviceLabel } = req.body || {};
    await query(
      `INSERT INTO device_tokens (id, user_id, platform, token, device_label, is_active)
       VALUES (?, ?, ?, ?, ?, 1)
       ON DUPLICATE KEY UPDATE user_id = VALUES(user_id), device_label = VALUES(device_label), is_active = 1`,
      [randomUUID(), req.user.id, platform || 'ANDROID', String(token || '').trim(), deviceLabel || null],
    );
    return ok(res, { registered: true }, 201);
  }),
);

notificationsRouter.post(
  '/notifications/devices/unregister',
  requireAuth,
  asyncHandler(async (req, res) => {
    await query('UPDATE device_tokens SET is_active = 0 WHERE user_id = ? AND token = ?', [
      req.user.id,
      String(req.body?.token || '').trim(),
    ]);
    return ok(res, { unregistered: true });
  }),
);
