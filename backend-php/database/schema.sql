-- SAIC CAMPUS — Complete MySQL 8 / MariaDB Schema
-- Charset: utf8mb4, Engine: InnoDB, UTC timestamps (DATETIME(3))

SET NAMES utf8mb4;
SET FOREIGN_KEY_CHECKS = 0;

-- 1. Academics Hierarchy
CREATE TABLE IF NOT EXISTS institutions (
  id CHAR(36) PRIMARY KEY,
  code VARCHAR(32) NOT NULL UNIQUE,
  name VARCHAR(200) NOT NULL,
  short_name VARCHAR(64) NOT NULL,
  timezone VARCHAR(64) NOT NULL DEFAULT 'Asia/Dhaka',
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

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

CREATE TABLE IF NOT EXISTS programs (
  id CHAR(36) PRIMARY KEY,
  institution_id CHAR(36) NOT NULL,
  code VARCHAR(32) NOT NULL UNIQUE,
  name VARCHAR(160) NOT NULL,
  degree_level ENUM('DIPLOMA','BSC') NOT NULL,
  duration_terms INT NOT NULL DEFAULT 8,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_programs_institution FOREIGN KEY (institution_id) REFERENCES institutions(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS departments (
  id CHAR(36) PRIMARY KEY,
  program_id CHAR(36) NOT NULL,
  code VARCHAR(32) NOT NULL,
  name VARCHAR(160) NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_dept_program_code (program_id, code),
  CONSTRAINT fk_departments_program FOREIGN KEY (program_id) REFERENCES programs(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS academic_sessions (
  id CHAR(36) PRIMARY KEY,
  program_id CHAR(36) NOT NULL,
  code VARCHAR(32) NOT NULL,
  name VARCHAR(100) NOT NULL,
  start_date DATE NULL,
  end_date DATE NULL,
  is_current TINYINT(1) NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_session_program_code (program_id, code),
  CONSTRAINT fk_sessions_program FOREIGN KEY (program_id) REFERENCES programs(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS academic_terms (
  id CHAR(36) PRIMARY KEY,
  session_id CHAR(36) NOT NULL,
  name VARCHAR(100) NOT NULL,
  sequence_order INT NOT NULL DEFAULT 1,
  is_current TINYINT(1) NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_terms_session FOREIGN KEY (session_id) REFERENCES academic_sessions(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS batches (
  id CHAR(36) PRIMARY KEY,
  department_id CHAR(36) NOT NULL,
  session_id CHAR(36) NOT NULL,
  code VARCHAR(32) NOT NULL,
  name VARCHAR(100) NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_batches_department FOREIGN KEY (department_id) REFERENCES departments(id),
  CONSTRAINT fk_batches_session FOREIGN KEY (session_id) REFERENCES academic_sessions(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS sections (
  id CHAR(36) PRIMARY KEY,
  batch_id CHAR(36) NOT NULL,
  code VARCHAR(32) NOT NULL,
  name VARCHAR(100) NOT NULL,
  shift VARCHAR(32) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_sections_batch FOREIGN KEY (batch_id) REFERENCES batches(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS subjects (
  id CHAR(36) PRIMARY KEY,
  department_id CHAR(36) NOT NULL,
  code VARCHAR(32) NOT NULL,
  name VARCHAR(160) NOT NULL,
  credit_hours DECIMAL(4,1) NOT NULL DEFAULT 3.0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_subject_dept_code (department_id, code),
  CONSTRAINT fk_subjects_department FOREIGN KEY (department_id) REFERENCES departments(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS subject_offerings (
  id CHAR(36) PRIMARY KEY,
  subject_id CHAR(36) NOT NULL,
  term_id CHAR(36) NOT NULL,
  section_id CHAR(36) NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_offering_sub_term_sec (subject_id, term_id, section_id),
  CONSTRAINT fk_offerings_subject FOREIGN KEY (subject_id) REFERENCES subjects(id),
  CONSTRAINT fk_offerings_term FOREIGN KEY (term_id) REFERENCES academic_terms(id),
  CONSTRAINT fk_offerings_section FOREIGN KEY (section_id) REFERENCES sections(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 2. Identity & RBAC
CREATE TABLE IF NOT EXISTS users (
  id CHAR(36) PRIMARY KEY,
  email VARCHAR(191) NOT NULL UNIQUE,
  phone VARCHAR(32) NULL UNIQUE,
  full_name VARCHAR(160) NOT NULL,
  avatar_storage_key VARCHAR(255) NULL,
  address VARCHAR(255) NULL,
  bio VARCHAR(255) NULL,
  date_of_birth DATE NULL,
  blood_group VARCHAR(12) NULL,
  id_card_locked TINYINT(1) NOT NULL DEFAULT 0,
  id_card_generated_at DATETIME(3) NULL,
  password_hash VARCHAR(255) NOT NULL,
  account_status ENUM('INCOMPLETE','PENDING_VERIFICATION','UNDER_REVIEW','VERIFIED','REJECTED','SUSPENDED','DEACTIVATED') NOT NULL DEFAULT 'PENDING_VERIFICATION',
  token_version INT NOT NULL DEFAULT 1,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  email_verified_at DATETIME(3) NULL,
  last_login_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_users_status (account_status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS roles (
  id CHAR(36) PRIMARY KEY,
  code VARCHAR(48) NOT NULL UNIQUE,
  name VARCHAR(100) NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS permissions (
  id CHAR(36) PRIMARY KEY,
  code VARCHAR(64) NOT NULL UNIQUE,
  description VARCHAR(255) NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS role_permissions (
  role_id CHAR(36) NOT NULL,
  permission_id CHAR(36) NOT NULL,
  PRIMARY KEY (role_id, permission_id),
  CONSTRAINT fk_rp_role FOREIGN KEY (role_id) REFERENCES roles(id) ON DELETE CASCADE,
  CONSTRAINT fk_rp_perm FOREIGN KEY (permission_id) REFERENCES permissions(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS user_roles (
  user_id CHAR(36) NOT NULL,
  role_id CHAR(36) NOT NULL,
  PRIMARY KEY (user_id, role_id),
  CONSTRAINT fk_ur_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_ur_role FOREIGN KEY (role_id) REFERENCES roles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS user_permissions (
  user_id CHAR(36) NOT NULL,
  permission_id CHAR(36) NOT NULL,
  PRIMARY KEY (user_id, permission_id),
  CONSTRAINT fk_up_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_up_perm FOREIGN KEY (permission_id) REFERENCES permissions(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS refresh_sessions (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  family_id CHAR(36) NOT NULL,
  token_hash CHAR(64) NOT NULL UNIQUE,
  user_agent VARCHAR(255) NULL,
  ip_address VARCHAR(64) NULL,
  expires_at DATETIME(3) NOT NULL,
  revoked_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_refresh_user (user_id),
  INDEX idx_refresh_family (family_id),
  INDEX idx_refresh_expires (expires_at),
  CONSTRAINT fk_refresh_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS security_tokens (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  purpose ENUM('PASSWORD_RESET','EMAIL_VERIFY') NOT NULL,
  code_hash CHAR(64) NOT NULL,
  expires_at DATETIME(3) NOT NULL,
  used_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_sec_tok_user_purpose (user_id, purpose, expires_at),
  INDEX idx_sec_tok_expires (expires_at),
  CONSTRAINT fk_sec_tok_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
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

-- 3. Students, Verification & Teachers
CREATE TABLE IF NOT EXISTS student_profiles (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL UNIQUE,
  student_id_number VARCHAR(64) NOT NULL,
  verified_student_id_number VARCHAR(64) NULL UNIQUE,
  program_id CHAR(36) NOT NULL,
  department_id CHAR(36) NOT NULL,
  session_id CHAR(36) NOT NULL,
  batch_id CHAR(36) NOT NULL,
  section_id CHAR(36) NOT NULL,
  branch_id CHAR(36) NULL,
  current_term_id CHAR(36) NULL,
  guardian_phone VARCHAR(32) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_student_cohort (department_id, batch_id, section_id),
  CONSTRAINT fk_sp_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_sp_program FOREIGN KEY (program_id) REFERENCES programs(id),
  CONSTRAINT fk_sp_department FOREIGN KEY (department_id) REFERENCES departments(id),
  CONSTRAINT fk_sp_session FOREIGN KEY (session_id) REFERENCES academic_sessions(id),
  CONSTRAINT fk_sp_batch FOREIGN KEY (batch_id) REFERENCES batches(id),
  CONSTRAINT fk_sp_section FOREIGN KEY (section_id) REFERENCES sections(id),
  CONSTRAINT fk_sp_branch FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL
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

CREATE TABLE IF NOT EXISTS verification_requests (
  id CHAR(36) PRIMARY KEY,
  student_profile_id CHAR(36) NOT NULL,
  submitted_student_id VARCHAR(64) NOT NULL,
  college_id_storage_key VARCHAR(255) NOT NULL,
  status ENUM('PENDING_VERIFICATION','UNDER_REVIEW','VERIFIED','REJECTED') NOT NULL DEFAULT 'PENDING_VERIFICATION',
  reviewer_user_id CHAR(36) NULL,
  review_notes TEXT NULL,
  reviewed_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_verif_status (status, created_at),
  CONSTRAINT fk_vr_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_vr_reviewer FOREIGN KEY (reviewer_user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS teacher_profiles (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL UNIQUE,
  department_id CHAR(36) NOT NULL,
  branch_id CHAR(36) NULL,
  employee_code VARCHAR(64) NULL UNIQUE,
  designation VARCHAR(120) NOT NULL DEFAULT 'Lecturer',
  qualification VARCHAR(160) NULL,
  is_guide_teacher TINYINT(1) NOT NULL DEFAULT 0,
  guide_section_id CHAR(36) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_tp_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_tp_department FOREIGN KEY (department_id) REFERENCES departments(id),
  CONSTRAINT fk_tp_branch FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL,
  CONSTRAINT fk_tp_guide_section FOREIGN KEY (guide_section_id) REFERENCES sections(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS teacher_assignments (
  id CHAR(36) PRIMARY KEY,
  teacher_profile_id CHAR(36) NOT NULL,
  subject_offering_id CHAR(36) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_ta_teacher_offering (teacher_profile_id, subject_offering_id),
  CONSTRAINT fk_ta_teacher FOREIGN KEY (teacher_profile_id) REFERENCES teacher_profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_ta_offering FOREIGN KEY (subject_offering_id) REFERENCES subject_offerings(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 4. Routine & Attendance
CREATE TABLE IF NOT EXISTS routine_entries (
  id CHAR(36) PRIMARY KEY,
  subject_offering_id CHAR(36) NOT NULL,
  teacher_profile_id CHAR(36) NULL,
  weekday ENUM('SATURDAY','SUNDAY','MONDAY','TUESDAY','WEDNESDAY','THURSDAY','FRIDAY') NOT NULL,
  start_time VARCHAR(8) NOT NULL,
  end_time VARCHAR(8) NOT NULL,
  room_label VARCHAR(64) NULL,
  status ENUM('DRAFT','PUBLISHED','ARCHIVED') NOT NULL DEFAULT 'DRAFT',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_routine_day_status (weekday, status),
  CONSTRAINT fk_re_offering FOREIGN KEY (subject_offering_id) REFERENCES subject_offerings(id) ON DELETE CASCADE,
  CONSTRAINT fk_re_teacher FOREIGN KEY (teacher_profile_id) REFERENCES teacher_profiles(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS routine_exceptions (
  id CHAR(36) PRIMARY KEY,
  routine_entry_id CHAR(36) NOT NULL,
  exception_date DATE NOT NULL,
  exception_type ENUM('CANCELLED','RESCHEDULED') NOT NULL DEFAULT 'CANCELLED',
  override_start_time VARCHAR(8) NULL,
  override_end_time VARCHAR(8) NULL,
  override_room VARCHAR(64) NULL,
  reason VARCHAR(255) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_rex_entry FOREIGN KEY (routine_entry_id) REFERENCES routine_entries(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS attendance_sessions (
  id CHAR(36) PRIMARY KEY,
  subject_offering_id CHAR(36) NOT NULL,
  teacher_user_id CHAR(36) NOT NULL,
  session_date DATE NOT NULL,
  notes TEXT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_att_offering_date (subject_offering_id, session_date),
  CONSTRAINT fk_as_offering FOREIGN KEY (subject_offering_id) REFERENCES subject_offerings(id) ON DELETE CASCADE,
  CONSTRAINT fk_as_teacher FOREIGN KEY (teacher_user_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS attendance_records (
  id CHAR(36) PRIMARY KEY,
  session_id CHAR(36) NOT NULL,
  student_profile_id CHAR(36) NOT NULL,
  status ENUM('PRESENT','ABSENT','LATE','EXCUSED') NOT NULL,
  remarks VARCHAR(255) NULL,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_att_session_student (session_id, student_profile_id),
  CONSTRAINT fk_ar_session FOREIGN KEY (session_id) REFERENCES attendance_sessions(id) ON DELETE CASCADE,
  CONSTRAINT fk_ar_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 5. Notices, Materials & Assignments
CREATE TABLE IF NOT EXISTS notices (
  id CHAR(36) PRIMARY KEY,
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  priority ENUM('LOW','NORMAL','HIGH','URGENT') NOT NULL DEFAULT 'NORMAL',
  status ENUM('DRAFT','PUBLISHED','ARCHIVED') NOT NULL DEFAULT 'DRAFT',
  audience_type ENUM('INSTITUTION','ROLE','PROGRAM','DEPARTMENT','SESSION','BATCH','SECTION') NOT NULL DEFAULT 'INSTITUTION',
  target_role VARCHAR(48) NULL,
  target_id CHAR(36) NULL,
  attachment_storage_key VARCHAR(255) NULL,
  attachment_name VARCHAR(200) NULL,
  created_by_user_id CHAR(36) NOT NULL,
  published_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_notices_status_pub (status, published_at),
  CONSTRAINT fk_notices_author FOREIGN KEY (created_by_user_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS study_materials (
  id CHAR(36) PRIMARY KEY,
  subject_offering_id CHAR(36) NOT NULL,
  uploaded_by_user_id CHAR(36) NOT NULL,
  title VARCHAR(200) NOT NULL,
  description TEXT NULL,
  file_storage_key VARCHAR(255) NOT NULL,
  file_name VARCHAR(200) NOT NULL,
  status ENUM('DRAFT','PUBLISHED','ARCHIVED') NOT NULL DEFAULT 'PUBLISHED',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_mat_offering FOREIGN KEY (subject_offering_id) REFERENCES subject_offerings(id) ON DELETE CASCADE,
  CONSTRAINT fk_mat_author FOREIGN KEY (uploaded_by_user_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS assignments (
  id CHAR(36) PRIMARY KEY,
  subject_offering_id CHAR(36) NOT NULL,
  created_by_user_id CHAR(36) NOT NULL,
  title VARCHAR(200) NOT NULL,
  instructions TEXT NOT NULL,
  due_at DATETIME(3) NOT NULL,
  max_marks DECIMAL(6,2) NOT NULL DEFAULT 100.00,
  attachment_storage_key VARCHAR(255) NULL,
  status ENUM('DRAFT','PUBLISHED','ARCHIVED') NOT NULL DEFAULT 'PUBLISHED',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_asgn_offering FOREIGN KEY (subject_offering_id) REFERENCES subject_offerings(id) ON DELETE CASCADE,
  CONSTRAINT fk_asgn_author FOREIGN KEY (created_by_user_id) REFERENCES users(id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS assignment_submissions (
  id CHAR(36) PRIMARY KEY,
  assignment_id CHAR(36) NOT NULL,
  student_profile_id CHAR(36) NOT NULL,
  text_content TEXT NULL,
  file_storage_key VARCHAR(255) NULL,
  file_name VARCHAR(200) NULL,
  status ENUM('SUBMITTED','LATE','REVIEWED','GRADED') NOT NULL DEFAULT 'SUBMITTED',
  marks_awarded DECIMAL(6,2) NULL,
  feedback TEXT NULL,
  submitted_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  graded_at DATETIME(3) NULL,
  UNIQUE KEY uq_sub_asgn_student (assignment_id, student_profile_id),
  CONSTRAINT fk_sub_asgn FOREIGN KEY (assignment_id) REFERENCES assignments(id) ON DELETE CASCADE,
  CONSTRAINT fk_sub_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 6. Grading, Exams & Results
CREATE TABLE IF NOT EXISTS grading_scales (
  id CHAR(36) PRIMARY KEY,
  program_id CHAR(36) NULL,
  name VARCHAR(120) NOT NULL,
  bands_json JSON NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_gs_program FOREIGN KEY (program_id) REFERENCES programs(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS exams (
  id CHAR(36) PRIMARY KEY,
  subject_offering_id CHAR(36) NOT NULL,
  grading_scale_id CHAR(36) NULL,
  title VARCHAR(160) NOT NULL,
  exam_date DATE NULL,
  max_marks DECIMAL(6,2) NOT NULL DEFAULT 100.00,
  status ENUM('DRAFT','IN_REVIEW','PUBLISHED','ARCHIVED') NOT NULL DEFAULT 'DRAFT',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_exam_offering FOREIGN KEY (subject_offering_id) REFERENCES subject_offerings(id) ON DELETE CASCADE,
  CONSTRAINT fk_exam_scale FOREIGN KEY (grading_scale_id) REFERENCES grading_scales(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS exam_marks (
  id CHAR(36) PRIMARY KEY,
  exam_id CHAR(36) NOT NULL,
  student_profile_id CHAR(36) NOT NULL,
  marks_obtained DECIMAL(6,2) NOT NULL,
  grade_letter VARCHAR(8) NULL,
  grade_point DECIMAL(4,2) NULL,
  remarks VARCHAR(255) NULL,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_mark_exam_student (exam_id, student_profile_id),
  CONSTRAINT fk_mark_exam FOREIGN KEY (exam_id) REFERENCES exams(id) ON DELETE CASCADE,
  CONSTRAINT fk_mark_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 7. Notifications & Audit Logs
CREATE TABLE IF NOT EXISTS notifications (
  id CHAR(36) PRIMARY KEY,
  recipient_user_id CHAR(36) NOT NULL,
  category VARCHAR(48) NOT NULL DEFAULT 'GENERAL',
  type VARCHAR(64) NOT NULL DEFAULT 'INFO',
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  deep_link_route VARCHAR(255) NULL,
  is_read TINYINT(1) NOT NULL DEFAULT 0,
  read_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_notif_user_read (recipient_user_id, is_read, created_at),
  CONSTRAINT fk_notif_user FOREIGN KEY (recipient_user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS notification_preferences (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  category VARCHAR(48) NOT NULL,
  in_app_enabled TINYINT(1) NOT NULL DEFAULT 1,
  push_enabled TINYINT(1) NOT NULL DEFAULT 1,
  email_enabled TINYINT(1) NOT NULL DEFAULT 1,
  UNIQUE KEY uq_pref_user_cat (user_id, category),
  CONSTRAINT fk_pref_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS device_tokens (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  platform ENUM('ANDROID','IOS','WEB') NOT NULL,
  token VARCHAR(512) NOT NULL UNIQUE,
  device_label VARCHAR(120) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_dt_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS audit_logs (
  id CHAR(36) PRIMARY KEY,
  actor_user_id CHAR(36) NULL,
  action VARCHAR(100) NOT NULL,
  entity_type VARCHAR(64) NOT NULL,
  entity_id VARCHAR(64) NULL,
  metadata JSON NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_audit_created (created_at),
  CONSTRAINT fk_audit_actor FOREIGN KEY (actor_user_id) REFERENCES users(id) ON DELETE SET NULL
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

CREATE TABLE IF NOT EXISTS email_templates (
  id CHAR(36) PRIMARY KEY,
  slug VARCHAR(80) NOT NULL UNIQUE,
  name VARCHAR(160) NOT NULL,
  category VARCHAR(64) NOT NULL DEFAULT 'GENERAL',
  subject VARCHAR(255) NOT NULL,
  body TEXT NOT NULL,
  message_type ENUM('template','html','text') NOT NULL DEFAULT 'template',
  is_system TINYINT(1) NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS teacher_student_assignments (
  id CHAR(36) PRIMARY KEY,
  teacher_profile_id CHAR(36) NOT NULL,
  student_profile_id CHAR(36) NOT NULL,
  assigned_by_user_id CHAR(36) NULL,
  assignment_type ENUM('ADMIN_ASSIGNED','GUIDE_LINKED') NOT NULL DEFAULT 'ADMIN_ASSIGNED',
  notes VARCHAR(255) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_tsa_teacher_student (teacher_profile_id, student_profile_id),
  INDEX idx_tsa_teacher (teacher_profile_id),
  INDEX idx_tsa_student (student_profile_id),
  CONSTRAINT fk_tsa_teacher FOREIGN KEY (teacher_profile_id) REFERENCES teacher_profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_tsa_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_tsa_assigner FOREIGN KEY (assigned_by_user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- 8. Baseline Idempotent Seed Data (safe for direct phpMyAdmin import & re-runs)
INSERT IGNORE INTO platform_settings (setting_key, setting_value) VALUES
  ('institution_name', 'Saic Institute of Management and Technology (SIMT)'),
  ('default_branch_code', 'MIRPUR-14'),
  ('allow_student_registration', 'true'),
  ('allow_teacher_registration', 'true'),
  ('require_teacher_admin_approval', 'true'),
  ('require_student_college_id', 'true'),
  ('special_settings_enabled', 'true'),
  ('maintenance_mode', 'false'),
  ('maintenance_message', 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.');

INSERT IGNORE INTO roles (id, code, name) VALUES
  ('10000000-0000-4000-8000-000000000001', 'STUDENT', 'Student'),
  ('10000000-0000-4000-8000-000000000002', 'TEACHER', 'Teacher'),
  ('10000000-0000-4000-8000-000000000003', 'GUIDE_TEACHER', 'Guide Teacher'),
  ('10000000-0000-4000-8000-000000000004', 'ADMIN', 'Administrator'),
  ('10000000-0000-4000-8000-000000000005', 'SUPER_ADMIN', 'Super Administrator');

INSERT IGNORE INTO permissions (id, code, description) VALUES
  ('20000000-0000-4000-8000-000000000001', 'ACADEMIC_STRUCTURE_MANAGE', 'ACADEMIC STRUCTURE MANAGE'),
  ('20000000-0000-4000-8000-000000000002', 'STUDENT_VERIFY', 'STUDENT VERIFY'),
  ('20000000-0000-4000-8000-000000000003', 'STUDENT_MANAGE', 'STUDENT MANAGE'),
  ('20000000-0000-4000-8000-000000000004', 'TEACHER_MANAGE', 'TEACHER MANAGE'),
  ('20000000-0000-4000-8000-000000000005', 'ROUTINE_MANAGE', 'ROUTINE MANAGE'),
  ('20000000-0000-4000-8000-000000000006', 'ATTENDANCE_MANAGE', 'ATTENDANCE MANAGE'),
  ('20000000-0000-4000-8000-000000000007', 'NOTICE_PUBLISH', 'NOTICE PUBLISH'),
  ('20000000-0000-4000-8000-000000000008', 'MATERIAL_MANAGE', 'MATERIAL MANAGE'),
  ('20000000-0000-4000-8000-000000000009', 'ASSIGNMENT_MANAGE', 'ASSIGNMENT MANAGE'),
  ('20000000-0000-4000-8000-000000000010', 'RESULT_MANAGE', 'RESULT MANAGE'),
  ('20000000-0000-4000-8000-000000000011', 'AUDIT_READ', 'AUDIT READ'),
  ('20000000-0000-4000-8000-000000000012', 'SMTP_MANAGE', 'SMTP MANAGE'),
  ('20000000-0000-4000-8000-000000000013', 'MESSAGE_SEND', 'MESSAGE SEND'),
  ('20000000-0000-4000-8000-000000000014', 'SETTINGS_MANAGE', 'SETTINGS MANAGE'),
  ('20000000-0000-4000-8000-000000000015', 'USER_IMPERSONATE', 'USER IMPERSONATE');

INSERT IGNORE INTO email_templates (id, slug, name, category, subject, body, message_type, is_system, is_active) VALUES
  ('30000000-0000-4000-8000-000000000001', 'welcome_student', 'Welcome & Registration Received', 'ONBOARDING', 'Welcome to SAIC CAMPUS, {{fullName}}', 'Hi {{fullName}},\n\nWelcome to SAIC CAMPUS at Saic Institute of Management and Technology (SIMT). Your {{roleLabel}} account (ID: {{uniqueId}}) has been created.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000002', 'email_verification_otp', 'Email Verification 6-Digit OTP', 'SECURITY', 'SAIC CAMPUS: Your email verification code is {{code}}', 'Hi {{fullName}},\n\nEnter the 6-digit verification code {{code}} on SAIC CAMPUS to verify your email address. Expires in 30 minutes.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000003', 'password_reset_otp', 'Password Reset 6-Digit Code', 'SECURITY', 'SAIC CAMPUS: Password reset code ({{code}})', 'Hi {{fullName}},\n\nUse the 6-digit code {{code}} to reset your SAIC CAMPUS password. This code expires in 15 minutes.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000004', 'password_changed_alert', 'Password Changed Security Alert', 'SECURITY', 'SAIC CAMPUS Security Alert: Your password was changed', 'Hi {{fullName}},\n\nYour SAIC CAMPUS password was just updated and all previous sessions were signed out.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000005', 'account_lockout_alert', 'Account Temporary Lockout Alert', 'SECURITY', 'SAIC CAMPUS Security Alert: Temporary account lockout', 'Hi {{fullName}},\n\nYour account was temporarily locked for 15 minutes after 5 consecutive failed login attempts.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000006', 'sessions_revoked_alert', 'All Sessions Signed Out Alert', 'SECURITY', 'SAIC CAMPUS Security: All active sessions signed out', 'Hi {{fullName}},\n\nAll active web and mobile sessions for your SAIC CAMPUS account were signed out.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000007', 'account_decision', 'Account Verification Approved / Rejected', 'VERIFICATION', 'SAIC CAMPUS: Update on your {{roleLabel}} registration', 'Hi {{fullName}},\n\nYour {{roleLabel}} account (ID: {{uniqueId}}) verification status has been updated to: {{status}}.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000008', 'admin_pending_teacher', 'Admin Alert: New Teacher Pending Approval', 'ADMIN', 'SAIC CAMPUS Admin Action: Confirm teacher {{teacherName}}', 'A new teacher {{teacherName}} ({{employeeCode}}, {{designation}}) registered and is waiting for admin confirmation.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000009', 'exam_results_published', 'Exam Results Published Notification', 'ACADEMICS', 'SAIC CAMPUS: Results published for {{examTitle}}', 'Hi {{fullName}},\n\nYour results for {{examTitle}} ({{subjectCode}} - {{subjectName}}) are now published on SAIC CAMPUS.', 'template', 1, 1),
  ('30000000-0000-4000-8000-000000000010', 'urgent_notice', 'High / Urgent Institutional Notice', 'NOTICE', 'SAIC CAMPUS Notice ({{priority}}): {{title}}', '{{body}}\n\nSign in to SAIC CAMPUS to view full notice details and attachments.', 'template', 1, 1);

SET FOREIGN_KEY_CHECKS = 1;
-- SAIC-Campus blueprint modules (Teacher / Admin / Super Admin).
-- Idempotent: safe to run on an existing install and on a fresh one.
-- Existing tables are reused where they already cover the blueprint
-- (branches = campuses, batches/sections = classes, attendance_sessions
-- + attendance_records, exams + exam_marks, notices, notifications,
-- device_tokens, audit_logs, roles/permissions).

CREATE TABLE IF NOT EXISTS branch_settings (
  branch_id CHAR(36) PRIMARY KEY,
  status ENUM('PENDING','ACTIVE','SUSPENDED','INACTIVE','ARCHIVED') NOT NULL DEFAULT 'ACTIVE',
  email VARCHAR(191) NULL,
  phone VARCHAR(32) NULL,
  logo_storage_key VARCHAR(255) NULL,
  campus_type VARCHAR(64) NULL,
  established_year INT NULL,
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_bs_branch FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS rooms (
  id CHAR(36) PRIMARY KEY,
  branch_id CHAR(36) NULL,
  code VARCHAR(32) NOT NULL,
  name VARCHAR(120) NOT NULL,
  capacity INT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_room_code (code),
  CONSTRAINT fk_room_branch FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS holidays (
  id CHAR(36) PRIMARY KEY,
  title VARCHAR(160) NOT NULL,
  holiday_date DATE NOT NULL,
  description VARCHAR(255) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_holiday_date (holiday_date)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS staff_profiles (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL UNIQUE,
  branch_id CHAR(36) NULL,
  employee_code VARCHAR(64) NULL UNIQUE,
  designation VARCHAR(120) NOT NULL DEFAULT 'Staff',
  joining_date DATE NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_staff_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_staff_branch FOREIGN KEY (branch_id) REFERENCES branches(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS salary_records (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  period VARCHAR(16) NOT NULL,
  amount DECIMAL(12,2) NOT NULL,
  status ENUM('PENDING','PAID') NOT NULL DEFAULT 'PENDING',
  paid_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_salary_user_period (user_id, period),
  CONSTRAINT fk_salary_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS student_enrollments (
  id CHAR(36) PRIMARY KEY,
  student_profile_id CHAR(36) NOT NULL,
  batch_id CHAR(36) NULL,
  section_id CHAR(36) NULL,
  term_id CHAR(36) NULL,
  roll_number VARCHAR(32) NULL,
  note VARCHAR(255) NULL,
  created_by_user_id CHAR(36) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_enroll_student (student_profile_id, created_at),
  CONSTRAINT fk_enroll_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS leave_requests (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  leave_type VARCHAR(48) NOT NULL DEFAULT 'CASUAL',
  from_date DATE NOT NULL,
  to_date DATE NOT NULL,
  reason TEXT NULL,
  status ENUM('PENDING','APPROVED','REJECTED') NOT NULL DEFAULT 'PENDING',
  reviewer_user_id CHAR(36) NULL,
  review_note VARCHAR(255) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_leave_user (user_id, status),
  CONSTRAINT fk_leave_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_leave_reviewer FOREIGN KEY (reviewer_user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS attendance_corrections (
  id CHAR(36) PRIMARY KEY,
  attendance_record_id CHAR(36) NOT NULL,
  requested_by_user_id CHAR(36) NOT NULL,
  old_status VARCHAR(16) NOT NULL,
  new_status ENUM('PRESENT','ABSENT','LATE','EXCUSED','LEAVE') NOT NULL,
  reason VARCHAR(255) NULL,
  status ENUM('PENDING','APPROVED','REJECTED') NOT NULL DEFAULT 'PENDING',
  reviewer_user_id CHAR(36) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_attcorr_status (status, created_at),
  CONSTRAINT fk_attcorr_record FOREIGN KEY (attendance_record_id) REFERENCES attendance_records(id) ON DELETE CASCADE,
  CONSTRAINT fk_attcorr_requester FOREIGN KEY (requested_by_user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_attcorr_reviewer FOREIGN KEY (reviewer_user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS exam_mark_components (
  exam_mark_id CHAR(36) PRIMARY KEY,
  written_marks DECIMAL(6,2) NULL,
  mcq_marks DECIMAL(6,2) NULL,
  practical_marks DECIMAL(6,2) NULL,
  attendance_marks DECIMAL(6,2) NULL,
  CONSTRAINT fk_emc_mark FOREIGN KEY (exam_mark_id) REFERENCES exam_marks(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Fees & accounts
CREATE TABLE IF NOT EXISTS fee_categories (
  id CHAR(36) PRIMARY KEY,
  code VARCHAR(48) NOT NULL UNIQUE,
  name VARCHAR(120) NOT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS fee_structures (
  id CHAR(36) PRIMARY KEY,
  fee_category_id CHAR(36) NOT NULL,
  program_id CHAR(36) NULL,
  department_id CHAR(36) NULL,
  batch_id CHAR(36) NULL,
  amount DECIMAL(12,2) NOT NULL,
  period VARCHAR(32) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_fs_category FOREIGN KEY (fee_category_id) REFERENCES fee_categories(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS student_invoices (
  id CHAR(36) PRIMARY KEY,
  invoice_number VARCHAR(32) NOT NULL UNIQUE,
  student_profile_id CHAR(36) NOT NULL,
  title VARCHAR(160) NOT NULL,
  total_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
  discount_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
  scholarship_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
  fine_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
  paid_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
  status ENUM('UNPAID','PARTIAL','PAID','CANCELLED') NOT NULL DEFAULT 'UNPAID',
  due_date DATE NULL,
  created_by_user_id CHAR(36) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_invoice_student (student_profile_id, status),
  CONSTRAINT fk_inv_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS invoice_items (
  id CHAR(36) PRIMARY KEY,
  invoice_id CHAR(36) NOT NULL,
  fee_category_id CHAR(36) NULL,
  description VARCHAR(200) NOT NULL,
  amount DECIMAL(12,2) NOT NULL,
  CONSTRAINT fk_item_invoice FOREIGN KEY (invoice_id) REFERENCES student_invoices(id) ON DELETE CASCADE,
  CONSTRAINT fk_item_category FOREIGN KEY (fee_category_id) REFERENCES fee_categories(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS payments (
  id CHAR(36) PRIMARY KEY,
  invoice_id CHAR(36) NOT NULL,
  receipt_number VARCHAR(32) NOT NULL UNIQUE,
  amount DECIMAL(12,2) NOT NULL,
  method VARCHAR(32) NOT NULL DEFAULT 'CASH',
  transaction_ref VARCHAR(120) NULL,
  status ENUM('PENDING','VERIFIED','REJECTED','REFUNDED') NOT NULL DEFAULT 'VERIFIED',
  received_by_user_id CHAR(36) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_payment_invoice (invoice_id, status),
  CONSTRAINT fk_pay_invoice FOREIGN KEY (invoice_id) REFERENCES student_invoices(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS refunds (
  id CHAR(36) PRIMARY KEY,
  payment_id CHAR(36) NOT NULL,
  amount DECIMAL(12,2) NOT NULL,
  reason VARCHAR(255) NULL,
  created_by_user_id CHAR(36) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_refund_payment FOREIGN KEY (payment_id) REFERENCES payments(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Library
CREATE TABLE IF NOT EXISTS book_categories (
  id CHAR(36) PRIMARY KEY,
  name VARCHAR(120) NOT NULL UNIQUE,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS books (
  id CHAR(36) PRIMARY KEY,
  category_id CHAR(36) NULL,
  title VARCHAR(220) NOT NULL,
  author VARCHAR(160) NULL,
  isbn VARCHAR(32) NULL,
  total_copies INT NOT NULL DEFAULT 1,
  available_copies INT NOT NULL DEFAULT 1,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_book_title (title),
  CONSTRAINT fk_book_category FOREIGN KEY (category_id) REFERENCES book_categories(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS book_issues (
  id CHAR(36) PRIMARY KEY,
  book_id CHAR(36) NOT NULL,
  user_id CHAR(36) NOT NULL,
  issued_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  due_date DATE NOT NULL,
  returned_at DATETIME(3) NULL,
  fine_amount DECIMAL(10,2) NOT NULL DEFAULT 0,
  status ENUM('ISSUED','RETURNED','LOST') NOT NULL DEFAULT 'ISSUED',
  INDEX idx_issue_user (user_id, status),
  CONSTRAINT fk_issue_book FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE,
  CONSTRAINT fk_issue_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Transport
CREATE TABLE IF NOT EXISTS vehicles (
  id CHAR(36) PRIMARY KEY,
  registration_number VARCHAR(32) NOT NULL UNIQUE,
  name VARCHAR(120) NOT NULL,
  capacity INT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS drivers (
  id CHAR(36) PRIMARY KEY,
  full_name VARCHAR(160) NOT NULL,
  phone VARCHAR(32) NULL,
  license_number VARCHAR(64) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS transport_routes (
  id CHAR(36) PRIMARY KEY,
  name VARCHAR(160) NOT NULL,
  vehicle_id CHAR(36) NULL,
  driver_id CHAR(36) NULL,
  monthly_fee DECIMAL(10,2) NOT NULL DEFAULT 0,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_route_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE SET NULL,
  CONSTRAINT fk_route_driver FOREIGN KEY (driver_id) REFERENCES drivers(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS pickup_points (
  id CHAR(36) PRIMARY KEY,
  route_id CHAR(36) NOT NULL,
  name VARCHAR(160) NOT NULL,
  pickup_time VARCHAR(8) NULL,
  sort_order INT NOT NULL DEFAULT 0,
  CONSTRAINT fk_pickup_route FOREIGN KEY (route_id) REFERENCES transport_routes(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS student_transport_assignments (
  id CHAR(36) PRIMARY KEY,
  student_profile_id CHAR(36) NOT NULL,
  route_id CHAR(36) NOT NULL,
  pickup_point_id CHAR(36) NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_transport_student_route (student_profile_id, route_id),
  CONSTRAINT fk_sta_student FOREIGN KEY (student_profile_id) REFERENCES student_profiles(id) ON DELETE CASCADE,
  CONSTRAINT fk_sta_route FOREIGN KEY (route_id) REFERENCES transport_routes(id) ON DELETE CASCADE,
  CONSTRAINT fk_sta_pickup FOREIGN KEY (pickup_point_id) REFERENCES pickup_points(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS vehicle_maintenance (
  id CHAR(36) PRIMARY KEY,
  vehicle_id CHAR(36) NOT NULL,
  title VARCHAR(200) NOT NULL,
  cost DECIMAL(12,2) NOT NULL DEFAULT 0,
  service_date DATE NOT NULL,
  note VARCHAR(255) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_maint_vehicle FOREIGN KEY (vehicle_id) REFERENCES vehicles(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- System
CREATE TABLE IF NOT EXISTS backup_logs (
  id CHAR(36) PRIMARY KEY,
  requested_by_user_id CHAR(36) NULL,
  file_name VARCHAR(200) NOT NULL,
  size_bytes BIGINT NOT NULL DEFAULT 0,
  status ENUM('CREATED','FAILED') NOT NULL DEFAULT 'CREATED',
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  CONSTRAINT fk_backup_user FOREIGN KEY (requested_by_user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS login_attempts (
  id CHAR(36) PRIMARY KEY,
  email VARCHAR(191) NOT NULL,
  ip_address VARCHAR(64) NULL,
  success TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  INDEX idx_login_email_time (email, created_at),
  INDEX idx_login_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS user_mfa (
  user_id CHAR(36) PRIMARY KEY,
  secret_enc TEXT NOT NULL,
  enabled TINYINT(1) NOT NULL DEFAULT 0,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- BTEB Board Results persistent server cache (user-initiated refresh only)
CREATE TABLE IF NOT EXISTS board_result_records (
  id CHAR(36) PRIMARY KEY,
  roll VARCHAR(16) NOT NULL,
  curriculum VARCHAR(80) NOT NULL,
  regulation VARCHAR(8) NOT NULL,
  payload_json LONGTEXT NOT NULL,
  content_hash CHAR(64) NOT NULL,
  last_fetched_at DATETIME(3) NOT NULL,
  last_changed_at DATETIME(3) NOT NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  UNIQUE KEY uq_board_result_lookup (roll, curriculum, regulation),
  INDEX idx_board_result_fetched (last_fetched_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- User Profile Update Requests (Student & Teacher full profile edits requiring Admin approval)
CREATE TABLE IF NOT EXISTS profile_update_requests (
  id CHAR(36) PRIMARY KEY,
  user_id CHAR(36) NOT NULL,
  role_type ENUM('STUDENT','TEACHER') NOT NULL,
  current_snapshot_json LONGTEXT NOT NULL,
  requested_changes_json LONGTEXT NOT NULL,
  reason VARCHAR(500) NULL,
  status ENUM('PENDING','APPROVED','REJECTED','CANCELLED') NOT NULL DEFAULT 'PENDING',
  reviewer_user_id CHAR(36) NULL,
  review_notes TEXT NULL,
  reviewed_at DATETIME(3) NULL,
  created_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  updated_at DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3) ON UPDATE CURRENT_TIMESTAMP(3),
  INDEX idx_pur_user_status (user_id, status, created_at),
  INDEX idx_pur_status_created (status, created_at),
  CONSTRAINT fk_pur_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT fk_pur_reviewer FOREIGN KEY (reviewer_user_id) REFERENCES users(id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
