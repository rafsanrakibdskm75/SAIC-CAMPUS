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
  requireSuperAdmin,
  setWebSessionCookie,
  signAccessToken,
} from '../middleware/auth.middleware.js';
import { asyncHandler, fail, ok } from '../middleware/response.js';
import {
  authLoginLimiter,
  authRecoveryLimiter,
  checkAccountLockout,
  checkOtpLockout,
  checkRecoveryRequestGuard,
  clearFailedLogins,
  clearFailedOtp,
  recordFailedLogin,
  recordFailedOtp,
  recordRecoveryRequest,
  registerLimiter,
  validatePasswordStrength,
} from '../middleware/security.middleware.js';
import { recordAudit } from '../services/audit.service.js';
import {
  sendAccountLockoutAlert,
  sendAdminPendingTeacherEmail,
  sendEmailVerificationCode,
  sendPasswordChangedAlert,
  sendPasswordResetCode,
  sendSessionsRevokedAlert,
  sendWelcomeEmail,
} from '../services/mail-templates.service.js';
import { loadPlatformSettings } from './admin.routes.js';
import {
  createUploadMiddleware,
  toStorageKey,
  verifyUploadedFileMagicBytes,
} from '../services/storage.service.js';

export const authRouter = Router();
const uploadCollegeId = createUploadMiddleware({ folder: 'college-ids', maxBytes: 5 * 1024 * 1024 });
const uploadAvatar = createUploadMiddleware({ folder: 'avatars', maxBytes: 5 * 1024 * 1024 });

function hashRefreshToken(raw) {
  return crypto.createHash('sha256').update(raw).digest('hex');
}

async function issueTokenPair(user, req, familyId = crypto.randomUUID(), ttlDays = env.JWT_REFRESH_TTL_DAYS) {
  const accessToken = signAccessToken(user);
  const rawRefresh = crypto.randomBytes(48).toString('base64url');
  const tokenHash = hashRefreshToken(rawRefresh);
  const expiresAt = new Date(Date.now() + ttlDays * 86400 * 1000);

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
      rememberMe: z.boolean().optional().default(true),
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
      const lockState = recordFailedLogin(email);
      if (lockState.justLocked) {
        void sendAccountLockoutAlert({
          to: user.email,
          fullName: user.full_name,
          ipAddress: req.ip || '',
        }).catch(() => {});
      }
      return fail(res, 401, 'INVALID_CREDENTIALS', 'Invalid email or password');
    }
    clearFailedLogins(email);
    if (user.account_status === 'SUSPENDED' || user.account_status === 'DEACTIVATED') {
      return fail(res, 403, 'ACCOUNT_DISABLED', `Account is ${user.account_status}`);
    }

    await query('UPDATE users SET last_login_at = NOW(3) WHERE id = ?', [user.id]);
    const refreshDays = parsed.data.rememberMe ? Math.max(env.JWT_REFRESH_TTL_DAYS, 30) : 1;
    const tokens = await issueTokenPair(user, req, crypto.randomUUID(), refreshDays);
    const authUser = await loadAuthUser(user.id, user.token_version);
    setWebSessionCookie(res, tokens.accessToken);

    return ok(res, { ...tokens, user: authUser, rememberMe: parsed.data.rememberMe });
  }),
);

// ───────────────────── BIOMETRIC / FINGERPRINT LOGIN (ENROLL AFTER FIRST LOGIN) ─────────────────────
authRouter.get(
  '/auth/biometric/status',
  requireAuth,
  asyncHandler(async (req, res) => {
    const devices = await query(
      `SELECT id, device_label, last_used_at, created_at
       FROM biometric_credentials
       WHERE user_id = ? AND revoked_at IS NULL
       ORDER BY created_at DESC`,
      [req.user.id],
    ).catch(() => []);
    return ok(res, { enabled: devices.length > 0, count: devices.length, devices });
  }),
);

authRouter.post(
  '/auth/biometric/enroll',
  requireAuth,
  asyncHandler(async (req, res) => {
    const deviceLabel = String(req.body?.deviceLabel || req.headers['user-agent'] || 'Campus Device').slice(0, 120);
    const rawToken = crypto.randomBytes(48).toString('base64url');
    const credHash = hashRefreshToken(rawToken);
    const id = crypto.randomUUID();

    await query(
      `INSERT INTO biometric_credentials (id, user_id, device_label, credential_hash)
       VALUES (?, ?, ?, ?)`,
      [id, req.user.id, deviceLabel, credHash],
    );

    await recordAudit({
      actorUserId: req.user.id,
      action: 'BIOMETRIC_ENROLLED',
      entityType: 'biometric_credential',
      entityId: id,
      metadata: { deviceLabel },
    });

    return ok(
      res,
      {
        credentialId: id,
        biometricToken: rawToken,
        email: req.user.email,
        deviceLabel,
      },
      201,
    );
  }),
);

authRouter.delete(
  '/auth/biometric/disable',
  requireAuth,
  asyncHandler(async (req, res) => {
    await query('UPDATE biometric_credentials SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [
      req.user.id,
    ]);
    await recordAudit({
      actorUserId: req.user.id,
      action: 'BIOMETRIC_DISABLED',
      entityType: 'user',
      entityId: req.user.id,
    });
    return ok(res, { disabled: true });
  }),
);

