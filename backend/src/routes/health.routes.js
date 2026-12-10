import fs from 'node:fs';
import { Router } from 'express';
import { checkDbHealth } from '../config/db.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import { getSmtpStatus } from '../services/smtp.service.js';
import { resolveStoragePath, verifySignedDownload } from '../services/storage.service.js';

export const healthRouter = Router();
export const rootHealthRouter = Router();

function sanitizeHostHeader(rawHost) {
  const host = String(rawHost || '').trim().toLowerCase();
  if (!host || !/^[a-z0-9.-]+(:\d{1,5})?$/.test(host)) {
    return 'unknown';
  }
  return host;
}

const healthHandler = asyncHandler(async (_req, res) => {
  const db = await checkDbHealth();
  const smtp = getSmtpStatus();
  res.setHeader('Cache-Control', 'no-store');

  // Security: Never expose internal DB name, internal DB host, or server IPs.
  const payload = {
    status: db.ok ? 'ok' : 'degraded',
    service: 'saic-campus-backend',
    timestampUtc: new Date().toISOString(),
    database: db.ok ? 'connected' : 'disconnected',
    smtp: { configured: Boolean(smtp.configured) },
    storageDriver: 'local',
    uptimeSeconds: Math.floor(process.uptime()),
  };

  if (!db.ok) {
    return res.status(503).json({ success: false, data: payload, error: { code: 'SERVICE_DEGRADED', message: 'Backend dependency unavailable' } });
  }
  return ok(res, payload);
});

const dnsHealthHandler = asyncHandler(async (req, res) => {
  res.setHeader('Cache-Control', 'no-store');
  const forwardedProto = String(req.headers['x-forwarded-proto'] || '')
    .split(',')[0]
    .trim()
    .toLowerCase();
  const protocol = forwardedProto === 'https' || req.secure ? 'https' : 'http';

  return ok(res, {
    status: 'ok',
    service: 'saic-campus-backend',
    host: sanitizeHostHeader(req.headers['x-forwarded-host'] || req.headers.host),
    protocol,
    tlsTerminated: protocol === 'https',
    dohRecommended: ['cloudflare', 'google'],
    timestampUtc: new Date().toISOString(),
  });
});

healthRouter.get('/health', healthHandler);
healthRouter.get('/health/dns', dnsHealthHandler);
rootHealthRouter.get('/health', healthHandler);
rootHealthRouter.get('/health/dns', dnsHealthHandler);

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
