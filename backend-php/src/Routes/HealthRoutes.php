<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Services\SmtpService;
use SaicCampus\Services\StorageService;
use Throwable;

final class HealthRoutes
{
    private static function sanitizeHostHeader(string $rawHost): string
    {
        $host = strtolower(trim($rawHost));
        if ($host === '' || preg_match('/^[a-z0-9.-]+(:\d{1,5})?$/', $host) !== 1) {
            return 'unknown';
        }
        return $host;
    }

    public static function register(Router $router): void
    {
        $healthHandler = static function (Request $req): void {
            $db = Db::checkHealth();
            $smtp = SmtpService::getStatus();
            Response::setHeader('Cache-Control', 'no-store');

            $maintenanceMode = false;
            $maintenanceMessage = 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.';
            if ($db['ok']) {
                try {
                    $ps = AdminRoutes::loadPlatformSettings();
                    $maintenanceMode = strtolower((string) ($ps['maintenance_mode'] ?? 'false')) === 'true';
                    $maintenanceMessage = (string) ($ps['maintenance_message'] ?? $maintenanceMessage);
                } catch (Throwable) {
                }
            }

            // Public payload stays minimal: no database/SMTP/storage detail
            // for unauthenticated visitors. Admin system health lives behind
            // /api/v1/superadmin/system/health.
            $payload = [
                'status' => $db['ok'] ? 'ok' : 'degraded',
                'timestampUtc' => Db::isoUtc(),
                'maintenanceMode' => $maintenanceMode,
                'maintenanceMessage' => $maintenanceMessage,
            ];

            if (!$db['ok']) {
                Response::json([
                    'success' => false,
                    'data' => $payload,
                    'error' => ['code' => 'SERVICE_DEGRADED', 'message' => 'Backend dependency unavailable'],
                ], 503);
            }
            Response::ok($payload);
        };

        $dnsHealthHandler = static function (Request $req): void {
            Response::setHeader('Cache-Control', 'no-store');
            $protocol = $req->isSecure() ? 'https' : 'http';
            $host = $req->header('x-forwarded-host') ?: $req->header('host');

            Response::ok([
                'status' => 'ok',
                'protocol' => $protocol,
                'timestampUtc' => Db::isoUtc(),
            ]);
        };

        $router->get(['/health', '/api/v1/health'], $healthHandler);
        $router->get(['/health/dns', '/api/v1/health/dns'], $dnsHealthHandler);

        $router->get('/api/v1/storage/download', static function (Request $req): void {
            $key = (string) ($req->query['key'] ?? '');
            $exp = $req->query['exp'] ?? null;
            $sig = $req->query['sig'] ?? null;
            $name = isset($req->query['name']) ? (string) $req->query['name'] : '';
            $boundUid = isset($req->query['uid']) ? trim((string) $req->query['uid']) : '';

            if (!StorageService::verifySignedDownload($key, $exp, $sig, $name, $boundUid)) {
                Response::fail(403, 'INVALID_SIGNATURE', 'Signed download link is invalid or expired');
            }

            // SRS §8.10 / §11.3: Private student College IDs and sensitive files
            // must never be served without authentication & identity match.
            if (StorageService::isSensitiveStorageKey($key) || $boundUid !== '') {
                $actor = AuthMiddleware::resolveAnyUser($req);
                if ($actor === null) {
                    Response::fail(401, 'UNAUTHORIZED', 'Authentication is required to access this private file');
                }
                if (
                    $boundUid !== ''
                    && (string) ($actor['id'] ?? '') !== $boundUid
                    && !AuthMiddleware::isAdminOrHigher($actor)
                ) {
                    Response::fail(403, 'FORBIDDEN', 'This download link is bound to a different user');
                }
            }

            try {
                $absPath = StorageService::resolveStoragePath($key);
                if (!is_file($absPath)) {
                    Response::fail(404, 'FILE_NOT_FOUND', 'Requested file not found');
                }
                Response::setHeader('Cross-Origin-Resource-Policy', 'same-origin');
                if ($name !== '') {
                    $safeName = str_replace(['"', "\r", "\n"], '', $name);
                    Response::setHeader('Content-Disposition', "inline; filename=\"{$safeName}\"");
                }
                Response::sendFile($absPath, null, 'private, no-store');
            } catch (Throwable) {
                Response::fail(400, 'INVALID_PATH', 'Invalid storage key');
            }
        });
    }
}