authRouter.post(
  '/auth/biometric/login',
  authLoginLimiter,
  asyncHandler(async (req, res) => {
    const parsed = z
      .object({
        email: z.string().email(),
        biometricToken: z.string().min(20),
      })
      .safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Valid email and biometric token are required');
    }
    const email = parsed.data.email.trim().toLowerCase();
    if (checkAccountLockout(email)) {
      return fail(res, 429, 'ACCOUNT_LOCKED', 'Account temporarily locked. Please wait 15 minutes.');
    }

    const user = await queryOne(
      'SELECT id, email, full_name, account_status, token_version, is_active FROM users WHERE email = ?',
      [email],
    );
    if (!user || !user.is_active) {
      return fail(res, 401, 'INVALID_BIOMETRIC', 'Fingerprint credential is not recognized on this account');
    }
    if (user.account_status === 'SUSPENDED' || user.account_status === 'DEACTIVATED') {
      return fail(res, 403, 'ACCOUNT_DISABLED', `Account is ${user.account_status}`);
    }

    const credHash = hashRefreshToken(parsed.data.biometricToken);
    const cred = await queryOne(
      `SELECT id FROM biometric_credentials
       WHERE user_id = ? AND credential_hash = ? AND revoked_at IS NULL
       LIMIT 1`,
      [user.id, credHash],
    );
    if (!cred) {
      return fail(res, 401, 'INVALID_BIOMETRIC', 'Fingerprint login was revoked or expired. Please sign in with password.');
    }

    await query('UPDATE biometric_credentials SET last_used_at = NOW(3) WHERE id = ?', [cred.id]);
    await query('UPDATE users SET last_login_at = NOW(3) WHERE id = ?', [user.id]);
    const tokens = await issueTokenPair(user, req, crypto.randomUUID(), Math.max(env.JWT_REFRESH_TTL_DAYS, 30));
    const authUser = await loadAuthUser(user.id, user.token_version);
    setWebSessionCookie(res, tokens.accessToken);

    await recordAudit({
      actorUserId: user.id,
      action: 'BIOMETRIC_LOGIN_SUCCESS',
      entityType: 'biometric_credential',
      entityId: cred.id,
    });

    return ok(res, { ...tokens, user: authUser, biometric: true });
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

const VALID_BLOOD_GROUPS = new Set(['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']);

authRouter.patch(
  '/auth/me/profile',
  requireAuth,
  asyncHandler(async (req, res) => {
    const isAdminActor =
      req.user.roles.includes('SUPER_ADMIN') || req.user.roles.includes('ADMIN');
    const isLocked = Boolean(req.user.idCardLocked) && !isAdminActor;

    const rawRoll = req.body?.studentIdNumber ?? req.body?.boardRoll;
    const tryingToEditLockedFields =
      (req.body?.fullName !== undefined &&
        String(req.body.fullName).trim() !== String(req.user.fullName || '').trim()) ||
      (req.body?.bloodGroup !== undefined &&
        String(req.body.bloodGroup || '').trim().toUpperCase() !== String(req.user.bloodGroup || '').trim().toUpperCase()) ||
      (rawRoll !== undefined &&
        String(rawRoll).trim() !== String(req.user.studentIdNumber || '').trim());

    if (isLocked && tryingToEditLockedFields) {
      return fail(
        res,
        403,
        'ID_CARD_LOCKED',
        'Your ID card is permanently saved. Only an Admin or Super Admin can modify Name, ID No, Blood Group, or Photo.',
      );
    }

    const updates = [];
    const params = [];

    if (!isLocked && req.body?.fullName !== undefined && String(req.body.fullName).trim().length >= 2) {
      updates.push('full_name = ?');
      params.push(String(req.body.fullName).trim().slice(0, 160));
    }
    if (!isLocked && req.body?.bloodGroup !== undefined) {
      const bg = String(req.body.bloodGroup || '').trim().toUpperCase();
      if (bg && !VALID_BLOOD_GROUPS.has(bg)) {
        return fail(res, 400, 'VALIDATION_ERROR', 'Invalid blood group. Choose A+, A-, B+, B-, AB+, AB-, O+, or O-.');
      }
      updates.push('blood_group = ?');
      params.push(bg || null);
    }
    if (req.body?.phone !== undefined) {
      updates.push('phone = ?');
      params.push(req.body.phone ? String(req.body.phone).trim().slice(0, 32) : null);
    }
    if (req.body?.address !== undefined) {
      updates.push('address = ?');
      params.push(req.body.address ? String(req.body.address).trim().slice(0, 255) : null);
    }
    if (req.body?.bio !== undefined) {
      updates.push('bio = ?');
      params.push(req.body.bio ? String(req.body.bio).trim().slice(0, 255) : null);
    }
    if (req.body?.dateOfBirth !== undefined) {
      const dob = String(req.body.dateOfBirth || '').trim();
      updates.push('date_of_birth = ?');
      params.push(/^\d{4}-\d{2}-\d{2}$/.test(dob) ? dob : null);
    }

    if (updates.length) {
      await query(`UPDATE users SET ${updates.join(', ')} WHERE id = ?`, [...params, req.user.id]);
    }

    if (!isLocked && rawRoll !== undefined && String(rawRoll).trim().length >= 2) {
      const roll = String(rawRoll).trim().slice(0, 64);
      await query('UPDATE student_profiles SET student_id_number = ? WHERE user_id = ?', [roll, req.user.id]);
    }
    if (req.body?.guardianPhone !== undefined) {
      const gp = req.body.guardianPhone ? String(req.body.guardianPhone).trim().slice(0, 32) : null;
      await query('UPDATE student_profiles SET guardian_phone = ? WHERE user_id = ?', [gp, req.user.id]);
    }

    invalidateUserAuthCache(req.user.id);
    const updated = await loadAuthUser(req.user.id, req.user.tokenVersion);
    return ok(res, { user: updated });
  }),
);

authRouter.post(
  '/auth/me/avatar',
  requireAuth,
  uploadAvatar.single('avatar'),
  asyncHandler(async (req, res) => {
    const isAdminActor =
      req.user.roles.includes('SUPER_ADMIN') || req.user.roles.includes('ADMIN');
    if (req.user.idCardLocked && !isAdminActor) {
      if (req.file?.path) fs.rmSync(req.file.path, { force: true });
      return fail(
        res,
        403,
        'ID_CARD_LOCKED',
        'Your ID card photo is permanently saved. Only an Admin or Super Admin can change it.',
      );
    }
    if (!req.file) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Please choose a profile picture (JPG, PNG, or WebP)');
    }
    if (!verifyUploadedFileMagicBytes(req.file.path, req.file.mimetype)) {
      fs.rmSync(req.file.path, { force: true });
      return fail(res, 400, 'INVALID_FILE_SIGNATURE', 'Profile picture must be a valid JPG, PNG, or WebP image');
    }
    const key = toStorageKey(req.file.path);
    await query('UPDATE users SET avatar_storage_key = ? WHERE id = ?', [key, req.user.id]);
    invalidateUserAuthCache(req.user.id);
    const updated = await loadAuthUser(req.user.id, req.user.tokenVersion);
    return ok(res, { user: updated });
  }),
);

authRouter.post(
  '/auth/me/id-card/lock',
  requireAuth,
  asyncHandler(async (req, res) => {
    if (!req.user.fullName) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Full name is required before saving your ID card');
    }
    if (!req.user.bloodGroup) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Please set your Blood Group first before permanently saving your ID card');
    }
    await query('UPDATE users SET id_card_locked = 1, id_card_generated_at = NOW(3) WHERE id = ?', [req.user.id]);
    invalidateUserAuthCache(req.user.id);
    await recordAudit({
      actorUserId: req.user.id,
      action: 'ID_CARD_PERMANENTLY_SAVED',
      entityType: 'user',
      entityId: req.user.id,
    });
    const updated = await loadAuthUser(req.user.id, req.user.tokenVersion);
    return ok(res, { user: updated, locked: true });
  }),
);

