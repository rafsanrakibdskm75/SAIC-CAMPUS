import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import { pool, query, queryOne } from '../src/config/db.js';

export const SYSTEM_ROLES = {
  STUDENT: 'STUDENT',
  TEACHER: 'TEACHER',
  ADMIN: 'ADMIN',
  SUPER_ADMIN: 'SUPER_ADMIN',
};

export const PERMISSIONS = [
  'ACADEMIC_STRUCTURE_MANAGE',
  'STUDENT_VERIFY',
  'STUDENT_MANAGE',
  'TEACHER_MANAGE',
  'ROUTINE_MANAGE',
  'ATTENDANCE_MANAGE',
  'NOTICE_PUBLISH',
  'MATERIAL_MANAGE',
  'ASSIGNMENT_MANAGE',
  'RESULT_MANAGE',
  'AUDIT_READ',
  'SMTP_MANAGE',
];

const DEPARTMENTS = [
  { program: 'DIPLOMA', code: 'CST', name: 'Computer Science & Technology' },
  { program: 'DIPLOMA', code: 'CIVIL', name: 'Civil Engineering' },
  { program: 'DIPLOMA', code: 'EEE', name: 'Electrical Engineering' },
  { program: 'DIPLOMA', code: 'MECH', name: 'Mechanical Engineering' },
  { program: 'DIPLOMA', code: 'ARCH', name: 'Architecture Engineering' },
  { program: 'DIPLOMA', code: 'AUTO', name: 'Automobile Engineering' },
  { program: 'BSC', code: 'CSE', name: 'B.Sc. in Computer Science & Engineering' },
  { program: 'BSC', code: 'BBA', name: 'Bachelor of Business Administration' },
];

async function seed() {
  // 1. Institution
  let inst = await queryOne('SELECT id FROM institutions WHERE code = ?', ['SIMT']);
  if (!inst) {
    const id = randomUUID();
    await query(
      'INSERT INTO institutions (id, code, name, short_name, timezone) VALUES (?, ?, ?, ?, ?)',
      [id, 'SIMT', 'Saic Institute of Management and Technology (SIMT)', 'SAIC CAMPUS', 'Asia/Dhaka'],
    );
    inst = { id };
  }

  // 1b. Default Branch (Mirpur-14)
  let defaultBranch = await queryOne('SELECT id FROM branches WHERE code = ?', ['MIRPUR-14']);
  if (!defaultBranch) {
    await query(
      'INSERT INTO branches (id, institution_id, code, name, address, is_default, is_active) VALUES (?, ?, ?, ?, ?, 1, 1)',
      [randomUUID(), inst.id, 'MIRPUR-14', 'Mirpur-14', 'Mirpur-14, Dhaka, Bangladesh'],
    );
  }

  // 1c. Default Super Admin Platform Settings
  const defaultSettings = [
    ['institution_name', 'Saic Institute of Management and Technology (SIMT)'],
    ['default_branch_code', 'MIRPUR-14'],
    ['allow_student_registration', 'true'],
    ['allow_teacher_registration', 'true'],
    ['require_teacher_admin_approval', 'true'],
    ['require_student_college_id', 'true'],
  ];
  for (const [k, v] of defaultSettings) {
    await query(
      'INSERT IGNORE INTO platform_settings (setting_key, setting_value) VALUES (?, ?)',
      [k, v],
    );
  }

  // 2. Programs
  const programIds = {};
  for (const prog of [
    { code: 'DIPLOMA', name: 'Diploma in Engineering', level: 'DIPLOMA', terms: 8 },
    { code: 'BSC', name: 'B.Sc. / Honours Program', level: 'BSC', terms: 8 },
  ]) {
    let row = await queryOne('SELECT id FROM programs WHERE code = ?', [prog.code]);
    if (!row) {
      const id = randomUUID();
      await query(
        'INSERT INTO programs (id, institution_id, code, name, degree_level, duration_terms) VALUES (?, ?, ?, ?, ?, ?)',
        [id, inst.id, prog.code, prog.name, prog.level, prog.terms],
      );
      row = { id };
    }
    programIds[prog.code] = row.id;
  }

  // 3. Departments
  for (const dept of DEPARTMENTS) {
    const progId = programIds[dept.program];
    const existing = await queryOne(
      'SELECT id FROM departments WHERE program_id = ? AND code = ?',
      [progId, dept.code],
    );
    if (!existing) {
      await query(
        'INSERT INTO departments (id, program_id, code, name) VALUES (?, ?, ?, ?)',
        [randomUUID(), progId, dept.code, dept.name],
      );
    }
  }

  // 4. Roles & Permissions
  const roleIds = {};
  for (const [code, name] of [
    ['STUDENT', 'Student'],
    ['TEACHER', 'Teacher'],
    ['ADMIN', 'Administrator'],
    ['SUPER_ADMIN', 'Super Administrator'],
  ]) {
    let row = await queryOne('SELECT id FROM roles WHERE code = ?', [code]);
    if (!row) {
      const id = randomUUID();
      await query('INSERT INTO roles (id, code, name) VALUES (?, ?, ?)', [id, code, name]);
      row = { id };
    }
    roleIds[code] = row.id;
  }

  for (const permCode of PERMISSIONS) {
    let pRow = await queryOne('SELECT id FROM permissions WHERE code = ?', [permCode]);
    if (!pRow) {
      const id = randomUUID();
      await query('INSERT INTO permissions (id, code, description) VALUES (?, ?, ?)', [
        id,
        permCode,
        permCode.replace(/_/g, ' '),
      ]);
      pRow = { id };
    }
    await query(
      'INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?), (?, ?)',
      [roleIds.SUPER_ADMIN, pRow.id, roleIds.ADMIN, pRow.id],
    );
  }

  // 5. Optional Super Admin account
  const adminEmail = (process.env.SEED_ADMIN_EMAIL || 'admin@saiccampus.edu.bd').trim().toLowerCase();
  const adminPassword = process.env.SEED_ADMIN_PASSWORD || 'ChangeMe12345!';
  const passwordHash = await bcrypt.hash(adminPassword, 10);

  let adminUser = await queryOne('SELECT id FROM users WHERE email = ?', [adminEmail]);
  if (!adminUser) {
    const id = randomUUID();
    await query(
      `INSERT INTO users (id, email, full_name, password_hash, account_status, email_verified_at, is_active)
       VALUES (?, ?, ?, ?, 'VERIFIED', NOW(3), 1)`,
      [id, adminEmail, 'Institutional Super Admin', passwordHash],
    );
    adminUser = { id };
  }
  await query('INSERT IGNORE INTO user_roles (user_id, role_id) VALUES (?, ?)', [
    adminUser.id,
    roleIds.SUPER_ADMIN,
  ]);

  console.log(`[db:seed] Baseline SAIC CAMPUS MySQL data ready. Super Admin: ${adminEmail}`);
}

seed()
  .catch((err) => {
    console.error('[db:seed] Failed:', err.message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
