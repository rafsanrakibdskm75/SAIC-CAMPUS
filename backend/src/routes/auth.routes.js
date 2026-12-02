import crypto from 'node:crypto';
import fs from 'node:fs';
import bcrypt from 'bcryptjs';
import { Router } from 'express';
import { z } from 'zod';
import { query, queryOne, withTransaction } from '../config/db.js';
import { env } from '../config/env.js';
import {
  clearWebSessionCookie,
  invalidateUserAuthCache,
  loadAuthUser,
  requireAuth,
  setWebSessionCookie,
  signAccessToken,
} from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import {
  authLoginLimiter,
  authRecoveryLimiter,
  checkAccountLockout,
  clearFailedLogins,
  recordFailedLogin,
  registerLimiter,
} from '../middleware/security.middleware.js';
import { recordAudit } from '../services/audit.service.js';
import { sendEmail } from '../services/smtp.service.js';
import {
  createUploadMiddleware,
  toStorageKey,
  verifyUploadedFileMagicBytes,
} from '../services/storage.service.js';

export const authRouter = Router();
const uploadCollegeId = createUploadMiddleware({ folder: 'college-ids', maxBytes: 5 * 1024 * 1024 });

function hashRefreshToken(raw) {
  return crypto.createHash('sha256').update(raw).digest('hex');
}

async function issueTokenPair(user, req, familyId = crypto.randomUUID()) {
  const accessToken = signAccessToken(user);
  const rawRefresh = crypto.randomBytes(48).toString('base64url');
  const tokenHash = hashRefreshToken(rawRefresh);
  const expiresAt = new Date(Date.now() + env.JWT_REFRESH_TTL_DAYS * 86400 * 1000);

  await query(
    `INSERT INTO refresh_sessions (id, user_id, family_id, token_hash, user_agent, ip_address, expires_at)
     VALUES (?, ?, ?, ?, ?, ?, ?)`,
    [
      crypto.randomUUID(),
      user.id,
      familyId,
      tokenHash,
      (req.headers['user-agent'] || '').slice(0, 250),
      (req.ip || '').slice(0, 60),
      expiresAt,
    ],
  );

  return { accessToken, refreshToken: rawRefresh };
}

authRouter.post(
  '/auth/login',
  authLoginLimiter,
  asyncHandler(async (req, res) => {
    const schema = z.object({
      email: z.string().email(),
      password: z.string().min(6),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Valid email and password are required');
    }

    const email = parsed.data.email.trim().toLowerCase();
    if (checkAccountLockout(email)) {
      return fail(
        res,
        429,
        'ACCOUNT_LOCKED',
        'Account temporarily locked after repeated failed login attempts. Try again in 15 minutes.',
      );
    }

    const user = await queryOne(
      'SELECT id, email, full_name, password_hash, account_status, token_version, is_active FROM users WHERE email = ?',
      [email],
    );
    if (!user || !user.is_active) {
      recordFailedLogin(email);
      return fail(res, 401, 'INVALID_CREDENTIALS', 'Invalid email or password');
    }
    const valid = await bcrypt.compare(parsed.data.password, user.password_hash);
    if (!valid) {
      recordFailedLogin(email);
      return fail(res, 401, 'INVALID_CREDENTIALS', 'Invalid email or password');
    }
    clearFailedLogins(email);
    if (user.account_status === 'SUSPENDED' || user.account_status === 'DEACTIVATED') {
      return fail(res, 403, 'ACCOUNT_DISABLED', `Account is ${user.account_status}`);
    }

    await query('UPDATE users SET last_login_at = NOW(3) WHERE id = ?', [user.id]);
    const tokens = await issueTokenPair(user, req);
    const authUser = await loadAuthUser(user.id, user.token_version);
    setWebSessionCookie(res, tokens.accessToken);

    return ok(res, { ...tokens, user: authUser });
  }),
);

authRouter.post(
  '/auth/refresh',
  asyncHandler(async (req, res) => {
    const rawRefresh = String(req.body?.refreshToken || '').trim();
    if (!rawRefresh) {
      return fail(res, 400, 'VALIDATION_ERROR', 'refreshToken is required');
    }
    const tokenHash = hashRefreshToken(rawRefresh);
    const session = await queryOne(
      'SELECT * FROM refresh_sessions WHERE token_hash = ?',
      [tokenHash],
    );
    if (!session) {
      return fail(res, 401, 'INVALID_REFRESH_TOKEN', 'Refresh session not found');
    }
    if (session.revoked_at || new Date(session.expires_at) < new Date()) {
      await query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE family_id = ? AND revoked_at IS NULL', [
        session.family_id,
      ]);
      return fail(res, 401, 'TOKEN_REVOKED', 'Refresh token expired or revoked');
    }

    const user = await queryOne(
      'SELECT id, token_version, is_active, account_status FROM users WHERE id = ?',
      [session.user_id],
    );
    if (!user || !user.is_active || user.account_status === 'SUSPENDED' || user.account_status === 'DEACTIVATED') {
      return fail(res, 401, 'UNAUTHORIZED', 'Account is no longer active');
    }

    await query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE id = ?', [session.id]);
    const tokens = await issueTokenPair(user, req, session.family_id);
    setWebSessionCookie(res, tokens.accessToken);
    return ok(res, tokens);
  }),
);

