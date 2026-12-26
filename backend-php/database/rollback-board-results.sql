-- SAIC-Campus Rollback: Persistent BTEB Board Results Cache Table
-- Reverts migration-board-results.sql safely.

DROP TABLE IF EXISTS board_result_records;
