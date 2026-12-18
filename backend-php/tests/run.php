<?php
declare(strict_types=1);

/**
 * Zero-dependency unit tests: php tests/run.php
 * Exit code 0 = all passed. No database needed.
 */

require_once dirname(__DIR__) . '/src/bootstrap.php';

use SaicCampus\Core\Cache;
use SaicCampus\Core\Env;
use SaicCampus\Core\Jwt;
use SaicCampus\Core\Request;
use SaicCampus\Core\Router;
use SaicCampus\Core\SecretBox;
use SaicCampus\Core\Validator;
use SaicCampus\Middleware\SecurityMiddleware;
use SaicCampus\Routes\AuthRoutes;
use SaicCampus\Services\StorageService;

$passed = 0;
$failed = 0;

function check(string $name, bool $ok): void
{
    global $passed, $failed;
    if ($ok) {
        $passed++;
        echo "  ok   {$name}\n";
    } else {
        $failed++;
        echo "  FAIL {$name}\n";
    }
}

function throws(callable $fn): bool
{
    try {
        $fn();
        return false;
    } catch (Throwable) {
        return true;
    }
}

echo "JWT\n";
$secret = str_repeat('a', 40);
$token = Jwt::sign(['sub' => 'user-1', 'tv' => 3], $secret, '15m');
$payload = Jwt::verify($token, $secret);
check('sign/verify roundtrip', ($payload['sub'] ?? '') === 'user-1');
check('wrong secret rejected', throws(static fn() => Jwt::verify($token, str_repeat('b', 40))));
$tampered = substr($token, 0, -2) . 'xx';
check('tampered signature rejected', throws(static fn() => Jwt::verify($tampered, $secret)));
$expHeader = Jwt::base64UrlEncode((string) json_encode(['alg' => 'HS256', 'typ' => 'JWT']));
$expPayload = Jwt::base64UrlEncode((string) json_encode(['sub' => 'user-1', 'iat' => time() - 7200, 'exp' => time() - 3600]));
$expired = $expHeader . '.' . $expPayload . '.'
    . Jwt::base64UrlEncode(hash_hmac('sha256', "{$expHeader}.{$expPayload}", $secret, true));
check('expired token rejected', throws(static fn() => Jwt::verify($expired, $secret)));
$noneHeader = Jwt::base64UrlEncode((string) json_encode(['alg' => 'none', 'typ' => 'JWT']));
$nonePayload = Jwt::base64UrlEncode((string) json_encode(['sub' => 'user-1', 'exp' => time() + 600]));
check('alg=none rejected', throws(static fn() => Jwt::verify("{$noneHeader}.{$nonePayload}.", $secret)));
check('ttl parsing', Jwt::parseTtlSeconds('15m') === 900 && Jwt::parseTtlSeconds('2h') === 7200
    && Jwt::parseTtlSeconds('7d') === 604800 && Jwt::parseTtlSeconds(120) === 120);

echo "Secrets fail closed\n";
check('short secret is weak', Env::isWeakSecretValue('abc123'));
check('placeholder secret is weak', Env::isWeakSecretValue('change-me-' . str_repeat('x', 40)));
check('dev-only secret is weak', Env::isWeakSecretValue('dev-only-' . str_repeat('x', 40)));
check('random-looking secret ok', !Env::isWeakSecretValue(bin2hex(random_bytes(32))));
putenv('SAIC_TEST_SECRET=short');
$_ENV['SAIC_TEST_SECRET'] = 'short';
check('requireSecret throws on weak value', throws(static fn() => Env::requireSecret('SAIC_TEST_SECRET')));
$strong = bin2hex(random_bytes(32));
putenv("SAIC_TEST_SECRET={$strong}");
$_ENV['SAIC_TEST_SECRET'] = $strong;
check('requireSecret returns strong value', Env::requireSecret('SAIC_TEST_SECRET') === $strong);

echo "SecretBox (SMTP password encryption)\n";
$box = SecretBox::encrypt('mailbox-password', $strong);
check('ciphertext differs from plaintext', $box !== 'mailbox-password' && SecretBox::isEncrypted($box));
check('decrypt roundtrip', SecretBox::decrypt($box, $strong) === 'mailbox-password');
check('wrong key does not decrypt', SecretBox::decrypt($box, str_repeat('z', 40)) !== 'mailbox-password');
check('legacy plaintext passes through', SecretBox::decrypt('old-plain', $strong) === 'old-plain');
check('empty stays empty', SecretBox::encrypt('', $strong) === '');

echo "CORS\n";
check('allowlisted origin allowed', SecurityMiddleware::isOriginAllowed('https://app.example.com', ['https://app.example.com']));
check('unknown origin denied', !SecurityMiddleware::isOriginAllowed('https://evil.example.com', ['https://app.example.com']));
check('wildcard never reflects with credentials', !SecurityMiddleware::isOriginAllowed('https://evil.example.com', ['*']));
check('empty allowlist denies', !SecurityMiddleware::isOriginAllowed('https://app.example.com', []));

