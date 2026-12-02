const token = localStorage.getItem('saic_access_token');
if (!token) {
  window.location.href = '/login';
}

const navEl = document.getElementById('portal-nav');
const content = document.getElementById('content');
const titleEl = document.getElementById('page-title');
const userPill = document.getElementById('user-pill');

let currentUser = null;
let isTeacher = false;

function esc(v) {
  return String(v ?? '').replace(/[&<>"']/g, (m) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[m]));
}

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

window.openSignedDownload = async (endpoint) => {
  try {
    const data = await api(endpoint);
    if (data?.downloadUrl) window.open(data.downloadUrl, '_blank');
  } catch (err) {
    alert(err.message);
  }
};

const views = {
  async overview() {
    titleEl.textContent = isTeacher ? 'Teacher Dashboard' : 'Student Dashboard';
    if (isTeacher) {
      const [classes, notices] = await Promise.all([
        api('teachers/me/assignments'),
        api('teachers/me/notices'),
      ]);
      content.innerHTML = `
        <div class="grid-3" style="margin-bottom:18px;">
          <div class="card"><p class="stat-lbl">Assigned Offerings</p><p class="stat-val">${classes.items.length}</p></div>
          <div class="card"><p class="stat-lbl">Published Notices</p><p class="stat-val">${notices.items.length}</p></div>
          <div class="card"><p class="stat-lbl">Account Status</p><p class="stat-val" style="font-size:18px;">${esc(currentUser.accountStatus)}</p></div>
        </div>
        <div class="card">
          <h3>My Assigned Classes</h3>
          <table><thead><tr><th>Subject</th><th>Section</th><th>Term</th></tr></thead><tbody>
            ${classes.items.map((c) => `<tr><td>${esc(c.subject_code)} — ${esc(c.subject_name)}</td><td>${esc(c.section_code)}</td><td>${esc(c.term_name)}</td></tr>`).join('') || '<tr><td colspan="3">No classes assigned yet</td></tr>'}
          </tbody></table>
        </div>`;
      return;
    }

    const verif = await api('verification/status').catch(() => null);
    const verified = currentUser.accountStatus === 'VERIFIED';
    const acad = verified ? await api('students/me/academic').catch(() => null) : null;

    content.innerHTML = `
      <div class="grid-3" style="margin-bottom:18px;">
        <div class="card"><p class="stat-lbl">Verification Status</p><p class="stat-val" style="font-size:18px;">${esc(currentUser.accountStatus)}</p></div>
        <div class="card"><p class="stat-lbl">Student ID</p><p class="stat-val" style="font-size:18px;">${esc(verif?.verifiedStudentIdNumber || verif?.studentIdNumber || '-')}</p></div>
        <div class="card"><p class="stat-lbl">Department / Section</p><p class="stat-val" style="font-size:18px;">${acad ? `${esc(acad.department_code)} · ${esc(acad.section_code)}` : 'Pending'}</p></div>
      </div>
      ${
        !verified
          ? `<div class="card" style="border-color:#f59e0b;">
              <h3>Account Verification Pending</h3>
              <p>Your College ID is under review by SAIC Administration. Once approved, full routine, attendance, materials, assignments, and results unlock automatically.</p>
              ${
                currentUser.accountStatus === 'REJECTED'
                  ? `<form id="resubmit-form" style="margin-top:14px;display:flex;flex-direction:column;gap:10px;max-width:440px;">
                      <input name="studentIdNumber" placeholder="Updated Student ID" value="${esc(verif?.studentIdNumber || '')}" />
                      <input type="file" name="collegeIdImage" accept=".jpg,.jpeg,.png,.webp,.pdf" required />
                      <button type="submit" class="btn btn-primary btn-sm">Resubmit College ID</button>
                    </form>`
                  : ''
              }
            </div>`
          : `<div class="card">
              <h3>Academic Profile</h3>
              <p><strong>Program:</strong> ${esc(acad?.program_name)} &nbsp;|&nbsp; <strong>Department:</strong> ${esc(acad?.department_name)} &nbsp;|&nbsp; <strong>Session:</strong> ${esc(acad?.session_code)} &nbsp;|&nbsp; <strong>Batch:</strong> ${esc(acad?.batch_code)} &nbsp;|&nbsp; <strong>Section:</strong> ${esc(acad?.section_code)}</p>
            </div>`
      }`;

    const rf = document.getElementById('resubmit-form');
    if (rf) {
      rf.onsubmit = async (e) => {
        e.preventDefault();
        await api('verification/resubmit', { method: 'POST', body: new FormData(rf) });
        alert('College ID resubmitted for review!');
        window.location.reload();
      };
    }
  },

  async routine() {
    titleEl.textContent = 'Class Routine';
    const data = await api(isTeacher ? 'teachers/me/routine' : 'students/me/routine');
    content.innerHTML = `<div class="card"><table><thead><tr><th>Day</th><th>Time</th><th>Subject</th><th>Room</th>${isTeacher ? '<th>Section</th>' : '<th>Teacher</th>'}</tr></thead><tbody>
      ${data.items.map((r) => `<tr><td>${esc(r.weekday)}</td><td>${esc(r.start_time)}–${esc(r.end_time)}</td><td>${esc(r.subject_code)} ${esc(r.subject_name)}</td><td>${esc(r.room_label || '-')}</td><td>${esc(isTeacher ? r.section_code : r.teacher_name || '-')}</td></tr>`).join('') || '<tr><td colspan="5">No published routine entries yet</td></tr>'}
    </tbody></table></div>`;
  },

  async attendance() {
    titleEl.textContent = isTeacher ? 'Take Attendance' : 'My Attendance';
    if (!isTeacher) {
      const data = await api('students/me/attendance');
      const total = data.records.length;
      const present = data.records.filter((r) => r.status === 'PRESENT' || r.status === 'LATE').length;
      const pct = total ? Math.round((present / total) * 100) : 0;
      content.innerHTML = `
        <div class="grid-3" style="margin-bottom:18px;">
          <div class="card"><p class="stat-lbl">Total Classes</p><p class="stat-val">${total}</p></div>
          <div class="card"><p class="stat-lbl">Present / Late</p><p class="stat-val">${present}</p></div>
          <div class="card"><p class="stat-lbl">Attendance Rate</p><p class="stat-val">${pct}%</p></div>
        </div>
        <div class="card"><table><thead><tr><th>Date</th><th>Subject</th><th>Status</th><th>Remarks</th></tr></thead><tbody>
          ${data.records.map((r) => `<tr><td>${esc(r.session_date)}</td><td>${esc(r.subject_code)} ${esc(r.subject_name)}</td><td><span class="badge ${r.status === 'PRESENT' ? 'badge-ok' : r.status === 'ABSENT' ? 'badge-err' : 'badge-warn'}">${esc(r.status)}</span></td><td>${esc(r.remarks || '-')}</td></tr>`).join('') || '<tr><td colspan="4">No attendance records yet</td></tr>'}
        </tbody></table></div>`;
      return;
    }

    const classes = await api('teachers/me/assignments');
    content.innerHTML = `
      <div class="card">
        <h3>Record Class Attendance</h3>
        <div class="form-row">
          <select id="att-offering">${classes.items.map((c) => `<option value="${c.subject_offering_id}" data-sec="${c.section_id}">${esc(c.subject_code)} — ${esc(c.section_code)}</option>`).join('')}</select>
          <input type="date" id="att-date" value="${new Date().toISOString().slice(0, 10)}" />
          <button class="btn btn-primary btn-sm" id="load-roster-btn">Load Students</button>
        </div>
        <div id="roster-area"></div>
      </div>`;

    document.getElementById('load-roster-btn').onclick = async () => {
      const sel = document.getElementById('att-offering');
      const opt = sel.options[sel.selectedIndex];
      if (!opt) return;
      const roster = await api(`teachers/me/classes/${opt.dataset.sec}`);
      const area = document.getElementById('roster-area');
      area.innerHTML = `
        <form id="att-submit-form" style="margin-top:12px;">
          <table><thead><tr><th>Student ID</th><th>Name</th><th>Status</th></tr></thead><tbody>
            ${roster.students.map((s) => `<tr><td>${esc(s.student_id_number)}</td><td>${esc(s.full_name)}</td><td><select data-sid="${s.student_profile_id}"><option>PRESENT</option><option>ABSENT</option><option>LATE</option><option>EXCUSED</option></select></td></tr>`).join('') || '<tr><td colspan="3">No verified students in this section</td></tr>'}
          </tbody></table>
          <button type="submit" class="btn btn-primary btn-sm" style="margin-top:12px;">Save Attendance Session</button>
        </form>`;
      document.getElementById('att-submit-form').onsubmit = async (e) => {
        e.preventDefault();
        const records = [...area.querySelectorAll('select[data-sid]')].map((s) => ({
          studentProfileId: s.dataset.sid,
          status: s.value,
        }));
        await api('teachers/me/attendance/sessions', {
          method: 'POST',
          body: JSON.stringify({
            subjectOfferingId: sel.value,
            sessionDate: document.getElementById('att-date').value,
            records,
          }),
        });
        alert('Attendance saved!');
      };
    };
  },

  async notices() {
    titleEl.textContent = 'Institutional Notices';
    const data = await api(isTeacher ? 'teachers/me/notices' : 'students/me/notices');
    content.innerHTML = `<div style="display:flex;flex-direction:column;gap:12px;">
      ${data.items.map((n) => `
        <div class="card">
          <div style="display:flex;justify-content:space-between;gap:8px;align-items:center;">
            <h3 style="margin:0;">${esc(n.title)}</h3>
            <span class="badge">${esc(n.priority)}</span>
          </div>
          <p style="margin-top:8px;white-space:pre-line;">${esc(n.body)}</p>
          ${n.attachment_storage_key ? `<button class="btn btn-outline btn-sm" style="margin-top:10px;" onclick="openSignedDownload('notices/${n.id}/download')">Download Attachment</button>` : ''}
        </div>`).join('') || '<div class="card">No published notices yet.</div>'}
    </div>`;
  },

  async materials() {
    titleEl.textContent = 'Study Materials';
    const data = await api(isTeacher ? 'teachers/me/materials' : 'students/me/materials');
    const teacherUpload = isTeacher
      ? `<div class="card" style="margin-bottom:18px;">
          <h3>Upload Study Material</h3>
          <form id="mat-form">
            <div class="form-row">
              <input name="subjectOfferingId" placeholder="Subject Offering ID" required />
              <input name="title" placeholder="Material Title" required />
              <input type="file" name="file" required />
            </div>
            <button type="submit" class="btn btn-primary btn-sm">Upload Material</button>
          </form>
        </div>`
      : '';
    content.innerHTML = `${teacherUpload}
      <div class="card"><table><thead><tr><th>Title</th><th>Subject</th><th>File</th><th>Action</th></tr></thead><tbody>
        ${data.items.map((m) => `<tr><td>${esc(m.title)}</td><td>${esc(m.subject_code)}</td><td>${esc(m.file_name)}</td><td><button class="btn btn-outline btn-sm" onclick="openSignedDownload('materials/${m.id}/download')">Download</button></td></tr>`).join('') || '<tr><td colspan="4">No study materials yet</td></tr>'}
      </tbody></table></div>`;
    const mf = document.getElementById('mat-form');
    if (mf) {
      mf.onsubmit = async (e) => {
        e.preventDefault();
        await api('teachers/me/materials', { method: 'POST', body: new FormData(mf) });
        loadTab('materials');
      };
    }
  },

  async assignments() {
    titleEl.textContent = 'Assignments';
    const data = await api(isTeacher ? 'teachers/me/assignments/list' : 'students/me/assignments');
    content.innerHTML = `<div style="display:flex;flex-direction:column;gap:12px;">
      ${data.items.map((a) => `
        <div class="card">
          <div style="display:flex;justify-content:space-between;align-items:center;">
            <h3 style="margin:0;">${esc(a.title)} (${esc(a.subject_code)})</h3>
            <span class="badge">Due: ${esc(String(a.due_at).slice(0, 16))} · Max ${a.max_marks}</span>
          </div>
          <p style="margin-top:6px;">${esc(a.instructions)}</p>
          ${
            !isTeacher
              ? `<form class="sub-form" data-id="${a.id}" style="margin-top:12px;display:flex;gap:8px;flex-wrap:wrap;">
                  <input name="textContent" placeholder="Write submission answer or note..." style="flex:1;min-width:200px;" />
                  <input type="file" name="file" style="width:auto;" />
                  <button type="submit" class="btn btn-primary btn-sm">Submit</button>
                </form>`
              : `<p style="margin-top:8px;font-size:12px;">Submissions: <strong>${a.submission_count}</strong></p>`
          }
        </div>`).join('') || '<div class="card">No assignments yet.</div>'}
    </div>`;

    document.querySelectorAll('.sub-form').forEach((form) => {
      form.onsubmit = async (e) => {
        e.preventDefault();
        await api(`students/me/assignments/${form.dataset.id}/submit`, {
          method: 'POST',
          body: new FormData(form),
        });
        alert('Assignment submitted!');
      };
    });
  },

  async results() {
    titleEl.textContent = 'Semester Results & Exams';
    if (isTeacher) {
      const exams = await api('teachers/me/exams');
      content.innerHTML = `<div class="card"><table><thead><tr><th>Exam</th><th>Subject</th><th>Section</th><th>Status</th></tr></thead><tbody>
        ${exams.items.map((e) => `<tr><td>${esc(e.title)}</td><td>${esc(e.subject_code)}</td><td>${esc(e.section_code)}</td><td><span class="badge">${esc(e.status)}</span></td></tr>`).join('') || '<tr><td colspan="4">No exams yet</td></tr>'}
      </tbody></table></div>`;
      return;
    }
    const [resData, examsData] = await Promise.all([api('students/me/results'), api('students/me/exams')]);
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:10px;">
        <div>
          <h3 style="margin:0;">Looking for BTEB Diploma Board Results?</h3>
          <p>Check your official Bangladesh Technical Education Board (BTEB) Diploma results or load the official board site.</p>
        </div>
        <a href="/board-results" class="btn btn-primary btn-sm">Open Diploma Board Results ↗</a>
      </div>
      <div class="card" style="margin-bottom:18px;">
        <h3>Published Campus Results</h3>
        <table><thead><tr><th>Exam</th><th>Subject</th><th>Marks</th><th>Grade</th><th>GPA</th></tr></thead><tbody>
          ${resData.results.map((r) => `<tr><td>${esc(r.exam_title)}</td><td>${esc(r.subject_code)} ${esc(r.subject_name)}</td><td>${r.marks_obtained} / ${r.max_marks}</td><td><strong>${esc(r.grade_letter || '-')}</strong></td><td>${r.grade_point ?? '-'}</td></tr>`).join('') || '<tr><td colspan="5">No published semester results yet</td></tr>'}
        </tbody></table>
      </div>
      <div class="card">
        <h3>Upcoming / Scheduled Exams</h3>
        <table><thead><tr><th>Title</th><th>Subject</th><th>Date</th><th>Status</th></tr></thead><tbody>
          ${examsData.items.map((e) => `<tr><td>${esc(e.title)}</td><td>${esc(e.subject_code)}</td><td>${esc(e.exam_date || '-')}</td><td><span class="badge">${esc(e.status)}</span></td></tr>`).join('') || '<tr><td colspan="4">No exams scheduled</td></tr>'}
        </tbody></table>
      </div>`;
  },

  async teachers() {
    titleEl.textContent = 'Faculty Directory';
    const data = await api('students/me/teachers');
    content.innerHTML = `<div class="card"><table><thead><tr><th>Name</th><th>Designation</th><th>Department</th><th>Qualification</th></tr></thead><tbody>
      ${data.items.map((t) => `<tr><td>${esc(t.full_name)}</td><td>${esc(t.designation)}</td><td>${esc(t.department_code)} — ${esc(t.department_name)}</td><td>${esc(t.qualification || '-')}</td></tr>`).join('') || '<tr><td colspan="4">No faculty listed yet</td></tr>'}
    </tbody></table></div>`;
  },

  async notifications() {
    titleEl.textContent = 'Notifications';
    const data = await api('notifications');
    content.innerHTML = `
      <div style="margin-bottom:12px;"><button class="btn btn-outline btn-sm" id="read-all-btn">Mark All as Read</button></div>
      <div style="display:flex;flex-direction:column;gap:10px;">
        ${data.items.map((n) => `<div class="card" style="${n.is_read ? 'opacity:0.75;' : 'border-left:4px solid var(--saic-primary);'}"><h3>${esc(n.title)}</h3><p>${esc(n.body)}</p></div>`).join('') || '<div class="card">No notifications yet.</div>'}
      </div>`;
    document.getElementById('read-all-btn').onclick = async () => {
      await api('notifications/read-all', { method: 'POST' });
      loadTab('notifications');
    };
  },
};

async function loadTab(tab) {
  document.querySelectorAll('#portal-nav .nav-item').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
  content.innerHTML = '<div class="card">Loading...</div>';
  try {
    await views[tab]();
  } catch (err) {
    content.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
}

document.getElementById('logout-btn').addEventListener('click', async () => {
  await fetch('/api/v1/auth/logout', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ refreshToken: localStorage.getItem('saic_refresh_token') }),
  }).catch(() => {});
  localStorage.clear();
  window.location.href = '/login';
});

(async function init() {
  try {
    const me = await api('auth/me');
    currentUser = me.user;
    isTeacher = currentUser.roles.includes('TEACHER') && !currentUser.roles.includes('STUDENT');
    userPill.textContent = `${currentUser.fullName} · ${currentUser.roles.join(', ')}`;

    const tabs = [
      ['overview', 'Dashboard'],
      ['routine', 'Class Routine'],
      ['attendance', isTeacher ? 'Take Attendance' : 'Attendance'],
      ['notices', 'Notices'],
      ['materials', 'Study Materials'],
      ['assignments', 'Assignments'],
      ['results', 'Results & Exams'],
      ...(isTeacher ? [] : [['teachers', 'Teachers Directory']]),
      ['notifications', 'Notifications'],
    ];

    navEl.innerHTML = tabs
      .map(([id, label], idx) => `<button class="nav-item ${idx === 0 ? 'active' : ''}" data-tab="${id}">${label}</button>`)
      .join('');
    navEl.querySelectorAll('.nav-item').forEach((btn) => {
      btn.addEventListener('click', () => loadTab(btn.dataset.tab));
    });

    loadTab('overview');
  } catch (err) {
    content.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
})();
