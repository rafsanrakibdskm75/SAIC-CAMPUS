import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import { z } from 'zod';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
dotenv.config({ path: path.resolve(__dirname, '../../.env') });

const envSchema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().int().min(1).max(65535).default(3001),
  HOST: z.string().trim().default('0.0.0.0'),

  DATABASE_URL: z.string().trim().optional(),
  DB_HOST: z.string().trim().default('localhost'),
  DB_PORT: z.coerce.number().int().default(3306),
  DB_USER: z.string().trim().default('root'),
  DB_PASSWORD: z.string().default(''),
  DB_NAME: z.string().trim().default('saic_campus_dev'),
  DB_POOL_LIMIT: z.coerce.number().int().min(2).max(50).default(10),

  CORS_ORIGINS: z.string().trim().default('http://localhost:3000,http://localhost:3001'),

  JWT_ACCESS_SECRET: z.string().default('dev-only-saic-jwt-access-secret-32-chars-minimum'),
  JWT_REFRESH_SECRET: z.string().default('dev-only-saic-jwt-refresh-secret-32-chars-minimum'),
  JWT_ACCESS_TTL: z.string().trim().default('15m'),
  JWT_REFRESH_TTL_DAYS: z.coerce.number().int().min(1).max(90).default(14),

  STORAGE_SIGNING_SECRET: z.string().default('dev-only-saic-storage-signing-secret-32-chars'),
  STORAGE_SIGNED_URL_TTL_SECONDS: z.coerce.number().int().min(30).max(3600).default(300),
  STORAGE_LOCAL_ROOT: z.string().trim().default('./storage'),

  SMTP_DRIVER: z.enum(['smtp', 'console', 'disabled']).default('console'),
  SMTP_HOST: z.string().trim().optional(),
  SMTP_PORT: z.coerce.number().int().min(1).max(65535).default(587),
  SMTP_SECURE: z.enum(['true', 'false']).default('false'),
  SMTP_USER: z.string().trim().optional(),
  SMTP_PASS: z.string().optional(),
  SMTP_FROM: z.string().trim().default('noreply@saiccampus.edu.bd'),
  SMTP_FROM_NAME: z.string().trim().default('SAIC CAMPUS'),
});

const parsed = envSchema.safeParse(process.env);
if (!parsed.success) {
  console.error('[env] Invalid environment configuration:', parsed.error.flatten().fieldErrors);
  process.exit(1);
}

export const env = parsed.data;

export function getMysqlConfig() {
  if (env.DATABASE_URL) {
    try {
      const u = new URL(env.DATABASE_URL);
      return {
        host: u.hostname || env.DB_HOST,
        port: Number(u.port || env.DB_PORT),
        user: decodeURIComponent(u.username || env.DB_USER),
        password: decodeURIComponent(u.password || env.DB_PASSWORD),
        database: u.pathname.replace(/^\//, '') || env.DB_NAME,
      };
    } catch {
      // Fallback to individual DB_* vars
    }
  }
  return {
    host: env.DB_HOST,
    port: env.DB_PORT,
    user: env.DB_USER,
    password: env.DB_PASSWORD,
    database: env.DB_NAME,
  };
}