echo "Trusted proxies\n";
check('public peer is not trusted by default', !Request::isTrustedProxy('203.0.113.9', ''));
check('loopback peer is trusted', Request::isTrustedProxy('127.0.0.1', ''));
check('private peer is trusted', Request::isTrustedProxy('172.17.0.2', ''));
check('listed CIDR peer is trusted', Request::isTrustedProxy('203.0.113.9', '203.0.113.0/24'));
check('unlisted CIDR peer denied', !Request::isTrustedProxy('198.51.100.9', '203.0.113.0/24'));
check('xff ignored from untrusted peer', Request::resolveClientIp('203.0.113.9', '1.2.3.4', false) === '203.0.113.9');
check('xff honoured from trusted peer', Request::resolveClientIp('127.0.0.1', '1.2.3.4, 10.0.0.1', true) === '1.2.3.4');
check('garbage xff falls back to peer', Request::resolveClientIp('127.0.0.1', 'not-an-ip', true) === '127.0.0.1');
check('cidr /32 exact', Request::ipInCidr('203.0.113.9', '203.0.113.9/32') && !Request::ipInCidr('203.0.113.10', '203.0.113.9/32'));

echo "Router\n";
$router = new Router();
$hit = null;
$router->get('/api/v1/things/:id', static function (Request $req) use (&$hit): void {
    $hit = $req->params['id'] ?? null;
});
$router->get('/favicon.svg', static function (Request $req) use (&$hit): void {
    $hit = 'favicon';
});
$makeReq = static function (string $path): Request {
    $req = new Request();
    $req->method = 'GET';
    $req->path = $path;
    return $req;
};
$router->dispatch($makeReq('/api/v1/things/abc-123'));
check('path param captured', $hit === 'abc-123');
$hit = null;
$router->dispatch($makeReq('/faviconXsvg'));
check('dot in route is literal, not any-char', $hit === null);
$router->dispatch($makeReq('/favicon.svg'));
check('literal dotted route matches', $hit === 'favicon');

echo "Uploads\n";
check('extension from mime, not filename', StorageService::extensionForMime('image/png') === 'png'
    && StorageService::extensionForMime('application/x-php') === 'bin');
$tmp = tempnam(sys_get_temp_dir(), 'saic-test-');
file_put_contents($tmp, "\x89PNG\r\n\x1a\n" . str_repeat("\0", 32));
check('png magic accepted', StorageService::verifyUploadedFileMagicBytes($tmp, 'image/png'));
check('png as jpeg rejected', !StorageService::verifyUploadedFileMagicBytes($tmp, 'image/jpeg'));
file_put_contents($tmp, '<?php echo 1;');
check('php disguised as text rejected', !StorageService::verifyUploadedFileMagicBytes($tmp, 'text/plain'));
file_put_contents($tmp, 'plain notes');
check('plain text accepted', StorageService::verifyUploadedFileMagicBytes($tmp, 'text/plain'));
file_put_contents($tmp, "\xd0\xcf\x11\xe0" . str_repeat("\0", 32));
check('legacy doc OLE magic accepted', StorageService::verifyUploadedFileMagicBytes($tmp, 'application/msword'));
@unlink($tmp);

echo "Student lookup privacy\n";
check('phone masked', AuthRoutes::maskPhone('01712345678') === '01*****678');
check('short phone fully masked', AuthRoutes::maskPhone('123') === '***');
check('empty phone stays empty', AuthRoutes::maskPhone('') === '');

echo "Validator\n";
check('email', Validator::isEmail('a@b.edu.bd') && !Validator::isEmail('not-an-email'));
check('uuid', Validator::isUuid('123e4567-e89b-12d3-a456-426614174000') && !Validator::isUuid('nope'));

echo "Password policy + CSP nonce + cache mutate\n";
check('short password rejected', SecurityMiddleware::validatePasswordStrength('abc12345') !== null);
check('common password rejected', SecurityMiddleware::validatePasswordStrength('password123') !== null);
$jwtClaims = Jwt::verify(Jwt::sign(['sub' => 'u1'], str_repeat('s', 40)), str_repeat('s', 40));
check('totp rfc4226 vector', \SaicCampus\Services\TotpService::codeForCounter('12345678901234567890', 1) === '287082');
$totpSecret = \SaicCampus\Services\TotpService::generateSecret();
$totpCode = \SaicCampus\Services\TotpService::codeForCounter(\SaicCampus\Services\TotpService::base32Decode($totpSecret), intdiv(time(), 30));
check('totp verify roundtrip', \SaicCampus\Services\TotpService::verify($totpSecret, $totpCode) && !\SaicCampus\Services\TotpService::verify($totpSecret, '000000'));
check('jwt iss/aud claims', ($jwtClaims['iss'] ?? '') === Jwt::ISSUER && ($jwtClaims['aud'] ?? '') === Jwt::AUDIENCE);
check('strong password accepted', SecurityMiddleware::validatePasswordStrength('Campus#2026x') === null);
check('csp nonce stable per request', SecurityMiddleware::cspNonce() === SecurityMiddleware::cspNonce() && strlen(SecurityMiddleware::cspNonce()) >= 16);
$mutKey = 'test:mutate:' . bin2hex(random_bytes(4));
Cache::mutate($mutKey, static fn($p) => [['count' => 1], 60000]);
$after = Cache::mutate($mutKey, static fn($p) => [['count' => (int) $p['count'] + 1], 60000]);
check('cache mutate increments', $after['count'] === 2);
Cache::delete($mutKey);

echo "\n{$passed} passed, {$failed} failed\n";
exit($failed === 0 ? 0 : 1);
