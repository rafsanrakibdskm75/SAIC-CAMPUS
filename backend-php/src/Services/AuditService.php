<?php
declare(strict_types=1);

namespace SaicCampus\Services;

use SaicCampus\Core\Db;
use Throwable;

final class AuditService
{
    /** @param array<string, mixed>|null $metadata */
    public static function record(
        ?string $actorUserId,
        string $action,
        string $entityType,
        ?string $entityId = null,
        ?array $metadata = null
    ): void {
        try {
            Db::execute(
                'INSERT INTO audit_logs (id, actor_user_id, action, entity_type, entity_id, metadata)
                 VALUES (?, ?, ?, ?, ?, ?)',
                [
                    Db::uuid(),
                    $actorUserId,
                    $action,
                    $entityType,
                    $entityId,
                    $metadata !== null ? json_encode($metadata, JSON_UNESCAPED_UNICODE) : null,
                ]
            );
        } catch (Throwable $e) {
            error_log('[audit] Failed to record audit log: ' . $e->getMessage());
        }
    }
}
