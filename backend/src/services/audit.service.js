import { randomUUID } from 'node:crypto';
import { query } from '../config/db.js';

export async function recordAudit({ actorUserId = null, action, entityType, entityId = null, metadata = null }) {
  try {
    await query(
      `INSERT INTO audit_logs (id, actor_user_id, action, entity_type, entity_id, metadata)
       VALUES (?, ?, ?, ?, ?, ?)`,
      [randomUUID(), actorUserId, action, entityType, entityId, metadata ? JSON.stringify(metadata) : null],
    );
  } catch (err) {
    console.warn('[audit] Failed to record audit log:', err instanceof Error ? err.message : err);
  }
}
