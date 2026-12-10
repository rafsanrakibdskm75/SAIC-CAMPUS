import jwt from 'jsonwebtoken';
import { query, queryOne } from '../config/db.js';
import { env } from '../config/env.js';
import { cache } from '../services/cache.service.js';
import { createSignedDownloadUrl } from '../services/storage.service.js';
import { fail } from './response.js';

export function signAccessToken(user) {
  return jwt.sign(
    { sub: user.id, tv: user.token_version ?? user.tokenVersion ?? 1 },
    env.JWT_ACCESS_SECRET,
    { expiresIn: env.JWT_ACCESS_TTL },
  );
}

export const WEB_SESSION_COOKIE = 'saic_web_token';

export function setWebSessionCookie(res, accessToken) {
  const isProd = env.NODE_ENV === 'production';
  const parts = [
    `${WEB_SESSION_COOKIE}=${encodeURIComponent(accessToken)}`,
    'Path=/',
    'HttpOnly',
    'SameSite=Lax',
    'Max-Age=86400',
  ];
  if (isProd) parts.push('Secure');
  res.setHeader('Set-Cookie', parts.join('; '));
}

export function clearWebSessionCookie(res) {
  res.setHeader(
    'Set-Cookie',
    `${WEB_SESSION_COOKIE}=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0`,
  );
}

function extractCookie(cookieHeader, name) {
  if (!cookieHeader) return null;
  const parts = String(cookieHeader).split(';');
  for (const part of parts) {
    const idx = part.indexOf('=');
    if (idx === -1) continue;
    const k = part.slice(0, idx).trim();
    if (k === name) {
      return decodeURIComponent(part.slice(idx + 1).trim());
    }
  }
  return null;
}

export async function resolveWebUser(req) {
  const token = extractCookie(req.headers.cookie, WEB_SESSION_COOKIE);
  if (!token) return null;
  try {
    const payload = jwt.verify(token, env.JWT_ACCESS_SECRET);
    const user = await loadAuthUser(payload.sub, payload.tv);
    if (!user || user.revoked) return null;
    if (user.accountStatus === 'SUSPENDED' || user.accountStatus === 'DEACTIVATED') return null;
    return user;
  } catch {
    return null;
  }
}

export async function requireWebAuth(req, res, next) {
  const user = await resolveWebUser(req);
  if (!user) {
    clearWebSessionCookie(res);
    const nextUrl = encodeURIComponent(req.originalUrl || '/portal');
    return res.redirect(302, `/login?next=${nextUrl}`);
  }
  req.user = user;
  return next();
}

export async function requireWebAdmin(req, res, next) {
  const user = await resolveWebUser(req);
  if (!user) {
    clearWebSessionCookie(res);
    return res.redirect(302, `/login?next=${encodeURIComponent(req.originalUrl || '/admin')}`);
  }
  const isAdmin = user.roles.includes('SUPER_ADMIN') || user.roles.includes('ADMIN');
  if (!isAdmin) {
    return res.redirect(302, '/portal');
  }
  req.user = user;
  return next();
}

export async function redirectIfAuthenticated(req, res, next) {
  const user = await resolveWebUser(req);
  if (user) {
    const isAdmin = user.roles.includes('SUPER_ADMIN') || user.roles.includes('ADMIN');
    return res.redirect(302, isAdmin ? '/admin' : '/portal');
  }
  return next();
}

