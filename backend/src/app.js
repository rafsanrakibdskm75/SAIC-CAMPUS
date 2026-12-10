import path from 'node:path';
import { fileURLToPath } from 'node:url';
import compression from 'compression';
import cors from 'cors';
import express from 'express';
import rateLimit from 'express-rate-limit';
import helmet from 'helmet';
import { env } from './config/env.js';
import {
  redirectIfAuthenticated,
  requireWebAdmin,
  requireWebAuth,
} from './middleware/auth.middleware.js';
import { fail } from './middleware/response.js';
import { securityShield } from './middleware/security.middleware.js';
import { academicsRouter } from './routes/academics.routes.js';
import { adminRouter } from './routes/admin.routes.js';
import { authRouter } from './routes/auth.routes.js';
import { boardResultsRouter } from './routes/board-results.routes.js';
import { campusRouter } from './routes/campus.routes.js';
import { healthRouter, rootHealthRouter } from './routes/health.routes.js';
import { messagesRouter } from './routes/messages.routes.js';
import { notificationsRouter } from './routes/notifications.routes.js';
import { studentsRouter } from './routes/students.routes.js';
import { teachersRouter } from './routes/teachers.routes.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const publicDir = path.resolve(__dirname, '../public');

export function createApp() {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', 1);

  app.use(compression());
  app.use(
    helmet({
      hsts: env.NODE_ENV === 'production',
      contentSecurityPolicy: {
        directives: {
          defaultSrc: ["'self'"],
          scriptSrc: ["'self'", "'unsafe-inline'"],
          scriptSrcAttr: ["'unsafe-inline'"],
          styleSrc: ["'self'", "'unsafe-inline'", 'https://fonts.googleapis.com'],
          fontSrc: ["'self'", 'https://fonts.gstatic.com', 'data:'],
          imgSrc: ["'self'", 'data:', 'https:'],
          connectSrc: ["'self'"],
          frameSrc: [
            "'self'",
            'https://bteb.gov.bd',
            'https://*.bteb.gov.bd',
            'https://btebadmission.gov.bd',
            'https://btebresultszone.com',
            'https://*.gov.bd',
          ],
          objectSrc: ["'none'"],
          frameAncestors: ["'none'"],
          baseUri: ["'self'"],
          upgradeInsecureRequests: null,
        },
      },
      frameguard: { action: 'deny' },
      referrerPolicy: { policy: 'strict-origin-when-cross-origin' },
      crossOriginResourcePolicy: { policy: 'cross-origin' },
    }),
  );

  const origins = env.CORS_ORIGINS.split(',').map((s) => s.trim()).filter(Boolean);
  app.use(cors({ origin: origins.length ? origins : true, credentials: true }));
  app.use(express.json({ limit: '1mb' }));
  app.use(express.urlencoded({ extended: true, limit: '1mb' }));
  app.use(securityShield);

  app.use(
    '/api/v1',
    rateLimit({
      windowMs: 60_000,
      max: 150,
      standardHeaders: true,
      legacyHeaders: false,
      message: { success: false, error: { code: 'RATE_LIMITED', message: 'Too many requests, please retry shortly.' } },
    }),
  );

  // Root Health & DNS Readiness Routes (reverse-proxy & uptime probes)
  app.use('/', rootHealthRouter);

  // API v1 Routes
  app.use('/api/v1', healthRouter);
  app.use('/api/v1', authRouter);
  app.use('/api/v1', academicsRouter);
  app.use('/api/v1', studentsRouter);
  app.use('/api/v1', teachersRouter);
  app.use('/api/v1', campusRouter);
  app.use('/api/v1', messagesRouter);
  app.use('/api/v1', notificationsRouter);
  app.use('/api/v1', adminRouter);
  app.use('/api/v1', boardResultsRouter);

  // Static Assets & Favicons (production long-term cache with ETag; versioned via ?v=)
  const isProd = env.NODE_ENV === 'production';
  app.use(
    '/assets',
    express.static(path.join(publicDir, 'assets'), {
      maxAge: isProd ? '7d' : 0,
      etag: true,
      lastModified: true,
    }),
  );
  const sendCachedPublicFile = (filename) => (_req, res) => {
    if (isProd) res.setHeader('Cache-Control', 'public, max-age=86400');
    res.sendFile(path.join(publicDir, filename));
  };
  app.get('/favicon.svg', sendCachedPublicFile('favicon.svg'));
  app.get(['/favicon.png', '/favicon.ico'], sendCachedPublicFile('favicon.png'));
  app.get('/apple-touch-icon.png', sendCachedPublicFile('apple-touch-icon.png'));

  // ── SEO: robots.txt & sitemap.xml ──
  app.get('/robots.txt', (req, res) => {
    const proto = req.headers['x-forwarded-proto'] || req.protocol || 'https';
    const host = req.headers.host || 'localhost:3001';
    const origin = `${proto}://${host}`;
    res.type('text/plain').send(
      [
        'User-agent: *',
        'Allow: /',
        'Allow: /about',
        'Allow: /departments',
        'Allow: /departments/',
        'Allow: /board-results',
        'Allow: /bteb-results',
        'Allow: /diploma-results',
        'Allow: /register',
        'Allow: /privacy',
        'Allow: /terms',
        'Disallow: /api/',
        'Disallow: /admin',
        'Disallow: /portal',
        'Disallow: /security',
        'Disallow: /verify-email',
        'Disallow: /reset-password',
        `Sitemap: ${origin}/sitemap.xml`,
      ].join('\n'),
    );
  });

  app.get('/sitemap.xml', (req, res) => {
    const proto = req.headers['x-forwarded-proto'] || req.protocol || 'https';
    const host = req.headers.host || 'localhost:3001';
    const origin = `${proto}://${host}`;
    const today = new Date().toISOString().slice(0, 10);
    const urls = [
      { loc: '/', changefreq: 'weekly', priority: '1.0' },
      { loc: '/about', changefreq: 'monthly', priority: '0.9' },
      { loc: '/departments/computer', changefreq: 'monthly', priority: '0.85' },
      { loc: '/departments/civil', changefreq: 'monthly', priority: '0.85' },
      { loc: '/departments/electrical', changefreq: 'monthly', priority: '0.85' },
      { loc: '/departments/mechanical', changefreq: 'monthly', priority: '0.85' },
      { loc: '/departments/architecture', changefreq: 'monthly', priority: '0.85' },
      { loc: '/departments/automobile', changefreq: 'monthly', priority: '0.85' },
      { loc: '/board-results', changefreq: 'daily', priority: '0.95' },
      { loc: '/bteb-results', changefreq: 'daily', priority: '0.85' },
      { loc: '/diploma-results', changefreq: 'daily', priority: '0.85' },
      { loc: '/register', changefreq: 'monthly', priority: '0.8' },
      { loc: '/login', changefreq: 'monthly', priority: '0.7' },
      { loc: '/privacy', changefreq: 'yearly', priority: '0.4' },
      { loc: '/terms', changefreq: 'yearly', priority: '0.4' },
    ];
    const xml = `<?xml version="1.0" encoding="UTF-8"?>
<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">
${urls
  .map(
    (u) =>
      `  <url><loc>${origin}${u.loc}</loc><lastmod>${today}</lastmod><changefreq>${u.changefreq}</changefreq><priority>${u.priority}</priority></url>`,
  )
  .join('\n')}
</urlset>`;
    res.type('application/xml').send(xml);
  });

  // ── Public Pages (NO login required) ──
  app.get('/', (_req, res) => res.sendFile(path.join(publicDir, 'index.html')));
  app.get(['/about', '/campus'], (_req, res) =>
    res.sendFile(path.join(publicDir, 'about.html')),
  );
  app.get(['/departments', '/departments/:slug'], (_req, res) =>
    res.sendFile(path.join(publicDir, 'department.html')),
  );
  app.get(['/board-results', '/bteb-results', '/diploma-results'], (_req, res) =>
    res.sendFile(path.join(publicDir, 'board-results.html')),
  );
  app.get('/login', redirectIfAuthenticated, (_req, res) =>
    res.sendFile(path.join(publicDir, 'login.html')),
  );
  app.get('/register', redirectIfAuthenticated, (_req, res) =>
    res.sendFile(path.join(publicDir, 'register.html')),
  );
  app.get('/register-teacher', redirectIfAuthenticated, (_req, res) =>
    res.sendFile(path.join(publicDir, 'register-teacher.html')),
  );
  app.get('/forgot-password', (_req, res) =>
    res.sendFile(path.join(publicDir, 'forgot-password.html')),
  );
  app.get('/reset-password', (_req, res) =>
    res.sendFile(path.join(publicDir, 'reset-password.html')),
  );
  app.get('/privacy', (_req, res) => res.sendFile(path.join(publicDir, 'privacy.html')));
  app.get('/terms', (_req, res) => res.sendFile(path.join(publicDir, 'terms.html')));

  // ── Login-Required Pages (server-side 302 redirect to /login if unauthenticated) ──
  app.get('/verify-email', requireWebAuth, (_req, res) =>
    res.sendFile(path.join(publicDir, 'verify-email.html')),
  );
  app.get('/security', requireWebAuth, (_req, res) =>
    res.sendFile(path.join(publicDir, 'security.html')),
  );
  app.get(
    [
      '/portal',
      '/portal/*',
      '/student',
      '/student/*',
      '/teacher',
      '/teacher/*',
      '/verification-status',
      '/teacher-pending',
    ],
    requireWebAuth,
    (_req, res) => res.sendFile(path.join(publicDir, 'portal.html')),
  );

  // ── Admin-Only Pages (requires login + ADMIN / SUPER_ADMIN role) ──
  app.get(['/admin', '/admin/*', '/dashboard'], requireWebAdmin, (_req, res) =>
    res.sendFile(path.join(publicDir, 'admin.html')),
  );

  // Helpful API root index
  app.get(['/api', '/api/v1'], (_req, res) =>
    res.json({
      success: true,
      data: {
        name: 'SAIC CAMPUS Unified REST API',
        version: 'v1',
        health: '/api/v1/health',
        docs: '/api/v1/docs',
      },
    }),
  );

  // 404 for unknown API paths (include method + path for easy debugging)
  app.use('/api', (req, res) =>
    fail(res, 404, 'NOT_FOUND', `API endpoint not found: ${req.method} ${req.originalUrl}`),
  );

  // Global error handler
  app.use((err, _req, res, _next) => {
    const status = Number(err?.status || err?.statusCode || 500);
    const code = err?.code || (status === 500 ? 'INTERNAL_ERROR' : 'REQUEST_ERROR');
    const message = err instanceof Error ? err.message : 'Unexpected server error';
    if (status >= 500) {
      console.error('[error]', err);
    }
    return fail(res, status, code, message);
  });

  return app;
}
