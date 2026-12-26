<?php
declare(strict_types=1);

namespace SaicCampus\Services;

use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use Throwable;

/**
 * Asynchronous FCM HTTP v1 push notification queue.
 *
 * Enqueues push jobs into `push_notification_jobs` without blocking HTTP
 * requests, and dispatches them in batches via a CLI cron worker
 * (`scripts/process-push-queue.php`) or admin trigger.
 *
 * Requires operator-supplied Firebase credentials via environment variables:
 *   - FCM_PROJECT_ID
 *   - FCM_SERVICE_ACCOUNT_JSON  (raw JSON string) OR
 *   - FCM_SERVICE_ACCOUNT_PATH  (path to service account JSON file)
 *
 * When credentials are not configured, jobs remain safely queued as PENDING
 * and are never falsely marked SENT.
 */
final class PushQueueService
{
    private const TOKEN_URI = 'https://oauth2.googleapis.com/token';
    private const FCM_SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';

    /** @var array{token:string,expires_at:int}|null */
    private static ?array $cachedAccessToken = null;

    public static function isFcmConfigured(): bool
    {
        return self::loadServiceAccount() !== null;
    }

    /**
     * Enqueues a push notification job if the recipient has push enabled for
     * the category and at least one active registered device token.
     *
     * @param array<string, mixed> $data
     */
    public static function enqueue(
        string $recipientUserId,
        string $category,
        string $title,
        string $body,
        ?string $deepLinkRoute = null,
        ?string $notificationId = null,
        array $data = []
    ): ?string {
        try {
            $pref = Db::queryOne(
                'SELECT push_enabled FROM notification_preferences WHERE user_id = ? AND category = ?',
                [$recipientUserId, $category]
            );
            if ($pref !== null && (int) ($pref['push_enabled'] ?? 1) === 0) {
                return null;
            }

            $tokenRow = Db::queryOne(
                'SELECT COUNT(*) AS c FROM device_tokens WHERE user_id = ? AND is_active = 1 AND token <> ""',
                [$recipientUserId]
            );
            if ((int) ($tokenRow['c'] ?? 0) === 0) {
                return null;
            }

            $id = Db::uuid();
            $payload = array_merge($data, [
                'category' => $category,
                'route' => $deepLinkRoute ?? '',
            ]);
            Db::execute(
                'INSERT INTO push_notification_jobs
                    (id, notification_id, recipient_user_id, category, title, body, deep_link_route, payload_json, status, next_attempt_at)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, \'PENDING\', NOW(3))',
                [
                    $id,
                    $notificationId,
                    $recipientUserId,
                    $category,
                    mb_substr(trim($title), 0, 200),
                    mb_substr(trim($body), 0, 1000),
                    $deepLinkRoute,
                    json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
                ]
            );
            return $id;
        } catch (Throwable) {
            // Never fail the primary academic/messaging request if queue table is not yet migrated.
            return null;
        }
    }

    /**
     * Returns queue depth grouped by status plus configuration readiness.
     *
     * @return array<string, mixed>
     */
    public static function queueStats(): array
    {
        $counts = [
            'PENDING' => 0,
            'PROCESSING' => 0,
            'SENT' => 0,
            'FAILED' => 0,
            'SKIPPED' => 0,
        ];
        try {
            $rows = Db::query(
                'SELECT status, COUNT(*) AS c FROM push_notification_jobs GROUP BY status'
            );
            foreach ($rows as $row) {
                $st = (string) ($row['status'] ?? '');
                if (array_key_exists($st, $counts)) {
                    $counts[$st] = (int) $row['c'];
                }
            }
        } catch (Throwable) {
            return [
                'fcmConfigured' => self::isFcmConfigured(),
                'tableReady' => false,
                'counts' => $counts,
            ];
        }

        return [
            'fcmConfigured' => self::isFcmConfigured(),
            'tableReady' => true,
            'counts' => $counts,
        ];
    }