authRouter.patch(
  '/admin/users/:userId/id-card',
  requireAuth,
  asyncHandler(async (req, res) => {
    const isAdminActor =
      req.user.roles.includes('SUPER_ADMIN') || req.user.roles.includes('ADMIN');
    if (!isAdminActor) {
      return fail(res, 403, 'FORBIDDEN', 'Only Admin or Super Admin can modify or unlock a user ID card');
    }
    const target = await queryOne('SELECT id FROM users WHERE id = ?', [req.params.userId]);
    if (!target) return fail(res, 404, 'NOT_FOUND', 'User not found');

    const updates = [];
    const params = [];
    if (req.body?.fullName !== undefined && String(req.body.fullName).trim().length >= 2) {
      updates.push('full_name = ?');
      params.push(String(req.body.fullName).trim().slice(0, 160));
    }
    if (req.body?.bloodGroup !== undefined) {
      const bg = String(req.body.bloodGroup || '').trim().toUpperCase();
      if (bg && !VALID_BLOOD_GROUPS.has(bg)) {
        return fail(res, 400, 'VALIDATION_ERROR', 'Invalid blood group');
      }
      updates.push('blood_group = ?');
      params.push(bg || null);
    }
    if (typeof req.body?.idCardLocked === 'boolean') {
      updates.push('id_card_locked = ?');
      params.push(req.body.idCardLocked ? 1 : 0);
    }
    if (updates.length) {
      await query(`UPDATE users SET ${updates.join(', ')} WHERE id = ?`, [...params, target.id]);
    }
    if (req.body?.studentIdNumber !== undefined && String(req.body.studentIdNumber).trim().length >= 2) {
      await query('UPDATE student_profiles SET student_id_number = ? WHERE user_id = ?', [
        String(req.body.studentIdNumber).trim().slice(0, 64),
        target.id,
      ]);
    }
    invalidateUserAuthCache(target.id);
    await recordAudit({
      actorUserId: req.user.id,
      action: 'ADMIN_ID_CARD_UPDATED',
      entityType: 'user',
      entityId: target.id,
      metadata: {
        fullName: req.body?.fullName,
        bloodGroup: req.body?.bloodGroup,
        idCardLocked: req.body?.idCardLocked,
      },
    });
    return ok(res, { updated: true, userId: target.id });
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
    const pwErr = validatePasswordStrength(parsed.data.newPassword);
    if (pwErr) return fail(res, 400, 'WEAK_PASSWORD', pwErr);

    const row = await queryOne('SELECT password_hash, email, full_name FROM users WHERE id = ?', [req.user.id]);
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
    void sendPasswordChangedAlert({
      to: row.email,
      fullName: row.full_name,
      ipAddress: req.ip || '',
    }).catch(() => {});
    return ok(res, { changed: true });
  }),
);

