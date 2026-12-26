<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Db;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Core\Validator;
use SaicCampus\Middleware\AuthMiddleware;
use SaicCampus\Services\PushQueueService;
use Throwable;

final class MessagesRoutes
{
    private static function requireVerifiedMessagingUser(Request $req): void
    {
        if (!AuthMiddleware::isAdminOrHigher($req->user) && ($req->user['accountStatus'] ?? '') !== 'VERIFIED') {
            Response::fail(403, 'ACCOUNT_NOT_VERIFIED', 'Your account must be verified to use campus messaging');
        }
    }

    /** @param array<string, mixed> $user */
    private static function isStudentOnly(array $user): bool
    {
        $roles = $user['roles'] ?? [];
        return in_array('STUDENT', $roles, true)
            && !in_array('TEACHER', $roles, true)
            && !in_array('ADMIN', $roles, true)
            && !in_array('SUPER_ADMIN', $roles, true);
    }

    /** @param array<string, mixed> $sender */
    private static function canMessagePeer(array $sender, string $peerId): bool
    {
        if (!self::isStudentOnly($sender)) {
            return true;
        }
        $row = Db::queryOne(
            "SELECT r.code FROM user_roles ur JOIN roles r ON r.id = ur.role_id
             WHERE ur.user_id = ? AND r.code IN ('TEACHER', 'ADMIN', 'SUPER_ADMIN') LIMIT 1",
            [$peerId]
        );
        return $row !== null;
    }

    public static function register(Router $router): void
    {
        $router->get('/api/v1/docs', AuthMiddleware::requireAuth(), AuthMiddleware::requireSuperAdmin(), static function (Request $req): void {
            Response::ok([
                'name' => 'SAIC CAMPUS Unified REST API (PHP + MySQL)',
                'version' => 'v1',
                'basePath' => '/api/v1',
                'auth' => 'Bearer JWT Access Token + Refresh Token (and HttpOnly Cookie on Web)',
                'groups' => [
                    'auth' => [
                        'POST /auth/login',
                        'POST /auth/refresh',
                        'POST /auth/logout',
                        'GET /auth/me',
                        'PATCH /auth/me/profile',
                        'POST /auth/me/avatar',
                        'POST /auth/me/id-card/lock',
                        'POST /auth/me/change-password',
                        'GET /auth/student-lookup?studentIdNumber=...',
                        'POST /auth/register/student',
                        'POST /auth/register/teacher',
                        'POST /auth/forgot-password',
                        'POST /auth/reset-password',
                        'POST /auth/resend-verification',
                        'POST /auth/verify-email',
                        'GET /auth/biometric/status | POST /auth/biometric/enroll | DELETE /auth/biometric/disable | POST /auth/biometric/login',
                        'GET /auth/sessions | DELETE /auth/sessions/:id | POST /auth/sessions/revoke-all | GET /auth/security-events',
                    ],
                    'academics' => [
                        'GET /academics/catalog',
                        'GET /settings/public',
                        'GET /admin/academics/overview',
                        'POST /admin/academics/{branches,programs,departments,sessions,terms,batches,sections,subjects,offerings}',
                    ],
                    'communication' => [
                        'GET /messages/contacts?q=...',
                        'GET /messages/inbox',
                        'GET /messages/thread/:peerUserId',
                        'POST /messages/send',
                        'GET /messages/unread-count',
                        'GET /notifications',
                        'PUT /notifications/preferences',
                    ],
                    'campus' => [
                        'GET /students/me/academic',
                        'GET /students/me/routine | /teachers/me/routine',
                        'GET /students/me/attendance | POST /teachers/me/attendance/sessions',
                        'GET /students/me/materials | POST /teachers/me/materials',
                        'GET /students/me/assignments | POST /teachers/me/assignments',
                        'GET /students/me/results | POST /exams/:id/marks',
                        'GET /students/me/notices | POST /admin/notices',
                        'GET /admin/search?q=...',
                    ],
                ],
            ]);
        });

        $router->get(
            '/api/v1/messages/unread-count',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                try {
                    $row = Db::queryOne(
                        'SELECT COUNT(*) AS total FROM campus_messages WHERE recipient_user_id = ? AND is_read = 0',
                        [$req->user['id']]
                    );
                } catch (Throwable) {
                    $row = ['total' => 0];
                }
                Response::ok(['unreadCount' => (int) ($row['total'] ?? 0)]);
            }
        );

