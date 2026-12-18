<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Cache;
use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;

final class BoardResultsRoutes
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

    private static function extractEmbeddedResultJson(string $rscText): ?array
    {
        if (preg_match('/"result":(\{)(?="roll":)/', $rscText, $m, PREG_OFFSET_CAPTURE) !== 1) {
            return null;
        }
        $start = (int) $m[1][1];
        $len = strlen($rscText);
        $depth = 0;
        $inString = false;
        $escaped = false;

        for ($i = $start; $i < $len; $i++) {
            $ch = $rscText[$i];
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
            } elseif ($ch === '{') {
                $depth++;
            } elseif ($ch === '}') {
                $depth--;
                if ($depth === 0) {
                    $rawJson = substr($rscText, $start, $i - $start + 1);
                    $decoded = json_decode($rawJson, true);
                    return is_array($decoded) ? $decoded : null;
                }
            }
        }
        return null;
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

    public static function register(Router $router): void
    {
        $router->get('/api/v1/board-results/exams', static function (Request $req): void {
            Response::ok(['exams' => self::BTEB_CURRICULUMS]);
        });

        $router->get('/api/v1/board-results/lookup', static function (Request $req): void {
            \SaicCampus\Middleware\SecurityMiddleware::rateLimit($req, 'board_lookup', 60, 15 * 60 * 1000, 'RATE_LIMITED', 'Too many result lookups. Please wait a few minutes.');
            $roll = trim((string) ($req->query['roll'] ?? ''));
            $curriculum = trim((string) ($req->query['curriculum'] ?? 'diploma_in_engineering')) ?: 'diploma_in_engineering';
            $regulation = trim((string) ($req->query['regulation'] ?? '2022')) ?: '2022';

            $errors = [];
            if (preg_match('/^\d{6,10}$/', $roll) !== 1) {
                $errors['roll'] = ['Roll must be a 6 to 10 digit BTEB roll number'];
            }
            if (preg_match('/^[a-z0-9_]+$/', $curriculum) !== 1) {
                $errors['curriculum'] = ['Invalid curriculum identifier'];
            }
            if (preg_match('/^\d{1,4}$/', $regulation) !== 1) {
                $errors['regulation'] = ['Regulation must be numeric (e.g. 2022, 2016, 2010, or 0)'];
            }
            if (!empty($errors)) {
                Response::fail(400, 'VALIDATION_ERROR', 'Invalid roll, curriculum, or regulation', $errors);
            }

            $cacheKey = "bteb:{$roll}:{$curriculum}:{$regulation}";
            $cached = Cache::get($cacheKey);
            if (is_array($cached)) {
                Response::ok(array_merge($cached, ['cached' => true]));
            }

            $upstreamUrl = 'https://btebresultszone.com/results/' . rawurlencode($roll)
                . '?curriculum=' . rawurlencode($curriculum)
                . '&regulation=' . rawurlencode($regulation);

            $res = self::httpGetRsc($upstreamUrl);
            if ($res['error'] !== null) {
                Response::fail(502, 'UPSTREAM_UNREACHABLE', 'Could not reach BTEB Results Zone: ' . $res['error']);
            }
            if (!$res['ok']) {
                Response::fail(502, 'UPSTREAM_ERROR', "BTEB Results Zone responded with HTTP {$res['status']}");
            }

            $rawResult = self::extractEmbeddedResultJson($res['body']);
            if (!$rawResult) {
                Response::fail(
                    404,
                    'RESULT_NOT_FOUND',
                    "No BTEB result found for Roll {$roll} ({$curriculum}, regulation {$regulation})."
                );
            }

            $picked = [
                'roll' => $rawResult['roll'] ?? $roll,
                'curriculumId' => $rawResult['curriculumId'] ?? $curriculum,
                'regulation' => $rawResult['regulation'] ?? $regulation,
                'deptCode' => $rawResult['deptCode'] ?? null,
                'institute' => $rawResult['institute'] ?? null,
                'currentFailedSubjects' => $rawResult['currentFailedSubjects'] ?? [],
                'semesterResults' => $rawResult['semesterResults'] ?? [],
                'latestResults' => $rawResult['latestResults'] ?? null,
                'sourceUrl' => $upstreamUrl,
            ];

            Cache::set($cacheKey, $picked, 10 * 60 * 1000);
            Response::ok(array_merge($picked, ['cached' => false]));
        });
    }
}