    /**
     * Processes up to $limit due PENDING jobs.
     *
     * @return array<string, mixed>
     */
    public static function processBatch(int $limit = 50): array
    {
        $limit = max(1, min(200, $limit));
        $serviceAccount = self::loadServiceAccount();
        if ($serviceAccount === null) {
            return [
                'status' => 'FCM_NOT_CONFIGURED',
                'fcmConfigured' => false,
                'processed' => 0,
                'sent' => 0,
                'retried' => 0,
                'failed' => 0,
                'skipped' => 0,
            ];
        }

        $accessToken = self::fetchAccessToken($serviceAccount);
        if ($accessToken === null) {
            return [
                'status' => 'OAUTH_TOKEN_ERROR',
                'fcmConfigured' => true,
                'processed' => 0,
                'sent' => 0,
                'retried' => 0,
                'failed' => 0,
                'skipped' => 0,
            ];
        }

        $projectId = (string) ($serviceAccount['project_id'] ?? Env::str('FCM_PROJECT_ID', ''));
        $jobs = Db::withTransaction(static function () use ($limit): array {
            $rows = Db::query(
                "SELECT * FROM push_notification_jobs
                 WHERE status = 'PENDING' AND next_attempt_at <= NOW(3)
                 ORDER BY next_attempt_at ASC
                 LIMIT ?
                 FOR UPDATE",
                [$limit]
            );
            foreach ($rows as $r) {
                Db::execute(
                    "UPDATE push_notification_jobs SET status = 'PROCESSING', updated_at = NOW(3) WHERE id = ?",
                    [$r['id']]
                );
            }
            return $rows;
        });

        $sent = 0;
        $retried = 0;
        $failed = 0;
        $skipped = 0;

        foreach ($jobs as $job) {
            $jobId = (string) $job['id'];
            $userId = (string) $job['recipient_user_id'];
            $tokens = Db::query(
                'SELECT id, token, platform FROM device_tokens WHERE user_id = ? AND is_active = 1 AND token <> ""',
                [$userId]
            );
            if ($tokens === []) {
                Db::execute(
                    "UPDATE push_notification_jobs SET status = 'SKIPPED', last_error = 'No active device tokens', updated_at = NOW(3) WHERE id = ?",
                    [$jobId]
                );
                $skipped++;
                continue;
            }

            $payloadData = [];
            if (!empty($job['payload_json'])) {
                $decoded = json_decode((string) $job['payload_json'], true);
                if (is_array($decoded)) {
                    foreach ($decoded as $k => $v) {
                        $payloadData[(string) $k] = is_scalar($v) ? (string) $v : '';
                    }
                }
            }
            if (!empty($job['deep_link_route'])) {
                $payloadData['route'] = (string) $job['deep_link_route'];
            }

            $deliveredAny = false;
            $lastErr = null;
            foreach ($tokens as $tok) {
                $result = self::sendFcmMessage(
                    $projectId,
                    $accessToken,
                    (string) $tok['token'],
                    (string) $job['title'],
                    (string) $job['body'],
                    $payloadData
                );
                if ($result['ok']) {
                    $deliveredAny = true;
                } else {
                    $lastErr = $result['error'];
                    if (!empty($result['unregistered'])) {
                        Db::execute('UPDATE device_tokens SET is_active = 0 WHERE id = ?', [$tok['id']]);
                    }
                }
            }

            if ($deliveredAny) {
                Db::execute(
                    "UPDATE push_notification_jobs
                     SET status = 'SENT', attempts = attempts + 1, sent_at = NOW(3), last_error = NULL, updated_at = NOW(3)
                     WHERE id = ?",
                    [$jobId]
                );
                $sent++;
                continue;
            }

            $nextAttempts = ((int) $job['attempts']) + 1;
            $maxAttempts = max(1, (int) ($job['max_attempts'] ?? 5));
            if ($nextAttempts >= $maxAttempts) {
                Db::execute(
                    "UPDATE push_notification_jobs
                     SET status = 'FAILED', attempts = ?, last_error = ?, updated_at = NOW(3)
                     WHERE id = ?",
                    [$nextAttempts, mb_substr((string) ($lastErr ?? 'Delivery failed'), 0, 250), $jobId]
                );
                $failed++;
            } else {
                $backoffSeconds = (int) min(3600, 30 * (2 ** $nextAttempts));
                Db::execute(
                    "UPDATE push_notification_jobs
                     SET status = 'PENDING', attempts = ?, last_error = ?,
                         next_attempt_at = DATE_ADD(NOW(3), INTERVAL ? SECOND), updated_at = NOW(3)
                     WHERE id = ?",
                    [$nextAttempts, mb_substr((string) ($lastErr ?? 'Transient error'), 0, 250), $backoffSeconds, $jobId]
                );
                $retried++;
            }
        }

        return [
            'status' => 'OK',
            'fcmConfigured' => true,
            'processed' => count($jobs),
            'sent' => $sent,
            'retried' => $retried,
            'failed' => $failed,
            'skipped' => $skipped,
        ];
    }

