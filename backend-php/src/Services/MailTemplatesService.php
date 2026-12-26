<?php
declare(strict_types=1);

namespace SaicCampus\Services;

use Throwable;

final class MailTemplatesService
{
    private static function esc(mixed $text): string
    {
        return htmlspecialchars((string) ($text ?? ''), ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
    }

    /** @param array<int, mixed> $details */
    private static function wrapCard(
        string $title,
        string $intro,
        string $codeBlock = '',
        array $details = [],
        string $footerNote = '',
        string $eyebrow = 'Saic Institute of Management & Technology (SIMT)'
    ): string {
        $detailRows = '';
        if (!empty($details)) {
            $rows = '';
            foreach ($details as [$label, $value]) {
                $l = self::esc($label);
                $v = self::esc($value);
                $rows .= "<tr><td style=\"padding:5px 0;font-size:13px;color:#64748b;width:42%;\">{$l}</td><td style=\"padding:5px 0;font-size:13px;color:#0f172a;font-weight:600;\">{$v}</td></tr>";
            }
            $detailRows = "<table role=\"presentation\" width=\"100%\" cellspacing=\"0\" cellpadding=\"0\" style=\"margin:18px 0;background:#f8fafc;border:1px solid #e2e8f0;border-radius:10px;padding:12px 16px;\">{$rows}</table>";
        }

        $otpHtml = '';
        if ($codeBlock !== '') {
            $c = self::esc($codeBlock);
            $otpHtml = "<div style=\"margin:22px 0;text-align:center;padding:18px 16px;background:#f3f6ec;border:1.5px dashed #5e7337;border-radius:12px;\">"
                . "<div style=\"font-size:11px;letter-spacing:0.14em;text-transform:uppercase;color:#465728;font-weight:700;margin-bottom:6px;\">Your 6-Digit Verification Code</div>"
                . "<div style=\"font-size:32px;font-weight:800;letter-spacing:0.28em;color:#362e27;font-family:'Courier New',monospace;\">{$c}</div>"
                . "</div>";
        }

        $t = self::esc($title);
        $eb = self::esc($eyebrow);
        $fn = $footerNote !== '' ? '<p style="margin:16px 0 0;font-size:13px;line-height:1.6;color:#64748b;">' . self::esc($footerNote) . '</p>' : '';

        return <<<HTML
<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8" /><title>{$t}</title></head>
<body style="margin:0;padding:24px 12px;background:#f5f1e4;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;color:#362e27;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:580px;margin:0 auto;background:#ffffff;border-radius:16px;border:1px solid rgba(54,46,39,0.12);overflow:hidden;">
    <tr>
      <td style="background:#362e27;padding:22px 28px;color:#ffffff;">
        <div style="font-size:11px;letter-spacing:0.12em;text-transform:uppercase;color:#fec868;font-weight:700;">{$eb}</div>
        <div style="font-size:20px;font-weight:800;margin-top:4px;letter-spacing:0.03em;">SAIC CAMPUS</div>
      </td>
    </tr>
    <tr>
      <td style="padding:28px;">
        <h2 style="margin:0 0 12px;font-size:19px;color:#0f172a;">{$t}</h2>
        <div style="font-size:14.5px;line-height:1.65;color:#334155;">{$intro}</div>
        {$otpHtml}
        {$detailRows}
        {$fn}
      </td>
    </tr>
    <tr>
      <td style="padding:16px 28px;background:#f8fafc;border-top:1px solid #e2e8f0;font-size:12px;color:#64748b;">
        Saic Institute of Management &amp; Technology (SIMT) &middot; Mirpur-14, Dhaka.<br/>
        This is an automated security and campus notification. Do not share verification codes with anyone.
      </td>
    </tr>
  </table>
</body>
</html>
HTML;
    }

    /** @param array<string, mixed> $opts */
    private static function safeSend(array $opts): void
    {
        try {
            SmtpService::sendEmail($opts);
        } catch (Throwable) {
            // Never break API flows on background email failures
        }
    }

    public static function sendWelcomeEmail(
        string $to,
        string $fullName,
        string $roleLabel,
        ?string $uniqueId = null,
        bool $autoVerified = false,
        ?string $verificationCode = null
    ): void {
        $roleLower = strtolower($roleLabel);
        $subject = $autoVerified
            ? "Welcome to SAIC CAMPUS, {$fullName}"
            : "SAIC CAMPUS: Your {$roleLower} registration is received";
        $nameEsc = self::esc($fullName);
        $roleEsc = self::esc($roleLower);

        $intro = $autoVerified
            ? "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">Welcome to <strong>SAIC CAMPUS</strong> at Saic Institute of Management and Technology (SIMT). Your {$roleEsc} account is active and ready to use on both the website and mobile app.</p>"
            : "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">Thanks for registering as a {$roleEsc} at <strong>Saic Institute of Management and Technology (SIMT)</strong>. Our campus admin team will review and confirm your account soon, and we will email you as soon as it is active.</p>";

        $html = self::wrapCard(
            $autoVerified ? 'Welcome to SAIC CAMPUS' : 'Registration Received',
            $intro,
            $verificationCode ?? '',
            [
                ['Account Role', $roleLabel],
                ['Unique ID', $uniqueId ?: 'Assigned'],
                ['Status', $autoVerified ? 'Verified & Active' : 'Pending Admin Confirmation'],
            ],
            $verificationCode
                ? 'Use the 6-digit code above to verify your email address within 30 minutes.'
                : 'If you did not create this account, please contact the SIMT campus office right away.'
        );

        self::safeSend(['to' => $to, 'subject' => $subject, 'body' => $html, 'messageType' => 'html']);
    }

    public static function sendEmailVerificationCode(string $to, string $fullName, string $code): void
    {
        $nameEsc = self::esc($fullName);
        $html = self::wrapCard(
            'Verify your email address',
            "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">Enter the 6-digit code below on SAIC CAMPUS to confirm your email address.</p>",
            $code,
            [['Expires In', '30 minutes']],
            'Never share this code with anyone. If you did not request this email, you can safely ignore it.'
        );
        self::safeSend([
            'to' => $to,
            'subject' => "SAIC CAMPUS: Your email verification code is {$code}",
            'body' => $html,
            'messageType' => 'html',
        ]);
    }

    public static function sendPasswordResetCode(string $to, string $fullName, string $code, string $ipAddress = ''): void
    {
        $nameEsc = self::esc($fullName);
        $details = [['Expires In', '15 minutes']];
        if ($ipAddress !== '') {
            $details[] = ['Request IP', $ipAddress];
        }
        $html = self::wrapCard(
            'Reset your password',
            "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">We received a request to reset your SAIC CAMPUS password. Use the 6-digit code below to set a new password.</p>",
            $code,
            $details,
            'If you did not ask to reset your password, ignore this email and your current password will stay the same.'
        );
        self::safeSend([
            'to' => $to,
            'subject' => "SAIC CAMPUS: Password reset code ({$code})",
            'body' => $html,
            'messageType' => 'html',
        ]);
    }

    public static function sendPasswordChangedAlert(string $to, string $fullName, string $ipAddress = ''): void
    {
        $nameEsc = self::esc($fullName);
        $details = [['Time (UTC)', gmdate('Y-m-d H:i:s')]];
        if ($ipAddress !== '') {
            $details[] = ['IP Address', $ipAddress];
        }
        $html = self::wrapCard(
            'Your password was changed',
            "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">Your SAIC CAMPUS password was just updated, and all previous sessions have been signed out for your protection.</p>",
            '',
            $details,
            'If you did not make this change, reset your password immediately and contact SIMT campus administration.'
        );
        self::safeSend([
            'to' => $to,
            'subject' => 'SAIC CAMPUS Security Alert: Your password was changed',
            'body' => $html,
            'messageType' => 'html',
        ]);
    }

    public static function sendAccountLockoutAlert(string $to, string $fullName, string $ipAddress = ''): void
    {
        $nameEsc = self::esc($fullName);
        $details = [
            ['Lock Duration', '15 minutes'],
            ['Time (UTC)', gmdate('Y-m-d H:i:s')],
        ];
        if ($ipAddress !== '') {
            $details[] = ['Source IP', $ipAddress];
        }
        $html = self::wrapCard(
            'Account temporarily locked after failed logins',
            "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">We blocked sign-in attempts to your SAIC CAMPUS account for 15 minutes after 5 incorrect password tries in a row.</p>",
            '',
            $details,
            'If this was not you, we recommend resetting your password right away once the cooldown ends.'
        );
        self::safeSend([
            'to' => $to,
            'subject' => 'SAIC CAMPUS Security Alert: Temporary account lockout',
            'body' => $html,
            'messageType' => 'html',
        ]);
    }

    public static function sendSessionsRevokedAlert(string $to, string $fullName): void
    {
        $nameEsc = self::esc($fullName);
        $html = self::wrapCard(
            'Signed out of all devices',
            "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">All active web and mobile sessions for your SAIC CAMPUS account were signed out.</p>",
            '',
            [['Time (UTC)', gmdate('Y-m-d H:i:s')]],
            'If you did not trigger this, change your password right away.'
        );
        self::safeSend([
            'to' => $to,
            'subject' => 'SAIC CAMPUS Security: All active sessions signed out',
            'body' => $html,
            'messageType' => 'html',
        ]);
    }

    public static function sendAccountDecisionEmail(
        string $to,
        string $fullName,
        string $roleLabel,
        ?string $uniqueId,
        bool $approved,
        string $notes = ''
    ): void {
        $roleLower = strtolower($roleLabel);
        $subject = $approved
            ? "SAIC CAMPUS: Your {$roleLower} account is confirmed"
            : "SAIC CAMPUS: Update on your {$roleLower} registration";
        $nameEsc = self::esc($fullName);
        $roleEsc = self::esc($roleLower);
        $notesHtml = $notes !== '' ? ' Reason: <strong>' . self::esc($notes) . '</strong>' : ' Please check your details and resubmit, or contact the campus office.';

        $intro = $approved
            ? "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">Good news! A campus administrator has confirmed your {$roleEsc} account at Saic Institute of Management and Technology (SIMT). You can sign in now on the website or mobile app.</p>"
            : "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">Your {$roleEsc} verification could not be approved at this time.{$notesHtml}</p>";

        $html = self::wrapCard(
            $approved ? "{$roleLabel} Account Confirmed" : "{$roleLabel} Registration Update",
            $intro,
            '',
            [
                ['Role', $roleLabel],
                ['Unique ID', $uniqueId ?: 'Assigned'],
                ['Status', $approved ? 'Verified & Active' : 'Rejected'],
            ]
        );
        self::safeSend(['to' => $to, 'subject' => $subject, 'body' => $html, 'messageType' => 'html']);
    }

    /** @param string|array<int, string> $to */
    public static function sendAdminPendingTeacherEmail(
        string|array $to,
        string $teacherName,
        string $teacherEmail,
        string $employeeCode,
        string $designation
    ): void {
        $html = self::wrapCard(
            'New teacher waiting for confirmation',
            '<p style="margin:0;">A new teacher just registered on SAIC CAMPUS and needs admin confirmation before accessing teacher tools.</p>',
            '',
            [
                ['Teacher Name', $teacherName],
                ['Unique Teacher ID', $employeeCode],
                ['Designation', $designation],
                ['Email', $teacherEmail],
            ],
            'Sign in to the Admin Portal and open the Teachers tab to confirm or reject this account.'
        );
        self::safeSend([
            'to' => $to,
            'subject' => "SAIC CAMPUS Admin Action: Confirm teacher {$teacherName} ({$employeeCode})",
            'body' => $html,
            'messageType' => 'html',
        ]);
    }

    public static function sendExamResultsPublishedEmail(
        string $to,
        string $fullName,
        string $examTitle,
        string $subjectCode,
        string $subjectName
    ): void {
        $nameEsc = self::esc($fullName);
        $examEsc = self::esc($examTitle);
        $html = self::wrapCard(
            'New exam results published',
            "<p style=\"margin:0 0 10px;\">Hi {$nameEsc},</p><p style=\"margin:0;\">Your results for <strong>{$examEsc}</strong> are now published on SAIC CAMPUS. Sign in to view your marks, grade, and GPA.</p>",
            '',
            [
                ['Exam', $examTitle],
                ['Subject', "{$subjectCode} - {$subjectName}"],
            ]
        );
        self::safeSend([
            'to' => $to,
            'subject' => "SAIC CAMPUS: Results published for {$examTitle}",
            'body' => $html,
            'messageType' => 'html',
        ]);
    }

    /** @param string|array<int, string> $to */
    public static function sendUrgentNoticeEmail(string|array $to, string $title, string $priority, string $body): void
    {
        $bodyEsc = self::esc($body);
        $html = self::wrapCard(
            "[{$priority}] {$title}",
            "<p style=\"margin:0;white-space:pre-line;\">{$bodyEsc}</p>",
            '',
            [['Priority', $priority]],
            'Sign in to SAIC CAMPUS to view attachments and full notice details.'
        );
        // Privacy protection: broadcast notices use BCC so recipients never
        // see other students' or teachers' personal email addresses.
        $recipients = is_array($to) ? $to : [$to];
        $opts = [
            'subject' => "SAIC CAMPUS Notice ({$priority}): {$title}",
            'body' => $html,
            'messageType' => 'html',
        ];
        if (count($recipients) > 1) {
            $opts['to'] = [];
            $opts['bcc'] = implode(',', $recipients);
        } else {
            $opts['to'] = $recipients;
        }
        self::safeSend($opts);
    }
}
