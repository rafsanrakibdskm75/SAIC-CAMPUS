import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import multer from 'multer';
import { env } from '../config/env.js';

const storageRoot = path.resolve(process.cwd(), env.STORAGE_LOCAL_ROOT);
fs.mkdirSync(storageRoot, { recursive: true });

const ALLOWED_MIME = new Set([
  'image/jpeg',
  'image/png',
  'image/webp',
  'application/pdf',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'text/plain',
]);

export function createUploadMiddleware({ folder = 'uploads', maxBytes = 25 * 1024 * 1024 } = {}) {
  const destDir = path.join(storageRoot, folder);
  fs.mkdirSync(destDir, { recursive: true });

  const storage = multer.diskStorage({
    destination: (_req, _file, cb) => cb(null, destDir),
    filename: (_req, file, cb) => {
      const ext = path.extname(file.originalname || '').toLowerCase().slice(0, 10);
      cb(null, `${Date.now()}-${crypto.randomUUID()}${ext}`);
    },
  });

  return multer({
    storage,
    limits: { fileSize: maxBytes },
    fileFilter: (_req, file, cb) => {
      if (!ALLOWED_MIME.has(file.mimetype)) {
        return cb(new Error(`Unsupported file type: ${file.mimetype}`));
      }
      cb(null, true);
    },
  });
}

export function verifyUploadedFileMagicBytes(absPath, mimeType) {
  const fd = fs.openSync(absPath, 'r');
  try {
    const buf = Buffer.alloc(12);
    const bytesRead = fs.readSync(fd, buf, 0, 12, 0);
    if (bytesRead < 4) return false;

    if (mimeType === 'image/jpeg') return buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff;
    if (mimeType === 'image/png') return buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47;
    if (mimeType === 'image/webp') return buf.toString('ascii', 0, 4) === 'RIFF' && buf.toString('ascii', 8, 12) === 'WEBP';
    if (mimeType === 'application/pdf') return buf.toString('ascii', 0, 4) === '%PDF';
    if (
      mimeType === 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' ||
      mimeType === 'application/vnd.openxmlformats-officedocument.presentationml.presentation'
    ) {
      return buf[0] === 0x50 && buf[1] === 0x4b && (buf[2] === 0x03 || buf[2] === 0x05);
    }
    if (mimeType === 'text/plain' || mimeType === 'application/msword' || mimeType === 'application/vnd.ms-powerpoint') {
      return true;
    }
    return false;
  } finally {
    fs.closeSync(fd);
  }
}

export function toStorageKey(absPath) {
  return path.relative(storageRoot, absPath).split(path.sep).join('/');
}

export function resolveStoragePath(storageKey) {
  const normalized = storageKey.replace(/^\/+/, '');
  const fullPath = path.resolve(storageRoot, normalized);
  if (!fullPath.startsWith(storageRoot)) {
    throw new Error('Invalid storage path');
  }
  return fullPath;
}

export function createSignedDownloadUrl(storageKey, fileName = '') {
  const exp = Math.floor(Date.now() / 1000) + env.STORAGE_SIGNED_URL_TTL_SECONDS;
  const payload = `${storageKey}|${exp}`;
  const sig = crypto
    .createHmac('sha256', env.STORAGE_SIGNING_SECRET)
    .update(payload)
    .digest('hex');
  const params = new URLSearchParams({ key: storageKey, exp: String(exp), sig });
  if (fileName) params.set('name', fileName);
  return `/api/v1/storage/download?${params.toString()}`;
}

export function verifySignedDownload(storageKey, exp, sig) {
  const expNum = Number(exp);
  if (!storageKey || !Number.isFinite(expNum) || Date.now() / 1000 > expNum) {
    return false;
  }
  const expected = crypto
    .createHmac('sha256', env.STORAGE_SIGNING_SECRET)
    .update(`${storageKey}|${expNum}`)
    .digest('hex');
  const a = Buffer.from(expected, 'utf8');
  const b = Buffer.from(String(sig || ''), 'utf8');
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}