export async function loadAuthUser(userId, tokenVersion) {
  const cacheKey = `auth:user:${userId}:v${tokenVersion}`;
  const cached = cache.get(cacheKey);
  if (cached) return cached;

  let user = null;
  try {
    user = await queryOne(
      `SELECT id, email, phone, full_name, avatar_storage_key, address, bio, date_of_birth,
              blood_group, id_card_locked, id_card_generated_at, account_status, token_version, is_active
       FROM users WHERE id = ?`,
      [userId],
    );
  } catch {
    user = await queryOne(
      `SELECT id, email, phone, full_name, account_status, token_version, is_active
       FROM users WHERE id = ?`,
      [userId],
    );
  }
  if (!user || !user.is_active) return null;
  if (user.token_version !== tokenVersion) return { revoked: true };

  const roleRows = await query(
    `SELECT r.code FROM user_roles ur JOIN roles r ON r.id = ur.role_id WHERE ur.user_id = ?`,
    [userId],
  );
  const permRows = await query(
    `SELECT DISTINCT p.code FROM permissions p
     LEFT JOIN role_permissions rp ON rp.permission_id = p.id
     LEFT JOIN user_roles ur ON ur.role_id = rp.role_id AND ur.user_id = ?
     LEFT JOIN user_permissions up ON up.permission_id = p.id AND up.user_id = ?
     WHERE ur.user_id IS NOT NULL OR up.user_id IS NOT NULL`,
    [userId, userId],
  );

  const roles = roleRows.map((r) => r.code);
  let teacherMeta = null;
  if (roles.includes('TEACHER')) {
    try {
      teacherMeta = await queryOne(
        `SELECT tp.id, tp.employee_code, tp.designation, tp.is_guide_teacher, tp.guide_section_id,
                d.code AS department_code, d.name AS department_name, br.name AS branch_name
         FROM teacher_profiles tp
         JOIN departments d ON d.id = tp.department_id
         LEFT JOIN branches br ON br.id = tp.branch_id
         WHERE tp.user_id = ? LIMIT 1`,
        [userId],
      );
    } catch {
      teacherMeta = null;
    }
  }
  let studentMeta = null;
  if (roles.includes('STUDENT')) {
    try {
      studentMeta = await queryOne(
        `SELECT sp.id, sp.student_id_number, sp.verified_student_id_number,
                d.code AS department_code, d.name AS department_name,
                ses.code AS session_code, ses.name AS session_name,
                b.code AS batch_code, sec.code AS section_code, br.name AS branch_name
         FROM student_profiles sp
         JOIN departments d ON d.id = sp.department_id
         JOIN academic_sessions ses ON ses.id = sp.session_id
         JOIN batches b ON b.id = sp.batch_id
         JOIN sections sec ON sec.id = sp.section_id
         LEFT JOIN branches br ON br.id = sp.branch_id
         WHERE sp.user_id = ? LIMIT 1`,
        [userId],
      );
    } catch {
      studentMeta = null;
    }
  }

  const authUser = {
    id: user.id,
    email: user.email,
    phone: user.phone,
    fullName: user.full_name,
    avatarUrl: user.avatar_storage_key ? createSignedDownloadUrl(user.avatar_storage_key) : null,
    address: user.address || null,
    bio: user.bio || null,
    dateOfBirth: user.date_of_birth ? String(user.date_of_birth).slice(0, 10) : null,
    bloodGroup: user.blood_group || null,
    idCardLocked: Boolean(user.id_card_locked),
    idCardGeneratedAt: user.id_card_generated_at || null,
    accountStatus: user.account_status,
    tokenVersion: user.token_version,
    roles,
    permissions: permRows.map((p) => p.code).sort(),
    isGuideTeacher: Boolean(teacherMeta?.is_guide_teacher),
    guideSectionId: teacherMeta?.guide_section_id || null,
    studentIdNumber: studentMeta?.student_id_number || studentMeta?.verified_student_id_number || null,
    employeeCode: teacherMeta?.employee_code || null,
    uniqueId: studentMeta?.student_id_number || studentMeta?.verified_student_id_number || teacherMeta?.employee_code || null,
    departmentCode: studentMeta?.department_code || teacherMeta?.department_code || null,
    departmentName: studentMeta?.department_name || teacherMeta?.department_name || null,
    sessionCode: studentMeta?.session_code || null,
    sessionName: studentMeta?.session_name || null,
    batchCode: studentMeta?.batch_code || null,
    sectionCode: studentMeta?.section_code || null,
    branchName: studentMeta?.branch_name || teacherMeta?.branch_name || 'Mirpur-14',
    designation: teacherMeta?.designation || null,
  };

  cache.set(cacheKey, authUser, 15_000);
  return authUser;
}

export function invalidateUserAuthCache(userId) {
  cache.deleteByPrefix(`auth:user:${userId}:`);
}

export async function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) {
    return fail(res, 401, 'UNAUTHORIZED', 'Bearer access token is required');
  }

  try {
    const token = header.slice(7).trim();
    const payload = jwt.verify(token, env.JWT_ACCESS_SECRET);
    const user = await loadAuthUser(payload.sub, payload.tv);
    if (!user) {
      return fail(res, 401, 'UNAUTHORIZED', 'User account is inactive or no longer exists');
    }
    if (user.revoked) {
      return fail(res, 401, 'TOKEN_REVOKED', 'Session invalidated; please sign in again');
    }
    if (user.accountStatus === 'SUSPENDED' || user.accountStatus === 'DEACTIVATED') {
      return fail(res, 403, 'ACCOUNT_DISABLED', `Account status ${user.accountStatus} cannot access the platform`);
    }
    req.user = user;
    return next();
  } catch {
    return fail(res, 401, 'UNAUTHORIZED', 'Invalid or expired access token');
  }
}

export function requirePermissions(...required) {
  return (req, res, next) => {
    const user = req.user;
    if (!user) return fail(res, 401, 'UNAUTHORIZED', 'Authentication required');
    if (user.roles.includes('SUPER_ADMIN')) return next();
    const hasAll = required.every((perm) => user.permissions.includes(perm));
    if (!hasAll) {
      return fail(res, 403, 'FORBIDDEN', 'Insufficient permissions for this action');
    }
    return next();
  };
}

export function requireVerifiedStudent(req, res, next) {
  const user = req.user;
  if (!user) return fail(res, 401, 'UNAUTHORIZED', 'Authentication required');
  if (user.accountStatus !== 'VERIFIED') {
    return fail(res, 403, 'STUDENT_NOT_VERIFIED', 'Your student account must be verified first');
  }
  return next();
}

export function requireSuperAdmin(req, res, next) {
  const user = req.user;
  if (!user) return fail(res, 401, 'UNAUTHORIZED', 'Authentication required');
  if (!user.roles.includes('SUPER_ADMIN')) {
    return fail(res, 403, 'FORBIDDEN', 'Only Super Admin can change system settings');
  }
  return next();
}

export function requireStudentProvisionAccess(req, res, next) {
  const user = req.user;
  if (!user) return fail(res, 401, 'UNAUTHORIZED', 'Authentication required');
  const isAdmin =
    user.roles.includes('SUPER_ADMIN') ||
    user.roles.includes('ADMIN') ||
    user.permissions.includes('STUDENT_MANAGE');
  const isGuideTeacher =
    user.roles.includes('TEACHER') &&
    user.accountStatus === 'VERIFIED' &&
    Boolean(user.isGuideTeacher);
  if (!isAdmin && !isGuideTeacher) {
    return fail(
      res,
      403,
      'FORBIDDEN',
      'Only administrators or designated Guide Teachers can create or pre-register students',
    );
  }
  return next();
}
