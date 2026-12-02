import mysql from 'mysql2/promise';
import { env, getMysqlConfig } from './env.js';

const cfg = getMysqlConfig();

export const pool = mysql.createPool({
  host: cfg.host,
  port: cfg.port,
  user: cfg.user,
  password: cfg.password,
  database: cfg.database,
  waitForConnections: true,
  connectionLimit: env.DB_POOL_LIMIT,
  queueLimit: 0,
  timezone: 'Z',
  charset: 'utf8mb4',
  multipleStatements: false,
  namedPlaceholders: false,
});

export async function query(sql, params = []) {
  const [rows] = await pool.execute(sql, params);
  return rows;
}

export async function queryOne(sql, params = []) {
  const rows = await query(sql, params);
  return rows[0] ?? null;
}

export async function withTransaction(fn) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();
    const tx = {
      async query(sql, params = []) {
        const [rows] = await conn.execute(sql, params);
        return rows;
      },
      async queryOne(sql, params = []) {
        const [rows] = await conn.execute(sql, params);
        return rows[0] ?? null;
      },
    };
    const result = await fn(tx);
    await conn.commit();
    return result;
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    conn.release();
  }
}

export async function checkDbHealth() {
  try {
    await query('SELECT 1 AS ok');
    return { ok: true, engine: 'mysql', database: cfg.database, host: cfg.host };
  } catch (err) {
    return {
      ok: false,
      engine: 'mysql',
      database: cfg.database,
      host: cfg.host,
      error: err instanceof Error ? err.message : 'Database unreachable',
    };
  }
}
