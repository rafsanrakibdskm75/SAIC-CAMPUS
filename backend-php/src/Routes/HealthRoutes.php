<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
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

            $startTime = (float) ($_SERVER['REQUEST_TIME_FLOAT'] ?? microtime(true));
            $payload = [
                'status' => $db['ok'] ? 'ok' : 'degraded',
                'service' => 'saic-campus-backend-php',
                'timestampUtc' => Db::isoUtc(),
                'database' => $db['ok'] ? 'connected' : 'disconnected',
                'databaseOk' => (bool) $db['ok'],
                'maintenanceMode' => $maintenanceMode,
                'maintenanceMessage' => $maintenanceMessage,
                'smtp' => [
                    'configured' => (bool) $smtp['configured'],
                    'driver' => (string) $smtp['driver'],
                ],
                'storageDriver' => 'local',
                'uptimeSeconds' => max(0, (int) floor(microtime(true) - $startTime)),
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
                'service' => 'saic-campus-backend-php',
                'host' => self::sanitizeHostHeader($host),
                'protocol' => $protocol,
                'tlsTerminated' => $protocol === 'https',
                'dohRecommended' => ['cloudflare', 'google'],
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

            if (!StorageService::verifySignedDownload($key, $exp, $sig)) {
                Response::fail(403, 'INVALID_SIGNATURE', 'Signed download link is invalid or expired');
            }

            try {
                $absPath = StorageService::resolveStoragePath($key);
                if (!is_file($absPath)) {
                    Response::fail(404, 'FILE_NOT_FOUND', 'Requested file not found');
                }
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