authRouter.get(
  '/auth/student-lookup',
  registerLimiter,
  asyncHandler(async (req, res) => {
    const rawId = String(req.query.studentIdNumber || '').trim();
    if (rawId.length < 2) {
      return fail(res, 400, 'VALIDATION_ERROR', 'studentIdNumber query parameter is required');
    }

    const existingProfile = await queryOne(
      'SELECT id FROM student_profiles WHERE student_id_number = ? OR verified_student_id_number = ? LIMIT 1',
      [rawId, rawId],
    );
    if (existingProfile) {
      return ok(res, { found: true, alreadyRegistered: true, student: null });
    }

    const pre = await queryOne(
      `SELECT prs.id, prs.student_id_number, prs.full_name, prs.phone, prs.guardian_phone,
              prs.program_id, prs.department_id, prs.session_id, prs.batch_id, prs.section_id,
              prs.branch_id, prs.current_term_id, prs.claimed_by_user_id,
              p.code AS program_code, p.name AS program_name,
              d.code AS department_code, d.name AS department_name,
              ses.code AS session_code, ses.name AS session_name,
              b.code AS batch_code, b.name AS batch_name,
              sec.code AS section_code, sec.name AS section_name,
              br.code AS branch_code, br.name AS branch_name
       FROM pre_registered_students prs
       JOIN programs p ON p.id = prs.program_id
       JOIN departments d ON d.id = prs.department_id
       JOIN academic_sessions ses ON ses.id = prs.session_id
       JOIN batches b ON b.id = prs.batch_id
       JOIN sections sec ON sec.id = prs.section_id
       LEFT JOIN branches br ON br.id = prs.branch_id
       WHERE prs.student_id_number = ?
       LIMIT 1`,
      [rawId],
    );

    if (!pre) {
      return ok(res, { found: false, alreadyRegistered: false, student: null });
    }
    if (pre.claimed_by_user_id) {
      return ok(res, { found: true, alreadyRegistered: true, student: null });
    }

    return ok(res, {
      found: true,
      alreadyRegistered: false,
      student: {
        id: pre.id,
        studentIdNumber: pre.student_id_number,
        fullName: pre.full_name,
        phone: pre.phone || '',
        guardianPhone: pre.guardian_phone || '',
        programId: pre.program_id,
        programCode: pre.program_code,
        programName: pre.program_name,
        departmentId: pre.department_id,
        departmentCode: pre.department_code,
        departmentName: pre.department_name,
        sessionId: pre.session_id,
        sessionCode: pre.session_code,
        sessionName: pre.session_name,
        batchId: pre.batch_id,
        batchCode: pre.batch_code,
        batchName: pre.batch_name,
        sectionId: pre.section_id,
        sectionCode: pre.section_code,
        sectionName: pre.section_name,
        branchId: pre.branch_id || null,
        branchCode: pre.branch_code || null,
        branchName: pre.branch_name || null,
        termId: pre.current_term_id || null,
      },
    });
  }),
);

