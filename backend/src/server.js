import { createApp } from './app.js';
import { pool } from './config/db.js';
import { env } from './config/env.js';
import { closeSmtpPool } from './services/smtp.service.js';

const app = createApp();

const server = app.listen(env.PORT, env.HOST, () => {
  console.log(`[saic-campus] Server running on http://${env.HOST}:${env.PORT}`);
  console.log(`[saic-campus] Landing Page : http://localhost:${env.PORT}/`);
  console.log(`[saic-campus] Admin Portal : http://localhost:${env.PORT}/admin`);
  console.log(`[saic-campus] Health Check : http://localhost:${env.PORT}/health`);
  console.log(`[saic-campus] DNS Health   : http://localhost:${env.PORT}/health/dns`);
  console.log(`[saic-campus] REST API v1  : http://localhost:${env.PORT}/api/v1/health`);
});

// Explicit HTTP timeouts for reverse-proxy (LiteSpeed/Nginx/ALB) stability
server.keepAliveTimeout = 65_000;
server.headersTimeout = 66_000;
server.requestTimeout = 30_000;

async function shutdown(signal) {
  console.log(`[saic-campus] Received ${signal}, shutting down gracefully...`);
  server.close(async () => {
    closeSmtpPool();
    await pool.end().catch(() => {});
    process.exit(0);
  });
}

process.on('SIGINT', () => void shutdown('SIGINT'));
process.on('SIGTERM', () => void shutdown('SIGTERM'));
