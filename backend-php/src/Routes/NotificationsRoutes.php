<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Services\PushQueueService;

final class NotificationsRoutes
{
    public static function register(Router $router): void
    {
        $router->get(
            '/api/v1/notifications',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $limit = min(max(1, (int) ($req->query['limit'] ?? 25)), 100);
                $unreadOnly = ($req->query['unreadOnly'] ?? '') === 'true';
                $whereExtra = $unreadOnly ? 'AND is_read = 0' : '';
                $items = Db::query(
                    "SELECT * FROM notifications WHERE recipient_user_id = ? {$whereExtra}
                     ORDER BY created_at DESC LIMIT ?",
                    [$req->user['id'], $limit]
                );
                $unreadRow = Db::queryOne(
                    'SELECT COUNT(*) AS count FROM notifications WHERE recipient_user_id = ? AND is_read = 0',
                    [$req->user['id']]
                );
                $totalRow = Db::queryOne(
                    'SELECT COUNT(*) AS count FROM notifications WHERE recipient_user_id = ?',
                    [$req->user['id']]
                );
                Response::ok([
                    'items' => $items,
                    'unreadCount' => (int) ($unreadRow['count'] ?? 0),
                    'total' => (int) ($totalRow['count'] ?? count($items)),
                ]);
            }
        );

        $router->get(
            '/api/v1/notifications/unread-count',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $row = Db::queryOne(
                    'SELECT COUNT(*) AS count FROM notifications WHERE recipient_user_id = ? AND is_read = 0',
                    [$req->user['id']]
                );
                Response::ok(['unreadCount' => (int) ($row['count'] ?? 0)]);
            }
        );

        $router->patch(
            '/api/v1/notifications/:id/read',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $id = $req->params['id'];
                Db::execute(
                    'UPDATE notifications SET is_read = 1, read_at = NOW(3) WHERE id = ? AND recipient_user_id = ?',
                    [$id, $req->user['id']]
                );
                Response::ok(['id' => $id, 'isRead' => true]);
            }
        );

        $router->post(
            '/api/v1/notifications/read-all',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                Db::execute(
                    'UPDATE notifications SET is_read = 1, read_at = NOW(3) WHERE recipient_user_id = ? AND is_read = 0',
                    [$req->user['id']]
                );
                Response::ok(['updated' => true]);
            }
        );

        $router->get(
            '/api/v1/notifications/preferences',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $items = Db::query('SELECT * FROM notification_preferences WHERE user_id = ?', [$req->user['id']]);
                Response::ok(['preferences' => $items]);
            }
        );

        $router->put(
            '/api/v1/notifications/preferences',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $prefs = is_array($req->body['preferences'] ?? null) ? $req->body['preferences'] : [];
                foreach ($prefs as $p) {
                    if (!is_array($p) || empty($p['category'])) {
                        continue;
                    }
                    Db::execute(
                        'INSERT INTO notification_preferences (id, user_id, category, in_app_enabled, push_enabled, email_enabled)
                         VALUES (?, ?, ?, ?, ?, ?)
                         ON DUPLICATE KEY UPDATE in_app_enabled = VALUES(in_app_enabled), push_enabled = VALUES(push_enabled), email_enabled = VALUES(email_enabled)',
                        [
                            Db::uuid(),
                            $req->user['id'],
                            (string) $p['category'],
                            !empty($p['inAppEnabled']) ? 1 : 0,
                            !empty($p['pushEnabled']) ? 1 : 0,
                            !empty($p['emailEnabled']) ? 1 : 0,
                        ]
                    );
                }
                $updated = Db::query('SELECT * FROM notification_preferences WHERE user_id = ?', [$req->user['id']]);
                Response::ok(['saved' => count($prefs), 'preferences' => $updated]);
            }
        );

        $router->post(
            '/api/v1/notifications/devices',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $platform = (string) ($req->body['platform'] ?? 'ANDROID');
                $token = trim((string) ($req->body['token'] ?? ''));
                $deviceLabel = !empty($req->body['deviceLabel']) ? (string) $req->body['deviceLabel'] : null;
                Db::execute(
                    'INSERT INTO device_tokens (id, user_id, platform, token, device_label, is_active)
                     VALUES (?, ?, ?, ?, ?, 1)
                     ON DUPLICATE KEY UPDATE user_id = VALUES(user_id), device_label = VALUES(device_label), is_active = 1',
                    [Db::uuid(), $req->user['id'], $platform, $token, $deviceLabel]
                );
                Response::ok(['registered' => true], 201);
            }
        );

        $router->post(
            '/api/v1/notifications/devices/unregister',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                $token = trim((string) ($req->body['token'] ?? ''));
                Db::execute(
                    'UPDATE device_tokens SET is_active = 0 WHERE user_id = ? AND token = ?',
                    [$req->user['id'], $token]
                );
                Response::ok(['unregistered' => true]);
            }
        );

        // Admin observability & manual trigger for the async FCM push queue
        $router->get(
            '/api/v1/admin/notifications/push-queue',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            static function (): void {
                Response::ok(PushQueueService::queueStats());
            }
        );

        $router->post(
            '/api/v1/admin/notifications/push-queue/process',
            AuthMiddleware::requireAuth(),
            AuthMiddleware::requireAdminOrSuperAdmin(),
            static function (Request $req): void {
                $limit = (int) ($req->body['limit'] ?? 50);
                Response::ok(PushQueueService::processBatch($limit));
            }
        );
    }
}
