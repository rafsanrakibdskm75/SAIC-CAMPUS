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
    console.log(`[db:setup] MySQL database \`${cfg.database}\` and all tables are ready.`);
  } finally {
    await conn.end();
  }
}

setup().catch((err) => {
  console.error('[db:setup] Failed:', err.message);
  process.exit(1);
});
