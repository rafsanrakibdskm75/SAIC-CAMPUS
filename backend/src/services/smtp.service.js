import nodemailer from 'nodemailer';
import { env } from '../config/env.js';

let transporter = null;

function escapeHtml(text) {
  return String(text)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function renderHtml(subject, body) {
  const safeSubject = escapeHtml(subject);
  const safeBody = escapeHtml(body).replace(/\r?\n/g, '<br />');
  return `<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8" /><title>${safeSubject}</title></head>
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
        <h2 style="margin:0 0 14px;font-size:18px;color:#0f172a;">${safeSubject}</h2>
        <div style="font-size:14px;line-height:1.65;color:#334155;">${safeBody}</div>
      </td>
    </tr>
    <tr>
      <td style="padding:16px 28px;background:#f8fafc;border-top:1px solid #e2e8f0;font-size:12px;color:#64748b;">
        Automated institutional email from SAIC CAMPUS. Please do not reply directly.
      </td>
    </tr>
  </table>
</body>
</html>`;
}

export function getSmtpStatus() {
  const driver = env.SMTP_DRIVER;
  const host = env.SMTP_HOST || null;
  const port = env.SMTP_PORT;
  const secure = env.SMTP_SECURE === 'true' || port === 465;
  const hasAuth = Boolean(env.SMTP_USER && env.SMTP_PASS);
  const configured =
    driver === 'smtp' ? Boolean(host) : driver === 'console' && env.NODE_ENV !== 'production';

  return {
    driver,
    configured,
    host,
    port,
    secure,
    from: env.SMTP_FROM,
    fromName: env.SMTP_FROM_NAME,
    hasAuth,
  };
}

function getTransporter() {
  const status = getSmtpStatus();
  if (status.driver !== 'smtp' || !status.host) return null;
  if (!transporter) {
    transporter = nodemailer.createTransport({
      pool: true,
      maxConnections: 5,
      maxMessages: 100,
      host: status.host,
      port: status.port,
      secure: status.secure,
      connectionTimeout: 10_000,
      greetingTimeout: 10_000,
      socketTimeout: 15_000,
      ...(status.hasAuth
        ? { auth: { user: env.SMTP_USER, pass: env.SMTP_PASS } }
        : {}),
    });
  }
  return transporter;
}

export async function verifySmtpConnection() {
  const status = getSmtpStatus();
  if (status.driver === 'disabled') {
    return { ok: false, message: 'SMTP email driver is disabled.' };
  }
  if (status.driver === 'console') {
    return { ok: status.configured, message: 'Console mode active (emails logged in development).' };
  }
  const t = getTransporter();
  if (!t) {
    return { ok: false, message: 'SMTP_HOST is not configured in .env.' };
  }
  try {
    await t.verify();
    return { ok: true, message: `Connected to ${status.host}:${status.port}` };
  } catch (err) {
    return { ok: false, message: err instanceof Error ? err.message : 'SMTP verification failed' };
  }
}

function stripDangerousHtml(html) {
  return String(html || '')
    .replace(/<\s*script\b[^>]*>[\s\S]*?<\s*\/\s*script\s*>/gi, '')
    .replace(/\son[a-z]+\s*=\s*(['"]).*?\1/gi, '')
    .replace(/javascript\s*:/gi, '');
}

function htmlToPlainText(html) {
  return String(html || '')
    .replace(/<br\s*\/?>/gi, '\n')
    .replace(/<\/p>/gi, '\n\n')
    .replace(/<[^>]+>/g, '')
    .trim();
}

export async function sendEmail({
  to,
  cc,
  bcc,
  replyTo,
  fromName,
  subject,
  body,
  messageType = 'template',
}) {
  const status = getSmtpStatus();
  if (!status.configured) {
    return { sent: false, driver: status.driver, message: 'Email delivery is not configured.' };
  }

  const normalizedType =
    messageType === 'html' || messageType === 'text' ? messageType : 'template';
  const senderName = (fromName || status.fromName || 'SAIC CAMPUS').trim();
  const recipients = Array.isArray(to) ? to.join(', ') : String(to || '').trim();

  if (status.driver === 'console') {
    console.log(
      `[SMTP:CONSOLE] Type=${normalizedType} | From="${senderName}" | To=${recipients} | Subject=${subject}`,
    );
    return {
      sent: true,
      driver: 'console',
      messageType: normalizedType,
      message: `Logged (${normalizedType}) email in console mode for ${recipients}`,
    };
  }

  const t = getTransporter();
  const mailOptions = {
    from: `"${senderName}" <${status.from}>`,
    to: recipients,
    subject,
    ...(cc ? { cc } : {}),
    ...(bcc ? { bcc } : {}),
    ...(replyTo ? { replyTo } : {}),
  };

  if (normalizedType === 'text') {
    mailOptions.text = String(body || '');
  } else if (normalizedType === 'html') {
    const safeHtml = stripDangerousHtml(body);
    mailOptions.html = safeHtml;
    mailOptions.text = htmlToPlainText(safeHtml);
  } else {
    mailOptions.text = String(body || '');
    mailOptions.html = renderHtml(subject, body);
  }

  await t.sendMail(mailOptions);
  return {
    sent: true,
    driver: 'smtp',
    messageType: normalizedType,
    message: `Email (${normalizedType}) sent via ${status.host}:${status.port} to ${recipients}`,
  };
}

export function closeSmtpPool() {
  if (transporter) {
    transporter.close();
    transporter = null;
  }
}
