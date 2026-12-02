import fs from 'node:fs';
import { Router } from 'express';
import { checkDbHealth } from '../config/db.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { getSmtpStatus } from '../services/smtp.service.js';
import { resolveStoragePath, verifySignedDownload } from '../services/storage.service.js';

export const healthRouter = Router();

healthRouter.get(
  '/health',
  asyncHandler(async (_req, res) => {
    const db = await checkDbHealth();
    const smtp = getSmtpStatus();
    return ok(res, {
      status: db.ok ? 'ok' : 'degraded',
      service: 'saic-campus-backend',
      timestampUtc: new Date().toISOString(),
      database: db,
      smtp: { driver: smtp.driver, configured: smtp.configured },
      storageDriver: 'local',
    });
  }),
);

healthRouter.get('/storage/download', (req, res) => {
  const { key, exp, sig, name } = req.query;
  if (!verifySignedDownload(String(key || ''), exp, sig)) {
    return fail(res, 403, 'INVALID_SIGNATURE', 'Signed download link is invalid or expired');
  }
  try {
    const absPath = resolveStoragePath(String(key));
    if (!fs.existsSync(absPath)) {
      return fail(res, 404, 'FILE_NOT_FOUND', 'Requested file not found');
    }
    res.setHeader('Cache-Control', 'private, no-store');
    if (name) {
      res.setHeader('Content-Disposition', `inline; filename="${String(name).replace(/"/g, '')}"`);
    }
    return fs.createReadStream(absPath).pipe(res);
  } catch {
    return fail(res, 400, 'INVALID_PATH', 'Invalid storage key');
  }
});
