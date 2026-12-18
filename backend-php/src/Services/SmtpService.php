<?php
declare(strict_types=1);

namespace SaicCampus\Services;

use RuntimeException;
use SaicCampus\Core\Env;
use SaicCampus\Core\SecretBox;
use Throwable;

/**
 * Dependency-free SMTP client supporting SSL/TLS (465), STARTTLS (587),
 * AUTH LOGIN/PLAIN, connection verification, console mode, and disabled mode.
 */
final class SmtpService
{
    private static function escapeHtml(string $text): string
    {
        return htmlspecialchars($text, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
    }

    private static function renderHtml(string $subject, string $body): string
    {
        $safeSubject = self::escapeHtml($subject);
        $safeBody = nl2br(self::escapeHtml($body));
        return <<<HTML
<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8" /><title>{$safeSubject}</title></head>
<body style="margin:0;padding:24px;background:#f4f7fb;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;color:#0f172a;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:580px;margin:0 auto;background:#ffffff;border-radius:12px;border:1px solid #e2e8f0;overflow:hidden;">
    <tr>
      <td style="background:#473c33;padding:20px 28px;color:#ffffff;">
        <div style="font-size:11px;letter-spacing:0.14em;text-transform:uppercase;color:#d6dfc5;font-weight:600;">SAIC Institute of Management &amp; Technology</div>
        <div style="font-size:20px;font-weight:700;margin-top:4px;">SAIC CAMPUS</div>
      </td>
    </tr>
    <tr>
      <td style="padding:28px;">
        <h2 style="margin:0 0 14px;font-size:18px;color:#0f172a;">{$safeSubject}</h2>
        <div style="font-size:14px;line-height:1.65;color:#334155;">{$safeBody}</div>
      </td>
    </tr>
    <tr>
      <td style="padding:16px 28px;background:#f8fafc;border-top:1px solid #e2e8f0;font-size:12px;color:#64748b;">
        Automated institutional email from SAIC CAMPUS. Please do not reply directly.
      </td>
    </tr>
  </table>
</body>
</html>
HTML;
    }

    public static function encryptionKey(): string
    {
        $dedicated = Env::str('SMTP_ENCRYPTION_KEY', '');
        return $dedicated !== '' ? $dedicated : Env::requireSecret('JWT_ACCESS_SECRET');
    }

    private static function smtpPassword(array $db): string
    {
        $stored = (string) ($db['smtp_pass'] ?? Env::get('SMTP_PASS', ''));
        if ($stored === '' || !SecretBox::isEncrypted($stored)) {
            return $stored;
        }
        try {
            return SecretBox::decrypt($stored, self::encryptionKey());
        } catch (Throwable) {
            return '';
        }
    }

    private static function loadDbOverrides(): array
    {
        try {
            $rows = \SaicCampus\Core\Db::query(
                "SELECT setting_key, setting_value FROM platform_settings WHERE setting_key LIKE 'smtp_%'"
            );
            $out = [];
            foreach ($rows as $r) {
                $out[(string) $r['setting_key']] = (string) $r['setting_value'];
            }
            return $out;
        } catch (Throwable) {
            return [];
        }
    }

    /**
     * @return array{driver:string,configured:bool,host:?string,port:int,secure:bool,from:string,fromName:string,hasAuth:bool,user:string}
     */
    public static function getStatus(): array
    {
        $db = self::loadDbOverrides();
        $driver = strtolower(trim($db['smtp_driver'] ?? Env::str('SMTP_DRIVER', 'smtp')));
        if (!in_array($driver, ['smtp', 'mail', 'console', 'disabled'], true)) {
            $driver = 'smtp';
        }
        $hostVal = trim($db['smtp_host'] ?? Env::str('SMTP_HOST', ''));
        $host = $hostVal !== '' ? $hostVal : null;
        $port = (int) ($db['smtp_port'] ?? Env::int('SMTP_PORT', 587));
        if ($port <= 0) {
            $port = 587;
        }
        $secureRaw = $db['smtp_secure'] ?? (Env::bool('SMTP_SECURE', false) ? 'true' : 'false');
        $secure = in_array(strtolower(trim((string) $secureRaw)), ['true', '1', 'yes'], true) || $port === 465;
        $user = trim($db['smtp_user'] ?? Env::str('SMTP_USER', ''));
        $pass = self::smtpPassword($db);
        $hasAuth = $user !== '' && $pass !== '';
        $from = trim($db['smtp_from'] ?? Env::str('SMTP_FROM', 'noreply@saiccampus.edu.bd'));
        $fromName = trim($db['smtp_from_name'] ?? Env::str('SMTP_FROM_NAME', 'SAIC CAMPUS'));

        $configured = match ($driver) {
            'smtp' => $host !== null,
            'mail' => function_exists('mail'),
            'console' => true,
            default => false,
        };

        return [
            'driver' => $driver,
            'configured' => $configured,
            'host' => $host,
            'port' => $port,
            'secure' => $secure,
            'from' => $from,
            'fromName' => $fromName,
            'hasAuth' => $hasAuth,
            'user' => $user,
        ];
    }

    /**
     * @return array{ok:bool,message:string}
     */
    public static function verifyConnection(): array
    {
        $status = self::getStatus();
        if ($status['driver'] === 'disabled') {
            return ['ok' => false, 'message' => 'SMTP email driver is disabled. Enable it below.'];
        }
        if ($status['driver'] === 'console') {
            return ['ok' => true, 'message' => 'Console/Log mode active (emails recorded in server log).'];
        }
        if ($status['driver'] === 'mail') {
            return [
                'ok' => function_exists('mail'),
                'message' => function_exists('mail')
                    ? 'PHP native mail() driver enabled.'
                    : 'PHP mail() function is disabled on this server.',
            ];
        }
        if (!$status['host']) {
            return ['ok' => false, 'message' => 'SMTP Host is not set yet. Enter your SMTP Host below (e.g. smtp.gmail.com).'];
        }

        try {
            $sock = self::openSmtpSession($status);
            self::smtpCommand($sock, 'QUIT', [221]);
            fclose($sock);
            return ['ok' => true, 'message' => "Connected to {$status['host']}:{$status['port']}"];
        } catch (Throwable $e) {
            return ['ok' => false, 'message' => $e->getMessage()];
        }
    }

    private static function stripDangerousHtml(string $html): string
    {
        $clean = preg_replace('/<\s*script\b[^>]*>[\s\S]*?<\s*\/\s*script\s*>/i', '', $html) ?? $html;
        $clean = preg_replace('/\son[a-z]+\s*=\s*([\'"]).*?\1/i', '', $clean) ?? $clean;
        $clean = preg_replace('/javascript\s*:/i', '', $clean) ?? $clean;
        return $clean;
    }

    private static function htmlToPlainText(string $html): string
    {
        $text = preg_replace('/<br\s*\/?>/i', "\n", $html) ?? $html;
        $text = preg_replace('/<\/p>/i', "\n\n", $text) ?? $text;
        return trim(strip_tags($text));
    }

    /**
     * @param array{to:string|array<int,string>,cc?:?string,bcc?:?string,replyTo?:?string,fromName?:?string,subject:string,body:string,messageType?:string} $opts
     * @return array{sent:bool,driver:string,messageType?:string,message:string}
     */
    public static function sendEmail(array $opts): array
    {
        $status = self::getStatus();
        if (!$status['configured']) {
            return ['sent' => false, 'driver' => $status['driver'], 'message' => 'Email delivery is not configured.'];
        }

        $type = $opts['messageType'] ?? 'template';
        $normalizedType = ($type === 'html' || $type === 'text') ? $type : 'template';
        $senderName = trim((string) (($opts['fromName'] ?? '') ?: $status['fromName'] ?: 'SAIC CAMPUS'));
        $toRaw = $opts['to'];
        $toList = is_array($toRaw) ? $toRaw : explode(',', (string) $toRaw);
        $toList = array_values(array_filter(array_map('trim', $toList)));
        $recipientsStr = implode(', ', $toList);
        $subject = (string) ($opts['subject'] ?? '');
        $body = (string) ($opts['body'] ?? '');

        if ($status['driver'] === 'console') {
            error_log("[SMTP:CONSOLE] Type={$normalizedType} | From=\"{$senderName}\" | To={$recipientsStr} | Subject={$subject}");
            return [
                'sent' => true,
                'driver' => 'console',
                'messageType' => $normalizedType,
                'message' => "Logged ({$normalizedType}) email in console mode for {$recipientsStr}",
            ];
        }

        if ($status['driver'] === 'mail') {
            $safeSender = str_replace(['"', "\r", "\n"], '', $senderName);
            $mailHeaders = [
                "From: \"{$safeSender}\" <{$status['from']}>",
                'MIME-Version: 1.0',
                $normalizedType === 'text' ? 'Content-Type: text/plain; charset=UTF-8' : 'Content-Type: text/html; charset=UTF-8',
            ];
            if (!empty($opts['cc'])) {
                $mailHeaders[] = 'Cc: ' . trim((string) $opts['cc']);
            }
            if (!empty($opts['replyTo'])) {
                $mailHeaders[] = 'Reply-To: ' . trim((string) $opts['replyTo']);
            }
            $payloadBody = $normalizedType === 'text'
                ? $body
                : ($normalizedType === 'html' ? self::stripDangerousHtml($body) : self::renderHtml($subject, $body));
            $ok = @mail($recipientsStr, '=?UTF-8?B?' . base64_encode($subject) . '?=', $payloadBody, implode("\r\n", $mailHeaders));
            return [
                'sent' => (bool) $ok,
                'driver' => 'mail',
                'messageType' => $normalizedType,
                'message' => $ok
                    ? "Email ({$normalizedType}) handed off to PHP mail() for {$recipientsStr}"
                    : 'PHP mail() failed on this server. Switch driver to SMTP with valid credentials.',
            ];
        }

        $ccList = !empty($opts['cc']) ? array_values(array_filter(array_map('trim', explode(',', (string) $opts['cc'])))) : [];
        $bccList = !empty($opts['bcc']) ? array_values(array_filter(array_map('trim', explode(',', (string) $opts['bcc'])))) : [];
        $allRcpts = array_unique(array_merge($toList, $ccList, $bccList));

        $boundary = 'saic_' . bin2hex(random_bytes(12));
        $encodedSubject = '=?UTF-8?B?' . base64_encode($subject) . '?=';
        $safeSender = str_replace(['"', "\r", "\n"], '', $senderName);

        $headers = [
            "From: \"{$safeSender}\" <{$status['from']}>",
            "To: {$recipientsStr}",
            "Subject: {$encodedSubject}",
            'Date: ' . gmdate('D, d M Y H:i:s') . ' +0000',
            'MIME-Version: 1.0',
        ];
        if (!empty($ccList)) {
            $headers[] = 'Cc: ' . implode(', ', $ccList);
        }
        if (!empty($opts['replyTo'])) {
            $headers[] = 'Reply-To: ' . trim((string) $opts['replyTo']);
        }

        if ($normalizedType === 'text') {
            $headers[] = 'Content-Type: text/plain; charset=UTF-8';
            $headers[] = 'Content-Transfer-Encoding: base64';
            $messageBody = chunk_split(base64_encode($body));
        } else {
            $htmlPart = $normalizedType === 'html'
                ? self::stripDangerousHtml($body)
                : self::renderHtml($subject, $body);
            $textPart = $normalizedType === 'html'
                ? self::htmlToPlainText($htmlPart)
                : $body;

            $headers[] = "Content-Type: multipart/alternative; boundary=\"{$boundary}\"";
            $messageBody = "--{$boundary}\r\n"
                . "Content-Type: text/plain; charset=UTF-8\r\n"
                . "Content-Transfer-Encoding: base64\r\n\r\n"
                . chunk_split(base64_encode($textPart)) . "\r\n"
                . "--{$boundary}\r\n"
                . "Content-Type: text/html; charset=UTF-8\r\n"
                . "Content-Transfer-Encoding: base64\r\n\r\n"
                . chunk_split(base64_encode($htmlPart)) . "\r\n"
                . "--{$boundary}--\r\n";
        }

        $rawMessage = implode("\r\n", $headers) . "\r\n\r\n" . $messageBody;
        // Dot-stuffing per RFC 5321
        $rawMessage = preg_replace('/^\./m', '..', $rawMessage) ?? $rawMessage;

        $sock = self::openSmtpSession($status);
        try {
            self::smtpCommand($sock, "MAIL FROM:<{$status['from']}>", [250]);
            foreach ($allRcpts as $rcpt) {
                self::smtpCommand($sock, "RCPT TO:<{$rcpt}>", [250, 251]);
            }
            self::smtpCommand($sock, 'DATA', [354]);
            fwrite($sock, $rawMessage . "\r\n.\r\n");
            self::readSmtpResponse($sock, [250]);
            self::smtpCommand($sock, 'QUIT', [221]);
        } finally {
            @fclose($sock);
        }

        return [
            'sent' => true,
            'driver' => 'smtp',
            'messageType' => $normalizedType,
            'message' => "Email ({$normalizedType}) sent via {$status['host']}:{$status['port']} to {$recipientsStr}",
        ];
    }

    /**
     * @return resource
     */
    private static function openSmtpSession(array $status)
    {
        $host = (string) $status['host'];
        $port = (int) $status['port'];
        $transport = $status['secure'] ? "ssl://{$host}:{$port}" : "tcp://{$host}:{$port}";

        // Verify the mail server certificate. SMTP_TLS_VERIFY=false is an
        // explicit opt-out for a local/self-signed relay only.
        $verifyTls = Env::bool('SMTP_TLS_VERIFY', true);
        $context = stream_context_create([
            'ssl' => [
                'verify_peer' => $verifyTls,
                'verify_peer_name' => $verifyTls,
                'allow_self_signed' => !$verifyTls,
                'peer_name' => $host,
            ],
        ]);

        $sock = @stream_socket_client($transport, $errno, $errstr, 10, STREAM_CLIENT_CONNECT, $context);
        if (!is_resource($sock)) {
            throw new RuntimeException("SMTP connection failed: {$errstr} ({$errno})");
        }
        stream_set_timeout($sock, 15);

        self::readSmtpResponse($sock, [220]);
        $ehlo = self::smtpCommand($sock, 'EHLO saiccampus.local', [250]);

        if (!$status['secure'] && stripos($ehlo, 'STARTTLS') !== false) {
            self::smtpCommand($sock, 'STARTTLS', [220]);
            $cryptoOk = @stream_socket_enable_crypto($sock, true, STREAM_CRYPTO_METHOD_TLS_CLIENT);
            if ($cryptoOk !== true) {
                throw new RuntimeException('SMTP STARTTLS negotiation failed');
            }
            self::smtpCommand($sock, 'EHLO saiccampus.local', [250]);
        }

        if ($status['hasAuth']) {
            $db = self::loadDbOverrides();
            $user = trim($db['smtp_user'] ?? Env::str('SMTP_USER', ''));
            $pass = self::smtpPassword($db);
            self::smtpCommand($sock, 'AUTH LOGIN', [334]);
            self::smtpCommand($sock, base64_encode($user), [334]);
            self::smtpCommand($sock, base64_encode($pass), [235]);
        }

        return $sock;
    }

    /**
     * @param resource $sock
     * @param array<int,int> $expectedCodes
     */
    private static function smtpCommand($sock, string $cmd, array $expectedCodes): string
    {
        fwrite($sock, $cmd . "\r\n");
        return self::readSmtpResponse($sock, $expectedCodes);
    }

    /**
     * @param resource $sock
     * @param array<int,int> $expectedCodes
     */
    private static function readSmtpResponse($sock, array $expectedCodes): string
    {
        $response = '';
        $code = 0;
        while (($line = fgets($sock, 515)) !== false) {
            $response .= $line;
            if (preg_match('/^(\d{3})([ -])/', $line, $m)) {
                $code = (int) $m[1];
                if ($m[2] === ' ') {
                    break;
                }
            } else {
                break;
            }
        }
        if (!in_array($code, $expectedCodes, true)) {
            throw new RuntimeException("Unexpected SMTP response ({$code}): " . trim($response));
        }
        return $response;
    }
}
