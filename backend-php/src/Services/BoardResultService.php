<?php
declare(strict_types=1);

namespace SaicCampus\Services;

use SaicCampus\Core\Db;
use SaicCampus\Core\Env;
use Throwable;

/**
 * Persistent MySQL-backed BTEB Board Results service with strict
 * user-initiated refresh semantics.
 *
 * Caching rules:
 * - Normal lookup checks `board_result_records` first. If a valid record
 *   exists, it is returned directly without contacting BTEB.
 * - No automatic background revalidation or age-based re-fetching ever occurs.
 * - Only an explicit user-triggered refresh (`$forceRefresh = true`) contacts
 *   BTEB for an existing record.
 * - Content changes are detected via canonical SHA-256 hash over
 *   `semesterResults` and `currentFailedSubjects`.
 * - Valid cached records are never deleted or overwritten by failed, empty,
 *   incomplete, or malformed upstream responses.
 */
final class BoardResultService
{
    public const BTEB_CURRICULUMS = [
        ['id' => 'diploma_in_engineering', 'label' => 'Diploma in Engineering', 'defaultRegulation' => '2022'],
        ['id' => 'ssc_vocational', 'label' => 'SSC (Vocational)', 'defaultRegulation' => '2022'],
        ['id' => 'dakhil_vocational', 'label' => 'Dakhil (Vocational)', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_engineering_army', 'label' => 'Diploma in Engineering (Army)', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_engineering_naval', 'label' => 'Diploma in Engineering (Naval)', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_textile_engineering', 'label' => 'Diploma in Textile Engineering', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_tourism_and_hospitality', 'label' => 'Diploma in Tourism And Hospitality', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_agriculture', 'label' => 'Diploma in Agriculture', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_fisheries', 'label' => 'Diploma in Fisheries', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_forestry', 'label' => 'Diploma in Forestry', 'defaultRegulation' => '2022'],
        ['id' => 'diploma_in_livestock', 'label' => 'Diploma in Livestock', 'defaultRegulation' => '2022'],
        ['id' => 'certificate_in_marine_trade', 'label' => 'Certificate In Marine Trade', 'defaultRegulation' => '0'],
        ['id' => 'diploma_in_medical_technology', 'label' => 'Diploma in Medical Technology', 'defaultRegulation' => '2022'],
        ['id' => 'hsc_bm', 'label' => 'HSC (BMT)', 'defaultRegulation' => '0'],
        ['id' => 'hsc_vocational', 'label' => 'HSC (Vocational)', 'defaultRegulation' => '2022'],
        ['id' => 'advanced_certificate_course', 'label' => 'Advanced Certificate Course', 'defaultRegulation' => '0'],
        ['id' => 'national_skill_standard_basic_certificate_course', 'label' => 'National Skill Standard Basic Certificate Course', 'defaultRegulation' => '0'],
        ['id' => 'one_year_certificate_course', 'label' => 'One Year Certificate Course', 'defaultRegulation' => '0'],
        ['id' => 'diploma_in_commerce', 'label' => 'Diploma in Commerce', 'defaultRegulation' => '2022'],
        ['id' => 'certificate_in_medical_ultrasound', 'label' => 'Certificate In Medical Ultrasound', 'defaultRegulation' => '0'],
    ];

    private const LEGACY_CURRICULUM_ALIASES = [
        'diploma_in_textile' => 'diploma_in_textile_engineering',
    ];

    /** @var callable(string, string, string): array{ok:bool,status:int,data:?array<string, mixed>,errorCode:?string,errorMessage:?string} */
    private $upstreamFetcher;

    /** @var object|null Optional custom store for unit tests (must expose find/insert/updatePayload/touchFetchedAt) */
    private ?object $store;

    /** @var callable(): string */
    private $clock;

    /**
     * @param callable|null $upstreamFetcher fn(string $roll, string $curriculum, string $regulation): array{ok:bool,status:int,data:?array<string, mixed>,errorCode:?string,errorMessage:?string}
     * @param object|null   $store           Optional in-memory store for testing; defaults to MySQL `board_result_records`.
     * @param callable|null $clock           Optional UTC clock returning `Y-m-d H:i:s.v`.
     */
    public function __construct(
        ?callable $upstreamFetcher = null,
        ?object $store = null,
        ?callable $clock = null
    ) {
        $this->upstreamFetcher = $upstreamFetcher ?? [self::class, 'fetchUpstream'];
        $this->store = $store;
        $this->clock = $clock ?? static fn(): string => Db::nowUtc();
    }

    public static function normalizeCurriculum(string $curriculum): string
    {
        $trimmed = strtolower(trim($curriculum));
        if ($trimmed === '') {
            return 'diploma_in_engineering';
        }
        return self::LEGACY_CURRICULUM_ALIASES[$trimmed] ?? $trimmed;
    }

    public static function isSupportedCurriculum(string $curriculum): bool
    {
        foreach (self::BTEB_CURRICULUMS as $item) {
            if ($item['id'] === $curriculum) {
                return true;
            }
        }
        return false;
    }

    public static function buildUpstreamUrl(string $roll, string $curriculum, string $regulation): string
    {
        return 'https://btebresultszone.com/results/' . rawurlencode($roll)
            . '?curriculum=' . rawurlencode($curriculum)
            . '&regulation=' . rawurlencode($regulation);
    }

    /**
     * Extract embedded RSC JSON result object from BTEB Results Zone response text.
     * Supports both the current `"results":[{"roll":...}]` array format and the
     * legacy `"result":{"roll":...}` object format.
     *
     * @return array<string, mixed>|null
     */
    public static function extractEmbeddedResultJson(
        string $rscText,
        ?string $preferredCurriculum = null,
        ?string $preferredRegulation = null
    ): ?array {
        // 1. Current BTEB Results Zone format: "results":[{"roll":...}, ...]
        if (preg_match('/"results":\s*(\[)\s*\{\s*"roll":/', $rscText, $am, PREG_OFFSET_CAPTURE) === 1) {
            $arrJson = self::extractBalancedJson($rscText, (int) $am[1][1], '[', ']');
            if ($arrJson !== null) {
                $list = json_decode($arrJson, true);
                if (is_array($list) && !empty($list)) {
                    foreach ($list as $item) {
                        if (!is_array($item)) {
                            continue;
                        }
                        $curMatch = $preferredCurriculum === null
                            || (string) ($item['curriculumId'] ?? '') === $preferredCurriculum;
                        $regMatch = $preferredRegulation === null
                            || (string) ($item['regulation'] ?? '') === $preferredRegulation;
                        if ($curMatch && $regMatch) {
                            return $item;
                        }
                    }
                    if (is_array($list[0] ?? null)) {
                        return $list[0];
                    }
                }
            }
        }

        // 2. Legacy format: "result":{"roll":...}
        if (preg_match('/"result":\s*(\{)(?=\s*"roll":)/', $rscText, $om, PREG_OFFSET_CAPTURE) === 1) {
            $objJson = self::extractBalancedJson($rscText, (int) $om[1][1], '{', '}');
            if ($objJson !== null) {
                $decoded = json_decode($objJson, true);
                return is_array($decoded) ? $decoded : null;
            }
        }

        return null;
    }

    private static function extractBalancedJson(string $text, int $start, string $openChar, string $closeChar): ?string
    {
        $len = strlen($text);
        $depth = 0;
        $inString = false;
        $escaped = false;

        for ($i = $start; $i < $len; $i++) {
            $ch = $text[$i];
            if ($inString) {
                if ($escaped) {
                    $escaped = false;
                } elseif ($ch === '\\') {
                    $escaped = true;
                } elseif ($ch === '"') {
                    $inString = false;
                }
                continue;
            }
            if ($ch === '"') {
                $inString = true;
            } elseif ($ch === $openChar) {
                $depth++;
            } elseif ($ch === $closeChar) {
                $depth--;
                if ($depth === 0) {
                    return substr($text, $start, $i - $start + 1);
                }
            }
        }
        return null;
    }

    /**
     * Validate that an upstream payload is structurally complete and safe to store.
     *
     * @param mixed $rawResult
     */
    public static function isValidUpstreamPayload(mixed $rawResult, string $expectedRoll): bool
    {
        if (!is_array($rawResult) || empty($rawResult)) {
            return false;
        }
        $rawRoll = trim((string) ($rawResult['roll'] ?? ''));
        if ($rawRoll === '' || preg_match('/^\d{6,10}$/', $rawRoll) !== 1) {
            return false;
        }
        if ($rawRoll !== $expectedRoll) {
            return false;
        }

        $hasSemesters = array_key_exists('semesterResults', $rawResult) && is_array($rawResult['semesterResults']);
        $hasLatest = array_key_exists('latestResults', $rawResult) && $rawResult['latestResults'] !== null;
        $hasInstitute = array_key_exists('institute', $rawResult) && !empty($rawResult['institute']);

        if (!$hasSemesters && !$hasLatest && !$hasInstitute) {
            return false;
        }

        if (array_key_exists('currentFailedSubjects', $rawResult) && !is_array($rawResult['currentFailedSubjects'])) {
            return false;
        }

        return true;
    }

    /**
     * Normalize an upstream BTEB payload into a consistent schema.
     *
     * @param array<string, mixed> $rawResult
     * @return array<string, mixed>
     */
    public static function normalizePayload(
        array $rawResult,
        string $roll,
        string $curriculum,
        string $regulation
    ): array {
        $semesters = is_array($rawResult['semesterResults'] ?? null)
            ? array_values($rawResult['semesterResults'])
            : [];
        $failedSubjects = is_array($rawResult['currentFailedSubjects'] ?? null)
            ? array_values($rawResult['currentFailedSubjects'])
            : [];

        return [
            'roll' => (string) ($rawResult['roll'] ?? $roll),
            'curriculumId' => (string) ($rawResult['curriculumId'] ?? $curriculum),
            'regulation' => (string) ($rawResult['regulation'] ?? $regulation),
            'deptCode' => $rawResult['deptCode'] ?? null,
            'institute' => $rawResult['institute'] ?? null,
            'currentFailedSubjects' => $failedSubjects,
            'semesterResults' => $semesters,
            'latestResults' => $rawResult['latestResults'] ?? null,
            'sourceUrl' => self::buildUpstreamUrl($roll, $curriculum, $regulation),
        ];
    }

    /**
     * Compute a deterministic SHA-256 content hash over semesterResults and
     * currentFailedSubjects so only genuine academic result changes update the DB.
     *
     * @param array<string, mixed> $normalizedPayload
     */
    public static function computeContentHash(array $normalizedPayload): string
    {
        $hashBasis = [
            'semesterResults' => self::canonicalize($normalizedPayload['semesterResults'] ?? []),
            'currentFailedSubjects' => self::canonicalize($normalizedPayload['currentFailedSubjects'] ?? []),
        ];
        $encoded = json_encode($hashBasis, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
        return hash('sha256', $encoded === false ? '' : $encoded);
    }

    private static function canonicalize(mixed $value): mixed
    {
        if (!is_array($value)) {
            return $value;
        }
        if (array_is_list($value)) {
            return array_map([self::class, 'canonicalize'], $value);
        }
        ksort($value);
        $sorted = [];
        foreach ($value as $k => $v) {
            $sorted[$k] = self::canonicalize($v);
        }
        return $sorted;
    }

    public static function formatUtcIso(?string $dbDatetime): ?string
    {
        if ($dbDatetime === null || trim($dbDatetime) === '') {
            return null;
        }
        $trimmed = trim($dbDatetime);
        if (str_contains($trimmed, 'T') && str_ends_with($trimmed, 'Z')) {
            return $trimmed;
        }
        // Convert MySQL DATETIME(3) "Y-m-d H:i:s.v" -> "Y-m-dTH:i:s.vZ"
        if (preg_match('/^(\d{4}-\d{2}-\d{2}) (\d{2}:\d{2}:\d{2})(\.\d{1,6})?$/', $trimmed, $m) === 1) {
            $ms = isset($m[3]) ? substr(str_pad($m[3], 4, '0'), 0, 4) : '.000';
            return $m[1] . 'T' . $m[2] . $ms . 'Z';
        }
        $ts = strtotime($trimmed . ' UTC');
        return $ts !== false ? gmdate('Y-m-d\TH:i:s.000\Z', $ts) : $trimmed;
    }

    /**
     * Execute a lookup or manual refresh.
     *
     * @return array{ok:bool,status:int,data?:array<string,mixed>,errorCode?:string,errorMessage?:string}
     */
    public function lookup(
        string $roll,
        string $curriculum,
        string $regulation,
        bool $forceRefresh = false
    ): array {
        $curriculum = self::normalizeCurriculum($curriculum);

        // 1. Normal lookup: return immediately from DB if a valid cached record exists.
        //    NEVER contact BTEB when a valid cached record exists and $forceRefresh is false.
        if (!$forceRefresh) {
            $existing = $this->findRecord($roll, $curriculum, $regulation);
            $decoded = $this->decodeStoredPayload($existing);
            if ($existing !== null && $decoded !== null) {
                return [
                    'ok' => true,
                    'status' => 200,
                    'data' => $this->withMetadata(
                        $decoded,
                        cached: true,
                        updated: false,
                        stale: false,
                        lastFetchedAt: (string) $existing['last_fetched_at'],
                        lastChangedAt: (string) $existing['last_changed_at'],
                        refreshError: null
                    ),
                ];
            }
        }

        // 2. Acquire per-record exclusive lock to protect against duplicate concurrent
        //    upstream requests for the same (roll, curriculum, regulation).
        return $this->withRecordLock($roll, $curriculum, $regulation, function () use ($roll, $curriculum, $regulation, $forceRefresh): array {
            $existing = $this->findRecord($roll, $curriculum, $regulation);
            $existingPayload = $this->decodeStoredPayload($existing);

            // Re-check inside lock for normal lookup (another request may have just populated it).
            if (!$forceRefresh && $existing !== null && $existingPayload !== null) {
                return [
                    'ok' => true,
                    'status' => 200,
                    'data' => $this->withMetadata(
                        $existingPayload,
                        cached: true,
                        updated: false,
                        stale: false,
                        lastFetchedAt: (string) $existing['last_fetched_at'],
                        lastChangedAt: (string) $existing['last_changed_at'],
                        refreshError: null
                    ),
                ];
            }

            // 3. Contact upstream BTEB source.
            $upstream = ($this->upstreamFetcher)($roll, $curriculum, $regulation);
            $now = ($this->clock)();

            if (!($upstream['ok'] ?? false) || !self::isValidUpstreamPayload($upstream['data'] ?? null, $roll)) {
                $errCode = (string) ($upstream['errorCode'] ?? 'INVALID_UPSTREAM_PAYLOAD');
                $errMsg = (string) ($upstream['errorMessage'] ?? 'BTEB returned an invalid or incomplete result payload.');
                $httpStatus = (int) ($upstream['status'] ?? 502);
                if ($httpStatus < 400 || $httpStatus >= 600) {
                    $httpStatus = 502;
                }

                // Never overwrite or delete valid cached data when upstream fails or returns garbage.
                if ($existing !== null && $existingPayload !== null) {
                    return [
                        'ok' => true,
                        'status' => 200,
                        'data' => $this->withMetadata(
                            $existingPayload,
                            cached: true,
                            updated: false,
                            stale: true,
                            lastFetchedAt: (string) $existing['last_fetched_at'],
                            lastChangedAt: (string) $existing['last_changed_at'],
                            refreshError: $errMsg
                        ),
                    ];
                }

                return [
                    'ok' => false,
                    'status' => $httpStatus,
                    'errorCode' => $errCode,
                    'errorMessage' => $errMsg,
                ];
            }

            /** @var array<string, mixed> $rawData */
            $rawData = $upstream['data'];
            $normalized = self::normalizePayload($rawData, $roll, $curriculum, $regulation);
            $newHash = self::computeContentHash($normalized);
            $payloadJson = json_encode($normalized, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES);
            if ($payloadJson === false) {
                if ($existing !== null && $existingPayload !== null) {
                    return [
                        'ok' => true,
                        'status' => 200,
                        'data' => $this->withMetadata(
                            $existingPayload,
                            cached: true,
                            updated: false,
                            stale: true,
                            lastFetchedAt: (string) $existing['last_fetched_at'],
                            lastChangedAt: (string) $existing['last_changed_at'],
                            refreshError: 'Failed to encode refreshed board result.'
                        ),
                    ];
                }
                return [
                    'ok' => false,
                    'status' => 500,
                    'errorCode' => 'ENCODE_ERROR',
                    'errorMessage' => 'Failed to encode board result payload.',
                ];
            }

            // 4. First-time insert
            if ($existing === null || $existingPayload === null) {
                $this->insertRecord(
                    id: Db::uuid(),
                    roll: $roll,
                    curriculum: $curriculum,
                    regulation: $regulation,
                    payloadJson: $payloadJson,
                    contentHash: $newHash,
                    now: $now
                );
                return [
                    'ok' => true,
                    'status' => 200,
                    'data' => $this->withMetadata(
                        $normalized,
                        cached: false,
                        updated: true,
                        stale: false,
                        lastFetchedAt: $now,
                        lastChangedAt: $now,
                        refreshError: null
                    ),
                ];
            }

            // 5. Manual refresh on existing record: compare content hash
            $storedHash = (string) ($existing['content_hash'] ?? '');
            if ($newHash !== $storedHash) {
                $this->updateRecordPayload(
                    id: (string) $existing['id'],
                    payloadJson: $payloadJson,
                    contentHash: $newHash,
                    now: $now
                );
                return [
                    'ok' => true,
                    'status' => 200,
                    'data' => $this->withMetadata(
                        $normalized,
                        cached: false,
                        updated: true,
                        stale: false,
                        lastFetchedAt: $now,
                        lastChangedAt: $now,
                        refreshError: null
                    ),
                ];
            }

            // 6. Unchanged: preserve existing payload and last_changed_at; update last_fetched_at only.
            $this->touchRecordFetchedAt((string) $existing['id'], $now);
            return [
                'ok' => true,
                'status' => 200,
                'data' => $this->withMetadata(
                    $existingPayload,
                    cached: true,
                    updated: false,
                    stale: false,
                    lastFetchedAt: $now,
                    lastChangedAt: (string) $existing['last_changed_at'],
                    refreshError: null
                ),
            ];
        });
    }

    /**
     * @param array<string, mixed> $payload
     * @return array<string, mixed>
     */
    private function withMetadata(
        array $payload,
        bool $cached,
        bool $updated,
        bool $stale,
        string $lastFetchedAt,
        string $lastChangedAt,
        ?string $refreshError
    ): array {
        return array_merge($payload, [
            'cached' => $cached,
            'updated' => $updated,
            'stale' => $stale,
            'lastFetchedAt' => self::formatUtcIso($lastFetchedAt),
            'lastChangedAt' => self::formatUtcIso($lastChangedAt),
            'refreshError' => $refreshError,
        ]);
    }

    /**
     * @param array<string, mixed>|null $row
     * @return array<string, mixed>|null
     */
    private function decodeStoredPayload(?array $row): ?array
    {
        if ($row === null || !isset($row['payload_json'])) {
            return null;
        }
        $decoded = json_decode((string) $row['payload_json'], true);
        if (!is_array($decoded) || empty($decoded['roll'])) {
            return null;
        }
        return $decoded;
    }

    /**
     * @return array<string, mixed>|null
     */
    private function findRecord(string $roll, string $curriculum, string $regulation): ?array
    {
        if ($this->store !== null) {
            return $this->store->find($roll, $curriculum, $regulation);
        }
        return Db::queryOne(
            'SELECT id, roll, curriculum, regulation, payload_json, content_hash,
                    last_fetched_at, last_changed_at, created_at, updated_at
             FROM board_result_records
             WHERE roll = ? AND curriculum = ? AND regulation = ?
             LIMIT 1',
            [$roll, $curriculum, $regulation]
        );
    }

    private function insertRecord(
        string $id,
        string $roll,
        string $curriculum,
        string $regulation,
        string $payloadJson,
        string $contentHash,
        string $now
    ): void {
        if ($this->store !== null) {
            $this->store->insert($id, $roll, $curriculum, $regulation, $payloadJson, $contentHash, $now);
            return;
        }
        Db::execute(
            'INSERT INTO board_result_records
                (id, roll, curriculum, regulation, payload_json, content_hash, last_fetched_at, last_changed_at, created_at, updated_at)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE
                payload_json = VALUES(payload_json),
                content_hash = VALUES(content_hash),
                last_fetched_at = VALUES(last_fetched_at),
                last_changed_at = VALUES(last_changed_at),
                updated_at = VALUES(updated_at)',
            [$id, $roll, $curriculum, $regulation, $payloadJson, $contentHash, $now, $now, $now, $now]
        );
    }

    private function updateRecordPayload(
        string $id,
        string $payloadJson,
        string $contentHash,
        string $now
    ): void {
        if ($this->store !== null) {
            $this->store->updatePayload($id, $payloadJson, $contentHash, $now);
            return;
        }
        Db::execute(
            'UPDATE board_result_records
             SET payload_json = ?, content_hash = ?, last_fetched_at = ?, last_changed_at = ?, updated_at = ?
             WHERE id = ?',
            [$payloadJson, $contentHash, $now, $now, $now, $id]
        );
    }

    private function touchRecordFetchedAt(string $id, string $now): void
    {
        if ($this->store !== null) {
            $this->store->touchFetchedAt($id, $now);
            return;
        }
        // Preserve updated_at / last_changed_at; update last_fetched_at only.
        Db::execute(
            'UPDATE board_result_records
             SET last_fetched_at = ?, updated_at = updated_at
             WHERE id = ?',
            [$now, $id]
        );
    }

    /**
     * Per-record file lock preventing duplicate concurrent upstream refreshes for
     * the exact same (roll, curriculum, regulation) tuple.
     *
     * @template T
     * @param callable(): T $fn
     * @return T
     */
    private function withRecordLock(string $roll, string $curriculum, string $regulation, callable $fn): mixed
    {
        $dir = Env::storageRoot() . DIRECTORY_SEPARATOR . '.cache';
        if (!is_dir($dir)) {
            @mkdir($dir, 0775, true);
        }
        $key = hash('sha256', "board_lock:{$roll}:{$curriculum}:{$regulation}");
        $lockPath = $dir . DIRECTORY_SEPARATOR . 'board_lock_' . $key . '.lock';
        $handle = @fopen($lockPath, 'c');
        if ($handle === false) {
            return $fn();
        }
        try {
            flock($handle, LOCK_EX);
            return $fn();
        } finally {
            flock($handle, LOCK_UN);
            fclose($handle);
        }
    }

    /**
     * Default upstream BTEB Results Zone RSC fetcher.
     *
     * @return array{ok:bool,status:int,data:?array<string, mixed>,errorCode:?string,errorMessage:?string}
     */
    public static function fetchUpstream(string $roll, string $curriculum, string $regulation): array
    {
        $upstreamUrl = self::buildUpstreamUrl($roll, $curriculum, $regulation);
        $res = self::httpGetRsc($upstreamUrl);

        if ($res['error'] !== null) {
            return [
                'ok' => false,
                'status' => 502,
                'data' => null,
                'errorCode' => 'UPSTREAM_UNREACHABLE',
                'errorMessage' => 'Could not reach BTEB Results Zone: ' . $res['error'],
            ];
        }
        if (!$res['ok']) {
            return [
                'ok' => false,
                'status' => 502,
                'data' => null,
                'errorCode' => 'UPSTREAM_ERROR',
                'errorMessage' => "BTEB Results Zone responded with HTTP {$res['status']}",
            ];
        }

        $rawResult = self::extractEmbeddedResultJson($res['body'], $curriculum, $regulation);
        if ($rawResult === null) {
            return [
                'ok' => false,
                'status' => 404,
                'data' => null,
                'errorCode' => 'RESULT_NOT_FOUND',
                'errorMessage' => "No BTEB result found for Roll {$roll} ({$curriculum}, regulation {$regulation}).",
            ];
        }

        return [
            'ok' => true,
            'status' => 200,
            'data' => $rawResult,
            'errorCode' => null,
            'errorMessage' => null,
        ];
    }

    /**
     * @return array{ok:bool,status:int,body:string,error:?string}
     */
    private static function httpGetRsc(string $url): array
    {
        $headers = [
            'accept: */*',
            'accept-language: en-US,en;q=0.9',
            'rsc: 1',
            'user-agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
        ];

        if (function_exists('curl_init')) {
            $ch = curl_init($url);
            curl_setopt_array($ch, [
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_HTTPHEADER => $headers,
                CURLOPT_TIMEOUT => 15,
                CURLOPT_FOLLOWLOCATION => true,
                CURLOPT_SSL_VERIFYPEER => true,
            ]);
            $body = curl_exec($ch);
            $status = (int) curl_getinfo($ch, CURLINFO_HTTP_CODE);
            $err = curl_error($ch);
            curl_close($ch);
            if ($body === false) {
                return ['ok' => false, 'status' => 0, 'body' => '', 'error' => $err ?: 'cURL error'];
            }
            return ['ok' => $status >= 200 && $status < 300, 'status' => $status, 'body' => (string) $body, 'error' => null];
        }

        $ctx = stream_context_create([
            'http' => [
                'method' => 'GET',
                'header' => implode("\r\n", $headers),
                'timeout' => 15,
                'ignore_errors' => true,
            ],
        ]);
        $body = @file_get_contents($url, false, $ctx);
        if ($body === false) {
            return ['ok' => false, 'status' => 0, 'body' => '', 'error' => 'Network error'];
        }
        $status = 200;
        if (isset($http_response_header[0]) && preg_match('/\s(\d{3})\s/', $http_response_header[0], $m)) {
            $status = (int) $m[1];
        }
        return ['ok' => $status >= 200 && $status < 300, 'status' => $status, 'body' => (string) $body, 'error' => null];
    }
}
