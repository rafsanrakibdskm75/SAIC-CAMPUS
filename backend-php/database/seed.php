<?php
declare(strict_types=1);

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use SaicCampus\Middleware\SecurityMiddleware;

const SEED_PERMISSIONS = [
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
    'FEE_MANAGE',
    'LIBRARY_MANAGE',
    'TRANSPORT_MANAGE',
    'LEAVE_MANAGE',
    'REPORT_READ',
    'CAMPUS_MANAGE',
    'ROLE_MANAGE',
    'BACKUP_MANAGE',
];

const SEED_DEPARTMENTS = [
    ['program' => 'DIPLOMA', 'code' => 'CST', 'name' => 'Computer Science & Technology'],
    ['program' => 'DIPLOMA', 'code' => 'CIVIL', 'name' => 'Civil Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'EEE', 'name' => 'Electrical Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'MECH', 'name' => 'Mechanical Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'ARCH', 'name' => 'Architecture Engineering'],
    ['program' => 'DIPLOMA', 'code' => 'AUTO', 'name' => 'Automobile Engineering'],
    ['program' => 'BSC', 'code' => 'CSE', 'name' => 'B.Sc. in Computer Science & Engineering'],
    ['program' => 'BSC', 'code' => 'BBA', 'name' => 'Bachelor of Business Administration'],
];

try {
    // 1. Institution
    $inst = Db::queryOne('SELECT id FROM institutions WHERE code = ?', ['SIMT']);
    if (!$inst) {
        $id = Db::uuid();
        Db::execute(
            'INSERT INTO institutions (id, code, name, short_name, timezone) VALUES (?, ?, ?, ?, ?)',
            [$id, 'SIMT', 'Saic Institute of Management and Technology (SIMT)', 'SAIC CAMPUS', 'Asia/Dhaka']
        );
        $inst = ['id' => $id];
    }

    // 1b. Default Branch (Mirpur-14)
    $defaultBranch = Db::queryOne('SELECT id FROM branches WHERE code = ?', ['MIRPUR-14']);
    if (!$defaultBranch) {
        Db::execute(
            'INSERT INTO branches (id, institution_id, code, name, address, is_default, is_active) VALUES (?, ?, ?, ?, ?, 1, 1)',
            [Db::uuid(), $inst['id'], 'MIRPUR-14', 'Mirpur-14', 'Mirpur-14, Dhaka, Bangladesh']
        );
    }

    // 1c. Default Super Admin Platform Settings
    $defaultSettings = [
        ['institution_name', 'Saic Institute of Management and Technology (SIMT)'],
        ['default_branch_code', 'MIRPUR-14'],
        ['allow_student_registration', 'true'],
        ['allow_teacher_registration', 'true'],
        ['require_teacher_admin_approval', 'true'],
        ['require_student_college_id', 'true'],
        ['special_settings_enabled', 'true'],
        ['maintenance_mode', 'false'],
        ['maintenance_message', 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.'],
        ['maintenance_title', 'Scheduled Maintenance'],
        ['maintenance_eta', ''],
        ['maintenance_animation', 'orbit'],
        ['maintenance_media', ''],
        ['maintenance_media_type', ''],
    ];
    foreach ($defaultSettings as [$k, $v]) {
        Db::execute('INSERT IGNORE INTO platform_settings (setting_key, setting_value) VALUES (?, ?)', [$k, $v]);
    }

    // 2. Programs
    $programIds = [];
    foreach ([
        ['code' => 'DIPLOMA', 'name' => 'Diploma in Engineering', 'level' => 'DIPLOMA', 'terms' => 8],
        ['code' => 'BSC', 'name' => 'B.Sc. / Honours Program', 'level' => 'BSC', 'terms' => 8],
    ] as $prog) {
        $row = Db::queryOne('SELECT id FROM programs WHERE code = ?', [$prog['code']]);
        if (!$row) {
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO programs (id, institution_id, code, name, degree_level, duration_terms) VALUES (?, ?, ?, ?, ?, ?)',
                [$id, $inst['id'], $prog['code'], $prog['name'], $prog['level'], $prog['terms']]
            );
            $row = ['id' => $id];
        }
        $programIds[$prog['code']] = $row['id'];
    }

    // 3. Departments
    foreach (SEED_DEPARTMENTS as $dept) {
        $progId = $programIds[$dept['program']];
        $existing = Db::queryOne('SELECT id FROM departments WHERE program_id = ? AND code = ?', [$progId, $dept['code']]);
        if (!$existing) {
            Db::execute(
                'INSERT INTO departments (id, program_id, code, name) VALUES (?, ?, ?, ?)',
                [Db::uuid(), $progId, $dept['code'], $dept['name']]
            );
        }
    }

    // 4. Roles & Permissions
    $roleIds = [];
    foreach ([
        ['STUDENT', 'Student'],
        ['TEACHER', 'Teacher'],
        ['GUIDE_TEACHER', 'Guide Teacher'],
        ['ADMIN', 'Administrator'],
        ['SUPER_ADMIN', 'Super Administrator'],
        ['ACCOUNTANT', 'Accountant'],
        ['LIBRARIAN', 'Librarian'],
        ['STAFF', 'Staff'],
    ] as [$code, $name]) {
        $row = Db::queryOne('SELECT id FROM roles WHERE code = ?', [$code]);
        if (!$row) {
            $id = Db::uuid();
            Db::execute('INSERT INTO roles (id, code, name) VALUES (?, ?, ?)', [$id, $code, $name]);
            $row = ['id' => $id];
        }
        $roleIds[$code] = $row['id'];
    }

    foreach (SEED_PERMISSIONS as $permCode) {
        $pRow = Db::queryOne('SELECT id FROM permissions WHERE code = ?', [$permCode]);
        if (!$pRow) {
            $id = Db::uuid();
            Db::execute(
                'INSERT INTO permissions (id, code, description) VALUES (?, ?, ?)',
                [$id, $permCode, str_replace('_', ' ', $permCode)]
            );
            $pRow = ['id' => $id];
        }
        Db::execute(
            'INSERT IGNORE INTO role_permissions (role_id, permission_id) VALUES (?, ?), (?, ?)',
            [$roleIds['SUPER_ADMIN'], $pRow['id'], $roleIds['ADMIN'], $pRow['id']]
        );
    }

    // 5. Super Admin account. No default password: creating the account
    // requires SEED_ADMIN_PASSWORD in .env (min 12 chars). Re-running the
    // seed on an existing install does not need it and never resets it.
    $adminEmail = strtolower(Env::str('SEED_ADMIN_EMAIL', 'admin@saiccampus.edu.bd'));
    $adminUser = Db::queryOne('SELECT id FROM users WHERE email = ?', [$adminEmail]);
    if (!$adminUser) {
        $adminPassword = (string) Env::get('SEED_ADMIN_PASSWORD', '');
        if (strlen($adminPassword) < 12 || Env::isWeakSecretValue($adminPassword, 12)) {
            throw new RuntimeException(
                'Set SEED_ADMIN_PASSWORD (min 12 chars, not a placeholder) in .env before seeding the Super Admin account'
            );
        }
        $passwordHash = SecurityMiddleware::hashPassword($adminPassword);
        $id = Db::uuid();
        Db::execute(
            "INSERT INTO users (id, email, full_name, password_hash, account_status, email_verified_at, is_active)
             VALUES (?, ?, ?, ?, 'VERIFIED', NOW(3), 1)",
            [$id, $adminEmail, 'Institutional Super Admin', $passwordHash]
        );
        $adminUser = ['id' => $id];
    }
    Db::execute('INSERT IGNORE INTO user_roles (user_id, role_id) VALUES (?, ?)', [$adminUser['id'], $roleIds['SUPER_ADMIN']]);

    echo "[db:seed] Baseline SAIC CAMPUS MySQL data ready. Super Admin: {$adminEmail}\n";
} catch (Throwable $e) {
    fwrite(STDERR, "[db:seed] Failed: " . $e->getMessage() . "\n");
    exit(1);
}