    /** @return array<string, mixed>|null */
    private static function loadServiceAccount(): ?array
    {
        $raw = Env::str('FCM_SERVICE_ACCOUNT_JSON', '');
        if ($raw === '') {
            $path = Env::str('FCM_SERVICE_ACCOUNT_PATH', '');
            if ($path !== '' && is_file($path) && is_readable($path)) {
                $raw = (string) file_get_contents($path);
            }
        }
        if ($raw === '') {
            return null;
        }
        $decoded = json_decode($raw, true);
        if (!is_array($decoded)) {
            return null;
        }
        $projectId = trim((string) ($decoded['project_id'] ?? Env::str('FCM_PROJECT_ID', '')));
        $clientEmail = trim((string) ($decoded['client_email'] ?? ''));
        $privateKey = trim((string) ($decoded['private_key'] ?? ''));
        if ($projectId === '' || $clientEmail === '' || $privateKey === '') {
            return null;
        }
        $decoded['project_id'] = $projectId;
        return $decoded;
    }

    /** @param array<string, mixed> $sa */
    private static function fetchAccessToken(array $sa): ?string
    {
        if (self::$cachedAccessToken !== null && self::$cachedAccessToken['expires_at'] > time() + 60) {
            return self::$cachedAccessToken['token'];
        }
        if (!function_exists('openssl_sign') || !function_exists('curl_init')) {
            return null;
        }

        $now = time();
        $header = self::base64Url(json_encode(['alg' => 'RS256', 'typ' => 'JWT']));
        $claims = self::base64Url(json_encode([
            'iss' => $sa['client_email'],
            'scope' => self::FCM_SCOPE,
            'aud' => self::TOKEN_URI,
            'iat' => $now,
            'exp' => $now + 3600,
        ]));
        $signingInput = $header . '.' . $claims;
        $signature = '';
        if (!openssl_sign($signingInput, $signature, (string) $sa['private_key'], OPENSSL_ALGO_SHA256)) {
            return null;
        }
        $jwt = $signingInput . '.' . self::base64Url($signature);

        $ch = curl_init(self::TOKEN_URI);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 10,
            CURLOPT_HTTPHEADER => ['Content-Type: application/x-www-form-urlencoded'],
            CURLOPT_POSTFIELDS => http_build_query([
                'grant_type' => 'urn:ietf:params:oauth:grant-type:jwt-bearer',
                'assertion' => $jwt,
            ]),
        ]);
        $resp = curl_exec($ch);
        $code = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        curl_close($ch);

        if ($code < 200 || $code >= 300 || !is_string($resp)) {
            return null;
        }
        $json = json_decode($resp, true);
        if (!is_array($json) || empty($json['access_token'])) {
            return null;
        }
        self::$cachedAccessToken = [
            'token' => (string) $json['access_token'],
            'expires_at' => $now + (int) ($json['expires_in'] ?? 3500),
        ];
        return self::$cachedAccessToken['token'];
    }

    /**
     * @param array<string, mixed> $data
     * @return array<string, mixed>
     */
    private static function sendFcmMessage(
        string $projectId,
        string $accessToken,
        string $deviceToken,
        string $title,
        string $body,
        array $data
    ): array {
        $url = 'https://fcm.googleapis.com/v1/projects/' . rawurlencode($projectId) . '/messages:send';
        $payload = [
            'message' => [
                'token' => $deviceToken,
                'notification' => [
                    'title' => $title,
                    'body' => $body,
                ],
                'data' => $data === [] ? (object) [] : $data,
            ],
        ];
        $ch = curl_init($url);
        curl_setopt_array($ch, [
            CURLOPT_POST => true,
            CURLOPT_RETURNTRANSFER => true,
            CURLOPT_TIMEOUT => 10,
            CURLOPT_HTTPHEADER => [
                'Authorization: Bearer ' . $accessToken,
                'Content-Type: application/json; charset=UTF-8',
            ],
            CURLOPT_POSTFIELDS => json_encode($payload, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES),
        ]);
        $resp = curl_exec($ch);
        $httpCode = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
        $curlErr = curl_error($ch);
        curl_close($ch);

        if ($httpCode >= 200 && $httpCode < 300) {
            return ['ok' => true, 'error' => null, 'unregistered' => false];
        }
        $bodyStr = is_string($resp) ? $resp : '';
        $unregistered = $httpCode === 404 || str_contains($bodyStr, 'UNREGISTERED') || str_contains($bodyStr, 'INVALID_ARGUMENT');
        return [
            'ok' => false,
            'error' => $curlErr !== '' ? $curlErr : "HTTP {$httpCode}",
            'unregistered' => $unregistered,
        ];
    }

    private static function base64Url(string $data): string
    {
        return rtrim(strtr(base64_encode($data), '+/', '-_'), '=');
    }
}
