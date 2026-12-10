import { randomUUID } from 'node:crypto';
import bcrypt from 'bcryptjs';
import mysql from 'mysql2/promise';
import { getMysqlConfig } from '../src/config/env.js';

const DEFAULT_PROGRAMS = [
  { code: 'DIPLOMA', name: 'Diploma in Engineering', level: 'DIPLOMA', terms: 8 },
  { code: 'BSC', name: 'B.Sc. / Honours Program', level: 'BSC', terms: 8 },
];

const DEFAULT_DEPARTMENTS = [
  { program: 'DIPLOMA', code: 'CST', name: 'Computer Science & Technology' },
  { program: 'DIPLOMA', code: 'CIVIL', name: 'Civil Engineering' },
  { program: 'DIPLOMA', code: 'EEE', name: 'Electrical Engineering' },
  { program: 'DIPLOMA', code: 'MECH', name: 'Mechanical Engineering' },
  { program: 'DIPLOMA', code: 'ARCH', name: 'Architecture Engineering' },
  { program: 'DIPLOMA', code: 'AUTO', name: 'Automobile Engineering' },
  { program: 'BSC', code: 'CSE', name: 'B.Sc. in Computer Science & Engineering' },
  { program: 'BSC', code: 'BBA', name: 'Bachelor of Business Administration' },
];

const DEFAULT_SESSIONS = [
  { code: '2025-26', name: 'Session 2025-2026', isCurrent: 1 },
  { code: '2024-25', name: 'Session 2024-2025', isCurrent: 0 },
  { code: '2023-24', name: 'Session 2023-2024', isCurrent: 0 },
];

const DEFAULT_SEMESTERS = [
  '1st Semester',
  '2nd Semester',
  '3rd Semester',
  '4th Semester',
  '5th Semester',
  '6th Semester',
  '7th Semester',
  '8th Semester',
];

const DEFAULT_SETTINGS = [
  ['institution_name', 'Saic Institute of Management and Technology (SIMT)'],
  ['default_branch_code', 'MIRPUR-14'],
  ['allow_student_registration', 'true'],
  ['allow_teacher_registration', 'true'],
  ['require_teacher_admin_approval', 'true'],
  ['require_student_college_id', 'true'],
];

const PERMISSIONS = [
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
  'MESSAGE_SEND',
  'SETTINGS_MANAGE',
  'USER_IMPERSONATE',
];

