<?php
declare(strict_types=1);

namespace SaicCampus\Routes;

use SaicCampus\Core\Request;
use SaicCampus\Core\Response;
use SaicCampus\Core\Router;
use SaicCampus\Middleware\SecurityMiddleware;
use SaicCampus\Services\BoardResultService;

final class BoardResultsRoutes
{
    public const BTEB_CURRICULUMS = BoardResultService::BTEB_CURRICULUMS;

    /**
     * Validate and normalize roll, curriculum, and regulation inputs.
     *
     * @return array{roll:string,curriculum:string,regulation:string}
     */
    private static function parseAndValidateParams(string $rawRoll, string $rawCurriculum, string $rawRegulation): array
    {
        $roll = trim($rawRoll);
        $curriculum = BoardResultService::normalizeCurriculum($rawCurriculum);
        $regulation = trim($rawRegulation) ?: '2022';

        $errors = [];
        if (preg_match('/^\d{6,10}$/', $roll) !== 1) {
            $errors['roll'] = ['Roll must be a 6 to 10 digit BTEB roll number'];
        }
        if (preg_match('/^[a-z0-9_]+$/', $curriculum) !== 1 || !BoardResultService::isSupportedCurriculum($curriculum)) {
            $errors['curriculum'] = ['Invalid or unsupported curriculum identifier'];
        }
        if (preg_match('/^\d{1,4}$/', $regulation) !== 1) {
            $errors['regulation'] = ['Regulation must be numeric (e.g. 2022, 2016, 2010, or 0)'];
        }
        if (!empty($errors)) {
            Response::fail(400, 'VALIDATION_ERROR', 'Invalid roll, curriculum, or regulation', $errors);
        }

        return [
            'roll' => $roll,
            'curriculum' => $curriculum,
            'regulation' => $regulation,
        ];
    }

    private static function isTruthyFlag(mixed $val): bool
    {
        if (is_bool($val)) {
            return $val;
        }
        $str = strtolower(trim((string) $val));
        return in_array($str, ['1', 'true', 'yes'], true);
    }

    private static function handleLookup(Request $req, bool $forceRefresh): void
    {
        $source = $req->method === 'POST' ? $req->body : $req->query;
        $params = self::parseAndValidateParams(
            (string) ($source['roll'] ?? ''),
            (string) ($source['curriculum'] ?? 'diploma_in_engineering'),
            (string) ($source['regulation'] ?? '2022')
        );

        if ($forceRefresh) {
            // Rate-limit manual upstream refreshes per client IP and per specific record.
            SecurityMiddleware::rateLimit(
                $req,
                'board_refresh_client',
                15,
                15 * 60 * 1000,
                'RATE_LIMITED',
                'Too many board result refresh requests. Please wait a few minutes.'
            );
            SecurityMiddleware::rateLimit(
                $req,
                "board_refresh_record:{$params['roll']}:{$params['curriculum']}:{$params['regulation']}",
                2,
                60 * 1000,
                'REFRESH_COOLDOWN',
                'This board result was just checked. Please wait a minute before checking again.'
            );
        } else {
            SecurityMiddleware::rateLimit(
                $req,
                'board_lookup',
                60,
                15 * 60 * 1000,
                'RATE_LIMITED',
                'Too many result lookups. Please wait a few minutes.'
            );
        }

        $service = new BoardResultService();
        $result = $service->lookup(
            $params['roll'],
            $params['curriculum'],
            $params['regulation'],
            $forceRefresh
        );

        if (!$result['ok']) {
            Response::fail(
                $result['status'],
                (string) ($result['errorCode'] ?? 'UPSTREAM_ERROR'),
                (string) ($result['errorMessage'] ?? 'Could not fetch BTEB board result.')
            );
        }

        Response::ok($result['data'] ?? []);
    }

    public static function register(Router $router): void
    {
        $router->get('/api/v1/board-results/exams', static function (Request $req): void {
            Response::ok(['exams' => BoardResultService::BTEB_CURRICULUMS]);
        });

        $router->get('/api/v1/board-results/lookup', static function (Request $req): void {
            $forceRefresh = self::isTruthyFlag($req->query['refresh'] ?? false);
            self::handleLookup($req, $forceRefresh);
        });

        $router->post('/api/v1/board-results/refresh', static function (Request $req): void {
            self::handleLookup($req, true);
        });
    }
}
