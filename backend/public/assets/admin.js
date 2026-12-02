const token = localStorage.getItem('saic_access_token');
if (!token) {
  window.location.href = '/login';
}

const content = document.getElementById('content');
const titleEl = document.getElementById('page-title');
const userPill = document.getElementById('admin-user-pill');

async function api(path, options = {}) {
  const res = await fetch(`/api/v1/${path}`, {
    ...options,
    headers: {
      ...(options.body instanceof FormData ? {} : { 'Content-Type': 'application/json' }),
      Authorization: `Bearer ${localStorage.getItem('saic_access_token') || ''}`,
      ...(options.headers || {}),
    },
  });
  const json = await res.json().catch(() => ({}));
  if (res.status === 401) {
    localStorage.clear();
    window.location.href = '/login';
    throw new Error('Session expired');
  }
  if (!res.ok || !json.success) {
    throw new Error(json?.error?.message || `Request failed (${res.status})`);
  }
  return json.data;
}

function esc(v) {
  return String(v ?? '').replace(/[&<>"']/g, (m) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[m]));
}

const views = {
  async dashboard() {
    titleEl.textContent = 'Dashboard Overview';
    const [dash, health] = await Promise.all([api('admin/dashboard'), api('health')]);
    const k = dash.kpis;
    content.innerHTML = `
      <div class="grid-4" style="margin-bottom:20px;">
        <div class="card"><p class="stat-lbl">Total Students</p><p class="stat-val">${k.students}</p></div>
        <div class="card"><p class="stat-lbl">Pending Verifications</p><p class="stat-val">${k.pendingVerifications}</p></div>
        <div class="card"><p class="stat-lbl">Active Teachers</p><p class="stat-val">${k.teachers}</p></div>
        <div class="card"><p class="stat-lbl">Published Notices</p><p class="stat-val">${k.publishedNotices}</p></div>
      </div>
      <div class="card" style="margin-bottom:20px;">
        <h3>System Health (MySQL &amp; SMTP)</h3>
        <p style="margin-top:6px;">
          <span class="badge ${health.database.ok ? 'badge-ok' : 'badge-err'}">MySQL: ${health.database.ok ? 'Connected' : 'Error'}</span>
          <span class="badge ${health.smtp.configured ? 'badge-ok' : 'badge-warn'}">SMTP: ${esc(health.smtp.driver)}</span>
          <span class="badge">UTC: ${esc(health.timestampUtc)}</span>
        </p>
      </div>
      <div class="grid-2">
        <div class="card">
          <h3>Recent Audit Logs</h3>
          <table><thead><tr><th>Action</th><th>Entity</th><th>Actor</th></tr></thead><tbody>
            ${dash.recentAudit.map((a) => `<tr><td>${esc(a.action)}</td><td>${esc(a.entity_type)}</td><td>${esc(a.actor_name || 'System')}</td></tr>`).join('') || '<tr><td colspan="3">No audit events yet</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <h3>Recent Notices</h3>
          <table><thead><tr><th>Title</th><th>Priority</th><th>Status</th></tr></thead><tbody>
            ${dash.recentNotices.map((n) => `<tr><td>${esc(n.title)}</td><td>${esc(n.priority)}</td><td><span class="badge">${esc(n.status)}</span></td></tr>`).join('') || '<tr><td colspan="3">No notices yet</td></tr>'}
          </tbody></table>
        </div>
      </div>`;
  },

  async verifications() {
    titleEl.textContent = 'Student ID Verifications';
    const data = await api('admin/verifications');
    content.innerHTML = `
      <div class="card">
        <table>
          <thead><tr><th>Student</th><th>ID Number</th><th>Cohort</th><th>Status</th><th>College ID</th><th>Actions</th></tr></thead>
          <tbody>
            ${data.items.map((v) => `
              <tr>
                <td><strong>${esc(v.full_name)}</strong><br/><small>${esc(v.email)}</small></td>
                <td>${esc(v.submitted_student_id)}</td>
                <td>${esc(v.department_code)} · ${esc(v.batch_code)} · ${esc(v.section_code)}</td>
                <td><span class="badge">${esc(v.status)}</span></td>
                <td><a href="${esc(v.collegeIdDownloadUrl)}" target="_blank" class="btn btn-sm btn-outline">View ID</a></td>
                <td>
                  <button class="btn btn-sm btn-primary" onclick="decideVerif('${v.id}','approve')">Approve</button>
                  <button class="btn btn-sm btn-danger" onclick="decideVerif('${v.id}','reject')">Reject</button>
                </td>
              </tr>`).join('') || '<tr><td colspan="6">No verification requests</td></tr>'}
          </tbody>
        </table>
      </div>`;
  },

  async students() {
    titleEl.textContent = 'Students Directory';
    const data = await api('admin/students?limit=100');
    content.innerHTML = `
      <div class="card">
        <table>
          <thead><tr><th>Name</th><th>Email</th><th>Student ID</th><th>Department</th><th>Batch/Sec</th><th>Status</th></tr></thead>
          <tbody>
            ${data.items.map((s) => `
              <tr>
                <td>${esc(s.full_name)}</td><td>${esc(s.email)}</td><td>${esc(s.student_id_number)}</td>
                <td>${esc(s.department_code)}</td><td>${esc(s.batch_code)} / ${esc(s.section_code)}</td>
                <td><span class="badge">${esc(s.account_status)}</span></td>
              </tr>`).join('') || '<tr><td colspan="6">No students registered yet</td></tr>'}
          </tbody>
        </table>
      </div>`;
  },

  async teachers() {
    titleEl.textContent = 'Faculty & Teachers';
    const [data, acad] = await Promise.all([api('admin/teachers'), api('admin/academics/overview')]);
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Provision New Teacher</h3>
        <form id="teacher-form">
          <div class="form-row">
            <input name="fullName" placeholder="Full Name" required />
            <input name="email" type="email" placeholder="Email" required />
            <input name="password" type="password" placeholder="Initial Password (min 8)" required />
            <input name="designation" placeholder="Designation (e.g. Lecturer)" value="Lecturer" />
            <select name="departmentId" required>
              ${acad.departments.map((d) => `<option value="${d.id}">${esc(d.code)} — ${esc(d.name)}</option>`).join('')}
            </select>
          </div>
          <button type="submit" class="btn btn-primary btn-sm">Create Teacher &amp; Send Welcome Email</button>
          <span id="teacher-msg" style="margin-left:10px;font-size:12px;"></span>
        </form>
      </div>
      <div class="card">
        <table>
          <thead><tr><th>Name</th><th>Email</th><th>Department</th><th>Designation</th><th>Status</th></tr></thead>
          <tbody>
            ${data.items.map((t) => `<tr><td>${esc(t.full_name)}</td><td>${esc(t.email)}</td><td>${esc(t.department_code)}</td><td>${esc(t.designation)}</td><td><span class="badge badge-ok">${esc(t.account_status)}</span></td></tr>`).join('') || '<tr><td colspan="5">No teachers yet</td></tr>'}
          </tbody>
        </table>
      </div>`;
    document.getElementById('teacher-form').onsubmit = async (e) => {
      e.preventDefault();
      const body = Object.fromEntries(new FormData(e.target).entries());
      await api('admin/teachers', { method: 'POST', body: JSON.stringify(body) });
      loadTab('teachers');
    };
  },

  async academics() {
    titleEl.textContent = 'Academic Structure';
    const a = await api('admin/academics/overview');
    content.innerHTML = `
      <div class="grid-4" style="margin-bottom:18px;">
        <div class="card"><p class="stat-lbl">Programs</p><p class="stat-val">${a.programs.length}</p></div>
        <div class="card"><p class="stat-lbl">Departments</p><p class="stat-val">${a.departments.length}</p></div>
        <div class="card"><p class="stat-lbl">Sessions / Terms</p><p class="stat-val">${a.sessions.length} / ${a.terms.length}</p></div>
        <div class="card"><p class="stat-lbl">Subjects / Offerings</p><p class="stat-val">${a.subjects.length} / ${a.offerings.length}</p></div>
      </div>
      <div class="card">
        <h3>Departments</h3>
        <table><thead><tr><th>Code</th><th>Name</th><th>Active</th></tr></thead><tbody>
          ${a.departments.map((d) => `<tr><td>${esc(d.code)}</td><td>${esc(d.name)}</td><td><span class="badge ${d.is_active ? 'badge-ok' : 'badge-warn'}">${d.is_active ? 'Active' : 'Inactive'}</span></td></tr>`).join('')}
        </tbody></table>
      </div>`;
  },

  async routine() {
    titleEl.textContent = 'Class Routine';
    const data = await api('admin/routine');
    content.innerHTML = `<div class="card"><table><thead><tr><th>Day</th><th>Time</th><th>Subject</th><th>Section</th><th>Room</th><th>Status</th></tr></thead><tbody>
      ${data.items.map((r) => `<tr><td>${esc(r.weekday)}</td><td>${esc(r.start_time)}–${esc(r.end_time)}</td><td>${esc(r.subject_code)} ${esc(r.subject_name)}</td><td>${esc(r.section_code)}</td><td>${esc(r.room_label || '-')}</td><td><span class="badge">${esc(r.status)}</span></td></tr>`).join('') || '<tr><td colspan="6">No routine entries yet</td></tr>'}
    </tbody></table></div>`;
  },

  async notices() {
    titleEl.textContent = 'Institutional Notices';
    const data = await api('admin/notices');
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Publish New Notice</h3>
        <form id="notice-form">
          <div class="form-row">
            <input name="title" placeholder="Notice Title" required />
            <select name="priority"><option>NORMAL</option><option>HIGH</option><option>URGENT</option><option>LOW</option></select>
          </div>
          <textarea name="body" rows="3" placeholder="Notice content..." required style="margin-bottom:10px;"></textarea>
          <button type="submit" class="btn btn-primary btn-sm">Publish Notice</button>
        </form>
      </div>
      <div class="card">
        <table><thead><tr><th>Title</th><th>Priority</th><th>Audience</th><th>Status</th><th>Author</th></tr></thead><tbody>
          ${data.items.map((n) => `<tr><td>${esc(n.title)}</td><td>${esc(n.priority)}</td><td>${esc(n.audience_type)}</td><td><span class="badge">${esc(n.status)}</span></td><td>${esc(n.author_name)}</td></tr>`).join('') || '<tr><td colspan="5">No notices yet</td></tr>'}
        </tbody></table>
      </div>`;
    document.getElementById('notice-form').onsubmit = async (e) => {
      e.preventDefault();
      const body = Object.fromEntries(new FormData(e.target).entries());
      await api('admin/notices', { method: 'POST', body: JSON.stringify(body) });
      loadTab('notices');
    };
  },

  async attendance() {
    titleEl.textContent = 'Attendance Oversight';
    const data = await api('admin/attendance/sessions');
    content.innerHTML = `<div class="card"><table><thead><tr><th>Date</th><th>Subject</th><th>Section</th><th>Teacher</th></tr></thead><tbody>
      ${data.items.map((s) => `<tr><td>${esc(s.session_date)}</td><td>${esc(s.subject_code)} ${esc(s.subject_name)}</td><td>${esc(s.section_code)}</td><td>${esc(s.teacher_name)}</td></tr>`).join('') || '<tr><td colspan="4">No attendance sessions yet</td></tr>'}
    </tbody></table></div>`;
  },

  async assignments() {
    titleEl.textContent = 'Assignments & Study Materials';
    const [asgn, mats] = await Promise.all([api('admin/assignments'), api('admin/materials')]);
    content.innerHTML = `
      <div class="grid-2">
        <div class="card"><h3>Assignments (${asgn.items.length})</h3><table><thead><tr><th>Title</th><th>Subject</th><th>Submissions</th></tr></thead><tbody>
          ${asgn.items.map((a) => `<tr><td>${esc(a.title)}</td><td>${esc(a.subject_code)}</td><td>${a.submission_count}</td></tr>`).join('') || '<tr><td colspan="3">None yet</td></tr>'}
        </tbody></table></div>
        <div class="card"><h3>Study Materials (${mats.items.length})</h3><table><thead><tr><th>Title</th><th>Subject</th><th>File</th></tr></thead><tbody>
          ${mats.items.map((m) => `<tr><td>${esc(m.title)}</td><td>${esc(m.subject_code)}</td><td>${esc(m.file_name)}</td></tr>`).join('') || '<tr><td colspan="3">None yet</td></tr>'}
        </tbody></table></div>
      </div>`;
  },

  async results() {
    titleEl.textContent = 'Exams & Grading Scales';
    const [exams, scales] = await Promise.all([api('admin/exams'), api('admin/grading-scales')]);
    content.innerHTML = `
      <div class="grid-2">
        <div class="card"><h3>Exams (${exams.items.length})</h3><table><thead><tr><th>Title</th><th>Subject</th><th>Status</th></tr></thead><tbody>
          ${exams.items.map((e) => `<tr><td>${esc(e.title)}</td><td>${esc(e.subject_code)}</td><td><span class="badge">${esc(e.status)}</span></td></tr>`).join('') || '<tr><td colspan="3">No exams yet</td></tr>'}
        </tbody></table></div>
        <div class="card"><h3>Grading Scales (${scales.items.length})</h3><table><thead><tr><th>Name</th><th>Active</th></tr></thead><tbody>
          ${scales.items.map((g) => `<tr><td>${esc(g.name)}</td><td><span class="badge badge-ok">${g.is_active ? 'Yes' : 'No'}</span></td></tr>`).join('') || '<tr><td colspan="2">No grading scales yet</td></tr>'}
        </tbody></table></div>
      </div>`;
  },

  async audit() {
    titleEl.textContent = 'Audit Logs';
    const data = await api('admin/audit-logs?limit=100');
    content.innerHTML = `<div class="card"><table><thead><tr><th>Time (UTC)</th><th>Action</th><th>Entity</th><th>Actor</th></tr></thead><tbody>
      ${data.items.map((a) => `<tr><td>${esc(a.created_at)}</td><td>${esc(a.action)}</td><td>${esc(a.entity_type)}</td><td>${esc(a.actor_name || 'System')}</td></tr>`).join('') || '<tr><td colspan="4">No logs yet</td></tr>'}
    </tbody></table></div>`;
  },

  async settings() {
    titleEl.textContent = 'SMTP Custom Mail Sender & Settings';
    const [me, smtp] = await Promise.all([api('auth/me'), api('admin/smtp/status')]);
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>SMTP Connection Status</h3>
        <p style="margin:8px 0;">
          <strong>Driver:</strong> ${esc(smtp.driver.toUpperCase())} &nbsp;|&nbsp;
          <strong>Server:</strong> ${smtp.host ? `${esc(smtp.host)}:${smtp.port}` : 'Not configured'} &nbsp;|&nbsp;
          <strong>Default From:</strong> ${esc(smtp.fromName)} &lt;${esc(smtp.from)}&gt;
        </p>
        <p style="margin-bottom:0;">
          <span class="badge ${smtp.connectionOk ? 'badge-ok' : 'badge-warn'}">${esc(smtp.connectionMessage)}</span>
        </p>
      </div>

      <div class="card" style="margin-bottom:18px;">
        <h3>Custom Mail Sender</h3>
        <p style="margin-bottom:14px;">Send custom institutional emails — choose message type (Branded Template, Custom HTML, or Plain Text) and customize the body.</p>
        <form id="smtp-custom-form" style="display:flex;flex-direction:column;gap:12px;">
          <div class="form-row">
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">To (comma-separated for multiple)</label>
              <input type="text" id="smtp-to" required value="${esc(me.user.email)}" placeholder="student@saiccampus.edu.bd, teacher@saiccampus.edu.bd" />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Message Type</label>
              <select id="smtp-type">
                <option value="template">Branded Template (SAIC HTML + Text)</option>
                <option value="html">Custom HTML</option>
                <option value="text">Plain Text Only</option>
              </select>
            </div>
          </div>
          <div class="form-row">
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Sender Name (optional)</label>
              <input type="text" id="smtp-from-name" value="${esc(smtp.fromName)}" placeholder="SAIC CAMPUS" />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">CC (optional)</label>
              <input type="text" id="smtp-cc" placeholder="cc@saiccampus.edu.bd" />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Reply-To (optional)</label>
              <input type="email" id="smtp-reply-to" placeholder="office@saiccampus.edu.bd" />
            </div>
          </div>
          <div>
            <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Subject</label>
            <input type="text" id="smtp-subject" required value="SAIC CAMPUS — Institutional Announcement" placeholder="Email subject" />
          </div>
          <div>
            <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Message Body</label>
            <textarea id="smtp-body" rows="6" required placeholder="Write your message body here...">Hello,\n\nThis is a message from SAIC CAMPUS Administration.</textarea>
          </div>
          <div>
            <button type="submit" class="btn btn-primary btn-sm">Send Custom Email</button>
          </div>
          <div id="smtp-msg"></div>
        </form>
      </div>

      <div class="card">
        <h3>Signed-In Administrator</h3>
        <p><strong>${esc(me.user.fullName)}</strong> (${esc(me.user.email)}) · Roles: ${esc(me.user.roles.join(', '))}</p>
      </div>`;

    const typeEl = document.getElementById('smtp-type');
    const bodyEl = document.getElementById('smtp-body');
    typeEl.addEventListener('change', () => {
      if (typeEl.value === 'html') {
        bodyEl.placeholder = '<h2>Hello Student</h2><p>Your exam schedule is now published.</p>';
      } else if (typeEl.value === 'text') {
        bodyEl.placeholder = 'Plain text email body (no HTML formatting)...';
      } else {
        bodyEl.placeholder = 'Write your message body (wrapped automatically in SAIC CAMPUS branded email template)...';
      }
    });

    document.getElementById('smtp-custom-form').onsubmit = async (e) => {
      e.preventDefault();
      const msgEl = document.getElementById('smtp-msg');
      msgEl.innerHTML = '<div class="alert">Sending email...</div>';
      try {
        const res = await api('admin/smtp/send', {
          method: 'POST',
          body: JSON.stringify({
            to: document.getElementById('smtp-to').value.trim(),
            cc: document.getElementById('smtp-cc').value.trim(),
            replyTo: document.getElementById('smtp-reply-to').value.trim(),
            fromName: document.getElementById('smtp-from-name').value.trim(),
            messageType: typeEl.value,
            subject: document.getElementById('smtp-subject').value.trim(),
            body: bodyEl.value,
          }),
        });
        msgEl.innerHTML = `<div class="alert ${res.sent ? 'alert-ok' : 'alert-err'}">${esc(res.message)}</div>`;
      } catch (err) {
        msgEl.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
      }
    };
  },
};

window.decideVerif = async (id, action) => {
  const notes = action === 'reject' ? prompt('Rejection reason:') : null;
  await api(`admin/verifications/${id}/${action}`, { method: 'POST', body: JSON.stringify({ notes }) });
  loadTab('verifications');
};

async function loadTab(tab) {
  document.querySelectorAll('.nav-item').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
  content.innerHTML = '<div class="card">Loading...</div>';
  try {
    await views[tab]();
  } catch (err) {
    content.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
}

document.querySelectorAll('.nav-item').forEach((btn) => {
  btn.addEventListener('click', () => loadTab(btn.dataset.tab));
});

document.getElementById('logout-btn').addEventListener('click', async () => {
  const refreshToken = localStorage.getItem('saic_refresh_token');
  await fetch('/api/v1/auth/logout', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken }),
  }).catch(() => {});
  localStorage.clear();
  window.location.href = '/login';
});

const savedUser = JSON.parse(localStorage.getItem('saic_user') || 'null');
if (savedUser) {
  userPill.textContent = `${savedUser.fullName} (${(savedUser.roles || []).join(', ')})`;
}

loadTab('dashboard');