async function runSeedUpdate() {
  const cfg = getMysqlConfig();
  const conn = await mysql.createConnection({
    host: cfg.host,
    port: cfg.port,
    user: cfg.user,
    password: cfg.password,
    database: cfg.database,
    multipleStatements: true,
  });

  async function queryOne(sql, params = []) {
    const [rows] = await conn.query(sql, params);
    return rows[0] || null;
  }

  async function ensureColumn(table, column, alterSql) {
    const [cols] = await conn.query(
      `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
       WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND COLUMN_NAME = ?`,
      [cfg.database, table, column],
    );
    if (!cols.length) {
      await conn.query(`ALTER TABLE ${table} ${alterSql}`);
      console.log(`[seedupdate] Added column ${table}.${column}`);
    }
  }

  try {
    console.log(`[seedupdate] Connected to MySQL database \`${cfg.database}\`. Checking schema & data...`);

    // 1. Ensure new tables exist (safe, non-destructive)
    await conn.query(`
      CREATE TABLE IF NOT EXISTS branches (
        id CHAR(36) PRIMARY KEY,
        institution_id CHAR(36) NOT NULL,
        code VARCHAR(32) NOT NULL UNIQUE,
        name VARCHAR(120) NOT NULL,
        address VARCHAR(255) NULL,
        is_default TINYINT(1) NOT NULL DEFAULT 0,
        is_active TINYINT(1) NOT NULL DEFAULT 1,
        created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
        updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
        CONSTRAINT fk_branches_institution FOREIGN KEY (institution_id) REFERENCES institutions(id)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

      CREATE TABLE IF NOT EXISTS platform_settings (
        setting_key VARCHAR(80) PRIMARY KEY,
        setting_value TEXT NOT NULL,
        updated_by_user_id CHAR(36) NULL,
        updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

      CREATE TABLE IF NOT EXISTS pre_registered_students (
        id CHAR(36) PRIMARY KEY,
        student_id_number VARCHAR(64) NOT NULL UNIQUE,
        full_name VARCHAR(160) NOT NULL,
        phone VARCHAR(32) NULL,
        guardian_phone VARCHAR(32) NULL,
        program_id CHAR(36) NOT NULL,
        department_id CHAR(36) NOT NULL,
        session_id CHAR(36) NOT NULL,
        batch_id CHAR(36) NOT NULL,
        section_id CHAR(36) NOT NULL,
        branch_id CHAR(36) NULL,
        current_term_id CHAR(36) NULL,
        created_by_user_id CHAR(36) NULL,
        claimed_by_user_id CHAR(36) NULL UNIQUE,
        claimed_at DATETIME(3) NULL,
        created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
        updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
        INDEX idx_pre_student_cohort (department_id, batch_id, section_id),
        CONSTRAINT fk_prs_program FOREIGN KEY (program_id) REFERENCES programs(id),
        CONSTRAINT fk_prs_department FOREIGN KEY (department_id) REFERENCES departments(id),
        CONSTRAINT fk_prs_session FOREIGN KEY (session_id) REFERENCES academic_sessions(id),
        CONSTRAINT fk_prs_batch FOREIGN KEY (batch_id) REFERENCES batches(id),
        CONSTRAINT fk_prs_section FOREIGN KEY (section_id) REFERENCES sections(id),
        CONSTRAINT fk_prs_branch FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL,
        CONSTRAINT fk_prs_creator FOREIGN KEY (created_by_user_id) REFERENCES users(id) ON DELETE SET NULL,
        CONSTRAINT fk_prs_claimer FOREIGN KEY (claimed_by_user_id) REFERENCES users(id) ON DELETE SET NULL
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

      CREATE TABLE IF NOT EXISTS campus_messages (
        id CHAR(36) PRIMARY KEY,
        sender_user_id CHAR(36) NOT NULL,
        recipient_user_id CHAR(36) NOT NULL,
        body TEXT NOT NULL,
        is_read TINYINT(1) NOT NULL DEFAULT 0,
        read_at DATETIME(3) NULL,
        created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
        INDEX idx_msg_pair (sender_user_id, recipient_user_id, created_at),
        INDEX idx_msg_recipient_unread (recipient_user_id, is_read, created_at),
        CONSTRAINT fk_msg_sender FOREIGN KEY (sender_user_id) REFERENCES users(id) ON DELETE CASCADE,
        CONSTRAINT fk_msg_recipient FOREIGN KEY (recipient_user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

      CREATE TABLE IF NOT EXISTS biometric_credentials (
        id CHAR(36) PRIMARY KEY,
        user_id CHAR(36) NOT NULL,
        device_label VARCHAR(120) NULL,
        credential_hash CHAR(64) NOT NULL UNIQUE,
        last_used_at DATETIME(3) NULL,
        revoked_at DATETIME(3) NULL,
        created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
        INDEX idx_bio_user (user_id, revoked_at),
        CONSTRAINT fk_bio_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
      ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
    `);

    // 2. Ensure new columns exist on existing tables
    await ensureColumn('users', 'avatar_storage_key', 'ADD COLUMN avatar_storage_key VARCHAR(255) NULL AFTER full_name');
    await ensureColumn('users', 'address', 'ADD COLUMN address VARCHAR(255) NULL AFTER avatar_storage_key');
    await ensureColumn('users', 'bio', 'ADD COLUMN bio VARCHAR(255) NULL AFTER address');
    await ensureColumn('users', 'date_of_birth', 'ADD COLUMN date_of_birth DATE NULL AFTER bio');
    await ensureColumn('users', 'blood_group', 'ADD COLUMN blood_group VARCHAR(12) NULL AFTER date_of_birth');
    await ensureColumn('users', 'id_card_locked', 'ADD COLUMN id_card_locked TINYINT(1) NOT NULL DEFAULT 0 AFTER blood_group');
    await ensureColumn('users', 'id_card_generated_at', 'ADD COLUMN id_card_generated_at DATETIME(3) NULL AFTER id_card_locked');
    await ensureColumn('teacher_profiles', 'is_guide_teacher', 'ADD COLUMN is_guide_teacher TINYINT(1) NOT NULL DEFAULT 0 AFTER qualification');
    await ensureColumn('teacher_profiles', 'guide_section_id', 'ADD COLUMN guide_section_id CHAR(36) NULL AFTER is_guide_teacher');
    await ensureColumn('teacher_profiles', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER department_id');
    await ensureColumn('student_profiles', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id');
    await ensureColumn('pre_registered_students', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id');
    await ensureColumn('pre_registered_students', 'current_term_id', 'ADD COLUMN current_term_id CHAR(36) NULL AFTER branch_id');

    // 3. Ensure Institution name is set to Saic Institute of Management and Technology (SIMT)
    let inst = await queryOne('SELECT id, name FROM institutions WHERE code = ?', ['SIMT']);
    if (!inst) {
      const id = randomUUID();
      await conn.query(
        'INSERT INTO institutions (id, code, name, short_name, timezone) VALUES (?, ?, ?, ?, ?)',
        [id, 'SIMT', 'Saic Institute of Management and Technology (SIMT)', 'SAIC CAMPUS', 'Asia/Dhaka'],
      );
      inst = { id };
      console.log('[seedupdate] Created institution SIMT.');
    } else if (inst.name !== 'Saic Institute of Management and Technology (SIMT)') {
      await conn.query('UPDATE institutions SET name = ? WHERE id = ?', [
        'Saic Institute of Management and Technology (SIMT)',
        inst.id,
      ]);
      console.log('[seedupdate] Updated institution display name to Saic Institute of Management and Technology (SIMT).');
    }

    // 4. Ensure default Mirpur-14 branch exists & backfill null branch_id rows
    let mirpurBranch = await queryOne('SELECT id FROM branches WHERE code = ?', ['MIRPUR-14']);
    if (!mirpurBranch) {
      const id = randomUUID();
      await conn.query(
        'INSERT INTO branches (id, institution_id, code, name, address, is_default, is_active) VALUES (?, ?, ?, ?, ?, 1, 1)',
        [id, inst.id, 'MIRPUR-14', 'Mirpur-14', 'Mirpur-14, Dhaka, Bangladesh'],
      );
      mirpurBranch = { id };
      console.log('[seedupdate] Created default branch: Mirpur-14.');
    }

    await conn.query('UPDATE student_profiles SET branch_id = ? WHERE branch_id IS NULL', [mirpurBranch.id]);
    await conn.query('UPDATE teacher_profiles SET branch_id = ? WHERE branch_id IS NULL', [mirpurBranch.id]);
    await conn.query('UPDATE pre_registered_students SET branch_id = ? WHERE branch_id IS NULL', [mirpurBranch.id]);

    // 5. Ensure default Super Admin platform settings exist (preserves any custom values)
    for (const [k, v] of DEFAULT_SETTINGS) {
      await conn.query(
        'INSERT IGNORE INTO platform_settings (setting_key, setting_value) VALUES (?, ?)',
        [k, v],
      );
    }

    // 6. Ensure roles & permissions exist
    const roleIds = {};
    for (const [code, name] of [
      ['STUDENT', 'Student'],
      ['TEACHER', 'Teacher'],
      ['GUIDE_TEACHER', 'Guide Teacher'],
      ['ADMIN', 'Administrator'],
      ['SUPER_ADMIN', 'Super Administrator'],
    ]) {
      let row = await queryOne('SELECT id FROM roles WHERE code = ?', [code]);
      if (!row) {
        const id = randomUUID();
        await conn.query('INSERT INTO roles (id, code, name) VALUES (?, ?, ?)', [id, code, name]);
        row = { id };
      }
      roleIds[code] = row.id;
    }

    const permIds = {};
    for (const permCode of PERMISSIONS) {
      let pRow = await queryOne('SELECT id FROM permissions WHERE code = ?', [permCode]);
      if (!pRow) {
        const id = randomUUID();
        await conn.query('INSERT INTO permissions (id, code, description) VALUES (?, ?, ?)', [
          id,
          permCode,
          permCode.replace(/_/g, ' '),
        ]);
        pRow = { id };
      }
      permIds[permCode] = pRow.id;
      await conn.query(
        'INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?)',
        [roleIds.SUPER_ADMIN, pRow.id],
      );
      if (permCode !== 'SETTINGS_MANAGE' && permCode !== 'USER_IMPERSONATE' && permCode !== 'SMTP_MANAGE') {
        await conn.query(
          'INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?)',
          [roleIds.ADMIN, pRow.id],
        );
      }
    }

    // 7. Ensure Super Admin account exists
    const adminEmail = (process.env.SEED_ADMIN_EMAIL || 'admin@saiccampus.edu.bd').trim().toLowerCase();
    const adminPassword = process.env.SEED_ADMIN_PASSWORD || 'ChangeMe12345!';
    let adminUser = await queryOne('SELECT id FROM users WHERE email = ?', [adminEmail]);
    if (!adminUser) {
      const id = randomUUID();
      const passwordHash = await bcrypt.hash(adminPassword, 10);
      await conn.query(
        `INSERT INTO users (id, email, full_name, password_hash, account_status, email_verified_at, is_active)
         VALUES (?, ?, ?, ?, 'VERIFIED', NOW(3), 1)`,
        [id, adminEmail, 'Institutional Super Admin', passwordHash],
      );
      adminUser = { id };
      console.log(`[seedupdate] Created Super Admin account: ${adminEmail}`);
    } else {
      await conn.query(
        "UPDATE users SET account_status = 'VERIFIED', is_active = 1 WHERE id = ?",
        [adminUser.id],
      );
    }
    await conn.query('INSERT IGNORE INTO user_roles (user_id, role_id) VALUES (?, ?)', [
      adminUser.id,
      roleIds.SUPER_ADMIN,
    ]);

    // 8. Ensure Programs exist
    const programIds = {};
    for (const prog of DEFAULT_PROGRAMS) {
      let row = await queryOne('SELECT id FROM programs WHERE code = ?', [prog.code]);
      if (!row) {
        const id = randomUUID();
        await conn.query(
          'INSERT INTO programs (id, institution_id, code, name, degree_level, duration_terms, is_active) VALUES (?, ?, ?, ?, ?, ?, 1)',
          [id, inst.id, prog.code, prog.name, prog.level, prog.terms],
        );
        row = { id };
        console.log(`[seedupdate] Created Program: ${prog.code} - ${prog.name}`);
      }
      programIds[prog.code] = row.id;
    }

    // 9. Ensure Departments exist
    const deptRows = [];
    for (const dept of DEFAULT_DEPARTMENTS) {
      const progId = programIds[dept.program];
      let row = await queryOne('SELECT id FROM departments WHERE program_id = ? AND code = ?', [
        progId,
        dept.code,
      ]);
      if (!row) {
        const id = randomUUID();
        await conn.query(
          'INSERT INTO departments (id, program_id, code, name, is_active) VALUES (?, ?, ?, ?, 1)',
          [id, progId, dept.code, dept.name],
        );
        row = { id };
        console.log(`[seedupdate] Created Department: ${dept.code} - ${dept.name}`);
      }
      deptRows.push({ ...dept, id: row.id, programId: progId });
    }

    // 10. Ensure Sessions & Default 1st-8th Semesters exist for each Program
    const currentSessionByProgram = {};
    for (const prog of DEFAULT_PROGRAMS) {
      const progId = programIds[prog.code];
      for (const ses of DEFAULT_SESSIONS) {
        let sRow = await queryOne('SELECT id FROM academic_sessions WHERE program_id = ? AND code = ?', [
          progId,
          ses.code,
        ]);
        if (!sRow) {
          const id = randomUUID();
          await conn.query(
            'INSERT INTO academic_sessions (id, program_id, code, name, is_current, is_active) VALUES (?, ?, ?, ?, ?, 1)',
            [id, progId, ses.code, ses.name, ses.isCurrent],
          );
          sRow = { id };
        }
        if (ses.isCurrent) {
          currentSessionByProgram[prog.code] = sRow.id;
        }

        // Ensure Semesters 1-8 exist for this session
        for (let i = 0; i < DEFAULT_SEMESTERS.length; i++) {
          const semName = DEFAULT_SEMESTERS[i];
          const seq = i + 1;
          const existingTerm = await queryOne(
            'SELECT id FROM academic_terms WHERE session_id = ? AND sequence_order = ?',
            [sRow.id, seq],
          );
          if (!existingTerm) {
            await conn.query(
              'INSERT INTO academic_terms (id, session_id, name, sequence_order, is_current, is_active) VALUES (?, ?, ?, ?, ?, 1)',
              [randomUUID(), sRow.id, semName, seq, seq === 1 ? 1 : 0],
            );
          }
        }
      }
    }

    // 11. Ensure Batches & Sections (A Morning, B Day) exist for every Department
    for (const dept of deptRows) {
      const sessId = currentSessionByProgram[dept.program];
      const batchCode = `${dept.code}-25`;
      let bRow = await queryOne(
        'SELECT id FROM batches WHERE department_id = ? AND session_id = ? AND code = ?',
        [dept.id, sessId, batchCode],
      );
      if (!bRow) {
        const id = randomUUID();
        await conn.query(
          'INSERT INTO batches (id, department_id, session_id, code, name, is_active) VALUES (?, ?, ?, ?, ?, 1)',
          [id, dept.id, sessId, batchCode, `${dept.code} Batch 2025`],
        );
        bRow = { id };
      }

      for (const sec of [
        { code: 'A', name: 'Section A', shift: 'Morning' },
        { code: 'B', name: 'Section B', shift: 'Day' },
      ]) {
        const existingSec = await queryOne('SELECT id FROM sections WHERE batch_id = ? AND code = ?', [
          bRow.id,
          sec.code,
        ]);
        if (!existingSec) {
          await conn.query(
            'INSERT INTO sections (id, batch_id, code, name, shift, is_active) VALUES (?, ?, ?, ?, ?, 1)',
            [randomUUID(), bRow.id, sec.code, sec.name, sec.shift],
          );
        }
      }
    }

    // 12. Ensure sample accounts with explicit user_roles & user_permissions
    async function ensureUserWithRolesAndPerms({ email, fullName, password, roles, permissions }) {
      const normalized = email.trim().toLowerCase();
      let u = await queryOne('SELECT id FROM users WHERE email = ?', [normalized]);
      if (!u) {
        const id = randomUUID();
        const hash = await bcrypt.hash(password, 10);
        await conn.query(
          `INSERT INTO users (id, email, full_name, password_hash, account_status, email_verified_at, is_active)
           VALUES (?, ?, ?, ?, 'VERIFIED', NOW(3), 1)`,
          [id, normalized, fullName, hash],
        );
        u = { id };
        console.log(`[seedupdate] Created user: ${normalized}`);
      }
      for (const rCode of roles) {
        if (roleIds[rCode]) {
          await conn.query('INSERT IGNORE INTO user_roles (user_id, role_id) VALUES (?, ?)', [
            u.id,
            roleIds[rCode],
          ]);
        }
      }
      for (const pCode of permissions) {
        if (permIds[pCode]) {
          await conn.query('INSERT IGNORE INTO user_permissions (user_id, permission_id) VALUES (?, ?)', [
            u.id,
            permIds[pCode],
          ]);
        }
      }
      return u.id;
    }

    // Super Admin explicit user_permissions
    for (const pCode of PERMISSIONS) {
      await conn.query('INSERT IGNORE INTO user_permissions (user_id, permission_id) VALUES (?, ?)', [
        adminUser.id,
        permIds[pCode],
      ]);
    }

    // Campus Admin
    await ensureUserWithRolesAndPerms({
      email: 'campus.admin@saiccampus.edu.bd',
      fullName: 'SIMT Campus Admin',
      password: 'Admin12345!',
      roles: ['ADMIN'],
      permissions: [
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
        'MESSAGE_SEND',
      ],
    });

    const cstDept = deptRows.find((d) => d.code === 'CST') || deptRows[0];
    const cstSessId = currentSessionByProgram.DIPLOMA;
    const cstTerm = await queryOne(
      'SELECT id FROM academic_terms WHERE session_id = ? AND sequence_order = 1 LIMIT 1',
      [cstSessId],
    );
    const cstBatch = await queryOne(
      'SELECT id FROM batches WHERE department_id = ? AND session_id = ? LIMIT 1',
      [cstDept.id, cstSessId],
    );
    const cstSectionA = await queryOne(
      "SELECT id FROM sections WHERE batch_id = ? AND code = 'A' LIMIT 1",
      [cstBatch.id],
    );

    // Guide Teacher
    const guideTeacherUserId = await ensureUserWithRolesAndPerms({
      email: 'guide.teacher@saiccampus.edu.bd',
      fullName: 'Md. Mahmudul Hasan (Guide Teacher)',
      password: 'Teacher12345!',
      roles: ['TEACHER', 'GUIDE_TEACHER'],
      permissions: [
        'STUDENT_MANAGE',
        'ATTENDANCE_MANAGE',
        'MATERIAL_MANAGE',
        'ASSIGNMENT_MANAGE',
        'RESULT_MANAGE',
        'MESSAGE_SEND',
      ],
    });
    const existingGuideTp = await queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [guideTeacherUserId]);
    if (!existingGuideTp) {
      await conn.query(
        `INSERT INTO teacher_profiles (id, user_id, department_id, branch_id, employee_code, designation, qualification, is_guide_teacher, guide_section_id, is_active)
         VALUES (?, ?, ?, ?, 'SIMT-T-1001', 'Senior Instructor', 'B.Sc. in CSE', 1, ?, 1)`,
        [randomUUID(), guideTeacherUserId, cstDept.id, mirpurBranch.id, cstSectionA?.id || null],
      );
    }

    // Regular Teacher
    const teacherUserId = await ensureUserWithRolesAndPerms({
      email: 'teacher@saiccampus.edu.bd',
      fullName: 'Farhana Akter (Lecturer)',
      password: 'Teacher12345!',
      roles: ['TEACHER'],
      permissions: ['ATTENDANCE_MANAGE', 'MATERIAL_MANAGE', 'ASSIGNMENT_MANAGE', 'MESSAGE_SEND'],
    });
    const existingTp = await queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [teacherUserId]);
    if (!existingTp) {
      await conn.query(
        `INSERT INTO teacher_profiles (id, user_id, department_id, branch_id, employee_code, designation, qualification, is_guide_teacher, is_active)
         VALUES (?, ?, ?, ?, 'SIMT-T-1002', 'Lecturer', 'B.Sc. in CSE', 0, 1)`,
        [randomUUID(), teacherUserId, cstDept.id, mirpurBranch.id],
      );
    }

    // Verified Student
    const studentUserId = await ensureUserWithRolesAndPerms({
      email: 'student@saiccampus.edu.bd',
      fullName: 'Tanvir Ahmed',
      password: 'Student12345!',
      roles: ['STUDENT'],
      permissions: ['MESSAGE_SEND'],
    });
    const existingSp = await queryOne('SELECT id FROM student_profiles WHERE user_id = ?', [studentUserId]);
    if (!existingSp && cstBatch && cstSectionA) {
      await conn.query(
        `INSERT INTO student_profiles (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id)
         VALUES (?, ?, 'SIMT-2025-001', 'SIMT-2025-001', ?, ?, ?, ?, ?, ?, ?)`,
        [
          randomUUID(),
          studentUserId,
          programIds.DIPLOMA,
          cstDept.id,
          cstSessId,
          cstBatch.id,
          cstSectionA.id,
          mirpurBranch.id,
          cstTerm?.id || null,
        ],
      );
    }

    // Sample Pre-Registered Student (for testing Roll Auto-Fill on /register)
    const existingPre = await queryOne('SELECT id FROM pre_registered_students WHERE student_id_number = ?', [
      'SIMT-2025-002',
    ]);
    if (!existingPre && cstBatch && cstSectionA) {
      await conn.query(
        `INSERT INTO pre_registered_students (id, student_id_number, full_name, phone, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, created_by_user_id)
         VALUES (?, 'SIMT-2025-002', 'Md. Sakib Hasan', '01700000002', ?, ?, ?, ?, ?, ?, ?, ?)`,
        [
          randomUUID(),
          programIds.DIPLOMA,
          cstDept.id,
          cstSessId,
          cstBatch.id,
          cstSectionA.id,
          mirpurBranch.id,
          cstTerm?.id || null,
          guideTeacherUserId,
        ],
      );
    }

    console.log(`[seedupdate] Done! Super Admin (${adminEmail}), Campus Admin, Guide Teacher, Teacher, Student, user_roles, user_permissions, and academic records are ready.`);
  } finally {
    await conn.end();
  }
}

runSeedUpdate().catch((err) => {
  console.error('[seedupdate] Failed:', err?.message || err?.code || String(err));
  if (err?.errors) {
    for (const sub of err.errors) {
      console.error('  -', sub?.message || sub?.code || String(sub));
    }
  }
  process.exit(1);
});
