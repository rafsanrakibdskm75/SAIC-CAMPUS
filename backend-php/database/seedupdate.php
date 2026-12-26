<?php
declare(strict_types=1);

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use SaicCampus\Middleware\SecurityMiddleware;

$DEFAULT_PROGRAMS = [
    ['code' => 'DIPLOMA', 'name' => 'Diploma in Engineering', 'level' => 'DIPLOMA', 'terms' => 8],
    ['code' => 'BSC', 'name' => 'B.Sc. / Honours Program', 'level' => 'BSC', 'terms' => 8],
];

$DEFAULT_DEPARTMENTS = [
    ['program' => 'DIPLOMA', 'code' => 'CST', 'name' => 'Computer Science & Technology'],
    ['program' => 'DIPLOMA', 'code' => 'CIVIL', 'name' => 'Civil Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'EEE', 'name' => 'Electrical Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'MECH', 'name' => 'Mechanical Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'ARCH', 'name' => 'Architecture Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'AUTO', 'name' => 'Automobile Engineering'],
    ['program' => 'BSC', 'code' => 'CSE', 'name' => 'B.Sc. in Computer Science & Engineering'],
    ['program' => 'BSC', 'code' => 'BBA', 'name' => 'Bachelor of Business Administration'],
];

$DEFAULT_SESSIONS = [
    ['code' => '2025-26', 'name' => 'Session 2025-2026', 'isCurrent' => 1],
    ['code' => '2024-25', 'name' => 'Session 2024-2025', 'isCurrent' => 0],
    ['code' => '2023-24', 'name' => 'Session 2023-2024', 'isCurrent' => 0],
];

$DEFAULT_SEMESTERS = [
    '1st Semester', '2nd Semester', '3rd Semester', '4th Semester',
    '5th Semester', '6th Semester', '7th Semester', '8th Semester',
];

$DEFAULT_SETTINGS = [
    ['institution_name', 'Saic Institute of Management and Technology (SIMT)'],
    ['default_branch_code', 'MIRPUR-14'],
    ['allow_student_registration', 'true'],
    ['allow_teacher_registration', 'true'],
    ['require_teacher_admin_approval', 'true'],
    ['require_student_college_id', 'true'],
];

$PERMISSIONS = [
    'ACADEMIC_STRUCTURE_MANAGE', 'STUDENT_VERIFY', 'STUDENT_MANAGE', 'TEACHER_MANAGE',
    'ROUTINE_MANAGE', 'ATTENDANCE_MANAGE', 'NOTICE_PUBLISH', 'MATERIAL_MANAGE',
    'ASSIGNMENT_MANAGE', 'RESULT_MANAGE', 'AUDIT_READ', 'SMTP_MANAGE',
    'MESSAGE_SEND', 'SETTINGS_MANAGE', 'USER_IMPERSONATE',
];

