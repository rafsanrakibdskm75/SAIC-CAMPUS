import { sendEmail } from './smtp.service.js';

function esc(text) {
  return String(text ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function wrapCard({ title, eyebrow = 'Saic Institute of Management & Technology (SIMT)', intro, codeBlock = '', details = [], footerNote = '' }) {
  const detailRows = details.length
    ? `<table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="margin:18px 0;background:#f8fafc;border:1px solid #e2e8f0;border-radius:10px;padding:12px 16px;">
        ${details
          .map(
            ([label, value]) =>
              `<tr><td style="padding:5px 0;font-size:13px;color:#64748b;width:42%;">${esc(label)}</td><td style="padding:5px 0;font-size:13px;color:#0f172a;font-weight:600;">${esc(value)}</td></tr>`,
          )
          .join('')}
       </table>`
    : '';

  const otpHtml = codeBlock
    ? `<div style="margin:22px 0;text-align:center;padding:18px 16px;background:#f3f6ec;border:1.5px dashed #5e7337;border-radius:12px;">
        <div style="font-size:11px;letter-spacing:0.14em;text-transform:uppercase;color:#465728;font-weight:700;margin-bottom:6px;">Your 6-Digit Verification Code</div>
        <div style="font-size:32px;font-weight:800;letter-spacing:0.28em;color:#362e27;font-family:'Courier New',monospace;">${esc(codeBlock)}</div>
       </div>`
    : '';

  return `<!DOCTYPE html>
<html lang="en">
<head><meta charset="utf-8" /><title>${esc(title)}</title></head>
<body style="margin:0;padding:24px 12px;background:#f5f1e4;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,sans-serif;color:#362e27;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:580px;margin:0 auto;background:#ffffff;border-radius:16px;border:1px solid rgba(54,46,39,0.12);overflow:hidden;">
    <tr>
      <td style="background:#362e27;padding:22px 28px;color:#ffffff;">
        <div style="font-size:11px;letter-spacing:0.12em;text-transform:uppercase;color:#fec868;font-weight:700;">${esc(eyebrow)}</div>
        <div style="font-size:20px;font-weight:800;margin-top:4px;letter-spacing:0.03em;">SAIC CAMPUS</div>
      </td>
    </tr>
    <tr>
      <td style="padding:28px;">
        <h2 style="margin:0 0 12px;font-size:19px;color:#0f172a;">${esc(title)}</h2>
        <div style="font-size:14.5px;line-height:1.65;color:#334155;">${intro}</div>
        ${otpHtml}
        ${detailRows}
        ${footerNote ? `<p style="margin:16px 0 0;font-size:13px;line-height:1.6;color:#64748b;">${esc(footerNote)}</p>` : ''}
      </td>
    </tr>
    <tr>
      <td style="padding:16px 28px;background:#f8fafc;border-top:1px solid #e2e8f0;font-size:12px;color:#64748b;">
        Saic Institute of Management &amp; Technology (SIMT) · Mirpur-14, Dhaka.<br/>
        This is an automated security and campus notification. Do not share verification codes with anyone.
      </td>
    </tr>
  </table>
</body>
</html>`;
}

export async function sendWelcomeEmail({ to, fullName, roleLabel, uniqueId, autoVerified = false, verificationCode = null }) {
  const subject = autoVerified
    ? `Welcome to SAIC CAMPUS, ${fullName}`
    : `SAIC CAMPUS: Your ${roleLabel.toLowerCase()} registration is received`;
  const intro = autoVerified
    ? `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
       <p style="margin:0;">Welcome to <strong>SAIC CAMPUS</strong> at Saic Institute of Management and Technology (SIMT). Your ${esc(roleLabel.toLowerCase())} account is active and ready to use on both the website and mobile app.</p>`
    : `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
       <p style="margin:0;">Thanks for registering as a ${esc(roleLabel.toLowerCase())} at <strong>Saic Institute of Management and Technology (SIMT)</strong>. Our campus admin team will review and confirm your account soon, and we will email you as soon as it is active.</p>`;

  const html = wrapCard({
    title: autoVerified ? 'Welcome to SAIC CAMPUS' : 'Registration Received',
    intro,
    codeBlock: verificationCode || '',
    details: [
      ['Account Role', roleLabel],
      ['Unique ID', uniqueId || 'Assigned'],
      ['Status', autoVerified ? 'Verified & Active' : 'Pending Admin Confirmation'],
    ],
    footerNote: verificationCode
      ? 'Use the 6-digit code above to verify your email address within 30 minutes.'
      : 'If you did not create this account, please contact the SIMT campus office right away.',
  });

  return sendEmail({ to, subject, body: html, messageType: 'html' });
}

export async function sendEmailVerificationCode({ to, fullName, code }) {
  const html = wrapCard({
    title: 'Verify your email address',
    intro: `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
            <p style="margin:0;">Enter the 6-digit code below on SAIC CAMPUS to confirm your email address.</p>`,
    codeBlock: code,
    details: [['Expires In', '30 minutes']],
    footerNote: 'Never share this code with anyone. If you did not request this email, you can safely ignore it.',
  });
  return sendEmail({
    to,
    subject: `SAIC CAMPUS: Your email verification code is ${code}`,
    body: html,
    messageType: 'html',
  });
}

export async function sendPasswordResetCode({ to, fullName, code, ipAddress = '' }) {
  const html = wrapCard({
    title: 'Reset your password',
    intro: `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
            <p style="margin:0;">We received a request to reset your SAIC CAMPUS password. Use the 6-digit code below to set a new password.</p>`,
    codeBlock: code,
    details: [
      ['Expires In', '15 minutes'],
      ...(ipAddress ? [['Request IP', ipAddress]] : []),
    ],
    footerNote: 'If you did not ask to reset your password, ignore this email and your current password will stay the same.',
  });
  return sendEmail({
    to,
    subject: `SAIC CAMPUS: Password reset code (${code})`,
    body: html,
    messageType: 'html',
  });
}

export async function sendPasswordChangedAlert({ to, fullName, ipAddress = '' }) {
  const html = wrapCard({
    title: 'Your password was changed',
    intro: `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
            <p style="margin:0;">Your SAIC CAMPUS password was just updated, and all previous sessions have been signed out for your protection.</p>`,
    details: [
      ['Time (UTC)', new Date().toISOString().replace('T', ' ').slice(0, 19)],
      ...(ipAddress ? [['IP Address', ipAddress]] : []),
    ],
    footerNote: 'If you did not make this change, reset your password immediately and contact SIMT campus administration.',
  });
  return sendEmail({
    to,
    subject: 'SAIC CAMPUS Security Alert: Your password was changed',
    body: html,
    messageType: 'html',
  });
}

export async function sendAccountLockoutAlert({ to, fullName, ipAddress = '' }) {
  const html = wrapCard({
    title: 'Account temporarily locked after failed logins',
    intro: `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
            <p style="margin:0;">We blocked sign-in attempts to your SAIC CAMPUS account for 15 minutes after 5 incorrect password tries in a row.</p>`,
    details: [
      ['Lock Duration', '15 minutes'],
      ['Time (UTC)', new Date().toISOString().replace('T', ' ').slice(0, 19)],
      ...(ipAddress ? [['Source IP', ipAddress]] : []),
    ],
    footerNote: 'If this was not you, we recommend resetting your password right away once the cooldown ends.',
  });
  return sendEmail({
    to,
    subject: 'SAIC CAMPUS Security Alert: Temporary account lockout',
    body: html,
    messageType: 'html',
  });
}

export async function sendSessionsRevokedAlert({ to, fullName }) {
  const html = wrapCard({
    title: 'Signed out of all devices',
    intro: `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
            <p style="margin:0;">All active web and mobile sessions for your SAIC CAMPUS account were signed out.</p>`,
    details: [['Time (UTC)', new Date().toISOString().replace('T', ' ').slice(0, 19)]],
    footerNote: 'If you did not trigger this, change your password right away.',
  });
  return sendEmail({
    to,
    subject: 'SAIC CAMPUS Security: All active sessions signed out',
    body: html,
    messageType: 'html',
  });
}

export async function sendAccountDecisionEmail({ to, fullName, roleLabel, uniqueId, approved, notes = '' }) {
  const subject = approved
    ? `SAIC CAMPUS: Your ${roleLabel.toLowerCase()} account is confirmed`
    : `SAIC CAMPUS: Update on your ${roleLabel.toLowerCase()} registration`;

  const intro = approved
    ? `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
       <p style="margin:0;">Good news! A campus administrator has confirmed your ${esc(roleLabel.toLowerCase())} account at Saic Institute of Management and Technology (SIMT). You can sign in now on the website or mobile app.</p>`
    : `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
       <p style="margin:0;">Your ${esc(roleLabel.toLowerCase())} verification could not be approved at this time.${notes ? ` Reason: <strong>${esc(notes)}</strong>` : ' Please check your details and resubmit, or contact the campus office.'}</p>`;

  const html = wrapCard({
    title: approved ? `${roleLabel} Account Confirmed` : `${roleLabel} Registration Update`,
    intro,
    details: [
      ['Role', roleLabel],
      ['Unique ID', uniqueId || 'Assigned'],
      ['Status', approved ? 'Verified & Active' : 'Rejected'],
    ],
  });

  return sendEmail({ to, subject, body: html, messageType: 'html' });
}

export async function sendAdminPendingTeacherEmail({ to, teacherName, teacherEmail, employeeCode, designation }) {
  const html = wrapCard({
    title: 'New teacher waiting for confirmation',
    intro: `<p style="margin:0;">A new teacher just registered on SAIC CAMPUS and needs admin confirmation before accessing teacher tools.</p>`,
    details: [
      ['Teacher Name', teacherName],
      ['Unique Teacher ID', employeeCode],
      ['Designation', designation],
      ['Email', teacherEmail],
    ],
    footerNote: 'Sign in to the Admin Portal and open the Teachers tab to confirm or reject this account.',
  });
  return sendEmail({
    to,
    subject: `SAIC CAMPUS Admin Action: Confirm teacher ${teacherName} (${employeeCode})`,
    body: html,
    messageType: 'html',
  });
}

export async function sendExamResultsPublishedEmail({ to, fullName, examTitle, subjectCode, subjectName }) {
  const html = wrapCard({
    title: 'New exam results published',
    intro: `<p style="margin:0 0 10px;">Hi ${esc(fullName)},</p>
            <p style="margin:0;">Your results for <strong>${esc(examTitle)}</strong> are now published on SAIC CAMPUS. Sign in to view your marks, grade, and GPA.</p>`,
    details: [
      ['Exam', examTitle],
      ['Subject', `${subjectCode} - ${subjectName}`],
    ],
  });
  return sendEmail({
    to,
    subject: `SAIC CAMPUS: Results published for ${examTitle}`,
    body: html,
    messageType: 'html',
  });
}

export async function sendUrgentNoticeEmail({ to, title, priority, body }) {
  const html = wrapCard({
    title: `[${priority}] ${title}`,
    intro: `<p style="margin:0;white-space:pre-line;">${esc(body)}</p>`,
    details: [['Priority', priority]],
    footerNote: 'Sign in to SAIC CAMPUS to view attachments and full notice details.',
  });
  return sendEmail({
    to,
    subject: `SAIC CAMPUS Notice (${priority}): ${title}`,
    body: html,
    messageType: 'html',
  });
}