        $router->get(
            '/api/v1/messages/contacts',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                self::requireVerifiedMessagingUser($req);
                $q = trim((string) ($req->query['q'] ?? ''));
                $like = Validator::likeContains($q);
                $isStudentOnly = self::isStudentOnly($req->user);

                $params = [$req->user['id'], $req->user['id']];
                $roleFilter = $isStudentOnly ? "AND r.code IN ('TEACHER', 'ADMIN', 'SUPER_ADMIN')" : '';
                $searchFilter = '';
                if ($q !== '') {
                    $searchFilter = 'AND (u.full_name LIKE ? OR u.email LIKE ? OR sp.student_id_number LIKE ? OR tp.employee_code LIKE ?)';
                    array_push($params, $like, $like, $like, $like);
                }

                $items = Db::query(
                    "SELECT u.id AS user_id, u.full_name, u.email,
                            MAX(r.code) AS primary_role,
                            MAX(sp.student_id_number) AS student_id_number,
                            MAX(tp.employee_code) AS employee_code,
                            MAX(tp.designation) AS designation,
                            MAX(tp.is_guide_teacher) AS is_guide_teacher,
                            (SELECT COUNT(*) FROM campus_messages cm
                             WHERE cm.sender_user_id = u.id AND cm.recipient_user_id = ? AND cm.is_read = 0) AS unread_count
                     FROM users u
                     JOIN user_roles ur ON ur.user_id = u.id
                     JOIN roles r ON r.id = ur.role_id
                     LEFT JOIN student_profiles sp ON sp.user_id = u.id
                     LEFT JOIN teacher_profiles tp ON tp.user_id = u.id
                     WHERE u.id <> ? AND u.is_active = 1 AND u.account_status = 'VERIFIED'
                       {$roleFilter}
                       {$searchFilter}
                     GROUP BY u.id, u.full_name, u.email
                     ORDER BY unread_count DESC, u.full_name ASC
                     LIMIT 60",
                    $params
                );

                $contacts = array_map(static function (array $c): array {
                    $isGuide = !empty($c['is_guide_teacher']);
                    $desig = $c['designation'] ?? null;
                    return [
                        'userId' => $c['user_id'],
                        'fullName' => $c['full_name'],
                        'email' => $c['email'],
                        'role' => $c['primary_role'],
                        'uniqueId' => ($c['student_id_number'] ?? null) ?: ($c['employee_code'] ?? '') ?: '',
                        'subtitle' => $isGuide
                            ? 'Guide Teacher · ' . ($desig ?: 'Faculty')
                            : ($desig ?: $c['primary_role']),
                        'unreadCount' => (int) ($c['unread_count'] ?? 0),
                    ];
                }, $items);

                Response::ok(['contacts' => $contacts]);
            }
        );

        $router->get(
            '/api/v1/messages/inbox',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                self::requireVerifiedMessagingUser($req);
                $uid = $req->user['id'];
                $rows = Db::query(
                    'SELECT cm.id, cm.sender_user_id, cm.recipient_user_id, cm.body, cm.is_read, cm.created_at,
                            CASE WHEN cm.sender_user_id = ? THEN cm.recipient_user_id ELSE cm.sender_user_id END AS peer_id,
                            u.full_name AS peer_name, u.email AS peer_email
                     FROM campus_messages cm
                     JOIN users u ON u.id = (CASE WHEN cm.sender_user_id = ? THEN cm.recipient_user_id ELSE cm.sender_user_id END)
                     WHERE cm.sender_user_id = ? OR cm.recipient_user_id = ?
                     ORDER BY cm.created_at DESC
                     LIMIT 200',
                    [$uid, $uid, $uid, $uid]
                );

                $byPeer = [];
                foreach ($rows as $r) {
                    $peerId = (string) $r['peer_id'];
                    if (!isset($byPeer[$peerId])) {
                        $byPeer[$peerId] = [
                            'peerUserId' => $peerId,
                            'peerName' => $r['peer_name'],
                            'peerEmail' => $r['peer_email'],
                            'lastMessage' => $r['body'],
                            'lastMessageAt' => $r['created_at'],
                            'unreadCount' => 0,
                        ];
                    }
                    if ((string) $r['recipient_user_id'] === $uid && empty($r['is_read'])) {
                        $byPeer[$peerId]['unreadCount']++;
                    }
                }

                Response::ok(['threads' => array_values($byPeer)]);
            }
        );

        $router->get(
            '/api/v1/messages/thread/:peerUserId',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                self::requireVerifiedMessagingUser($req);
                $uid = $req->user['id'];
                $peerId = $req->params['peerUserId'];
                $peer = Db::queryOne('SELECT id, full_name, email FROM users WHERE id = ? AND is_active = 1', [$peerId]);
                if (!$peer) {
                    Response::fail(404, 'NOT_FOUND', 'Recipient not found');
                }
                if (!self::canMessagePeer($req->user, (string) $peerId)) {
                    Response::fail(403, 'FORBIDDEN', 'Students can only message verified faculty and administrators');
                }

                Db::execute(
                    'UPDATE campus_messages SET is_read = 1, read_at = NOW(3) WHERE sender_user_id = ? AND recipient_user_id = ? AND is_read = 0',
                    [$peerId, $uid]
                );

                // Fetch latest 100 messages (or older page via ?before=<timestamp>)
                // in DESC order, then reverse so new messages beyond #100 are never hidden.
                $before = trim((string) ($req->query['before'] ?? ''));
                $limit = max(10, min(100, (int) ($req->query['limit'] ?? 100)));
                $params = [$uid, $peerId, $peerId, $uid];
                $beforeSql = '';
                if ($before !== '') {
                    $beforeSql = ' AND created_at < ?';
                    $params[] = $before;
                }
                $messages = Db::query(
                    "SELECT id, sender_user_id, recipient_user_id, body, is_read, created_at
                     FROM campus_messages
                     WHERE ((sender_user_id = ? AND recipient_user_id = ?)
                        OR (sender_user_id = ? AND recipient_user_id = ?))
                       {$beforeSql}
                     ORDER BY created_at DESC
                     LIMIT {$limit}",
                    $params
                );
                $messages = array_reverse($messages);

                $formatted = array_map(static fn(array $m): array => [
                    'id' => $m['id'],
                    'senderUserId' => $m['sender_user_id'],
                    'recipientUserId' => $m['recipient_user_id'],
                    'isMine' => (string) $m['sender_user_id'] === $uid,
                    'body' => $m['body'],
                    'isRead' => (bool) $m['is_read'],
                    'createdAt' => $m['created_at'],
                ], $messages);

                Response::ok([
                    'peer' => ['userId' => $peer['id'], 'fullName' => $peer['full_name'], 'email' => $peer['email']],
                    'messages' => $formatted,
                    'hasMore' => count($formatted) === $limit,
                ]);
            }
        );

        $router->post(
            '/api/v1/messages/send',
            AuthMiddleware::requireAuth(),
            static function (Request $req): void {
                self::requireVerifiedMessagingUser($req);
                $recipientUserId = trim((string) ($req->body['recipientUserId'] ?? ''));
                $body = trim((string) ($req->body['body'] ?? ''));
                if (!Validator::isUuid($recipientUserId) || $body === '' || mb_strlen($body) > 2000) {
                    Response::fail(400, 'VALIDATION_ERROR', 'recipientUserId and a message body are required');
                }
                if ($recipientUserId === $req->user['id']) {
                    Response::fail(400, 'VALIDATION_ERROR', 'You cannot message yourself');
                }
                $recipient = Db::queryOne('SELECT id, full_name FROM users WHERE id = ? AND is_active = 1', [$recipientUserId]);
                if (!$recipient) {
                    Response::fail(404, 'NOT_FOUND', 'Recipient not found');
                }
                if (!self::canMessagePeer($req->user, $recipientUserId)) {
                    Response::fail(403, 'FORBIDDEN', 'Students can only message verified faculty and administrators');
                }

                $id = Db::uuid();
                Db::execute(
                    'INSERT INTO campus_messages (id, sender_user_id, recipient_user_id, body) VALUES (?, ?, ?, ?)',
                    [$id, $req->user['id'], $recipientUserId, $body]
                );

                try {
                    $notifId = Db::uuid();
                    $notifTitle = 'Message from ' . $req->user['fullName'];
                    $notifBody = mb_substr($body, 0, 180);
                    Db::execute(
                        "INSERT INTO notifications (id, recipient_user_id, category, type, title, body, deep_link_route)
                         VALUES (?, ?, 'GENERAL', 'DIRECT_MESSAGE', ?, ?, '/portal')",
                        [$notifId, $recipientUserId, $notifTitle, $notifBody]
                    );
                    PushQueueService::enqueue(
                        $recipientUserId,
                        'GENERAL',
                        $notifTitle,
                        $notifBody,
                        '/student/messages',
                        $notifId
                    );
                } catch (Throwable) {
                }

                Response::ok([
                    'id' => $id,
                    'senderUserId' => $req->user['id'],
                    'recipientUserId' => $recipientUserId,
                    'isMine' => true,
                    'body' => $body,
                    'isRead' => false,
                    'createdAt' => Db::isoUtc(),
                ], 201);
            }
        );
    }
}
