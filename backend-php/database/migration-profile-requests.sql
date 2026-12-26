-- Migration: profile_update_requests table for Student & Teacher full profile edit approval workflow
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
