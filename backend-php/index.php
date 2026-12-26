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
use SaicCampus\Routes\BlueprintRoutes;
use SaicCampus\Routes\CampusRoutes;
use SaicCampus\Routes\HealthRoutes;
use SaicCampus\Routes\MessagesRoutes;
use SaicCampus\Routes\NotificationsRoutes;
use SaicCampus\Routes\ProfileRequestsRoutes;
use SaicCampus\Routes\StudentsRoutes;
use SaicCampus\Routes\TeachersRoutes;

try {
    $req = Request::capture();

    // 1. Security Headers, CORS & request sanitization (scanner/path probes
    //    are always blocked; regex payload filtering is opt-in via
    //    WAF_PAYLOAD_FILTER because prepared statements are the real defense).
    SecurityMiddleware::applySecurityHeaders();
    SecurityMiddleware::applyCors($req);
    SecurityMiddleware::securityShield($req);

    // 2. Global API v1 Rate Limiter (API_RATE_LIMIT_PER_MINUTE, default 600/min
    //    per IP so a campus behind one NAT IP is not throttled) & Maintenance Mode API Gate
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
                if ($assetsRoot !== false && $target !== false && str_starts_with($target, $assetsRoot . DIRECTORY_SEPARATOR) && is_file($target)) {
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
    ProfileRequestsRoutes::register($router);
    BlueprintRoutes::register($router);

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
                            $esc = static fn(string $v): string => htmlspecialchars($v, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
                            $msg = $esc((string) ($ps['maintenance_message'] ?? 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.'));
                            $title = $esc((string) ($ps['maintenance_title'] ?? 'Scheduled Maintenance'));
                            $eta = $esc((string) ($ps['maintenance_eta'] ?? ''));
                            $anim = (string) ($ps['maintenance_animation'] ?? 'orbit');
                            if (!in_array($anim, ['orbit', 'pulse', 'wave', 'none'], true)) {
                                $anim = 'orbit';
                            }
                            $media = (string) ($ps['maintenance_media'] ?? '');
                            $mediaType = (string) ($ps['maintenance_media_type'] ?? '');
                            $mediaHtml = '';
                            if ($media !== '' && str_starts_with($media, '/assets/maintenance/')) {
                                $mediaHtml = $mediaType === 'video'
                                    ? '<video class="media" src="' . $esc($media) . '" autoplay muted loop playsinline></video>'
                                    : '<img class="media" src="' . $esc($media) . '" alt="" />';
                            }
                            $etaHtml = $eta !== '' ? '<p class="eta">Back by ' . $eta . '</p>' : '';
                            $nonce = SecurityMiddleware::cspNonce();
                            $html = <<<HTML
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>{$title} — SAIC CAMPUS</title>
  <style>
    *{box-sizing:border-box}body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;padding:24px;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:#f4f1e6;background-image:repeating-linear-gradient(transparent,transparent 31px,rgba(94,115,55,.09) 32px);color:#2e3a1e}
    .card{max-width:520px;width:100%;background:#fffdf6;border:1px solid rgba(94,115,55,.25);border-radius:18px;padding:36px 30px;text-align:center;box-shadow:12px 12px 0 #fec868}
    .brand{font-family:ui-monospace,Menlo,Consolas,monospace;font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#5e7337;font-weight:700;margin-bottom:14px}
    .media{width:100%;max-height:300px;object-fit:cover;border-radius:12px;margin-bottom:20px;display:block}
    h1{margin:0 0 12px;font-size:28px;font-weight:800;line-height:1.2;letter-spacing:-.02em}
    p{margin:0 0 14px;font-size:15px;line-height:1.65;color:#55604a}
    .eta{font-family:ui-monospace,Menlo,Consolas,monospace;font-size:13px;color:#2e3a1e;background:#eef2e2;border-radius:8px;padding:8px 12px;display:inline-block}
    .stage{height:74px;display:flex;align-items:center;justify-content:center;margin:6px 0 16px}
    .orbit{position:relative;width:58px;height:58px}
    .orbit::before,.orbit::after{content:"";position:absolute;inset:0;border-radius:50%;border:3px solid rgba(94,115,55,.25);border-top-color:#5e7337;animation:spin 1.6s linear infinite}
    .orbit::after{inset:11px;border-top-color:#fec868;animation-duration:1.1s;animation-direction:reverse}
    .pulse{width:20px;height:20px;border-radius:50%;background:#5e7337;animation:pulse 1.6s ease-in-out infinite}
    .wave{display:flex;gap:6px;align-items:flex-end;height:44px}
    .wave span{width:8px;border-radius:4px;background:#5e7337;animation:wave 1.2s ease-in-out infinite}
    .wave span:nth-child(2){animation-delay:.15s;background:#fec868}.wave span:nth-child(3){animation-delay:.3s}.wave span:nth-child(4){animation-delay:.45s;background:#fec868}.wave span:nth-child(5){animation-delay:.6s}
    @keyframes spin{to{transform:rotate(360deg)}}
    @keyframes pulse{0%,100%{transform:scale(1);opacity:1}50%{transform:scale(1.7);opacity:.45}}
    @keyframes wave{0%,100%{height:14px}50%{height:44px}}
    @media (prefers-reduced-motion:reduce){.orbit::before,.orbit::after,.pulse,.wave span{animation:none}}
    .btn{border-radius:12px;padding:12px 22px;font-weight:700;font-size:14px;cursor:pointer;border:0;background:#465728;color:#fff;min-height:44px}
    .hint{margin-top:14px;font-size:12.5px;color:#8a927d}
  </style>
</head>
<body>
  <div class="card">
    <div class="brand">SAIC Campus</div>
    {$mediaHtml}
    <div class="stage" data-anim="{$anim}"></div>
    <h1>{$title}</h1>
    <p>{$msg}</p>
    {$etaHtml}
    <div><button type="button" class="btn" id="retry">Check again</button></div>
    <p class="hint">This page checks by itself every 30 seconds.</p>
  </div>
  <script nonce="{$nonce}">
    var stage=document.querySelector('.stage');var anim=stage.getAttribute('data-anim');
    if(anim==='orbit')stage.innerHTML='<div class="orbit"></div>';
    else if(anim==='pulse')stage.innerHTML='<div class="pulse"></div>';
    else if(anim==='wave')stage.innerHTML='<div class="wave"><span></span><span></span><span></span><span></span><span></span></div>';
    else stage.style.display='none';
    document.getElementById('retry').addEventListener('click',function(){window.location.reload();});
    setInterval(function(){fetch('/api/v1/settings/public').then(function(r){return r.json();}).then(function(j){if(j&&j.data&&j.data.maintenanceMode===false)window.location.reload();}).catch(function(){});},30000);
  </script>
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
            $htmlPath = $publicDir . DIRECTORY_SEPARATOR . $filename;
            $html = is_file($htmlPath) ? file_get_contents($htmlPath) : false;
            if ($html === false) {
                Response::fail(404, 'FILE_NOT_FOUND', 'Requested file not found');
            }
            $nonce = \SaicCampus\Middleware\SecurityMiddleware::cspNonce();
            $html = preg_replace('/<script(?![^>]*\bsrc=)(?![^>]*\bnonce=)/i', '<script nonce="' . $nonce . '"', $html) ?? $html;
            // Subfolder install (XAMPP htdocs\\Backend): keep every link,
            // asset and API call inside the folder instead of jumping to root.
            $base = Request::basePath();
            if ($base !== '') {
                $html = preg_replace('/(href|src|action)="\/(?!\/)/', '$1="' . $base . '/', $html) ?? $html;
                $html = str_replace(
                    ["fetch('/", 'fetch("/', "location.href = '/", "location.href='/", 'location.href = "/'],
                    ["fetch('" . $base . '/', 'fetch("' . $base . '/', "location.href = '" . $base . '/', "location.href='" . $base . '/', 'location.href = "' . $base . '/'],
                    $html
                );
            }
            Response::setHeader('Cache-Control', 'no-store');
            Response::text($html, 200, 'text/html; charset=utf-8');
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