authRouter.post(
  '/auth/logout',
  asyncHandler(async (req, res) => {
    const rawRefresh = String(req.body?.refreshToken || '').trim();
    if (rawRefresh) {
      await query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE token_hash = ?', [
        hashRefreshToken(rawRefresh),
      ]);
    }
    clearWebSessionCookie(res);
    return ok(res, { loggedOut: true });
  }),
);

authRouter.get(
  '/auth/me',
  requireAuth,
  asyncHandler(async (req, res) => {
    return ok(res, { user: req.user });
  }),
);

authRouter.patch(
  '/auth/me/profile',
  requireAuth,
  asyncHandler(async (req, res) => {
    const phone = req.body?.phone ? String(req.body.phone).trim() : null;
    await query('UPDATE users SET phone = ? WHERE id = ?', [phone, req.user.id]);
    invalidateUserAuthCache(req.user.id);
    const updated = await loadAuthUser(req.user.id, req.user.tokenVersion);
    return ok(res, { user: updated });
  }),
);

authRouter.post(
  '/auth/me/change-password',
  requireAuth,
  asyncHandler(async (req, res) => {
    const schema = z.object({
      currentPassword: z.string().min(6),
      newPassword: z.string().min(8),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'currentPassword and newPassword (min 8 chars) are required');
    }
    const row = await queryOne('SELECT password_hash FROM users WHERE id = ?', [req.user.id]);
    const matches = await bcrypt.compare(parsed.data.currentPassword, row.password_hash);
    if (!matches) {
      return fail(res, 400, 'INVALID_PASSWORD', 'Current password is incorrect');
    }
    const newHash = await bcrypt.hash(parsed.data.newPassword, 10);
    await query('UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ?', [
      newHash,
      req.user.id,
    ]);
    await query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [
      req.user.id,
    ]);
    invalidateUserAuthCache(req.user.id);
    return ok(res, { changed: true });
  }),
);

