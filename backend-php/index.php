<?php
declare(strict_types=1);

require_once __DIR__ . '/src/bootstrap.php';

use SaicCampus\Core\Env;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Middleware\SecurityMiddleware;
use SaicCampus\Routes\AcademicsRoutes;
use SaicCampus\Routes\AdminRoutes;
use SaicCampus\Routes\AuthRoutes;
use SaicCampus\Routes\BoardResultsRoutes;
use SaicCampus\Routes\CampusRoutes;
use SaicCampus\Routes\HealthRoutes;
use SaicCampus\Routes\MessagesRoutes;
use SaicCampus\Routes\NotificationsRoutes;
use SaicCampus\Routes\StudentsRoutes;
use SaicCampus\Routes\TeachersRoutes;

try {
    $req = Request::capture();

    // 1. Security Headers, CORS & Defense-in-Depth WAF Shield
    SecurityMiddleware::applySecurityHeaders();
    SecurityMiddleware::applyCors($req);
    SecurityMiddleware::securityShield($req);

    // 2. Global API v1 Rate Limiter (150 req / 60s per IP) & Maintenance Mode API Gate
    if (str_starts_with($req->path, '/api/v1')) {
        SecurityMiddleware::apiLimiter()($req);

        $maintenanceOpenApiPaths = [
            '/api/v1/health',
            '/api/v1/health/dns',
            '/api/v1/settings/public',
            '/api/v1/auth/login',
            '/api/v1/auth/logout',
            '/api/v1/auth/me',
            '/api/v1/auth/refresh',
        ];
        if (!in_array($req->path, $maintenanceOpenApiPaths, true)) {
            try {
                $ps = AdminRoutes::loadPlatformSettings();
                if (strtolower((string) ($ps['maintenance_mode'] ?? 'false')) === 'true') {
                    $caller = AuthMiddleware::resolveAnyUser($req);
                    if (!AuthMiddleware::isAdminOrHigher($caller)) {
                        $msg = (string) ($ps['maintenance_message'] ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.');
                        Response::fail(503, 'MAINTENANCE_MODE', $msg);
                    }
                }
            } catch (Throwable) {
            }
        }
    }

    // 3. Static Assets & Favicons
    $publicDir = Env::publicDir();
    $isProd = Env::isProd();

    if ($req->method === 'GET' || $req->method === 'HEAD') {
        if (str_starts_with($req->path, '/assets/')) {
            $rel = ltrim(substr($req->path, strlen('/assets/')), '/');
            if ($rel !== '' && !str_contains($rel, '..')) {
                $assetsRoot = realpath($publicDir . DIRECTORY_SEPARATOR . 'assets');
                $target = realpath($publicDir . DIRECTORY_SEPARATOR . 'assets' . DIRECTORY_SEPARATOR . str_replace('/', DIRECTORY_SEPARATOR, $rel));
                if ($assetsRoot !== false && $target !== false && str_starts_with($target, $assetsRoot) && is_file($target)) {
                    Response::sendFile($target, null, $isProd ? 'public, max-age=604800' : 'no-cache');
                }
            }
        }
    }

    // 4. Register All Routes
    $router = new Router();

    HealthRoutes::register($router);
    AuthRoutes::register($router);
    AcademicsRoutes::register($router);
    StudentsRoutes::register($router);
    TeachersRoutes::register($router);
    CampusRoutes::register($router);
    MessagesRoutes::register($router);
    NotificationsRoutes::register($router);
    AdminRoutes::register($router);
    BoardResultsRoutes::register($router);

    // Favicons
    $sendCachedPublicFile = static function (string $filename) use ($publicDir, $isProd): callable {
        return static function (Request $req) use ($publicDir, $filename, $isProd): void {
            $cache = $isProd ? 'public, max-age=86400' : 'no-cache';
            Response::sendFile($publicDir . DIRECTORY_SEPARATOR . $filename, null, $cache);
        };
    };
    $router->get('/favicon.svg', $sendCachedPublicFile('favicon.svg'));
    $router->get(['/favicon.png', '/favicon.ico'], $sendCachedPublicFile('favicon.png'));
    $router->get('/apple-touch-icon.png', $sendCachedPublicFile('apple-touch-icon.png'));

    // SEO: robots.txt & sitemap.xml
    $router->get('/robots.txt', static function (Request $req): void {
        $origin = $req->origin();
        $txt = implode("\n", [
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
            "Sitemap: {$origin}/sitemap.xml",
        ]);
        Response::text($txt, 200, 'text/plain; charset=utf-8');
    });

    $router->get('/sitemap.xml', static function (Request $req): void {
        $origin = $req->origin();
        $today = gmdate('Y-m-d');
        $urls = [
            ['loc' => '/', 'changefreq' => 'weekly', 'priority' => '1.0'],
            ['loc' => '/about', 'changefreq' => 'monthly', 'priority' => '0.9'],
            ['loc' => '/departments/computer', 'changefreq' => 'monthly', 'priority' => '0.85'],
            ['loc' => '/departments/civil', 'changefreq' => 'monthly', 'priority' => '0.85'],
            ['loc' => '/departments/electrical', 'changefreq' => 'monthly', 'priority' => '0.85'],
            ['loc' => '/departments/mechanical', 'changefreq' => 'monthly', 'priority' => '0.85'],
            ['loc' => '/departments/architecture', 'changefreq' => 'monthly', 'priority' => '0.85'],
            ['loc' => '/departments/automobile', 'changefreq' => 'monthly', 'priority' => '0.85'],
            ['loc' => '/board-results', 'changefreq' => 'daily', 'priority' => '0.95'],
            ['loc' => '/bteb-results', 'changefreq' => 'daily', 'priority' => '0.85'],
            ['loc' => '/diploma-results', 'changefreq' => 'daily', 'priority' => '0.85'],
            ['loc' => '/register', 'changefreq' => 'monthly', 'priority' => '0.8'],
            ['loc' => '/login', 'changefreq' => 'monthly', 'priority' => '0.7'],
            ['loc' => '/privacy', 'changefreq' => 'yearly', 'priority' => '0.4'],
            ['loc' => '/terms', 'changefreq' => 'yearly', 'priority' => '0.4'],
        ];
        $lines = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'];
        foreach ($urls as $u) {
            $lines[] = "  <url><loc>{$origin}{$u['loc']}</loc><lastmod>{$today}</lastmod><changefreq>{$u['changefreq']}</changefreq><priority>{$u['priority']}</priority></url>";
        }
        $lines[] = '</urlset>';
        Response::text(implode("\n", $lines), 200, 'application/xml; charset=utf-8');
    });

    // Helper to send HTML page from public/ (enforces server-side Maintenance Mode for all non-admin pages)
    $sendPage = static function (string $filename, bool $allowDuringMaintenance = false) use ($publicDir): callable {
        return static function (Request $req) use ($publicDir, $filename, $allowDuringMaintenance): void {
            $bypassMaintenance = $allowDuringMaintenance
                || ($filename === 'login.html' && (($req->query['admin'] ?? '') === '1'));

            if (!$bypassMaintenance) {
                $resolvedUser = AuthMiddleware::resolveAnyUser($req);
                $isAdminUser = AuthMiddleware::isAdminOrHigher($resolvedUser);
                if (!$isAdminUser) {
                    try {
                        $ps = AdminRoutes::loadPlatformSettings();
                        if (strtolower((string) ($ps['maintenance_mode'] ?? 'false')) === 'true') {
                            $msg = htmlspecialchars(
                                (string) ($ps['maintenance_message'] ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.'),
                                ENT_QUOTES | ENT_SUBSTITUTE,
                                'UTF-8'
                            );
                            $html = <<<HTML
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Scheduled Maintenance — SAIC CAMPUS</title>
  <style>
    *{box-sizing:border-box}body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:linear-gradient(135deg,#2f3c1a 0%,#465728 52%,#1f2912 100%);color:#fff}
    .card{max-width:480px;width:100%;background:rgba(255,255,255,.09);backdrop-filter:blur(12px);border:1px solid rgba(255,255,255,.18);border-radius:20px;padding:34px 28px;text-align:center;box-shadow:0 24px 60px rgba(0,0,0,.35)}
    .icon{width:70px;height:70px;margin:0 auto 18px;border-radius:18px;background:rgba(254,200,104,.18);display:flex;align-items:center;justify-content:center;font-size:34px}
    .brand{font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#fec868;font-weight:700;margin-bottom:8px}
    h1{margin:0 0 12px;font-size:24px;font-weight:800;line-height:1.25}
    p{margin:0 0 24px;font-size:14.5px;line-height:1.6;color:rgba(255,255,255,.88)}
    .actions{display:flex;gap:10px;justify-content:center;flex-wrap:wrap}
    .btn{border-radius:10px;padding:10px 20px;font-weight:700;font-size:14px;cursor:pointer;text-decoration:none;display:inline-block}
    .btn-primary{background:#fec868;color:#1f2912;border:none}
    .btn-outline{background:rgba(255,255,255,.12);color:#fff;border:1px solid rgba(255,255,255,.25)}
  </style>
</head>
<body>
  <div class="card">
    <div class="icon">&#128736;&#65039;</div>
    <div class="brand">SAIC CAMPUS</div>
    <h1>Scheduled Maintenance</h1>
    <p>{$msg}</p>
    <div class="actions">
      <button type="button" class="btn btn-primary" onclick="window.location.reload()">Check Again</button>
    </div>
  </div>
</body>
</html>
HTML;
                            Response::setHeader('Retry-After', '300');
                            Response::setHeader('Cache-Control', 'no-store');
                            Response::text($html, 503, 'text/html; charset=utf-8');
                        }
                    } catch (Throwable) {
                    }
                }
            }
            Response::sendFile($publicDir . DIRECTORY_SEPARATOR . $filename, 'text/html; charset=utf-8');
        };
    };

    // Public Pages (no login required)
    $router->get('/', $sendPage('index.html'));
    $router->get(['/about', '/campus'], $sendPage('about.html'));
    $router->get(['/departments', '/departments/:slug'], $sendPage('department.html'));
    $router->get(['/board-results', '/bteb-results', '/diploma-results'], $sendPage('board-results.html'));
    $router->get('/login', AuthMiddleware::redirectIfAuthenticated(), $sendPage('login.html'));
    $router->get('/register', AuthMiddleware::redirectIfAuthenticated(), $sendPage('register.html'));
    $router->get('/register-teacher', AuthMiddleware::redirectIfAuthenticated(), $sendPage('register-teacher.html'));
    $router->get('/forgot-password', $sendPage('forgot-password.html'));
    $router->get('/reset-password', $sendPage('reset-password.html'));
    $router->get('/privacy', $sendPage('privacy.html'));
    $router->get('/terms', $sendPage('terms.html'));

    // Login-Required Pages (server-side 302 redirect to /login)
    $router->get('/verify-email', AuthMiddleware::requireWebAuth(), $sendPage('verify-email.html'));
    $router->get('/security', AuthMiddleware::requireWebAuth(), $sendPage('security.html'));
    $router->get(
        ['/portal', '/portal/*', '/student', '/student/*', '/teacher', '/teacher/*', '/verification-status', '/teacher-pending'],
        AuthMiddleware::requireWebAuth(),
        $sendPage('portal.html')
    );

    // Admin-Only Pages (requires login + ADMIN / SUPER_ADMIN; always accessible during maintenance)
    $router->get(['/admin', '/admin/*', '/dashboard'], AuthMiddleware::requireWebAdmin(), $sendPage('admin.html', true));

    // Helpful API root index
    $router->get(['/api', '/api/v1'], static function (Request $req): void {
        Response::ok([
            'name' => 'SAIC CAMPUS Unified REST API (PHP + MySQL)',
            'version' => 'v1',
            'health' => '/api/v1/health',
            'docs' => '/api/v1/docs',
        ]);
    });

    // 5. Dispatch
    $matched = $router->dispatch($req);
    if (!$matched) {
        if (str_starts_with($req->path, '/api')) {
            Response::fail(404, 'NOT_FOUND', "API endpoint not found: {$req->method} {$req->originalUrl}");
        }
        Response::text('404 Not Found', 404);
    }
} catch (Throwable $e) {
    $status = (int) ($e->getCode() >= 400 && $e->getCode() < 600 ? $e->getCode() : 500);
    $code = $status === 500 ? 'INTERNAL_ERROR' : 'REQUEST_ERROR';
    if ($status >= 500) {
        error_log('[error] ' . $e->getMessage() . ' in ' . $e->getFile() . ':' . $e->getLine());
    }
    Response::fail($status, $code, Env::isProd() && $status === 500 ? 'Unexpected server error' : $e->getMessage());
}
