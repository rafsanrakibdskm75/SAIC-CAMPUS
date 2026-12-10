import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import mysql from 'mysql2/promise';
import { getMysqlConfig } from '../src/config/env.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));

async function setup() {
  const cfg = getMysqlConfig();
  const conn = await mysql.createConnection({
    host: cfg.host,
    port: cfg.port,
    user: cfg.user,
    password: cfg.password,
    database: cfg.database,
    multipleStatements: true,
  }).catch(async () =>
    mysql.createConnection({
      host: cfg.host,
      port: cfg.port,
      user: cfg.user,
      password: cfg.password,
      multipleStatements: true,
    }),
  );

  try {
    try {
      await conn.query(
        `CREATE DATABASE IF NOT EXISTS \`${cfg.database}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;`,
      );
    } catch {
      // On cPanel / shared hosting, the database already exists and CREATE DATABASE may be restricted.
    }
    await conn.query(`USE \`${cfg.database}\`;`);
    const schemaSql = fs.readFileSync(path.join(__dirname, 'schema.sql'), 'utf8');
    await conn.query(schemaSql);

    // Idempotent column migrations for existing deployments
    async function ensureColumn(table, column, alterSql) {
      const [cols] = await conn.query(
        `SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
         WHERE TABLE_SCHEMA = ? AND TABLE_NAME = ? AND COLUMN_NAME = ?`,
        [cfg.database, table, column],
      );
      if (!cols.length) {
        await conn.query(`ALTER TABLE ${table} ${alterSql}`);
      }
    }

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

    console.log(`[db:setup] MySQL database \`${cfg.database}\` and all tables are ready.`);
  } finally {
    await conn.end();
  }
}

setup().catch((err) => {
  console.error('[db:setup] Failed:', err.message);
  process.exit(1);
});