authRouter.post(
  '/auth/register/student',
  registerLimiter,
  uploadCollegeId.single('collegeIdImage'),
  asyncHandler(async (req, res) => {
    const schema = z.object({
      fullName: z.string().min(2).max(160),
      email: z.string().email(),
      phone: z.string().optional(),
      password: z.string().min(8),
      studentIdNumber: z.string().min(2).max(64),
      programId: z.string().uuid(),
      departmentId: z.string().uuid(),
      sessionId: z.string().uuid(),
      batchId: z.string().uuid(),
      sectionId: z.string().uuid(),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      if (req.file?.path) fs.rmSync(req.file.path, { force: true });
      return fail(res, 400, 'VALIDATION_ERROR', 'Invalid student registration fields', parsed.error.flatten().fieldErrors);
    }
    if (!req.file) {
      return fail(res, 400, 'MISSING_COLLEGE_ID', 'College ID image is required');
    }
    if (!verifyUploadedFileMagicBytes(req.file.path, req.file.mimetype)) {
      fs.rmSync(req.file.path, { force: true });
      return fail(res, 400, 'INVALID_FILE_SIGNATURE', 'Uploaded file signature does not match an allowed image/PDF type');
    }

    const data = parsed.data;
    const email = data.email.trim().toLowerCase();
    const existing = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (existing) {
      return fail(res, 409, 'EMAIL_EXISTS', 'An account with this email already exists');
    }

    const passwordHash = await bcrypt.hash(data.password, 10);
    const storageKey = toStorageKey(req.file.path);

    const created = await withTransaction(async (tx) => {
      const userId = crypto.randomUUID();
      const profileId = crypto.randomUUID();
      const verifId = crypto.randomUUID();

      await tx.query(
        `INSERT INTO users (id, email, phone, full_name, password_hash, account_status, is_active)
         VALUES (?, ?, ?, ?, ?, 'PENDING_VERIFICATION', 1)`,
        [userId, email, data.phone?.trim() || null, data.fullName.trim(), passwordHash],
      );

      const studentRole = await tx.queryOne('SELECT id FROM roles WHERE code = ?', ['STUDENT']);
      if (studentRole) {
        await tx.query('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [userId, studentRole.id]);
      }

      await tx.query(
        `INSERT INTO student_profiles (id, user_id, student_id_number, program_id, department_id, session_id, batch_id, section_id)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
        [profileId, userId, data.studentIdNumber.trim(), data.programId, data.departmentId, data.sessionId, data.batchId, data.sectionId],
      );

      await tx.query(
        `INSERT INTO verification_requests (id, student_profile_id, submitted_student_id, college_id_storage_key, status)
         VALUES (?, ?, ?, ?, 'PENDING_VERIFICATION')`,
        [verifId, profileId, data.studentIdNumber.trim(), storageKey],
      );

      return { userId, profileId, verifId };
    });

    await recordAudit({
      actorUserId: created.userId,
      action: 'STUDENT_REGISTERED',
      entityType: 'student_profile',
      entityId: created.profileId,
      metadata: { studentIdNumber: data.studentIdNumber },
    });

    // Fire-and-forget welcome SMTP email
    void sendEmail({
      to: email,
      subject: 'SAIC CAMPUS — Registration Received',
      body: `Hello ${data.fullName},\n\nYour SAIC CAMPUS student registration (ID: ${data.studentIdNumber}) has been received and is pending administrator verification.\n\nYou will receive an email once your account is verified.`,
    }).catch(() => {});

    const tokens = await issueTokenPair({ id: created.userId, token_version: 1 }, req);
    const authUser = await loadAuthUser(created.userId, 1);
    setWebSessionCookie(res, tokens.accessToken);
    return ok(res, { ...tokens, user: authUser, verificationRequestId: created.verifId }, 201);
  }),
);

// ───────────────────── SECURITY, PASSWORD RECOVERY & SESSIONS ─────────────────────
function generateSixDigitCode() {
  return String(crypto.randomInt(100000, 1000000));
}

function hashCode(code) {
  return crypto.createHash('sha256').update(String(code).trim()).digest('hex');
}

authRouter.post(
  '/auth/forgot-password',
  authRecoveryLimiter,
  asyncHandler(async (req, res) => {
    const parsed = z.object({ email: z.string().email() }).safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Please enter a valid email address');
    }
    const email = parsed.data.email.trim().toLowerCase();
    const user = await queryOne('SELECT id, full_name, email, is_active FROM users WHERE email = ?', [email]);

    if (user && user.is_active) {
      const code = generateSixDigitCode();
      const expiresAt = new Date(Date.now() + 15 * 60 * 1000);
      await query(
        "UPDATE security_tokens SET used_at = NOW(3) WHERE user_id = ? AND purpose = 'PASSWORD_RESET' AND used_at IS NULL",
        [user.id],
      );
      await query(
        `INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
         VALUES (?, ?, 'PASSWORD_RESET', ?, ?)`,
        [crypto.randomUUID(), user.id, hashCode(code), expiresAt],
      );
      await recordAudit({
        actorUserId: user.id,
        action: 'PASSWORD_RESET_REQUESTED',
        entityType: 'user',
        entityId: user.id,
      });
      void sendEmail({
        to: user.email,
        subject: 'SAIC CAMPUS — Password Reset Code',
        body: `Hello ${user.full_name},\n\nYour password reset verification code is: ${code}\n\nThis code expires in 15 minutes. If you did not request a password reset, you can safely ignore this email.`,
      }).catch(() => {});
    }

    // Anti-enumeration: always return the same neutral message
    return ok(res, {
      sent: true,
      message: 'If an active account exists for this email, a 6-digit reset code has been sent.',
    });
  }),
);

authRouter.post(
  '/auth/reset-password',
  authRecoveryLimiter,
  asyncHandler(async (req, res) => {
    const parsed = z
      .object({
        email: z.string().email(),
        code: z.string().min(6).max(12),
        newPassword: z.string().min(8),
      })
      .safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Valid email, 6-digit code, and newPassword (min 8 chars) are required');
    }

    const email = parsed.data.email.trim().toLowerCase();
    const user = await queryOne('SELECT id, full_name, email FROM users WHERE email = ? AND is_active = 1', [email]);
    if (!user) {
      return fail(res, 400, 'INVALID_CODE', 'Invalid or expired reset code');
    }

    const tokenRow = await queryOne(
      `SELECT id FROM security_tokens
       WHERE user_id = ? AND purpose = 'PASSWORD_RESET' AND code_hash = ? AND used_at IS NULL AND expires_at > NOW(3)
       ORDER BY created_at DESC LIMIT 1`,
      [user.id, hashCode(parsed.data.code)],
    );
    if (!tokenRow) {
      return fail(res, 400, 'INVALID_CODE', 'Invalid or expired reset code');
    }

    const newHash = await bcrypt.hash(parsed.data.newPassword, 10);
    await withTransaction(async (tx) => {
      await tx.query('UPDATE security_tokens SET used_at = NOW(3) WHERE id = ?', [tokenRow.id]);
      await tx.query('UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ?', [
        newHash,
        user.id,
      ]);
      await tx.query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [
        user.id,
      ]);
    });

    invalidateUserAuthCache(user.id);
    await recordAudit({
      actorUserId: user.id,
      action: 'PASSWORD_RESET_COMPLETED',
      entityType: 'user',
      entityId: user.id,
    });

    void sendEmail({
      to: user.email,
      subject: 'SAIC CAMPUS — Password Changed',
      body: `Hello ${user.full_name},\n\nYour SAIC CAMPUS password was successfully reset and all previous sessions have been signed out.\n\nIf you did not perform this change, contact campus administration immediately.`,
    }).catch(() => {});

    return ok(res, { reset: true, message: 'Password reset successfully. Please sign in with your new password.' });
  }),
);

authRouter.post(
  '/auth/resend-verification',
  authRecoveryLimiter,
  asyncHandler(async (req, res) => {
    const parsed = z.object({ email: z.string().email() }).safeParse(req.body);
    if (!parsed.success) return fail(res, 400, 'VALIDATION_ERROR', 'Valid email is required');

    const email = parsed.data.email.trim().toLowerCase();
    const user = await queryOne('SELECT id, full_name, email, email_verified_at FROM users WHERE email = ?', [email]);
    if (user && !user.email_verified_at) {
      const code = generateSixDigitCode();
      const expiresAt = new Date(Date.now() + 30 * 60 * 1000);
      await query(
        "UPDATE security_tokens SET used_at = NOW(3) WHERE user_id = ? AND purpose = 'EMAIL_VERIFY' AND used_at IS NULL",
        [user.id],
      );
      await query(
        `INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
         VALUES (?, ?, 'EMAIL_VERIFY', ?, ?)`,
        [crypto.randomUUID(), user.id, hashCode(code), expiresAt],
      );
      void sendEmail({
        to: user.email,
        subject: 'SAIC CAMPUS — Email Verification Code',
        body: `Hello ${user.full_name},\n\nYour SAIC CAMPUS email verification code is: ${code}\n\nThis code expires in 30 minutes.`,
      }).catch(() => {});
    }
    return ok(res, {
      sent: true,
      message: 'If this email is awaiting verification, a 6-digit verification code has been sent.',
    });
  }),
);

authRouter.post(
  '/auth/verify-email',
  authRecoveryLimiter,
  asyncHandler(async (req, res) => {
    const parsed = z.object({ email: z.string().email(), code: z.string().min(6).max(12) }).safeParse(req.body);
    if (!parsed.success) return fail(res, 400, 'VALIDATION_ERROR', 'Valid email and 6-digit code are required');

    const email = parsed.data.email.trim().toLowerCase();
    const user = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (!user) return fail(res, 400, 'INVALID_CODE', 'Invalid or expired verification code');

    const tokenRow = await queryOne(
      `SELECT id FROM security_tokens
       WHERE user_id = ? AND purpose = 'EMAIL_VERIFY' AND code_hash = ? AND used_at IS NULL AND expires_at > NOW(3)
       ORDER BY created_at DESC LIMIT 1`,
      [user.id, hashCode(parsed.data.code)],
    );
    if (!tokenRow) return fail(res, 400, 'INVALID_CODE', 'Invalid or expired verification code');

    await withTransaction(async (tx) => {
      await tx.query('UPDATE security_tokens SET used_at = NOW(3) WHERE id = ?', [tokenRow.id]);
      await tx.query('UPDATE users SET email_verified_at = NOW(3) WHERE id = ?', [user.id]);
    });
    invalidateUserAuthCache(user.id);
    await recordAudit({ actorUserId: user.id, action: 'EMAIL_VERIFIED', entityType: 'user', entityId: user.id });

    return ok(res, { verified: true, message: 'Your email address has been verified.' });
  }),
);

authRouter.get(
  '/auth/sessions',
  requireAuth,
  asyncHandler(async (req, res) => {
    const sessions = await query(
      `SELECT id, user_agent, ip_address, expires_at, revoked_at, created_at
       FROM refresh_sessions
       WHERE user_id = ? AND revoked_at IS NULL AND expires_at > NOW(3)
       ORDER BY created_at DESC LIMIT 25`,
      [req.user.id],
    );
    return ok(res, { sessions });
  }),
);

authRouter.delete(
  '/auth/sessions/:id',
  requireAuth,
  asyncHandler(async (req, res) => {
    await query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE id = ? AND user_id = ?', [
      req.params.id,
      req.user.id,
    ]);
    await recordAudit({
      actorUserId: req.user.id,
      action: 'SESSION_REVOKED',
      entityType: 'refresh_session',
      entityId: req.params.id,
    });
    return ok(res, { revoked: true, id: req.params.id });
  }),
);

authRouter.post(
  '/auth/sessions/revoke-all',
  requireAuth,
  asyncHandler(async (req, res) => {
    await withTransaction(async (tx) => {
      await tx.query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [
        req.user.id,
      ]);
      await tx.query('UPDATE users SET token_version = token_version + 1 WHERE id = ?', [req.user.id]);
    });
    invalidateUserAuthCache(req.user.id);
    await recordAudit({
      actorUserId: req.user.id,
      action: 'ALL_SESSIONS_REVOKED',
      entityType: 'user',
      entityId: req.user.id,
    });
    return ok(res, { revokedAll: true });
  }),
);

authRouter.get(
  '/auth/security-events',
  requireAuth,
  asyncHandler(async (req, res) => {
    const events = await query(
      `SELECT id, action, entity_type, entity_id, created_at
       FROM audit_logs
       WHERE actor_user_id = ?
       ORDER BY created_at DESC LIMIT 20`,
      [req.user.id],
    );
    return ok(res, { events });
  }),
);
