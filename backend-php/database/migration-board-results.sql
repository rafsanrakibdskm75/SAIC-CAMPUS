-- SAIC-Campus Migration: Persistent BTEB Board Results Cache Table
-- Idempotent UP migration. Rollback counterpart: rollback-board-results.sql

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