authRouter.post(
  '/auth/register/student',
  registerLimiter,
  uploadCollegeId.single('collegeIdImage'),
  asyncHandler(async (req, res) => {
    const rawStudentId = String(req.body?.studentIdNumber || '').trim();
    const preReg = rawStudentId
      ? await queryOne(
          'SELECT * FROM pre_registered_students WHERE student_id_number = ? AND claimed_by_user_id IS NULL LIMIT 1',
          [rawStudentId],
        )
      : null;

    if (preReg) {
      const claimSchema = z.object({
        email: z.string().email(),
        password: z.string().min(8),
        phone: z.string().optional(),
        studentIdNumber: z.string().min(2).max(64),
      });
      const parsedClaim = claimSchema.safeParse(req.body);
      if (!parsedClaim.success) {
        if (req.file?.path) fs.rmSync(req.file.path, { force: true });
        return fail(
          res,
          400,
          'VALIDATION_ERROR',
          'Valid email and password (min 8 chars) are required to activate your student account',
          parsedClaim.error.flatten().fieldErrors,
        );
      }
      if (req.file && !verifyUploadedFileMagicBytes(req.file.path, req.file.mimetype)) {
        fs.rmSync(req.file.path, { force: true });
        return fail(res, 400, 'INVALID_FILE_SIGNATURE', 'Uploaded file signature does not match an allowed image/PDF type');
      }

      const email = parsedClaim.data.email.trim().toLowerCase();
      const existingEmail = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
      if (existingEmail) {
        if (req.file?.path) fs.rmSync(req.file.path, { force: true });
        return fail(res, 409, 'EMAIL_EXISTS', 'An account with this email already exists');
      }

      const existingProfile = await queryOne(
        'SELECT id FROM student_profiles WHERE student_id_number = ? OR verified_student_id_number = ?',
        [preReg.student_id_number, preReg.student_id_number],
      );
      if (existingProfile) {
        if (req.file?.path) fs.rmSync(req.file.path, { force: true });
        return fail(res, 409, 'STUDENT_ID_EXISTS', 'An account for this College Student ID / Roll already exists. Please sign in.');
      }

      const passwordHash = await bcrypt.hash(parsedClaim.data.password, 10);
      const phone = parsedClaim.data.phone?.trim() || preReg.phone || null;

      const created = await withTransaction(async (tx) => {
        const userId = crypto.randomUUID();
        const profileId = crypto.randomUUID();

        await tx.query(
          `INSERT INTO users (id, email, phone, full_name, password_hash, account_status, email_verified_at, is_active)
           VALUES (?, ?, ?, ?, ?, 'VERIFIED', NOW(3), 1)`,
          [userId, email, phone, preReg.full_name, passwordHash],
        );

        const studentRole = await tx.queryOne('SELECT id FROM roles WHERE code = ?', ['STUDENT']);
        if (studentRole) {
          await tx.query('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [userId, studentRole.id]);
        }

        await tx.query(
          `INSERT INTO student_profiles
             (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, guardian_phone)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            profileId,
            userId,
            preReg.student_id_number,
            preReg.student_id_number,
            preReg.program_id,
            preReg.department_id,
            preReg.session_id,
            preReg.batch_id,
            preReg.section_id,
            preReg.branch_id || null,
            preReg.current_term_id || null,
            preReg.guardian_phone || null,
          ],
        );

        await tx.query(
          'UPDATE pre_registered_students SET claimed_by_user_id = ?, claimed_at = NOW(3) WHERE id = ?',
          [userId, preReg.id],
        );

        return { userId, profileId };
      });

      await recordAudit({
        actorUserId: created.userId,
        action: 'STUDENT_CLAIMED_PRE_REGISTERED',
        entityType: 'student_profile',
        entityId: created.profileId,
        metadata: { studentIdNumber: preReg.student_id_number },
      });

      void sendWelcomeEmail({
        to: email,
        fullName: preReg.full_name,
        roleLabel: 'Student',
        uniqueId: preReg.student_id_number,
        autoVerified: true,
      }).catch(() => {});

      const tokens = await issueTokenPair({ id: created.userId, token_version: 1 }, req);
      const authUser = await loadAuthUser(created.userId, 1);
      setWebSessionCookie(res, tokens.accessToken);
      return ok(res, { ...tokens, user: authUser, autoVerified: true }, 201);
    }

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
      branchId: z.string().uuid().optional().or(z.literal('')),
      termId: z.string().uuid().optional().or(z.literal('')),
    });
    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      if (req.file?.path) fs.rmSync(req.file.path, { force: true });
      return fail(res, 400, 'VALIDATION_ERROR', 'Please check all required student registration fields', parsed.error.flatten().fieldErrors);
    }
    const settings = await loadPlatformSettings();
    if (settings.allow_student_registration === 'false') {
      if (req.file?.path) fs.rmSync(req.file.path, { force: true });
      return fail(res, 403, 'REGISTRATION_CLOSED', 'Student self-registration is currently turned off by the Super Admin');
    }
    const requireId = settings.require_student_college_id !== 'false';
    if (requireId && !req.file) {
      return fail(res, 400, 'MISSING_COLLEGE_ID', 'Please upload a clear photo of your College ID card');
    }
    if (req.file && !verifyUploadedFileMagicBytes(req.file.path, req.file.mimetype)) {
      fs.rmSync(req.file.path, { force: true });
      return fail(res, 400, 'INVALID_FILE_SIGNATURE', 'Uploaded file must be a valid JPG, PNG, WebP, or PDF');
    }

    const data = parsed.data;
    const email = data.email.trim().toLowerCase();
    const existing = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (existing) {
      if (req.file?.path) fs.rmSync(req.file.path, { force: true });
      return fail(res, 409, 'EMAIL_EXISTS', 'An account with this email already exists');
    }

    const defaultBranch = await queryOne('SELECT id FROM branches WHERE is_active = 1 ORDER BY is_default DESC, created_at ASC LIMIT 1').catch(() => null);
    const resolvedBranchId = data.branchId || defaultBranch?.id || null;
    const resolvedTermId = data.termId || null;
    const passwordHash = await bcrypt.hash(data.password, 10);
    const storageKey = req.file ? toStorageKey(req.file.path) : '';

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
        `INSERT INTO student_profiles (id, user_id, student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
        [profileId, userId, data.studentIdNumber.trim(), data.programId, data.departmentId, data.sessionId, data.batchId, data.sectionId, resolvedBranchId, resolvedTermId],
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
      metadata: { studentIdNumber: data.studentIdNumber, branchId: resolvedBranchId },
    });

    const verifyCode = generateSixDigitCode();
    await query(
      `INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
       VALUES (?, ?, 'EMAIL_VERIFY', ?, DATE_ADD(NOW(3), INTERVAL 30 MINUTE))`,
      [crypto.randomUUID(), created.userId, hashCode(verifyCode)],
    ).catch(() => {});

    void sendWelcomeEmail({
      to: email,
      fullName: data.fullName.trim(),
      roleLabel: 'Student',
      uniqueId: data.studentIdNumber.trim(),
      autoVerified: false,
      verificationCode: verifyCode,
    }).catch(() => {});

    const tokens = await issueTokenPair({ id: created.userId, token_version: 1 }, req);
    const authUser = await loadAuthUser(created.userId, 1);
    setWebSessionCookie(res, tokens.accessToken);
    return ok(res, { ...tokens, user: authUser, verificationRequestId: created.verifId }, 201);
  }),
);

authRouter.post(
  '/auth/register/teacher',
  registerLimiter,
  asyncHandler(async (req, res) => {
    const settings = await loadPlatformSettings();
    if (settings.allow_teacher_registration === 'false') {
      return fail(res, 403, 'REGISTRATION_CLOSED', 'Teacher self-registration is currently turned off by the Super Admin');
    }

    const schema = z.object({
      fullName: z.string().trim().min(2).max(160),
      email: z.string().email(),
      phone: z.string().trim().optional().or(z.literal('')),
      password: z.string().min(8),
      departmentId: z.string().uuid(),
      branchId: z.string().uuid().optional().or(z.literal('')),
      designation: z.string().trim().min(2).max(120).default('Lecturer'),
      qualification: z.string().trim().max(160).optional().or(z.literal('')),
      employeeCode: z.string().trim().max(64).optional().or(z.literal('')),
    });

    const parsed = schema.safeParse(req.body);
    if (!parsed.success) {
      return fail(res, 400, 'VALIDATION_ERROR', 'Please check all required teacher registration fields', parsed.error.flatten().fieldErrors);
    }

    const d = parsed.data;
    const email = d.email.trim().toLowerCase();
    const existing = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (existing) {
      return fail(res, 409, 'EMAIL_EXISTS', 'An account with this email already exists');
    }

    const employeeCode = d.employeeCode
      ? d.employeeCode.toUpperCase()
      : `SIMT-T-${crypto.randomInt(100000, 999999)}`;

    const dupCode = await queryOne('SELECT id FROM teacher_profiles WHERE employee_code = ?', [employeeCode]);
    if (dupCode) {
      return fail(res, 409, 'EMPLOYEE_CODE_EXISTS', 'This Teacher Unique ID is already registered');
    }

    const defaultBranch = await queryOne('SELECT id FROM branches WHERE is_active = 1 ORDER BY is_default DESC, created_at ASC LIMIT 1').catch(() => null);
    const resolvedBranchId = d.branchId || defaultBranch?.id || null;
    const needsApproval = settings.require_teacher_admin_approval !== 'false';
    const accountStatus = needsApproval ? 'PENDING_VERIFICATION' : 'VERIFIED';
    const passwordHash = await bcrypt.hash(d.password, 10);

    const created = await withTransaction(async (tx) => {
      const userId = crypto.randomUUID();
      const teacherId = crypto.randomUUID();

      await tx.query(
        `INSERT INTO users (id, email, phone, full_name, password_hash, account_status, is_active)
         VALUES (?, ?, ?, ?, ?, ?, 1)`,
        [userId, email, d.phone || null, d.fullName, passwordHash, accountStatus],
      );

      const role = await tx.queryOne('SELECT id FROM roles WHERE code = ?', ['TEACHER']);
      if (role) {
        await tx.query('INSERT INTO user_roles (user_id, role_id) VALUES (?, ?)', [userId, role.id]);
      }

      await tx.query(
        `INSERT INTO teacher_profiles (id, user_id, department_id, branch_id, employee_code, designation, qualification, is_active)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
        [teacherId, userId, d.departmentId, resolvedBranchId, employeeCode, d.designation, d.qualification || null, needsApproval ? 0 : 1],
      );

      // Notify all Admins & Super Admins so they can confirm the teacher account
      if (needsApproval) {
        const admins = await tx.query(
          `SELECT DISTINCT ur.user_id FROM user_roles ur
           JOIN roles r ON r.id = ur.role_id
           WHERE r.code IN ('ADMIN', 'SUPER_ADMIN')`,
        );
        for (const a of admins) {
          await tx.query(
            `INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
             VALUES (?, ?, 'GENERAL', 'TEACHER_APPROVAL', ?, ?, '/admin')`,
            [
              crypto.randomUUID(),
              a.user_id,
              'New Teacher Registration Pending',
              `${d.fullName} (${employeeCode}) registered as ${d.designation} and is waiting for admin confirmation.`,
            ],
          );
        }
      }

      return { userId, teacherId };
    });

    await recordAudit({
      actorUserId: created.userId,
      action: 'TEACHER_SELF_REGISTERED',
      entityType: 'teacher_profile',
      entityId: created.teacherId,
      metadata: { email, employeeCode, needsApproval },
    });

    const teacherVerifyCode = generateSixDigitCode();
    await query(
      `INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
       VALUES (?, ?, 'EMAIL_VERIFY', ?, DATE_ADD(NOW(3), INTERVAL 30 MINUTE))`,
      [crypto.randomUUID(), created.userId, hashCode(teacherVerifyCode)],
    ).catch(() => {});

    void sendWelcomeEmail({
      to: email,
      fullName: d.fullName,
      roleLabel: 'Teacher',
      uniqueId: employeeCode,
      autoVerified: !needsApproval,
      verificationCode: teacherVerifyCode,
    }).catch(() => {});

    if (needsApproval) {
      query(
        `SELECT DISTINCT u.email FROM users u
         JOIN user_roles ur ON ur.user_id = u.id
         JOIN roles r ON r.id = ur.role_id
         WHERE r.code IN ('ADMIN', 'SUPER_ADMIN') AND u.is_active = 1`,
      )
        .then((adminRows) => {
          const emails = adminRows.map((a) => a.email).filter(Boolean);
          if (emails.length) {
            return sendAdminPendingTeacherEmail({
              to: emails,
              teacherName: d.fullName,
              teacherEmail: email,
              employeeCode,
              designation: d.designation,
            });
          }
        })
        .catch(() => {});
    }

    const tokens = await issueTokenPair({ id: created.userId, token_version: 1 }, req);
    const authUser = await loadAuthUser(created.userId, 1);
    setWebSessionCookie(res, tokens.accessToken);
    return ok(
      res,
      {
        ...tokens,
        user: authUser,
        teacherId: created.teacherId,
        employeeCode,
        pendingApproval: needsApproval,
      },
      201,
    );
  }),
);

// ───────────────────── SECURITY, PASSWORD RECOVERY & SESSIONS ─────────────────────
function generateSixDigitCode() {
  return String(crypto.randomInt(100000, 1000000));
}

function hashCode(code) {
  return crypto.createHash('sha256').update(String(code || '').replace(/\s+/g, '').trim()).digest('hex');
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
    const guard = checkRecoveryRequestGuard(email);
    if (!guard.allowed) {
      return fail(res, 429, guard.code, guard.message, {
        retryAfterSeconds: guard.retryAfterSeconds,
      });
    }
    const recState = recordRecoveryRequest(email);

    const user = await queryOne('SELECT id, full_name, email, is_active FROM users WHERE email = ?', [email]);

    if (user && user.is_active) {
      const code = generateSixDigitCode();
      clearFailedOtp(email, 'PASSWORD_RESET');
      await query(
        "UPDATE security_tokens SET used_at = NOW(3) WHERE user_id = ? AND purpose = 'PASSWORD_RESET' AND used_at IS NULL",
        [user.id],
      );
      await query(
        `INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
         VALUES (?, ?, 'PASSWORD_RESET', ?, DATE_ADD(NOW(3), INTERVAL 15 MINUTE))`,
        [crypto.randomUUID(), user.id, hashCode(code)],
      );
      await recordAudit({
        actorUserId: user.id,
        action: 'PASSWORD_RESET_REQUESTED',
        entityType: 'user',
        entityId: user.id,
      });
      void sendPasswordResetCode({
        to: user.email,
        fullName: user.full_name,
        code,
        ipAddress: req.ip || '',
      }).catch(() => {});
    }

    // Anti-enumeration: always return the same neutral message
    return ok(res, {
      sent: true,
      cooldownSeconds: recState.banned ? recState.retryAfterSeconds : 30,
      tempBanMinutes: recState.banned ? recState.banMinutes : null,
      message: recState.banned
        ? `Reset code sent. Note: further requests are paused for ${recState.banMinutes} minutes due to repeated attempts.`
        : 'If an active account exists for this email, a 6-digit reset code has been sent. You can request another code after 30 seconds.',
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
    if (checkOtpLockout(email, 'PASSWORD_RESET')) {
      return fail(res, 429, 'OTP_LOCKED', 'Too many wrong reset codes. Please wait 15 minutes and request a new code.');
    }
    const pwErr = validatePasswordStrength(parsed.data.newPassword);
    if (pwErr) return fail(res, 400, 'WEAK_PASSWORD', pwErr);

    const user = await queryOne('SELECT id, full_name, email FROM users WHERE email = ? AND is_active = 1', [email]);
    if (!user) {
      recordFailedOtp(email, 'PASSWORD_RESET');
      return fail(res, 400, 'INVALID_CODE', 'Invalid or expired reset code');
    }

    const tokenRow = await queryOne(
      `SELECT id FROM security_tokens
       WHERE user_id = ? AND purpose = 'PASSWORD_RESET' AND code_hash = ? AND used_at IS NULL AND expires_at > NOW(3)
       ORDER BY created_at DESC LIMIT 1`,
      [user.id, hashCode(parsed.data.code)],
    );
    if (!tokenRow) {
      recordFailedOtp(email, 'PASSWORD_RESET');
      return fail(res, 400, 'INVALID_CODE', 'Invalid or expired reset code');
    }
    clearFailedOtp(email, 'PASSWORD_RESET');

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

    void sendPasswordChangedAlert({
      to: user.email,
      fullName: user.full_name,
      ipAddress: req.ip || '',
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
      clearFailedOtp(email, 'EMAIL_VERIFY');
      await query(
        "UPDATE security_tokens SET used_at = NOW(3) WHERE user_id = ? AND purpose = 'EMAIL_VERIFY' AND used_at IS NULL",
        [user.id],
      );
      await query(
        `INSERT INTO security_tokens (id, user_id, purpose, code_hash, expires_at)
         VALUES (?, ?, 'EMAIL_VERIFY', ?, DATE_ADD(NOW(3), INTERVAL 30 MINUTE))`,
        [crypto.randomUUID(), user.id, hashCode(code)],
      );
      void sendEmailVerificationCode({
        to: user.email,
        fullName: user.full_name,
        code,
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
    if (checkOtpLockout(email, 'EMAIL_VERIFY')) {
      return fail(res, 429, 'OTP_LOCKED', 'Too many wrong verification codes. Please wait 15 minutes and request a new code.');
    }
    const user = await queryOne('SELECT id FROM users WHERE email = ?', [email]);
    if (!user) {
      recordFailedOtp(email, 'EMAIL_VERIFY');
      return fail(res, 400, 'INVALID_CODE', 'Invalid or expired verification code');
    }

    const tokenRow = await queryOne(
      `SELECT id FROM security_tokens
       WHERE user_id = ? AND purpose = 'EMAIL_VERIFY' AND code_hash = ? AND used_at IS NULL AND expires_at > NOW(3)
       ORDER BY created_at DESC LIMIT 1`,
      [user.id, hashCode(parsed.data.code)],
    );
    if (!tokenRow) {
      recordFailedOtp(email, 'EMAIL_VERIFY');
      return fail(res, 400, 'INVALID_CODE', 'Invalid or expired verification code');
    }
    clearFailedOtp(email, 'EMAIL_VERIFY');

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
    void sendSessionsRevokedAlert({
      to: req.user.email,
      fullName: req.user.fullName,
    }).catch(() => {});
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

// ───────────────────── ADMIN PASSWORD RESET & SUPER ADMIN AUTO-LOGIN ─────────────────────
authRouter.post(
  '/admin/users/:userId/reset-password',
  requireAuth,
  asyncHandler(async (req, res) => {
    const isSuperAdmin = req.user.roles.includes('SUPER_ADMIN');
    const isAdmin = isSuperAdmin || req.user.roles.includes('ADMIN');
    if (!isAdmin) {
      return fail(res, 403, 'FORBIDDEN', 'Only administrators or Super Admin can change user passwords');
    }

    const newPassword = String(req.body?.newPassword || '');
    const pwErr = validatePasswordStrength(newPassword);
    if (pwErr) return fail(res, 400, 'WEAK_PASSWORD', pwErr);

    const target = await queryOne('SELECT id, email, full_name, token_version FROM users WHERE id = ?', [
      req.params.userId,
    ]);
    if (!target) return fail(res, 404, 'NOT_FOUND', 'User account not found');

    const targetRoles = await query(
      'SELECT r.code FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = ?',
      [target.id],
    );
    const targetIsSuperAdmin = targetRoles.some((r) => r.code === 'SUPER_ADMIN');
    if (targetIsSuperAdmin && !isSuperAdmin) {
      return fail(res, 403, 'FORBIDDEN', 'Only Super Admin can change a Super Admin password');
    }

    const hash = await bcrypt.hash(newPassword, 10);
    await withTransaction(async (tx) => {
      await tx.query('UPDATE users SET password_hash = ?, token_version = token_version + 1 WHERE id = ?', [
        hash,
        target.id,
      ]);
      await tx.query('UPDATE refresh_sessions SET revoked_at = NOW(3) WHERE user_id = ? AND revoked_at IS NULL', [
        target.id,
      ]);
    });
    invalidateUserAuthCache(target.id);

    await recordAudit({
      actorUserId: req.user.id,
      action: 'ADMIN_USER_PASSWORD_CHANGED',
      entityType: 'user',
      entityId: target.id,
      metadata: { targetEmail: target.email },
    });

    void sendPasswordChangedAlert({
      to: target.email,
      fullName: target.full_name,
      ipAddress: req.ip || '',
    }).catch(() => {});

    return ok(res, { changed: true, userId: target.id, email: target.email });
  }),
);

authRouter.post(
  '/admin/users/:userId/impersonate',
  requireAuth,
  requireSuperAdmin,
  asyncHandler(async (req, res) => {
    const target = await queryOne(
      'SELECT id, email, full_name, token_version, is_active FROM users WHERE id = ?',
      [req.params.userId],
    );
    if (!target || !target.is_active) {
      return fail(res, 404, 'NOT_FOUND', 'Active user account not found');
    }

    const tokens = await issueTokenPair(target, req);
    const authUser = await loadAuthUser(target.id, target.token_version);
    setWebSessionCookie(res, tokens.accessToken);

    await recordAudit({
      actorUserId: req.user.id,
      action: 'SUPER_ADMIN_AUTO_LOGIN',
      entityType: 'user',
      entityId: target.id,
      metadata: { targetEmail: target.email, targetRoles: authUser?.roles || [] },
    });

    const isTargetAdmin =
      authUser?.roles?.includes('SUPER_ADMIN') || authUser?.roles?.includes('ADMIN');
    return ok(res, {
      ...tokens,
      user: authUser,
      redirectTo: isTargetAdmin ? '/admin' : '/portal',
    });
  }),
);