try {
    $cfg = Env::getMysqlConfig();
    $pdo = Db::pdo();
    echo "[seedupdate] Connected to MySQL database `{$cfg['database']}`. Checking schema & data...\n";

    // 1. Ensure newer tables exist
    $pdo->exec("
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
    ");

    // 2. Ensure columns exist
    $ensureColumn = static function (string $table, string $column, string $alterSql) use ($pdo, $cfg): void {
        $row = Db::queryOne(
            'SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND COLUMN_NAME = ?',
            [$cfg['database'], $table, $column]
        );
        if (!$row) {
            $pdo->exec("ALTER TABLE {$table} {$alterSql}");
            echo "[seedupdate] Added column {$table}.{$column}\n";
        }
    };

    $ensureColumn('users', 'avatar_storage_key', 'ADD COLUMN avatar_storage_key VARCHAR(255) NULL AFTER full_name');
    $ensureColumn('users', 'address', 'ADD COLUMN address VARCHAR(255) NULL AFTER avatar_storage_key');
    $ensureColumn('users', 'bio', 'ADD COLUMN bio VARCHAR(255) NULL AFTER address');
    $ensureColumn('users', 'date_of_birth', 'ADD COLUMN date_of_birth DATE NULL AFTER bio');
    $ensureColumn('users', 'blood_group', 'ADD COLUMN blood_group VARCHAR(12) NULL AFTER date_of_birth');
    $ensureColumn('users', 'id_card_locked', 'ADD COLUMN id_card_locked TINYINT(1) NOT NULL DEFAULT 0 AFTER blood_group');
    $ensureColumn('users', 'id_card_generated_at', 'ADD COLUMN id_card_generated_at DATETIME(3) NULL AFTER id_card_locked');
    $ensureColumn('teacher_profiles', 'is_guide_teacher', 'ADD COLUMN is_guide_teacher TINYINT(1) NOT NULL DEFAULT 0 AFTER qualification');
    $ensureColumn('teacher_profiles', 'guide_section_id', 'ADD COLUMN guide_section_id CHAR(36) NULL AFTER is_guide_teacher');
    $ensureColumn('teacher_profiles', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER department_id');
    $ensureColumn('student_profiles', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id');
    $ensureColumn('pre_registered_students', 'branch_id', 'ADD COLUMN branch_id CHAR(36) NULL AFTER section_id');
    $ensureColumn('pre_registered_students', 'current_term_id', 'ADD COLUMN current_term_id CHAR(36) NULL AFTER branch_id');

    // 3. Institution
    $inst = Db::queryOne('SELECT id, name FROM institutions WHERE code = ?', ['SIMT']);
    if (!$inst) {
        $id = Db::uuid();
        Db::execute(
            'INSERT INTO institutions (id, code, name, short_name, timezone) VALUES (?, ?, ?, ?, ?)',
            [$id, 'SIMT', 'Saic Institute of Management and Technology (SIMT)', 'SAIC CAMPUS', 'Asia/Dhaka']
        );
        $inst = ['id' => $id];
        echo "[seedupdate] Created institution SIMT.\n";
    } elseif ($inst['name'] !== 'Saic Institute of Management and Technology (SIMT)') {
        Db::execute('UPDATE institutions SET name = ? WHERE id = ?', ['Saic Institute of Management and Technology (SIMT)', $inst['id']]);
    }

    // 4. Default Mirpur-14 Branch
    $mirpurBranch = Db::queryOne('SELECT id FROM branches WHERE code = ?', ['MIRPUR-14']);
    if (!$mirpurBranch) {
        $id = Db::uuid();
        Db::execute(
            'INSERT INTO branches (id, institution_id, code, name, address, is_default, is_active) VALUES (?, ?, ?, ?, ?, 1, 1)',
            [$id, $inst['id'], 'MIRPUR-14', 'Mirpur-14', 'Mirpur-14, Dhaka, Bangladesh']
        );
        $mirpurBranch = ['id' => $id];
        echo "[seedupdate] Created default branch: Mirpur-14.\n";
    }
    Db::execute('UPDATE student_profiles SET branch_id = ? WHERE branch_id IS NULL', [$mirpurBranch['id']]);
    Db::execute('UPDATE teacher_profiles SET branch_id = ? WHERE branch_id IS NULL', [$mirpurBranch['id']]);
    Db::execute('UPDATE pre_registered_students SET branch_id = ? WHERE branch_id IS NULL', [$mirpurBranch['id']]);

    // 5. Settings
    foreach ($DEFAULT_SETTINGS as [$k, $v]) {
        Db::execute('INSERT IGNORE INTO platform_settings (setting_key, setting_value) VALUES (?, ?)', [$k, $v]);
    }

    // 6. Roles & Permissions
    $roleIds = [];
    foreach ([
        ['STUDENT', 'Student'],
        ['TEACHER', 'Teacher'],
        ['GUIDE_TEACHER', 'Guide Teacher'],
        ['ADMIN', 'Administrator'],
        ['SUPER_ADMIN', 'Super Administrator'],
    ] as [$code, $name]) {
        $row = Db::queryOne('SELECT id FROM roles WHERE code = ?', [$code]);
        if (!$row) {
            $id = Db::uuid();
            Db::execute('INSERT INTO roles (id, code, name) VALUES (?, ?, ?)', [$id, $code, $name]);
            $row = ['id' => $id];
        }
        $roleIds[$code] = $row['id'];
    }

    $permIds = [];
    foreach ($PERMISSIONS as $permCode) {
        $pRow = Db::queryOne('SELECT id FROM permissions WHERE code = ?', [$permCode]);
        if (!$pRow) {
            $id = Db::uuid();
            Db::execute('INSERT INTO permissions (id, code, description) VALUES (?, ?, ?)', [$id, $permCode, str_replace('_', ' ', $permCode)]);
            $pRow = ['id' => $id];
        }
        $permIds[$permCode] = $pRow['id'];
        Db::execute('INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?)', [$roleIds['SUPER_ADMIN'], $pRow['id']]);
        if (!in_array($permCode, ['SETTINGS_MANAGE', 'USER_IMPERSONATE', 'SMTP_MANAGE'], true)) {
            Db::execute('INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?)', [$roleIds['ADMIN'], $pRow['id']]);
        }
    }

    // 7. Super Admin
    $adminEmail = strtolower(Env::str('SEED_ADMIN_EMAIL', 'admin@saiccampus.edu.bd'));
    $adminUser = Db::queryOne('SELECT id FROM users WHERE email = ?', [$adminEmail]);
    if (!$adminUser) {
        $adminPassword = (string) Env::get('SEED_ADMIN_PASSWORD', '');
        if (strlen($adminPassword) < 12 || Env::isWeakSecretValue($adminPassword, 12)) {
            throw new RuntimeException(
                'Set SEED_ADMIN_PASSWORD (min 12 chars, not a placeholder) in .env before seeding the Super Admin account'
            );
        }
        $id = Db::uuid();
        $hash = SecurityMiddleware::hashPassword($adminPassword);
        Db::execute(
            "INSERT INTO users (id, email, full_name, password_hash, account_status, email_verified_at, is_active)
             VALUES (?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
            [$id, $adminEmail, 'Institutional Super Admin', $hash]
        );
        $adminUser = ['id' => $id];
        echo "[seedupdate] Created Super Admin account: {$adminEmail}\n";
    } else {
        Db::execute("UPDATE users SET account_status = 'VERIFIED', is_active = 1 WHERE id = ?", [$adminUser['id']]);
    }
    Db::execute('INSERT IGNORE INTO user_roles (user_id, role_id) VALUES (?, ?)', [$adminUser['id'], $roleIds['SUPER_ADMIN']]);
    foreach ($PERMISSIONS as $pCode) {
        Db::execute('INSERT IGNORE INTO user_permissions (user_id, permission_id) VALUES (?, ?)', [$adminUser['id'], $permIds[$pCode]]);
    }

    // 8. Programs
    $programIds = [];
    foreach ($DEFAULT_PROGRAMS as $prog) {
        $row = Db::queryOne('SELECT id FROM programs WHERE code = ?', [$prog['code']]);
        if (!$row) {
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO programs (id, institution_id, code, name, degree_level, duration_terms, is_active) VALUES (?, ?, ?, ?, ?, ?, 1)',
                [$id, $inst['id'], $prog['code'], $prog['name'], $prog['level'], $prog['terms']]
            );
            $row = ['id' => $id];
        }
        $programIds[$prog['code']] = $row['id'];
    }

    // 9. Departments
    $deptRows = [];
    foreach ($DEFAULT_DEPARTMENTS as $dept) {
        $progId = $programIds[$dept['program']];
        $row = Db::queryOne('SELECT id FROM departments WHERE program_id = ? AND code = ?', [$progId, $dept['code']]);
        if (!$row) {
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO departments (id, program_id, code, name, is_active) VALUES (?, ?, ?, ?, 1)',
                [$id, $progId, $dept['code'], $dept['name']]
            );
            $row = ['id' => $id];
        }
        $deptRows[] = array_merge($dept, ['id' => $row['id'], 'programId' => $progId]);
    }

    // 10. Sessions & Semesters 1-8
    $currentSessionByProgram = [];
    foreach ($DEFAULT_PROGRAMS as $prog) {
        $progId = $programIds[$prog['code']];
        foreach ($DEFAULT_SESSIONS as $ses) {
            $sRow = Db::queryOne('SELECT id FROM academic_sessions WHERE program_id = ? AND code = ?', [$progId, $ses['code']]);
            if (!$sRow) {
                $id = Db::uuid();
                Db::execute(
                    'INSERT INTO academic_sessions (id, program_id, code, name, is_current, is_active) VALUES (?, ?, ?, ?, ?, 1)',
                    [$id, $progId, $ses['code'], $ses['name'], $ses['isCurrent']]
                );
                $sRow = ['id' => $id];
            }
            if ($ses['isCurrent']) {
                $currentSessionByProgram[$prog['code']] = $sRow['id'];
            }
            foreach ($DEFAULT_SEMESTERS as $idx => $semName) {
                $seq = $idx + 1;
                if (!Db::queryOne('SELECT id FROM academic_terms WHERE session_id = ? AND sequence_order = ?', [$sRow['id'], $seq])) {
                    Db::execute(
                        'INSERT INTO academic_terms (id, session_id, name, sequence_order, is_current, is_active) VALUES (?, ?, ?, ?, ?, 1)',
                        [Db::uuid(), $sRow['id'], $semName, $seq, $seq === 1 ? 1 : 0]
                    );
                }
            }
        }
    }

    // 11. Batches & Sections
    foreach ($deptRows as $dept) {
        $sessId = $currentSessionByProgram[$dept['program']];
        $batchCode = $dept['code'] . '-25';
        $bRow = Db::queryOne('SELECT id FROM batches WHERE department_id = ? AND session_id = ? AND code = ?', [$dept['id'], $sessId, $batchCode]);
        if (!$bRow) {
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO batches (id, department_id, session_id, code, name, is_active) VALUES (?, ?, ?, ?, ?, 1)',
                [$id, $dept['id'], $sessId, $batchCode, $dept['code'] . ' Batch 2025']
            );
            $bRow = ['id' => $id];
        }
        foreach ([
            ['code' => 'A', 'name' => 'Section A', 'shift' => 'Morning'],
            ['code' => 'B', 'name' => 'Section B', 'shift' => 'Day'],
        ] as $sec) {
            if (!Db::queryOne('SELECT id FROM sections WHERE batch_id = ? AND code = ?', [$bRow['id'], $sec['code']])) {
                Db::execute(
                    'INSERT INTO sections (id, batch_id, code, name, shift, is_active) VALUES (?, ?, ?, ?, ?, 1)',
                    [Db::uuid(), $bRow['id'], $sec['code'], $sec['name'], $sec['shift']]
                );
            }
        }
    }

    // 12. Sample accounts — OFF unless SEED_SAMPLE_ACCOUNTS=true.
    // Passwords come from SEED_SAMPLE_PASSWORD, or a random one is
    // generated per account and printed once here. Nothing hardcoded.
    $samplePassword = static function (): string {
        $fromEnv = (string) Env::get('SEED_SAMPLE_PASSWORD', '');
        if (strlen($fromEnv) >= 12 && !Env::isWeakSecretValue($fromEnv, 12)) {
            return $fromEnv;
        }
        return bin2hex(random_bytes(9)) . 'A1!';
    };
    $ensureUser = static function (string $email, string $fullName, string $password, array $roles, array $perms) use ($roleIds, $permIds): string {
        $norm = strtolower(trim($email));
        $u = Db::queryOne('SELECT id FROM users WHERE email = ?', [$norm]);
        if (!$u) {
            $id = Db::uuid();
            $hash = SecurityMiddleware::hashPassword($password);
            Db::execute(
                "INSERT INTO users (id, email, full_name, password_hash, account_status, email_verified_at, is_active)
                 VALUES (?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
                [$id, $norm, $fullName, $hash]
            );
            $u = ['id' => $id];
            echo "[seedupdate] Created user: {$norm} (password: {$password})\n";
        }
        foreach ($roles as $rCode) {
            if (isset($roleIds[$rCode])) {
                Db::execute('INSERT IGNORE INTO user_roles (user_id, role_id) VALUES (?, ?)', [$u['id'], $roleIds[$rCode]]);
            }
        }
        foreach ($perms as $pCode) {
            if (isset($permIds[$pCode])) {
                Db::execute('INSERT IGNORE INTO user_permissions (user_id, permission_id) VALUES (?, ?)', [$u['id'], $permIds[$pCode]]);
            }
        }
        return (string) $u['id'];
    };

    if (!Env::bool('SEED_SAMPLE_ACCOUNTS', false)) {
        echo "[seedupdate] Sample accounts skipped (set SEED_SAMPLE_ACCOUNTS=true to create them).\n";
    } else {
    $ensureUser(
        'campus.admin@saiccampus.edu.bd',
        'SIMT Campus Admin',
        $samplePassword(),
        ['ADMIN'],
        [
            'ACADEMIC_STRUCTURE_MANAGE', 'STUDENT_VERIFY', 'STUDENT_MANAGE', 'TEACHER_MANAGE',
            'ROUTINE_MANAGE', 'ATTENDANCE_MANAGE', 'NOTICE_PUBLISH', 'MATERIAL_MANAGE',
            'ASSIGNMENT_MANAGE', 'RESULT_MANAGE', 'AUDIT_READ', 'MESSAGE_SEND',
        ]
    );

    $cstDept = $deptRows[0];
    foreach ($deptRows as $dr) {
        if ($dr['code'] === 'CST') {
            $cstDept = $dr;
            break;
        }
    }
    $cstSessId = $currentSessionByProgram['DIPLOMA'];
    $cstTerm = Db::queryOne('SELECT id FROM academic_terms WHERE session_id = ? AND sequence_order = 1 LIMIT 1', [$cstSessId]);
    $cstBatch = Db::queryOne('SELECT id FROM batches WHERE department_id = ? AND session_id = ? LIMIT 1', [$cstDept['id'], $cstSessId]);
    $cstSectionA = $cstBatch ? Db::queryOne("SELECT id FROM sections WHERE batch_id = ? AND code = 'A' LIMIT 1", [$cstBatch['id']]) : null;

    $guideTeacherUserId = $ensureUser(
        'guide.teacher@saiccampus.edu.bd',
        'Md. Mahmudul Hasan (Guide Teacher)',
        $samplePassword(),
        ['TEACHER', 'GUIDE_TEACHER'],
        ['STUDENT_MANAGE', 'ATTENDANCE_MANAGE', 'MATERIAL_MANAGE', 'ASSIGNMENT_MANAGE', 'RESULT_MANAGE', 'MESSAGE_SEND']
    );
    if (!Db::queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [$guideTeacherUserId])) {
        Db::execute(
            "INSERT INTO teacher_profiles (id, user_id, department_id, branch_id, employee_code, designation, qualification, is_guide_teacher, guide_section_id, is_active)
             VALUES (?, ?, ?, ?, 'SIMT-T-1001', 'Senior Instructor', 'B.Sc. in CSE', 1, ?, 1)",
            [Db::uuid(), $guideTeacherUserId, $cstDept['id'], $mirpurBranch['id'], $cstSectionA['id'] ?? null]
        );
    }

    $teacherUserId = $ensureUser(
        'teacher@saiccampus.edu.bd',
        'Farhana Akter (Lecturer)',
        $samplePassword(),
        ['TEACHER'],
        ['ATTENDANCE_MANAGE', 'MATERIAL_MANAGE', 'ASSIGNMENT_MANAGE', 'MESSAGE_SEND']
    );
    if (!Db::queryOne('SELECT id FROM teacher_profiles WHERE user_id = ?', [$teacherUserId])) {
        Db::execute(
            "INSERT INTO teacher_profiles (id, user_id, department_id, branch_id, employee_code, designation, qualification, is_guide_teacher, is_active)
             VALUES (?, ?, ?, ?, 'SIMT-T-1002', 'Lecturer', 'B.Sc. in CSE', 0, 1)",
            [Db::uuid(), $teacherUserId, $cstDept['id'], $mirpurBranch['id']]
        );
    }

    $studentUserId = $ensureUser(
        'student@saiccampus.edu.bd',
        'Tanvir Ahmed',
        $samplePassword(),
        ['STUDENT'],
        ['MESSAGE_SEND']
    );
    if (!Db::queryOne('SELECT id FROM student_profiles WHERE user_id = ?', [$studentUserId]) && $cstBatch && $cstSectionA) {
        Db::execute(
            "INSERT INTO student_profiles (id, user_id, student_id_number, verified_student_id_number, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id)
             VALUES (?, ?, 'SIMT-2025-001', 'SIMT-2025-001', ?, ?, ?, ?, ?, ?, ?)",
            [Db::uuid(), $studentUserId, $programIds['DIPLOMA'], $cstDept['id'], $cstSessId, $cstBatch['id'], $cstSectionA['id'], $mirpurBranch['id'], $cstTerm['id'] ?? null]
        );
    }

    if (!Db::queryOne('SELECT id FROM pre_registered_students WHERE student_id_number = ?', ['SIMT-2025-002']) && $cstBatch && $cstSectionA) {
        Db::execute(
            "INSERT INTO pre_registered_students (id, student_id_number, full_name, phone, program_id, department_id, session_id, batch_id, section_id, branch_id, current_term_id, created_by_user_id)
             VALUES (?, 'SIMT-2025-002', 'Md. Sakib Hasan', '01700000002', ?, ?, ?, ?, ?, ?, ?, ?)",
            [Db::uuid(), $programIds['DIPLOMA'], $cstDept['id'], $cstSessId, $cstBatch['id'], $cstSectionA['id'], $mirpurBranch['id'], $cstTerm['id'] ?? null, $guideTeacherUserId]
        );
    }

    }
    echo "[seedupdate] Done. Super Admin ({$adminEmail}), roles, permissions and academic records are ready.\n";
} catch (Throwable $e) {
    fwrite(STDERR, "[seedupdate] Failed: " . $e->getMessage() . "\n");
    exit(1);
}
