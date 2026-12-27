// Session is an HttpOnly cookie; the server already gated this page.
// Wipe any tokens an older version left in localStorage.
localStorage.removeItem('saic_access_token');
localStorage.removeItem('saic_refresh_token');

const navEl = document.getElementById('portal-nav');
const content = document.getElementById('content');
const titleEl = document.getElementById('page-title');
const userPill = document.getElementById('user-pill');

let currentUser = null;
let isTeacher = false;
let currentLang = localStorage.getItem('saic_lang') || 'en';
document.documentElement.lang = currentLang;
SaicCore.observeWorkspace(content, currentLang);

const BN_TABS = {
  overview: 'ড্যাশবোর্ড',
  classes: 'আমার ক্লাস',
  guideStudents: 'গাইড: শিক্ষার্থী',
  routine: 'ক্লাস রুটিন',
  attendance: 'উপস্থিতি',
  notices: 'নোটিশ',
  messages: 'মেসেজ',
  materials: 'স্টাডি ম্যাটেরিয়াল',
  assignments: 'অ্যাসাইনমেন্ট',
  results: 'ফলাফল ও পরীক্ষা',
  teachers: 'শিক্ষক তালিকা',
  notifications: 'নোটিফিকেশন',
  specialSettings: 'স্পেশাল সেটিংস',
  settings: 'লেআউট ও সেটিংস',
  profile: 'প্রোফাইল',
};

SaicCore.bindThemeToggle('theme-toggle-btn');

function updateLangButton() {
  const btn = document.getElementById('lang-toggle-btn');
  if (btn) btn.textContent = currentLang === 'bn' ? 'English' : 'বাংলা';
}
updateLangButton();
document.getElementById('lang-toggle-btn')?.addEventListener('click', () => {
  currentLang = currentLang === 'bn' ? 'en' : 'bn';
  localStorage.setItem('saic_lang', currentLang);
  updateLangButton();
  window.location.reload();
});

const esc = SaicCore.esc;
const api = (path, options = {}) => SaicCore.apiFetch(path, options);

const PORTAL_NAV_ICONS = {
  overview: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="14" y="14" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/></svg>',
  classes: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2z"/><path d="M22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z"/></svg>',
  guideStudents: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>',
  routine: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="18" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>',
  attendance: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 11l3 3L22 4"/><path d="M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"/></svg>',
  notices: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 11l18-5v12L3 14v-3z"/><path d="M11.6 16.8a3 3 0 1 1-5.8-1.6"/></svg>',
  messages: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>',
  materials: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 19.5A2.5 2.5 0 0 1 6.5 17H20"/><path d="M6.5 2H20v20H6.5A2.5 2.5 0 0 1 4 19.5v-15A2.5 2.5 0 0 1 6.5 2z"/></svg>',
  assignments: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><polyline points="14 2 14 8 20 8"/><line x1="16" y1="13" x2="8" y2="13"/><line x1="16" y1="17" x2="8" y2="17"/></svg>',
  results: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M22 10v6M2 10l10-5 10 5-10 5z"/><path d="M6 12v5c3 3 9 3 12 0v-5"/></svg>',
  teachers: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="12" cy="7" r="4"/></svg>',
  notifications: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>',
  specialSettings: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/></svg>',
  settings: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 0 1 0 2.83 2 2 0 0 1-2.83 0l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-2 2 2 2 0 0 1-2-2v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 0 1-2.83 0 2 2 0 0 1 0-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1-2-2 2 2 0 0 1 2-2h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 0 1 0-2.83 2 2 0 0 1 2.83 0l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 2-2 2 2 0 0 1 2 2v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 0 1 2.83 0 2 2 0 0 1 0 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9a1.65 1.65 0 0 0 1.51 1H21a2 2 0 0 1 2 2 2 2 0 0 1-2 2h-.09a1.65 1.65 0 0 0-1.51 1z"/></svg>',
  profile: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M12 2a5 5 0 1 0 0 10 5 5 0 0 0 0-10z"/><path d="M4 21v-1a7 7 0 0 1 16 0v1"/></svg>',
};

const SPARK_PATHS = {
  blue: 'M0,22 C18,18 30,24 48,14 C66,6 82,16 100,8 C118,2 132,10 150,4',
  emerald: 'M0,24 C20,20 35,14 52,16 C70,18 85,8 104,10 C122,12 136,4 150,3',
  violet: 'M0,18 C22,22 38,10 56,12 C74,14 90,6 108,9 C125,11 138,5 150,6',
  amber: 'M0,20 C18,14 34,22 54,15 C72,9 88,15 108,8 C126,3 138,9 150,5',
};

const SPARK_STROKES = {
  blue: '#1565f5',
  emerald: '#10b981',
  violet: '#7c3aed',
  amber: '#d97706',
};

function renderHeroBanner({ name, subtitleHtml, dateText }) {
  return `
    <section class="saic-hero-banner" aria-label="Welcome banner">
      <img class="saic-hero-banner-bg" src="/assets/images/saic-campus-landscape.jpg" alt="" />
      <div class="saic-hero-banner-scrim"></div>
      <div class="saic-hero-banner-content">
        <p class="saic-hero-kicker">Welcome back,</p>
        <h2 class="saic-hero-title">${esc(name)}</h2>
        <p class="saic-hero-sub">${subtitleHtml}</p>
        <span class="saic-hero-date-pill">
          <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="18" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>
          ${esc(dateText)}
        </span>
      </div>
      <div class="saic-hero-tagline" aria-hidden="true">Together<br/>Towards<br/>Excellence</div>
    </section>`;
}

function renderKpiCards(cards) {
  return `<div class="saic-kpi-grid">${cards.map((c) => `
    <div class="saic-kpi-card saic-kpi-card--${c.tone}">
      <div class="saic-kpi-top">
        <div class="saic-kpi-icon saic-kpi-icon--${c.tone}">${c.iconSvg}</div>
        <div>
          <p class="saic-kpi-label">${esc(c.label)}</p>
          <div class="saic-kpi-val-row">
            <p class="saic-kpi-val" ${c.smallVal ? 'style="font-size:18px;"' : ''}>${esc(String(c.value))}</p>
            ${c.trend ? `<span class="saic-kpi-trend">${esc(c.trend)}</span>` : ''}
          </div>
        </div>
      </div>
      <svg class="saic-kpi-spark" viewBox="0 0 150 28" preserveAspectRatio="none" aria-hidden="true">
        <path d="${SPARK_PATHS[c.tone] || SPARK_PATHS.blue}" fill="none" stroke="${SPARK_STROKES[c.tone] || SPARK_STROKES.blue}" stroke-width="2.2" stroke-linecap="round" />
      </svg>
    </div>`).join('')}</div>`;
}

function renderQuickActionsCard(title, actions) {
  return `
    <div class="card">
      <div class="saic-card-head">
        <h3 class="saic-card-title">${esc(title)}</h3>
      </div>
      <div class="saic-quick-grid-6">
        ${actions.map((a) => `
          <button type="button" class="saic-quick-action-tile" data-portal-act="loadTab" data-tab="${esc(a.tab)}">
            <span class="saic-kpi-icon saic-kpi-icon--${a.tone}" style="width:38px;height:38px;border-radius:11px;">${a.iconSvg}</span>
            <span>${esc(a.label)}</span>
          </button>`).join('')}
      </div>
    </div>`;
}

function renderOverviewNoticesCard(notices) {
  return `
    <div class="card">
      <div class="saic-card-head">
        <h3 class="saic-card-title">Published Notices</h3>
        <button type="button" class="saic-link-btn" data-portal-act="loadTab" data-tab="notices">View All →</button>
      </div>
      <div class="saic-activity-list">
        ${(notices || []).slice(0, 4).map((n) => {
          const isUrgent = n.priority === 'URGENT';
          const isHigh = n.priority === 'HIGH';
          const tone = isUrgent ? 'amber' : isHigh ? 'violet' : 'blue';
          return `
            <div class="saic-activity-item">
              <div class="saic-activity-dot saic-kpi-icon--${tone}">${PORTAL_NAV_ICONS.notices}</div>
              <div style="min-width:0;flex:1;">
                <div class="saic-activity-title">${esc(n.title)}</div>
                <div class="saic-activity-sub">${esc(n.priority || 'NORMAL')} · ${esc(String(n.published_at || '').slice(0, 10) || 'Recent')}</div>
              </div>
            </div>`;
        }).join('') || '<p style="font-size:13px;color:var(--saic-muted);margin:0;">No published notices yet.</p>'}
      </div>
    </div>`;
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
    const todayStr = new Date().toLocaleDateString('en-US', {
      weekday: 'short',
      month: 'short',
      day: 'numeric',
      year: 'numeric',
    });

    if (isTeacher) {
      if (currentUser.accountStatus !== 'VERIFIED') {
        content.innerHTML = `
          ${renderHeroBanner({
            name: currentUser.fullName,
            subtitleHtml: 'Faculty · SAIC Institute of Management &amp; Technology',
            dateText: todayStr,
          })}
          <div class="card" style="border-color:#f59e0b;">
            <h3>Waiting for Admin Confirmation</h3>
            <p style="margin-top:8px;">
              Your teacher registration at <strong>Saic Institute of Management and Technology (SIMT)</strong> has been received.
              A campus administrator will review and confirm your account soon. We will notify you by email as soon as your teacher tools are active.
            </p>
            <p style="margin-top:10px;font-size:13px;color:var(--saic-muted);">Current status: <span class="badge badge-warn">${esc(currentUser.accountStatus)}</span></p>
          </div>`;
        return;
      }
      const [classes, notices, routineRes] = await Promise.all([
        api('teachers/me/assignments'),
        api('teachers/me/notices'),
        api('teachers/me/routine').catch(() => ({ items: [] })),
      ]);
      const activeTerm = classes.items[0]?.term_name || 'Current Term';
      const teacherKpis = [
        { tone: 'blue', label: 'Assigned Offerings', value: classes.items.length, trend: 'Active', iconSvg: PORTAL_NAV_ICONS.classes },
        { tone: 'emerald', label: 'Published Notices', value: notices.items.length, iconSvg: PORTAL_NAV_ICONS.notices },
        { tone: 'violet', label: 'Account Status', value: currentUser.accountStatus, smallVal: true, iconSvg: PORTAL_NAV_ICONS.attendance },
        { tone: 'amber', label: 'Active Term', value: activeTerm, smallVal: true, iconSvg: PORTAL_NAV_ICONS.routine },
      ];
      const teacherQuickActions = [
        { tab: 'classes', label: 'My Classes', tone: 'blue', iconSvg: PORTAL_NAV_ICONS.classes },
        { tab: 'attendance', label: 'Take Attendance', tone: 'emerald', iconSvg: PORTAL_NAV_ICONS.attendance },
        { tab: 'materials', label: 'Materials', tone: 'violet', iconSvg: PORTAL_NAV_ICONS.materials },
        { tab: 'assignments', label: 'Assignments', tone: 'amber', iconSvg: PORTAL_NAV_ICONS.assignments },
        { tab: 'results', label: 'Exams & Marks', tone: 'blue', iconSvg: PORTAL_NAV_ICONS.results },
        { tab: 'notices', label: 'Notices', tone: 'emerald', iconSvg: PORTAL_NAV_ICONS.notices },
      ];
      content.innerHTML = `
        ${renderHeroBanner({
          name: currentUser.fullName,
          subtitleHtml: `Faculty · ${esc(activeTerm)} · SAIC Institute of Management &amp; Technology`,
          dateText: todayStr,
        })}
        ${renderKpiCards(teacherKpis)}
        <div class="saic-bento-3" style="grid-template-columns: 1.15fr 1fr;">
          ${renderQuickActionsCard(currentLang === 'bn' ? 'দ্রুত অ্যাকশন' : 'Quick Actions', teacherQuickActions)}
          ${renderOverviewNoticesCard(notices.items)}
        </div>
        <div class="card" style="margin-bottom:18px;">
          <div class="saic-card-head">
            <h3 class="saic-card-title">My Assigned Classes</h3>
            <button type="button" class="saic-link-btn" data-portal-act="loadTab" data-tab="classes">Manage →</button>
          </div>
          <table><thead><tr><th>Subject</th><th>Section</th><th>Term</th></tr></thead><tbody>
            ${classes.items.map((c) => `<tr><td>${esc(c.subject_code)} — ${esc(c.subject_name)}</td><td>${esc(c.section_code)}</td><td>${esc(c.term_name)}</td></tr>`).join('') || '<tr><td colspan="3">No classes assigned yet</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <div class="saic-card-head">
            <h3 class="saic-card-title">Class Schedule</h3>
            <button type="button" class="saic-link-btn" data-portal-act="loadTab" data-tab="routine">Full Routine →</button>
          </div>
          <table><thead><tr><th>Day</th><th>Time</th><th>Subject</th><th>Room</th><th>Section</th></tr></thead><tbody>
            ${(routineRes.items || []).slice(0, 6).map((r) => `<tr><td>${esc(r.weekday)}</td><td>${esc(r.start_time)}–${esc(r.end_time)}</td><td>${esc(r.subject_code)} ${esc(r.subject_name)}</td><td>${esc(r.room_label || '-')}</td><td>${esc(r.section_code || '-')}</td></tr>`).join('') || '<tr><td colspan="5">No published routine entries yet</td></tr>'}
          </tbody></table>
        </div>`;
      return;
    }

    const verif = await api('verification/status').catch(() => null);
    const verified = currentUser.accountStatus === 'VERIFIED';
    const [acad, attData, noticesRes, routineRes] = verified
      ? await Promise.all([
          api('students/me/academic').catch(() => null),
          api('students/me/attendance').catch(() => ({ records: [] })),
          api('students/me/notices').catch(() => ({ items: [] })),
          api('students/me/routine').catch(() => ({ items: [] })),
        ])
      : [null, { records: [] }, { items: [] }, { items: [] }];

    const attRecords = attData?.records || [];
    const attTotal = attRecords.length;
    const attPresent = attRecords.filter((r) => r.status === 'PRESENT' || r.status === 'LATE').length;
    const attPct = attTotal ? Math.round((attPresent / attTotal) * 100) : 0;
    const routineItems = routineRes?.items || [];
    const uniqueSubjects = new Set(routineItems.map((r) => r.subject_code).filter(Boolean));
    const noticesList = noticesRes?.items || [];

    const studentSubtitle = acad
      ? `${esc(acad.program_name || 'Student')} · ${esc(acad.department_code || '')}${acad.section_code ? ` · Section ${esc(acad.section_code)}` : ''}`
      : 'Student · SAIC Institute of Management &amp; Technology';

    const studentKpis = [
      { tone: 'blue', label: 'Attendance Rate', value: verified ? `${attPct}%` : '—', trend: verified && attTotal ? `${attPresent}/${attTotal}` : '', iconSvg: PORTAL_NAV_ICONS.attendance },
      { tone: 'emerald', label: 'Enrolled Subjects', value: verified ? (uniqueSubjects.size || routineItems.length) : '—', iconSvg: PORTAL_NAV_ICONS.classes },
      { tone: 'violet', label: 'Published Notices', value: noticesList.length, iconSvg: PORTAL_NAV_ICONS.notices },
      { tone: 'amber', label: 'Account Status', value: currentUser.accountStatus, smallVal: true, iconSvg: PORTAL_NAV_ICONS.profile },
    ];
    const studentQuickActions = [
      { tab: 'routine', label: 'Class Routine', tone: 'blue', iconSvg: PORTAL_NAV_ICONS.routine },
      { tab: 'attendance', label: 'Attendance', tone: 'emerald', iconSvg: PORTAL_NAV_ICONS.attendance },
      { tab: 'materials', label: 'Materials', tone: 'violet', iconSvg: PORTAL_NAV_ICONS.materials },
      { tab: 'assignments', label: 'Assignments', tone: 'amber', iconSvg: PORTAL_NAV_ICONS.assignments },
      { tab: 'results', label: 'Results', tone: 'blue', iconSvg: PORTAL_NAV_ICONS.results },
      { tab: 'notices', label: 'Notices', tone: 'emerald', iconSvg: PORTAL_NAV_ICONS.notices },
    ];

    content.innerHTML = `
      ${renderHeroBanner({
        name: currentUser.fullName,
        subtitleHtml: studentSubtitle,
        dateText: todayStr,
      })}
      ${renderKpiCards(studentKpis)}
      <section class="portal-overview-section" aria-labelledby="portal-actions-title">
        <h2 id="portal-actions-title" class="sr-only">${currentLang === 'bn' ? 'দ্রুত অ্যাকশন' : 'Quick actions'}</h2>
        <div class="saic-bento-3" style="grid-template-columns: 1.15fr 1fr;">
          ${renderQuickActionsCard(currentLang === 'bn' ? 'দ্রুত অ্যাকশন' : 'Quick Actions', studentQuickActions)}
          ${renderOverviewNoticesCard(noticesList)}
        </div>
      </section>
      <section class="portal-overview-section" aria-labelledby="portal-status-title">
        <h2 id="portal-status-title" class="sr-only">${currentLang === 'bn' ? 'শিক্ষার্থীর সংক্ষিপ্ত বিবরণ' : 'Student overview'}</h2>
        ${
          !verified
            ? `<div class="card" style="border-color:#f59e0b;">
                <h3>Account Verification Pending</h3>
                <p>Your College ID (<strong>${esc(verif?.verifiedStudentIdNumber || verif?.studentIdNumber || '-')}</strong>) is under review by SAIC Administration. Once approved, full routine, attendance, materials, assignments, and results unlock automatically.</p>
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
            : `<div class="card" style="margin-bottom:18px;">
                <div class="saic-card-head">
                  <h3 class="saic-card-title">Academic Profile</h3>
                  <span class="badge badge-ok">ID: ${esc(verif?.verifiedStudentIdNumber || verif?.studentIdNumber || '-')}</span>
                </div>
                <p style="margin:0;"><strong>Program:</strong> ${esc(acad?.program_name)} &nbsp;|&nbsp; <strong>Department:</strong> ${esc(acad?.department_name)} &nbsp;|&nbsp; <strong>Session:</strong> ${esc(acad?.session_code)} &nbsp;|&nbsp; <strong>Batch:</strong> ${esc(acad?.batch_code)} &nbsp;|&nbsp; <strong>Section:</strong> ${esc(acad?.section_code)}</p>
              </div>
              <div class="card">
                <div class="saic-card-head">
                  <h3 class="saic-card-title">Upcoming Schedule</h3>
                  <button type="button" class="saic-link-btn" data-portal-act="loadTab" data-tab="routine">Full Routine →</button>
                </div>
                <table><thead><tr><th>Day</th><th>Time</th><th>Subject</th><th>Room</th><th>Teacher</th></tr></thead><tbody>
                  ${routineItems.slice(0, 6).map((r) => `<tr><td>${esc(r.weekday)}</td><td>${esc(r.start_time)}–${esc(r.end_time)}</td><td>${esc(r.subject_code)} ${esc(r.subject_name)}</td><td>${esc(r.room_label || '-')}</td><td>${esc(r.teacher_name || '-')}</td></tr>`).join('') || '<tr><td colspan="5">No published routine entries yet</td></tr>'}
                </tbody></table>
              </div>`
        }
      </section>`;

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

  async specialSettings() {
    if (!isTeacher) {
      content.innerHTML = '<div class="alert alert-err">Teacher access only.</div>';
      return;
    }
    titleEl.textContent = 'Teacher Special Settings';
    const [sp, assignedRes] = await Promise.all([
      api('special-settings/me'),
      api('teachers/me/assigned-students').catch(() => ({ items: [], isGuideTeacher: false })),
    ]);

    if (!sp.specialSettingsEnabled) {
      content.innerHTML = '<div class="card"><h3>Special Settings Disabled</h3><p>Special Settings is currently hidden by Super Admin.</p></div>';
      return;
    }

    const d = sp.details || {};
    const students = assignedRes.items || [];
    const canLink = Boolean(sp.isGuideTeacher || assignedRes.isGuideTeacher);

    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;border-color:var(--saic-primary);">
        <span class="badge badge-ok" style="margin-bottom:6px;">Role Scope: TEACHER${canLink ? ' · GUIDE TEACHER' : ''}</span>
        <h3 style="margin:4px 0 8px;">Teacher Special Settings Details</h3>
        <p style="font-size:12.5px;color:var(--saic-muted);margin:0 0 12px;">Visible only to Teacher accounts. Students, Admins, and Super Admins have their own separate settings.</p>
        <table><tbody>
          <tr><th style="width:220px;">Employee / Teacher ID</th><td><strong>${esc(d.employeeCode || '-')}</strong></td></tr>
          <tr><th>Designation</th><td>${esc(d.designation || 'Faculty')}</td></tr>
          <tr><th>Department</th><td>${esc(d.department || '-')}</td></tr>
          <tr><th>Campus Branch</th><td>${esc(d.branch || 'Mirpur-14')}</td></tr>
          <tr><th>Guide Teacher Status</th><td>${canLink ? `<span class="badge badge-ok">Guide Teacher${d.guideSection ? ` (${esc(d.guideSection)})` : ''}</span>` : '<span class="badge">Regular Teacher</span>'}</td></tr>
          <tr><th>Assigned Students Under Me</th><td><strong>${students.length}</strong></td></tr>
        </tbody></table>
      </div>

      ${
        canLink
          ? `<div class="card" style="margin-bottom:18px;border-color:#16a34a;">
              <h3>Guide Teacher — Link Student by Student ID</h3>
              <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 12px;">As a Guide Teacher, you can directly link or assign any registered student under your supervision using their Student ID / Roll.</p>
              <form id="gt-link-student-form">
                <div class="form-row">
                  <input name="studentIdNumber" placeholder="Enter Student ID / Board Roll *" required />
                  <input name="notes" placeholder="Optional note (e.g. Section A Mentee)" />
                  <button type="submit" class="btn btn-primary btn-sm" style="max-width:190px;">Link Student ID</button>
                </div>
              </form>
            </div>`
          : ''
      }

      <div class="card">
        <h3>My Assigned Students (${students.length})</h3>
        <table>
          <thead><tr><th>Student ID</th><th>Name</th><th>Email / Phone</th><th>Cohort</th><th>Source</th>${canLink ? '<th>Action</th>' : ''}</tr></thead>
          <tbody>
            ${students.map((s) => `
              <tr>
                <td><strong>${esc(s.student_id_number)}</strong></td>
                <td>${esc(s.full_name)}</td>
                <td>${esc(s.email)}<br/><small style="color:var(--saic-muted);">${esc(s.phone || '-')}</small></td>
                <td>${esc(s.department_code)} · ${esc(s.batch_code)}/${esc(s.section_code)}</td>
                <td><span class="badge ${s.assignment_type === 'GUIDE_LINKED' ? 'badge-ok' : ''}">${s.assignment_type === 'GUIDE_LINKED' ? 'Guide Linked' : 'Admin Assigned'}</span></td>
                ${canLink ? `<td><button type="button" class="btn btn-sm btn-danger" data-portal-act="unlinkGuideStudent" data-id="${esc(s.id)}">Unlink</button></td>` : ''}
              </tr>`).join('') || `<tr><td colspan="${canLink ? 6 : 5}">No students assigned under your supervision yet.</td></tr>`}
          </tbody>
        </table>
      </div>`;

    const linkForm = document.getElementById('gt-link-student-form');
    if (linkForm) {
      linkForm.onsubmit = async (e) => {
        e.preventDefault();
        try {
          const payload = Object.fromEntries(new FormData(linkForm).entries());
          const res = await api('teachers/me/assigned-students/link', { method: 'POST', body: JSON.stringify(payload) });
          SaicCore.toast(`Linked ${res.studentName} (${res.studentIdNumber})!`);
          loadTab('specialSettings');
        } catch (err) {
          SaicCore.toast(err.message, 'err');
        }
      };
    }
  },

  async settings() {
    const roleKey = isTeacher ? 'teacher' : 'student';
    titleEl.textContent = isTeacher ? 'Teacher Layout & Settings' : 'Student Layout & Settings';
    const prefRes = await api('notifications/preferences').catch(() => ({ preferences: [] }));
    const prefs = prefRes.preferences || [];
    const prefMap = Object.fromEntries(prefs.map((p) => [p.category, p]));
    const categories = [
      ['NOTICE', 'Institutional Notices'],
      ['RESULT', 'Exam Results & Marks'],
      ['ASSIGNMENT', 'Assignments & Deadlines'],
      ['ATTENDANCE', 'Attendance Alerts'],
      ['GENERAL', 'Direct Messages & General'],
    ];
    const layout = getPortalLayoutPrefs(roleKey);
    const isDark = document.body.classList.contains('dark');
    const homeChoices = isTeacher
      ? [['overview', 'Teacher Dashboard'], ['classes', 'My Classes'], ['attendance', 'Take Attendance'], ['notices', 'Notices']]
      : [['overview', 'Student Dashboard'], ['routine', 'Class Routine'], ['attendance', 'My Attendance'], ['notices', 'Notices']];

    content.innerHTML = `
      <div class="grid-2" style="align-items:start;">
        <div class="card">
          <span class="badge badge-ok" style="margin-bottom:6px;">${isTeacher ? 'Teacher Panel Layout' : 'Student Panel Layout'}</span>
          <h3 style="margin:4px 0 4px;">${isTeacher ? 'Teacher Layout Settings' : 'Student Layout Settings'}</h3>
          <p style="font-size:12.5px;color:var(--saic-muted);margin:0 0 12px;">Separate layout settings saved exclusively for your ${roleKey} panel.</p>
          <form id="portal-layout-form" style="display:flex;flex-direction:column;gap:12px;">
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Density / Spacing</label>
              <select name="density">
                <option value="comfortable" ${layout.density !== 'compact' ? 'selected' : ''}>Comfortable (Spacious)</option>
                <option value="compact" ${layout.density === 'compact' ? 'selected' : ''}>Compact (More rows visible)</option>
              </select>
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Default Home Tab</label>
              <select name="defaultTab">
                ${homeChoices.map(([v, lbl]) => `<option value="${v}" ${layout.defaultTab === v ? 'selected' : ''}>${lbl}</option>`).join('')}
              </select>
            </div>
            <label style="display:flex;align-items:center;gap:8px;font-size:13px;">
              <input type="checkbox" name="showQuickCards" ${layout.showQuickCards !== false ? 'checked' : ''} style="width:auto;" />
              Show Quick-Action Shortcut Cards on Dashboard
            </label>
            <div style="display:flex;gap:8px;flex-wrap:wrap;">
              <button type="submit" class="btn btn-primary btn-sm">Save Layout</button>
              <button type="button" class="btn btn-outline btn-sm" id="set-theme-btn">Switch to ${isDark ? 'Light' : 'Dark'} Mode</button>
              <button type="button" class="btn btn-outline btn-sm" id="set-lang-btn">${currentLang === 'bn' ? 'English' : 'বাংলা'}</button>
            </div>
          </form>
          <div style="margin-top:16px;padding-top:14px;border-top:1px solid var(--saic-border);display:flex;gap:8px;flex-wrap:wrap;">
            <a href="${SaicCore.basePath}/security" class="btn btn-outline btn-sm">Security &amp; Sessions →</a>
            <button type="button" class="btn btn-outline btn-sm" data-portal-act="loadTab" data-tab="profile">Profile &amp; ID Card</button>
          </div>
        </div>

        <div class="card">
          <h3>Notification Preferences</h3>
          <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 12px;">Choose which alerts you receive in-app, via push, or by email.</p>
          <form id="portal-pref-form">
            <table>
              <thead><tr><th>Category</th><th>In-App</th><th>Push</th><th>Email</th></tr></thead>
              <tbody>
                ${categories.map(([cat, label]) => {
                  const p = prefMap[cat] || { in_app_enabled: 1, push_enabled: 1, email_enabled: 1 };
                  return `
                  <tr data-cat="${cat}">
                    <td><strong>${esc(label)}</strong></td>
                    <td><input type="checkbox" class="pref-inapp" ${p.in_app_enabled !== 0 ? 'checked' : ''} style="width:auto;" /></td>
                    <td><input type="checkbox" class="pref-push" ${p.push_enabled !== 0 ? 'checked' : ''} style="width:auto;" /></td>
                    <td><input type="checkbox" class="pref-email" ${p.email_enabled !== 0 ? 'checked' : ''} style="width:auto;" /></td>
                  </tr>`;
                }).join('')}
              </tbody>
            </table>
            <div style="display:flex;align-items:center;gap:10px;margin-top:12px;">
              <button type="submit" class="btn btn-primary btn-sm">Save Preferences</button>
              <span id="portal-pref-msg" style="font-size:12.5px;"></span>
            </div>
          </form>
        </div>
      </div>`;

    document.getElementById('portal-layout-form').onsubmit = (e) => {
      e.preventDefault();
      const fd = new FormData(e.target);
      const next = {
        density: String(fd.get('density') || 'comfortable'),
        defaultTab: String(fd.get('defaultTab') || 'overview'),
        showQuickCards: fd.get('showQuickCards') === 'on',
      };
      localStorage.setItem(`saic_layout_${roleKey}`, JSON.stringify(next));
      applyPortalLayoutPrefs(roleKey);
      SaicCore.toast(`${isTeacher ? 'Teacher' : 'Student'} layout settings saved!`);
    };
    document.getElementById('set-theme-btn')?.addEventListener('click', () => {
      document.getElementById('theme-toggle-btn')?.click();
      loadTab('settings', false);
    });
    document.getElementById('set-lang-btn')?.addEventListener('click', () => {
      document.getElementById('lang-toggle-btn')?.click();
    });
    document.getElementById('portal-pref-form').onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('portal-pref-msg');
      msg.textContent = 'Saving...';
      const payload = [...document.querySelectorAll('#portal-pref-form tr[data-cat]')].map((tr) => ({
        category: tr.dataset.cat,
        inAppEnabled: tr.querySelector('.pref-inapp').checked,
        pushEnabled: tr.querySelector('.pref-push').checked,
        emailEnabled: tr.querySelector('.pref-email').checked,
      }));
      try {
        await api('notifications/preferences', { method: 'PUT', body: JSON.stringify({ preferences: payload }) });
        msg.style.color = '#15803d';
        msg.textContent = 'Preferences saved!';
        SaicCore.toast('Notification preferences saved!');
      } catch (err) {
        msg.style.color = '#b91c1c';
        msg.textContent = err.message;
      }
    };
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
        <div class="card"><div class="saic-table-region" role="region" aria-label="Attendance records" tabindex="0"><table><thead><tr><th>Date</th><th>Subject</th><th>Status</th><th>Remarks</th></tr></thead><tbody>
          ${data.records.map((r) => `<tr><td>${esc(r.session_date)}</td><td>${esc(r.subject_code)} ${esc(r.subject_name)}</td><td><span class="badge ${r.status === 'PRESENT' ? 'badge-ok' : r.status === 'ABSENT' ? 'badge-err' : 'badge-warn'}">${esc(r.status)}</span></td><td>${esc(r.remarks || '-')}</td></tr>`).join('') || '<tr><td colspan="4">No attendance records yet</td></tr>'}
        </tbody></table></div></div>`;
      return;
    }

    const classes = await api('teachers/me/assignments');
    content.innerHTML = `
      <div class="card">
        <h3>Record Class Attendance</h3>
        <div class="form-row">
          <label class="saic-field"><span>Class</span><select id="att-offering">${classes.items.map((c) => `<option value="${c.subject_offering_id}" data-sec="${c.section_id}">${esc(c.subject_code)} — ${esc(c.section_code)}</option>`).join('')}</select></label>
          <label class="saic-field"><span>Date</span><input type="date" id="att-date" value="${new Date().toISOString().slice(0, 10)}" /></label>
          <button class="btn btn-primary btn-sm" id="load-roster-btn">Load Students</button>
        </div>
        <div id="att-feedback" class="saic-inline-feedback" role="status" hidden></div>
        <div id="roster-area"></div>
      </div>`;

    const offeringSelect = document.getElementById('att-offering');
    offeringSelect.addEventListener('change', () => {
      document.getElementById('roster-area').replaceChildren();
      SaicCore.setInlineFeedback(document.getElementById('att-feedback'));
    });
    document.getElementById('load-roster-btn').disabled = !offeringSelect.options.length;
    document.getElementById('load-roster-btn').onclick = async () => {
      const sel = document.getElementById('att-offering');
      const opt = sel.options[sel.selectedIndex];
      if (!opt) return;
      const offeringId = opt.value;
      const area = document.getElementById('roster-area');
      const feedback = document.getElementById('att-feedback');
      const loadButton = document.getElementById('load-roster-btn');
      loadButton.disabled = true;
      SaicCore.setInlineFeedback(feedback, 'Loading students…');
      let roster;
      try {
        roster = await api(`teachers/me/classes/${opt.dataset.sec}`);
        SaicCore.setInlineFeedback(feedback);
      } catch (err) {
        SaicCore.setInlineFeedback(feedback, err.message, 'err');
        return;
      } finally {
        loadButton.disabled = false;
      }
      if (sel.value !== offeringId || !area.isConnected) return;
      area.innerHTML = `
        <form id="att-submit-form" style="margin-top:12px;">
          <div class="saic-table-region" role="region" aria-label="Class roster" tabindex="0"><table><thead><tr><th>Student ID</th><th>Name</th><th>Status</th></tr></thead><tbody>
            ${roster.students.map((s) => `<tr><td>${esc(s.student_id_number)}</td><td>${esc(s.full_name)}</td><td><select data-sid="${s.student_profile_id}"><option>PRESENT</option><option>ABSENT</option><option>LATE</option><option>EXCUSED</option></select></td></tr>`).join('') || '<tr><td colspan="3">No verified students in this section</td></tr>'}
          </tbody></table></div>
          <button type="submit" class="btn btn-primary btn-sm" style="margin-top:12px;" ${roster.students.length ? '' : 'disabled'}>Save Attendance Session</button>
        </form>`;
      document.getElementById('att-submit-form').onsubmit = async (e) => {
        e.preventDefault();
        const records = [...area.querySelectorAll('select[data-sid]')].map((s) => ({
          studentProfileId: s.dataset.sid,
          status: s.value,
        }));
        const submit = e.currentTarget.querySelector('button[type="submit"]');
        submit.disabled = true;
        SaicCore.setInlineFeedback(feedback, 'Saving attendance…');
        try {
          await api('teachers/me/attendance/sessions', {
            method: 'POST',
            body: JSON.stringify({
              subjectOfferingId: offeringId,
              sessionDate: document.getElementById('att-date').value,
              records,
            }),
          });
          SaicCore.setInlineFeedback(feedback, 'Attendance saved!', 'ok');
        } catch (err) {
          SaicCore.setInlineFeedback(feedback, err.message, 'err');
        } finally {
          submit.disabled = false;
        }
      };
    };
  },

  async notices() {
    titleEl.textContent = 'Institutional Notices';
    const data = await api(isTeacher ? 'teachers/me/notices' : 'students/me/notices');
    const items = data.items || [];
    window._portalNoticesCache = items;
    const readIds = getReadNoticeIds();
    const prioClass = (p) => (p === 'URGENT' ? 'badge-err' : p === 'HIGH' ? 'badge-warn' : '');
    content.innerHTML = `<div style="display:flex;flex-direction:column;gap:12px;">
      ${items.map((n) => {
        const isUnread = !readIds.has(n.id);
        return `
        <div class="card" style="${isUnread ? 'border-color:#ef4444;' : ''}">
          <div style="display:flex;justify-content:space-between;gap:8px;align-items:center;flex-wrap:wrap;">
            <h3 style="margin:0;display:flex;align-items:center;gap:8px;">
              ${isUnread ? '<span title="Unread notice" style="display:inline-block;width:10px;height:10px;border-radius:50%;background:#ef4444;box-shadow:0 0 0 3px rgba(239,68,68,0.22);flex-shrink:0;"></span>' : ''}
              <span>${esc(n.title)}</span>
            </h3>
            <div style="display:flex;gap:6px;align-items:center;">
              ${isUnread ? '<span class="badge badge-err">NEW</span>' : ''}
              <span class="badge ${prioClass(n.priority)}">${esc(n.priority)}</span>
            </div>
          </div>
          <p style="margin-top:8px;white-space:pre-line;color:var(--saic-muted);">${esc(String(n.body || '').slice(0, 220))}${String(n.body || '').length > 220 ? '…' : ''}</p>
          <div style="display:flex;gap:8px;flex-wrap:wrap;margin-top:10px;">
            <button class="btn btn-primary btn-sm" data-portal-act="viewNoticeDetails" data-id="${esc(n.id)}">Open Notice Pop-Up</button>
            ${n.attachment_storage_key ? `<button class="btn btn-outline btn-sm" data-portal-act="openSignedDownload" data-endpoint="notices/${esc(n.id)}/download">Download Attachment</button>` : ''}
          </div>
        </div>`;
      }).join('') || '<div class="card">No published notices yet.</div>'}
    </div>`;
    refreshPortalUnreadIndicators(false);
  },

  async materials() {
    titleEl.textContent = 'Study Materials';
    const [data, classes] = await Promise.all([
      api(isTeacher ? 'teachers/me/materials' : 'students/me/materials'),
      isTeacher ? api('teachers/me/assignments') : Promise.resolve({ items: [] }),
    ]);
    window._portalMaterialsCache = data.items || [];
    const teacherUpload = isTeacher
      ? `<div class="card" style="margin-bottom:18px;">
          <h3>Upload Study Material</h3>
          <form id="mat-form">
            <div class="form-row">
              <select name="subjectOfferingId" required>
                ${classes.items.map((c) => `<option value="${c.subject_offering_id}">${esc(c.subject_code)} ${esc(c.subject_name)} — ${esc(c.section_code)}</option>`).join('') || '<option value="">No assigned classes</option>'}
              </select>
              <input name="title" placeholder="Material Title *" required />
              <input type="file" name="file" required />
            </div>
            <input name="description" placeholder="Short description (optional)" style="margin-bottom:10px;" />
            <button type="submit" class="btn btn-primary btn-sm">Upload Material</button>
          </form>
        </div>`
      : '';
    content.innerHTML = `${teacherUpload}
      <div class="card"><table><thead><tr><th>Title</th><th>Subject</th><th>File</th><th>Actions</th></tr></thead><tbody>
        ${data.items.map((m) => `<tr><td><strong>${esc(m.title)}</strong></td><td>${esc(m.subject_code)}</td><td>${esc(m.file_name)}</td><td style="display:flex;gap:6px;flex-wrap:wrap;"><button class="btn btn-outline btn-sm" data-portal-act="viewMaterialDetails" data-id="${esc(m.id)}">Details</button><button class="btn btn-primary btn-sm" data-portal-act="openSignedDownload" data-endpoint="materials/${esc(m.id)}/download">Download</button></td></tr>`).join('') || '<tr><td colspan="4">No study materials yet</td></tr>'}
      </tbody></table></div>`;
    const mf = document.getElementById('mat-form');
    if (mf) {
      mf.onsubmit = async (e) => {
        e.preventDefault();
        const saved = await SaicCore.runFormAction(mf, () =>
          api('teachers/me/materials', { method: 'POST', body: new FormData(mf) }),
          { pending: 'Uploading…', success: 'Material uploaded.' });
        if (saved) { SaicCore.toast('Study material uploaded!'); loadTab('materials'); }
      };
    }
  },

  async assignments() {
    titleEl.textContent = 'Assignments';
    const [data, classes] = await Promise.all([
      api(isTeacher ? 'teachers/me/assignments/list' : 'students/me/assignments'),
      isTeacher ? api('teachers/me/assignments') : Promise.resolve({ items: [] }),
    ]);
    window._portalAssignmentsCache = data.items || [];
    const teacherCreate = isTeacher
      ? `<div class="card" style="margin-bottom:18px;">
          <h3>Create New Assignment</h3>
          <form id="asgn-create-form">
            <div class="form-row">
              <select name="subjectOfferingId" required>
                ${classes.items.map((c) => `<option value="${c.subject_offering_id}">${esc(c.subject_code)} ${esc(c.subject_name)} — ${esc(c.section_code)}</option>`).join('') || '<option value="">No assigned classes</option>'}
              </select>
              <input name="title" placeholder="Assignment Title *" required />
              <input name="dueAtUtc" type="datetime-local" required />
              <input name="maxMarks" type="number" value="100" min="1" placeholder="Max Marks" style="max-width:110px;" />
            </div>
            <textarea name="instructions" rows="2" placeholder="Instructions for students..." style="margin-bottom:10px;"></textarea>
            <div class="form-row" style="align-items:center;">
              <input type="file" name="file" />
              <button type="submit" class="btn btn-primary btn-sm">Publish Assignment</button>
            </div>
          </form>
        </div>`
      : '';
    content.innerHTML = `${teacherCreate}<div style="display:flex;flex-direction:column;gap:12px;">
      ${data.items.map((a) => `
        <div class="card">
          <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;">
            <h3 style="margin:0;">${esc(a.title)} (${esc(a.subject_code)})</h3>
            <div style="display:flex;gap:8px;align-items:center;">
              <span class="badge">Due: ${esc(String(a.due_at).slice(0, 16))} · Max ${a.max_marks}</span>
              <button class="btn btn-outline btn-sm" data-portal-act="viewAssignmentDetails" data-id="${esc(a.id)}">Details</button>
            </div>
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

    const cf = document.getElementById('asgn-create-form');
    if (cf) {
      cf.onsubmit = async (e) => {
        e.preventDefault();
        const saved = await SaicCore.runFormAction(cf, async () => {
          const fd = new FormData(cf);
          const rawDue = fd.get('dueAtUtc');
          if (rawDue) fd.set('dueAtUtc', new Date(String(rawDue)).toISOString());
          await api('teachers/me/assignments', { method: 'POST', body: fd });
        }, { success: 'Assignment published.' });
        if (saved) loadTab('assignments');
      };
    }

    document.querySelectorAll('.sub-form').forEach((form) => {
      form.onsubmit = async (e) => {
        e.preventDefault();
        await SaicCore.runFormAction(form, () =>
          api(`students/me/assignments/${form.dataset.id}/submit`, {
            method: 'POST', body: new FormData(form),
          }), { pending: 'Submitting…', success: 'Assignment submitted.' });
      };
    });
  },

  async results() {
    titleEl.textContent = 'Semester Results & Exams';
    if (isTeacher) {
      const [exams, classes] = await Promise.all([api('teachers/me/exams'), api('teachers/me/assignments')]);
      const secByOffering = Object.fromEntries(classes.items.map((c) => [c.subject_offering_id, c.section_id]));
      content.innerHTML = `
        <div class="card" style="margin-bottom:18px;">
          <h3>Exams &amp; Marks Entry</h3>
          <table><thead><tr><th>Exam</th><th>Subject</th><th>Section</th><th>Max Marks</th><th>Status</th><th>Action</th></tr></thead><tbody>
            ${exams.items.map((e) => `
              <tr>
                <td>${esc(e.title)}</td>
                <td>${esc(e.subject_code)}</td>
                <td>${esc(e.section_code)}</td>
                <td>${e.max_marks}</td>
                <td><span class="badge">${esc(e.status)}</span></td>
                <td><button class="btn btn-sm btn-primary" data-portal-act="openExamMarks" data-exam-id="${esc(e.id)}" data-sec-id="${esc(secByOffering[e.subject_offering_id] || '')}" data-title="${esc(e.title)}" data-max="${esc(e.max_marks)}">Enter Marks</button></td>
              </tr>`).join('') || '<tr><td colspan="6">No exams yet</td></tr>'}
          </tbody></table>
        </div>`;
      return;
    }
    const [resData, examsData] = await Promise.all([api('students/me/results'), api('students/me/exams')]);
    const savedRoll = String(currentUser.studentIdNumber || '').trim();
    const isBoardRoll = /^\d{6,10}$/.test(savedRoll);
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:10px;margin-bottom:10px;">
          <div>
            <h3 style="margin:0;">BTEB Diploma Board Result ${isBoardRoll ? `(Roll: ${esc(savedRoll)})` : ''}</h3>
            <p style="font-size:13px;color:var(--saic-muted);margin-top:2px;">
              ${isBoardRoll ? 'Auto-fetched using the Board Roll saved in your profile.' : 'Save your 6–10 digit BTEB Board Roll in My Profile (or below) to auto-load your board results here.'}
            </p>
          </div>
          <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;">
            <select id="bteb-reg-sel" style="width:auto;padding:6px 10px;font-size:12.5px;">
              <option value="2022" selected>Reg 2022</option>
              <option value="2016">Reg 2016</option>
              <option value="2010">Reg 2010</option>
            </select>
            <a href="${SaicCore.basePath}/board-results" class="btn btn-outline btn-sm">Full Lookup ↗</a>
          </div>
        </div>
        ${
          !isBoardRoll
            ? `<form id="quick-roll-form" style="display:flex;gap:8px;flex-wrap:wrap;margin-top:8px;">
                <input name="boardRoll" required pattern="\\d{6,10}" placeholder="Enter 6–10 digit BTEB Board Roll (e.g. 700123)" style="flex:1;min-width:220px;" />
                <button type="submit" class="btn btn-primary btn-sm">Save Roll &amp; Auto-Find Result</button>
              </form>`
            : ''
        }
        <div id="auto-board-result-box" style="margin-top:10px;">${isBoardRoll ? 'Looking up official BTEB result for Roll ' + esc(savedRoll) + '...' : ''}</div>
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

    const fetchAutoBoardResult = async (roll) => {
      const box = document.getElementById('auto-board-result-box');
      const reg = document.getElementById('bteb-reg-sel')?.value || '2022';
      if (!box || !/^\d{6,10}$/.test(roll)) return;
      box.innerHTML = `<div style="font-size:13px;color:var(--saic-muted);">Fetching official BTEB result for Roll <strong>${esc(roll)}</strong> (Reg ${esc(reg)})...</div>`;
      try {
        const b = await api(`board-results/lookup?roll=${encodeURIComponent(roll)}&curriculum=diploma_in_engineering&regulation=${encodeURIComponent(reg)}`);
        const semRows = (b.semesterResults || [])
          .map((s) => {
            const sem = s.semester || s.term || '-';
            const res = s.exam_results?.[0] || s;
            const gpa = res.gpa ?? res.cgpa ?? '-';
            const passed = res.passed === false ? 'Referred' : 'Passed';
            return `<tr><td>Semester ${esc(sem)}</td><td><strong>${esc(gpa)}</strong></td><td><span class="badge ${passed === 'Passed' ? 'badge-ok' : 'badge-warn'}">${passed}</span></td></tr>`;
          })
          .join('');
        const failed = (b.currentFailedSubjects || []).map((f) => `${f.subject_code || ''} ${f.subject_name || f}`).filter(Boolean);
        box.innerHTML = `
          <div style="font-size:13px;margin-bottom:8px;">
            <strong>Roll:</strong> <span class="mono">${esc(b.roll)}</span> &nbsp;|&nbsp;
            <strong>Institute:</strong> ${esc(b.institute?.name || 'SIMT')} &nbsp;|&nbsp;
            <strong>Regulation:</strong> ${esc(b.regulation)}
          </div>
          ${semRows ? `<table><thead><tr><th>Semester</th><th>GPA</th><th>Status</th></tr></thead><tbody>${semRows}</tbody></table>` : '<p>Result record loaded, no semester GPA rows yet.</p>'}
          ${failed.length ? `<div class="alert alert-warn" style="margin-top:10px;"><strong>Referred Subjects:</strong> ${esc(failed.join(', '))}</div>` : ''}`;
      } catch (err) {
        box.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
      }
    };

    if (isBoardRoll) {
      fetchAutoBoardResult(savedRoll);
      document.getElementById('bteb-reg-sel')?.addEventListener('change', () => fetchAutoBoardResult(savedRoll));
    }

    const qf = document.getElementById('quick-roll-form');
    if (qf) {
      qf.onsubmit = async (e) => {
        e.preventDefault();
        const roll = String(new FormData(qf).get('boardRoll') || '').trim();
        const res = await api('auth/me/profile', { method: 'PATCH', body: JSON.stringify({ boardRoll: roll }) });
        currentUser = res.user;
        localStorage.setItem('saic_user', JSON.stringify(currentUser));
        loadTab('results', false);
      };
    }
  },

  async classes() {
    titleEl.textContent = 'My Classes & Student Roster';
    const classes = await api('teachers/me/assignments');
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Assigned Offerings (${classes.items.length})</h3>
        <table><thead><tr><th>Subject</th><th>Section</th><th>Term</th><th>Action</th></tr></thead><tbody>
          ${classes.items.map((c) => `<tr><td>${esc(c.subject_code)} — ${esc(c.subject_name)}</td><td>${esc(c.section_code)} (${esc(c.section_name)})</td><td>${esc(c.term_name)}</td><td><button class="btn btn-sm btn-outline" data-portal-act="loadClassRoster" data-sec-id="${esc(c.section_id)}" data-sec-code="${esc(c.section_code)}">View Students</button></td></tr>`).join('') || '<tr><td colspan="4">No classes assigned yet</td></tr>'}
        </tbody></table>
      </div>`;
  },

  async guideStudents() {
    titleEl.textContent = 'Guide Teacher — Student Info & Accounts';
    const [preData, acad] = await Promise.all([
      api('teachers/me/students/pre-registered'),
      api('academics/catalog'),
    ]);
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Add Student Information / Create Student Account</h3>
        <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 12px;">
          Fill up student information by College Student ID / Roll so students can auto-fill on registration (just Gmail &amp; Password), or check the box to create their verified account right now.
        </p>
        <form id="gt-student-form">
          <div class="form-row">
            <input name="studentIdNumber" placeholder="College Student ID / Roll *" required />
            <input name="fullName" placeholder="Full Name *" required />
            <input name="phone" placeholder="Phone (optional)" />
            <input name="guardianPhone" placeholder="Guardian Phone (optional)" />
          </div>
          <div class="form-row">
            <select name="programId" id="gt-prog" required></select>
            <select name="departmentId" id="gt-dept" required></select>
            <select name="sessionId" id="gt-sess" required></select>
            <select name="batchId" id="gt-batch" required></select>
            <select name="sectionId" id="gt-sec" required></select>
          </div>
          <label style="display:flex;align-items:center;gap:8px;font-size:13px;font-weight:600;margin:8px 0;">
            <input type="checkbox" id="gt-create-acc" style="width:auto;" />
            Also create verified login account for student now (Gmail &amp; Password)
          </label>
          <div id="gt-acc-fields" class="form-row" style="display:none;">
            <input name="email" type="email" placeholder="Student Gmail / Email" />
            <input name="password" type="password" minlength="10" placeholder="Initial Password (min 10 chars)" />
          </div>
          <div style="display:flex;align-items:center;gap:10px;margin-top:6px;">
            <button type="submit" class="btn btn-primary btn-sm">Save Student</button>
            <span id="gt-msg" style="font-size:12.5px;"></span>
          </div>
        </form>
      </div>
      <div class="card">
        <h3>Pre-Registered Student Records (${preData.items.length})</h3>
        <table>
          <thead><tr><th>Roll / ID</th><th>Name</th><th>Cohort</th><th>Phone</th><th>Status</th><th>Action</th></tr></thead>
          <tbody>
            ${preData.items.map((p) => `
              <tr>
                <td><strong>${esc(p.student_id_number)}</strong></td>
                <td>${esc(p.full_name)}</td>
                <td>${esc(p.department_code)} · ${esc(p.session_code)} · ${esc(p.batch_code)}/${esc(p.section_code)}</td>
                <td>${esc(p.phone || '-')}</td>
                <td>${p.claimed_by_user_id ? `<span class="badge badge-ok">Active (${esc(p.claimed_email || 'Claimed')})</span>` : '<span class="badge badge-warn">Waiting for Student</span>'}</td>
                <td>
                  ${!p.claimed_by_user_id ? `<button class="btn btn-sm btn-primary" data-portal-act="gtCreateAccount" data-sid="${esc(p.student_id_number)}" data-name="${esc(p.full_name)}">Create Account</button>` : '—'}
                </td>
              </tr>`).join('') || '<tr><td colspan="6">No student records added yet</td></tr>'}
          </tbody>
        </table>
      </div>`;

    const progEl = document.getElementById('gt-prog');
    const deptEl = document.getElementById('gt-dept');
    const sessEl = document.getElementById('gt-sess');
    const batchEl = document.getElementById('gt-batch');
    const secEl = document.getElementById('gt-sec');
    const fillSel = (el, list, fn, empty) => {
      el.innerHTML = list.length ? list.map((x) => `<option value="${x.id}">${esc(fn(x))}</option>`).join('') : `<option value="">${empty}</option>`;
    };
    const syncSections = () => {
      const secs = acad.sections.filter((s) => s.batch_id === batchEl.value);
      fillSel(secEl, secs.length ? secs : acad.sections, (s) => `${s.code} — ${s.name}`, 'No sections');
    };
    const syncBatches = () => {
      const exact = acad.batches.filter((b) => b.department_id === deptEl.value && b.session_id === sessEl.value);
      const list = exact.length ? exact : acad.batches.filter((b) => b.department_id === deptEl.value);
      fillSel(batchEl, list.length ? list : acad.batches, (b) => `${b.code} — ${b.name}`, 'No batches');
      syncSections();
    };
    const syncProg = () => {
      const depts = acad.departments.filter((d) => d.program_id === progEl.value);
      const sess = acad.sessions.filter((s) => s.program_id === progEl.value);
      fillSel(deptEl, depts.length ? depts : acad.departments, (d) => `${d.code} — ${d.name}`, 'No departments');
      fillSel(sessEl, sess.length ? sess : acad.sessions, (s) => `${s.code} — ${s.name}`, 'No sessions');
      syncBatches();
    };
    fillSel(progEl, acad.programs, (p) => `${p.code} — ${p.name}`, 'No programs');
    progEl.onchange = syncProg;
    deptEl.onchange = syncBatches;
    sessEl.onchange = syncBatches;
    batchEl.onchange = syncSections;
    syncProg();

    const cb = document.getElementById('gt-create-acc');
    const accBox = document.getElementById('gt-acc-fields');
    cb.onchange = () => {
      accBox.style.display = cb.checked ? '' : 'none';
      accBox.querySelectorAll('input').forEach((i) => { i.required = cb.checked; });
    };

    document.getElementById('gt-student-form').onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('gt-msg');
      msg.textContent = 'Saving...';
      try {
        const payload = Object.fromEntries(new FormData(e.target).entries());
        payload.createAccount = cb.checked;
        if (!payload.createAccount) {
          delete payload.email;
          delete payload.password;
        }
        await api('teachers/me/students/pre-register', { method: 'POST', body: JSON.stringify(payload) });
        loadTab('guideStudents');
      } catch (err) {
        msg.style.color = '#b91c1c';
        msg.textContent = err.message;
      }
    };
  },

  async teachers() {
    titleEl.textContent = 'Faculty Directory';
    const data = await api('students/me/teachers');
    content.innerHTML = `<div class="card"><table><thead><tr><th>Name</th><th>Designation</th><th>Department</th><th>Qualification</th></tr></thead><tbody>
      ${data.items.map((t) => `<tr><td>${esc(t.full_name)}</td><td>${esc(t.designation)}</td><td>${esc(t.department_code)} — ${esc(t.department_name)}</td><td>${esc(t.qualification || '-')}</td></tr>`).join('') || '<tr><td colspan="4">No faculty listed yet</td></tr>'}
    </tbody></table></div>`;
  },

  async messages() {
    titleEl.textContent = 'Campus Messages';
    const data = await api('messages/contacts');
    const contacts = data.contacts || [];
    content.innerHTML = `
      <div class="grid-2" style="align-items:start;">
        <div class="card">
          <h3>Contacts (${contacts.length})</h3>
          <input id="msg-contact-search" type="search" placeholder="Search by Unique ID or name..." style="margin:8px 0 12px;" />
          <div id="msg-contact-list" style="display:flex;flex-direction:column;gap:6px;max-height:420px;overflow-y:auto;">
            ${contacts
              .map(
                (c) => `
              <button type="button" class="btn btn-outline" data-search="${esc(`${c.uniqueId} ${c.fullName} ${c.subtitle}`).toLowerCase()}"
                style="justify-content:space-between;border-radius:10px;text-align:left;padding:10px 12px;"
                data-portal-act="openPortalThread" data-uid="${esc(c.userId)}" data-name="${esc(c.fullName)}">
                <span>
                  <strong style="display:block;font-size:13.5px;">${esc(c.fullName)}</strong>
                  <small style="color:var(--saic-muted);font-weight:500;">${esc(c.subtitle)}${c.uniqueId ? ` · ${esc(c.uniqueId)}` : ''}</small>
                </span>
                ${c.unreadCount ? `<span style="display:inline-flex;align-items:center;gap:5px;"><span style="width:9px;height:9px;border-radius:50%;background:#ef4444;display:inline-block;box-shadow:0 0 0 2px rgba(239,68,68,0.25);"></span><span class="badge badge-err">${c.unreadCount} new</span></span>` : ''}
              </button>`,
              )
              .join('') || '<p>No contacts available yet.</p>'}
          </div>
        </div>
        <div class="card" id="msg-thread-box">
          <h3>Conversation</h3>
          <p style="margin-top:8px;">Select a contact on the left to start messaging. Messages sync live with the mobile app.</p>
        </div>
      </div>`;
    document.getElementById('msg-contact-search').oninput = (e) => {
      const q = e.target.value.trim().toLowerCase();
      document.querySelectorAll('#msg-contact-list button[data-search]').forEach((b) => {
        b.style.display = !q || b.dataset.search.includes(q) ? 'flex' : 'none';
      });
    };
  },

  async notifications() {
    titleEl.textContent = 'Notifications & Preferences';
    const [data, prefsData] = await Promise.all([api('notifications'), api('notifications/preferences')]);
    const categories = ['GENERAL', 'NOTICE', 'ATTENDANCE', 'ASSIGNMENT', 'RESULT'];
    const prefMap = Object.fromEntries((prefsData.preferences || []).map((p) => [p.category, p]));
    content.innerHTML = `
      <div style="margin-bottom:12px;"><button class="btn btn-outline btn-sm" id="read-all-btn">Mark All as Read</button></div>
      <div style="display:flex;flex-direction:column;gap:10px;margin-bottom:20px;">
        ${data.items.map((n) => `<div class="card" style="${n.is_read ? 'opacity:0.75;' : 'border-left:4px solid var(--saic-primary);'}"><h3>${esc(n.title)}</h3><p>${esc(n.body)}</p></div>`).join('') || '<div class="card">No notifications yet.</div>'}
      </div>
      <div class="card">
        <h3>Notification Preferences</h3>
        <form id="notif-pref-form">
          <table>
            <thead><tr><th>Category</th><th>In-App</th><th>Push</th><th>Email</th></tr></thead>
            <tbody>
              ${categories.map((cat) => {
                const p = prefMap[cat] || { in_app_enabled: 1, push_enabled: 1, email_enabled: 1 };
                return `<tr>
                  <td><strong>${cat}</strong></td>
                  <td><input type="checkbox" data-cat="${cat}" data-k="inAppEnabled" ${p.in_app_enabled ? 'checked' : ''} style="width:auto;" /></td>
                  <td><input type="checkbox" data-cat="${cat}" data-k="pushEnabled" ${p.push_enabled ? 'checked' : ''} style="width:auto;" /></td>
                  <td><input type="checkbox" data-cat="${cat}" data-k="emailEnabled" ${p.email_enabled ? 'checked' : ''} style="width:auto;" /></td>
                </tr>`;
              }).join('')}
            </tbody>
          </table>
          <button type="submit" class="btn btn-primary btn-sm" style="margin-top:12px;">Save Preferences</button>
        </form>
      </div>`;
    document.getElementById('read-all-btn').onclick = async () => {
      await api('notifications/read-all', { method: 'POST' });
      loadTab('notifications');
    };
    document.getElementById('notif-pref-form').onsubmit = async (e) => {
      e.preventDefault();
      const preferences = categories.map((cat) => {
        const getVal = (k) => Boolean(document.querySelector(`input[data-cat="${cat}"][data-k="${k}"]`)?.checked);
        return { category: cat, inAppEnabled: getVal('inAppEnabled'), pushEnabled: getVal('pushEnabled'), emailEnabled: getVal('emailEnabled') };
      });
      await SaicCore.runFormAction(e.currentTarget, () =>
        api('notifications/preferences', { method: 'PUT', body: JSON.stringify({ preferences }) }),
        { success: 'Notification preferences saved.' });
    };
  },

  async profile() {
    titleEl.textContent = 'My Profile & Digital ID Card';
    const [reqData, catalog] = await Promise.all([
      api('auth/me/profile-update-request').catch(() => null),
      api('academics/catalog').catch(() => ({ programs: [], departments: [], sessions: [], terms: [], batches: [], sections: [], branches: [] })),
    ]);
    const u = currentUser;
    const isAdminUser = u.roles.includes('ADMIN') || u.roles.includes('SUPER_ADMIN');
    const locked = Boolean(u.idCardLocked) && !isAdminUser;
    const cp = reqData?.currentProfile || {};
    const pendingReq = reqData?.pendingRequest || null;
    const latestReq = reqData?.latestRequest || null;
    const prefill = { ...cp, ...(pendingReq?.requestedChanges || {}) };

    const bloodOptions = ['', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-']
      .map((bg) => `<option value="${bg}" ${(prefill.bloodGroup || u.bloodGroup || '') === bg ? 'selected' : ''}>${bg || 'Select Blood Group'}</option>`)
      .join('');
    const mkOpts = (list, selectedId, placeholder) =>
      `<option value="">${esc(placeholder)}</option>` +
      (list || []).map((item) => {
        const label = item.code ? `${item.code} — ${item.name}` : item.name;
        return `<option value="${esc(item.id)}" ${String(selectedId || '') === String(item.id) ? 'selected' : ''}>${esc(label)}</option>`;
      }).join('');

    const avatarHtml = u.avatarUrl
      ? `<img src="${esc(u.avatarUrl)}" alt="Profile Picture" style="width:74px;height:74px;border-radius:50%;object-fit:cover;border:2px solid var(--saic-primary);" />`
      : `<div style="width:74px;height:74px;border-radius:50%;background:var(--saic-primary);color:#fff;display:grid;place-items:center;font-size:26px;font-weight:800;">${esc((u.fullName || 'U')[0].toUpperCase())}</div>`;

    const deptDisplay = u.departmentCode ? `${u.departmentCode} - ${u.departmentName || ''}` : 'Not assigned';
    const sessionDisplay = u.sessionCode || (isTeacher ? (u.designation || 'Faculty') : 'Not assigned');
    const idDisplay = u.uniqueId || u.studentIdNumber || u.employeeCode || 'Pending';

    const statusBannerHtml = pendingReq
      ? `<div class="alert alert-warn" style="margin:8px 0 14px;">
          <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;">
            <strong>Pending Admin Approval</strong>
            <button type="button" class="btn btn-sm btn-outline" id="cancel-profile-req-btn" data-id="${esc(pendingReq.id)}">Cancel Request</button>
          </div>
          <p style="margin:6px 0 6px;font-size:12.5px;">Your submitted profile changes are waiting for admin review. Live profile info will update automatically once approved.</p>
          <ul style="margin:0;padding-left:18px;font-size:12px;">
            ${(pendingReq.diff || []).map((d) => `<li><strong>${esc(d.label)}:</strong> ${esc(d.oldValue || 'Empty')} → <strong>${esc(d.newValue || 'Clear')}</strong></li>`).join('')}
          </ul>
        </div>`
      : latestReq && latestReq.status === 'REJECTED'
        ? `<div class="alert alert-err" style="margin:8px 0 14px;">
            <strong>Last Profile Update Request Declined</strong>
            ${latestReq.reviewNotes ? `<div style="margin-top:4px;font-size:12.5px;">Admin note: ${esc(latestReq.reviewNotes)}</div>` : ''}
          </div>`
        : latestReq && latestReq.status === 'APPROVED'
          ? `<div class="alert alert-ok" style="margin:8px 0 14px;font-size:12.5px;">
              Last profile update request was approved on ${esc(String(latestReq.reviewedAt || '').slice(0, 10))}.
            </div>`
          : '';

    content.innerHTML = `
      <div class="grid-2" style="align-items:start;">
        <div class="card">
          <h3>Account Information</h3>
          ${statusBannerHtml}
          <div style="display:flex;align-items:center;gap:16px;margin:14px 0 16px;flex-wrap:wrap;">
            ${avatarHtml}
            <div style="flex:1;min-width:180px;">
              <div style="font-size:17px;font-weight:700;">${esc(u.fullName)}</div>
              <div style="font-size:13px;color:var(--saic-muted);">${esc(u.email)}</div>
              <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;">
                <span class="badge badge-ok">${esc(u.accountStatus)}</span>
                <span class="badge">ID: ${esc(idDisplay)}</span>
                ${u.bloodGroup ? `<span class="badge badge-err">Blood: ${esc(u.bloodGroup)}</span>` : ''}
                ${u.isGuideTeacher ? '<span class="badge badge-ok">Guide Teacher</span>' : ''}
              </div>
            </div>
          </div>

          <div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;padding:10px 12px;border-radius:10px;background:var(--saic-surface-alt);font-size:12.5px;margin-bottom:14px;">
            <div><strong>Department:</strong> ${esc(deptDisplay)}</div>
            <div><strong>ID No:</strong> <span class="mono">${esc(idDisplay)}</span></div>
            <div><strong>${isTeacher ? 'Designation' : 'Session'}:</strong> ${esc(sessionDisplay)}</div>
            <div><strong>Blood Group:</strong> ${esc(u.bloodGroup || 'Not set')}</div>
          </div>

          <form id="profile-avatar-form" style="margin-bottom:16px;padding:12px;border-radius:10px;background:var(--saic-surface-alt);">
            <label style="font-size:12px;font-weight:600;display:block;margin-bottom:6px;">Profile Picture (instant update)</label>
            <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;">
              <input type="file" name="avatar" accept=".jpg,.jpeg,.png,.webp" ${locked ? 'disabled' : 'required'} style="flex:1;min-width:180px;" />
              <button type="submit" class="btn btn-primary btn-sm" ${locked ? 'disabled' : ''}>Upload Photo</button>
            </div>
          </form>

          <form id="profile-info-form" style="display:flex;flex-direction:column;gap:10px;">
            <p style="font-size:12px;color:var(--saic-muted);margin:0;">Edit any personal or academic field below and submit for Admin review. Changes apply after Admin approval.</p>
            <div class="form-row">
              <div>
                <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Full Name</label>
                <input name="fullName" value="${esc(prefill.fullName || u.fullName || '')}" required />
              </div>
              <div>
                <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Blood Group</label>
                <select name="bloodGroup">${bloodOptions}</select>
              </div>
            </div>
            <div class="form-row">
              <div>
                <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Phone Number</label>
                <input name="phone" value="${esc(prefill.phone || u.phone || '')}" placeholder="01XXXXXXXXX" />
              </div>
              <div>
                <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Date of Birth</label>
                <input name="dateOfBirth" type="date" value="${esc(prefill.dateOfBirth || u.dateOfBirth || '')}" />
              </div>
            </div>
            <div class="form-row">
              <div>
                <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Address</label>
                <input name="address" value="${esc(prefill.address || u.address || '')}" placeholder="Mirpur-14, Dhaka" />
              </div>
              <div>
                <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Short Bio</label>
                <input name="bio" value="${esc(prefill.bio || u.bio || '')}" placeholder="Short note..." />
              </div>
            </div>
            ${
              !isTeacher
                ? `<div class="form-row">
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Student ID / BTEB Board Roll</label>
                      <input name="studentIdNumber" value="${esc(prefill.studentIdNumber || u.studentIdNumber || '')}" placeholder="e.g. 700123" />
                    </div>
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Guardian Phone</label>
                      <input name="guardianPhone" value="${esc(prefill.guardianPhone || '')}" placeholder="01XXXXXXXXX" />
                    </div>
                  </div>
                  <div class="form-row">
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Program</label>
                      <select name="programId">${mkOpts(catalog.programs, prefill.programId, 'Select Program')}</select>
                    </div>
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Department</label>
                      <select name="departmentId">${mkOpts(catalog.departments, prefill.departmentId, 'Select Department')}</select>
                    </div>
                  </div>
                  <div class="form-row">
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Session</label>
                      <select name="sessionId">${mkOpts(catalog.sessions, prefill.sessionId, 'Select Session')}</select>
                    </div>
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Batch</label>
                      <select name="batchId">${mkOpts(catalog.batches, prefill.batchId, 'Select Batch')}</select>
                    </div>
                  </div>
                  <div class="form-row">
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Section</label>
                      <select name="sectionId">${mkOpts(catalog.sections, prefill.sectionId, 'Select Section')}</select>
                    </div>
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Branch</label>
                      <select name="branchId">${mkOpts(catalog.branches, prefill.branchId, 'Select Branch')}</select>
                    </div>
                  </div>`
                : `<div class="form-row">
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Designation</label>
                      <input name="designation" value="${esc(prefill.designation || u.designation || '')}" placeholder="Lecturer / Instructor" />
                    </div>
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Qualification</label>
                      <input name="qualification" value="${esc(prefill.qualification || '')}" placeholder="BSc / MSc in Engineering" />
                    </div>
                  </div>
                  <div class="form-row">
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Employee Code</label>
                      <input name="employeeCode" value="${esc(prefill.employeeCode || u.employeeCode || '')}" placeholder="EMP-001" />
                    </div>
                    <div>
                      <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Department</label>
                      <select name="departmentId">${mkOpts(catalog.departments, prefill.departmentId, 'Select Department')}</select>
                    </div>
                  </div>
                  <div>
                    <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Branch</label>
                    <select name="branchId">${mkOpts(catalog.branches, prefill.branchId, 'Select Branch')}</select>
                  </div>`
            }
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Note for Admin (Optional)</label>
              <input name="reason" value="${esc(pendingReq?.reason || '')}" placeholder="e.g. Correcting spelling or updated phone number" />
            </div>
            <div style="display:flex;align-items:center;gap:10px;margin-top:4px;flex-wrap:wrap;">
              <button type="submit" class="btn btn-primary btn-sm">${pendingReq ? 'Update Pending Request' : 'Submit for Admin Approval'}</button>
              <span id="profile-save-msg" style="font-size:12.5px;"></span>
            </div>
          </form>
        </div>

        <div style="display:flex;flex-direction:column;gap:18px;">
          <div class="card">
            <h3>Digital College ID Card</h3>
            <div id="saic-id-card-preview" style="max-width:340px;margin:14px auto;border-radius:18px;overflow:hidden;border:1px solid var(--saic-border-strong);box-shadow:var(--saic-shadow-md);background:#fff;color:#1e293b;">
              <div style="background:linear-gradient(135deg,#3d4c22,#5e7337);padding:16px;text-align:center;color:#fff;">
                <img src="/assets/images/web-logo.svg" alt="SIMT Logo" style="width:44px;height:44px;margin:0 auto 6px;border-radius:10px;" />
                <div style="font-size:13px;font-weight:800;letter-spacing:.03em;line-height:1.25;">Saic Institute of Management &amp; Technology (SIMT)</div>
                <div style="font-size:11px;color:#fec868;font-weight:600;margin-top:3px;">${esc(u.branchName || 'Mirpur-14')} Campus · ${isTeacher ? 'FACULTY ID' : 'STUDENT ID'}</div>
              </div>
              <div style="padding:18px 18px 16px;text-align:center;">
                ${
                  u.avatarUrl
                    ? `<img src="${esc(u.avatarUrl)}" alt="Photo" style="width:92px;height:92px;border-radius:50%;object-fit:cover;border:3px solid #5e7337;margin:0 auto 10px;" />`
                    : `<div style="width:92px;height:92px;border-radius:50%;background:#5e7337;color:#fff;display:grid;place-items:center;font-size:32px;font-weight:800;margin:0 auto 10px;border:3px solid #fec868;">${esc((u.fullName || 'U')[0].toUpperCase())}</div>`
                }
                <div style="font-size:17px;font-weight:800;color:#0f172a;">${esc(u.fullName)}</div>
                <div style="font-size:12px;color:#5e7337;font-weight:700;margin-bottom:12px;">${esc(deptDisplay)}</div>
                <table style="width:100%;font-size:12.5px;text-align:left;background:#f8fafc;border-radius:10px;overflow:hidden;">
                  <tbody>
                    <tr><td style="padding:6px 10px;color:#64748b;">ID No</td><td style="padding:6px 10px;font-weight:700;" class="mono">${esc(idDisplay)}</td></tr>
                    <tr><td style="padding:6px 10px;color:#64748b;">${isTeacher ? 'Designation' : 'Session'}</td><td style="padding:6px 10px;font-weight:600;">${esc(sessionDisplay)}</td></tr>
                    <tr><td style="padding:6px 10px;color:#64748b;">Blood Group</td><td style="padding:6px 10px;font-weight:700;color:#b91c1c;">${esc(u.bloodGroup || 'Not Set')}</td></tr>
                  </tbody>
                </table>
              </div>
              <div style="background:#362e27;color:#e2e8f0;font-size:10.5px;text-align:center;padding:8px 12px;">
                ${u.idCardLocked ? '✓ Permanently Verified Digital ID · SAIC CAMPUS' : 'Preview Mode · Save Permanently to Lock ID Card'}
              </div>
            </div>

            <div style="display:flex;gap:8px;justify-content:center;flex-wrap:wrap;margin-top:12px;">
              <button type="button" class="btn btn-primary btn-sm" id="download-id-card-btn">Download ID Card (PNG)</button>
              <a class="btn btn-outline btn-sm" href="${SaicCore.basePath}/api/v1/auth/me/id-card/download">Download ID Card (PDF, print)</a>
              ${
                !u.idCardLocked
                  ? `<button type="button" class="btn btn-accent btn-sm" id="lock-id-card-btn">Save Permanently</button>`
                  : `<span class="badge badge-ok" style="padding:7px 12px;">Permanently Saved (Admin Only to Edit)</span>`
              }
            </div>
          </div>

          <div class="card">
            <h3>Change Password</h3>
            <form id="change-pw-form" style="display:flex;flex-direction:column;gap:10px;margin-top:10px;">
              <input name="currentPassword" type="password" required placeholder="Current Password" />
              <input name="newPassword" type="password" required minlength="10" placeholder="New Password (min 10 chars, letters + numbers)" />
              <button type="submit" class="btn btn-primary btn-sm">Change Password</button>
            </form>
          </div>
        </div>
      </div>`;

    document.getElementById('profile-avatar-form').onsubmit = async (e) => {
      e.preventDefault();
      try {
        const res = await api('auth/me/avatar', { method: 'POST', body: new FormData(e.target) });
        currentUser = res.user;
        localStorage.setItem('saic_user', JSON.stringify(currentUser));
        loadTab('profile', false);
      } catch (err) {
        alert(err.message);
      }
    };

    document.getElementById('cancel-profile-req-btn')?.addEventListener('click', async (e) => {
      const id = e.currentTarget.getAttribute('data-id');
      if (!confirm('Cancel your pending profile update request?')) return;
      try {
        await api(`auth/me/profile-update-request/${encodeURIComponent(id)}`, { method: 'DELETE' });
        SaicCore.toast('Pending request cancelled.');
        loadTab('profile', false);
      } catch (err) {
        alert(err.message);
      }
    });

    document.getElementById('profile-info-form').onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('profile-save-msg');
      msg.style.color = '';
      msg.textContent = 'Submitting for admin approval...';
      try {
        const payload = Object.fromEntries(new FormData(e.target).entries());
        const res = await api('auth/me/profile-update-request', { method: 'POST', body: JSON.stringify(payload) });
        SaicCore.toast(res.message || 'Submitted for admin approval.');
        loadTab('profile', false);
      } catch (err) {
        msg.style.color = '#b91c1c';
        msg.textContent = err.message;
      }
    };

    document.getElementById('lock-id-card-btn')?.addEventListener('click', async () => {
      if (!confirm('Permanently save your Digital ID Card? Once saved, ONLY an Admin or Super Admin can modify your Name, Photo, ID No, or Blood Group.')) {
        return;
      }
      try {
        const res = await api('auth/me/id-card/lock', { method: 'POST' });
        currentUser = res.user;
        localStorage.setItem('saic_user', JSON.stringify(currentUser));
        alert('ID Card permanently saved and locked!');
        loadTab('profile', false);
      } catch (err) {
        alert(err.message);
      }
    });

    document.getElementById('download-id-card-btn')?.addEventListener('click', () => {
      downloadIdCardPng(currentUser, { deptDisplay, sessionDisplay, idDisplay, isTeacher });
    });

    document.getElementById('change-pw-form').onsubmit = async (e) => {
      e.preventDefault();
      const body = Object.fromEntries(new FormData(e.target).entries());
      await api('auth/me/change-password', { method: 'POST', body: JSON.stringify(body) });
      alert('Password changed! Please sign in again.');
      SaicCore.clearSession();
      window.location.href = SaicCore.basePath + '/login';
    };
  },
};

async function downloadIdCardPng(u, meta) {
  const canvas = document.createElement('canvas');
  canvas.width = 640;
  canvas.height = 1000;
  const ctx = canvas.getContext('2d');

  // Card background
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, 640, 1000);

  // Header gradient
  const hdr = ctx.createLinearGradient(0, 0, 640, 260);
  hdr.addColorStop(0, '#3d4c22');
  hdr.addColorStop(1, '#5e7337');
  ctx.fillStyle = hdr;
  ctx.fillRect(0, 0, 640, 250);

  const loadImg = (src) =>
    new Promise((resolve) => {
      if (!src) return resolve(null);
      const img = new Image();
      img.crossOrigin = 'anonymous';
      img.onload = () => resolve(img);
      img.onerror = () => resolve(null);
      img.src = src;
    });

  const [logoImg, avatarImg] = await Promise.all([
    loadImg('/assets/images/saic-logo.png'),
    loadImg(u.avatarUrl),
  ]);

  if (logoImg) {
    ctx.drawImage(logoImg, 276, 26, 88, 88);
  }
  ctx.fillStyle = '#ffffff';
  ctx.font = 'bold 24px sans-serif';
  ctx.textAlign = 'center';
  ctx.fillText('Saic Institute of Management & Technology', 320, 154);
  ctx.fillStyle = '#fec868';
  ctx.font = 'bold 19px sans-serif';
  ctx.fillText(`${u.branchName || 'Mirpur-14'} Campus · ${meta.isTeacher ? 'FACULTY ID CARD' : 'STUDENT ID CARD'}`, 320, 192);

  // Avatar circle
  ctx.save();
  ctx.beginPath();
  ctx.arc(320, 360, 92, 0, Math.PI * 2);
  ctx.closePath();
  ctx.lineWidth = 8;
  ctx.strokeStyle = '#5e7337';
  ctx.stroke();
  ctx.clip();
  if (avatarImg) {
    ctx.drawImage(avatarImg, 228, 268, 184, 184);
  } else {
    ctx.fillStyle = '#5e7337';
    ctx.fillRect(228, 268, 184, 184);
    ctx.fillStyle = '#ffffff';
    ctx.font = 'bold 74px sans-serif';
    ctx.fillText((u.fullName || 'U')[0].toUpperCase(), 320, 386);
  }
  ctx.restore();

  // Name & Dept
  ctx.fillStyle = '#0f172a';
  ctx.font = 'bold 32px sans-serif';
  ctx.fillText(u.fullName || '', 320, 505);
  ctx.fillStyle = '#5e7337';
  ctx.font = 'bold 21px sans-serif';
  ctx.fillText(meta.deptDisplay, 320, 545);

  // Details box
  ctx.fillStyle = '#f8fafc';
  ctx.fillRect(54, 585, 532, 265);
  ctx.strokeStyle = '#e2e8f0';
  ctx.lineWidth = 2;
  ctx.strokeRect(54, 585, 532, 265);

  const rows = [
    ['ID No', meta.idDisplay],
    ['Department', meta.deptDisplay],
    [meta.isTeacher ? 'Designation' : 'Session', meta.sessionDisplay],
    ['Blood Group', u.bloodGroup || 'Not Set'],
  ];
  ctx.textAlign = 'left';
  rows.forEach(([k, v], i) => {
    const y = 638 + i * 58;
    ctx.fillStyle = '#64748b';
    ctx.font = '600 20px sans-serif';
    ctx.fillText(k, 80, y);
    ctx.fillStyle = k === 'Blood Group' ? '#b91c1c' : '#0f172a';
    ctx.font = 'bold 22px sans-serif';
    ctx.fillText(String(v).slice(0, 28), 240, y);
  });

  // Footer
  ctx.fillStyle = '#362e27';
  ctx.fillRect(0, 920, 640, 80);
  ctx.fillStyle = '#f8fafc';
  ctx.font = '600 18px sans-serif';
  ctx.textAlign = 'center';
  ctx.fillText(u.idCardLocked ? 'Verified Official Digital ID · SAIC CAMPUS' : 'SAIC CAMPUS Digital ID Preview', 320, 966);

  const link = document.createElement('a');
  link.download = `SAIC-ID-Card-${String(meta.idDisplay).replace(/[^A-Za-z0-9_-]/g, '')}.png`;
  link.href = canvas.toDataURL('image/png');
  link.click();
}

window.loadClassRoster = async (sectionId, sectionCode) => {
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: `Section ${sectionCode} — Student Roster`,
    subtitle: 'Verified students enrolled in this class section',
    backLabel: 'Back to My Classes',
    onBack: () => loadTab('classes'),
    bodyHtml: '<div class="card">Loading roster...</div>',
  });
  try {
    const data = await api(`teachers/me/classes/${sectionId}`);
    const body = document.getElementById('saic-subpage-body');
    body.innerHTML = `<div class="card">
      <h3>Students (${data.students.length})</h3>
      <table><thead><tr><th>Student ID / Roll</th><th>Full Name</th><th>Email</th></tr></thead><tbody>
        ${data.students.map((s) => `<tr><td><strong>${esc(s.student_id_number)}</strong></td><td>${esc(s.full_name)}</td><td>${esc(s.email)}</td></tr>`).join('') || '<tr><td colspan="3">No verified students in this section</td></tr>'}
      </tbody></table>
    </div>`;
  } catch (err) {
    const body = document.getElementById('saic-subpage-body');
    if (body) body.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
};

window.openExamMarks = async (examId, sectionId, title, maxMarks) => {
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: `Enter Marks — ${title}`,
    subtitle: `Maximum Marks: ${maxMarks}`,
    backLabel: 'Back to Exams',
    onBack: () => loadTab('results'),
    bodyHtml: sectionId
      ? '<div class="card">Loading students...</div>'
      : '<div class="alert alert-err">Unable to resolve section roster for this exam.</div>',
  });
  if (!sectionId) return;
  try {
    const roster = await api(`teachers/me/classes/${sectionId}`);
    const body = document.getElementById('saic-subpage-body');
    body.innerHTML = `<div class="card">
      <div id="marks-save-msg"></div>
      <form id="marks-entry-form">
        <table><thead><tr><th>Student ID</th><th>Name</th><th>Marks Obtained</th><th>Grade</th><th>GPA</th></tr></thead><tbody>
          ${roster.students.map((s) => `
            <tr>
              <td><strong>${esc(s.student_id_number)}</strong></td>
              <td>${esc(s.full_name)}</td>
              <td><input type="number" step="0.5" min="0" max="${maxMarks}" data-sid="${s.student_profile_id}" class="mk-score" placeholder="0–${maxMarks}" /></td>
              <td><input data-sid="${s.student_profile_id}" class="mk-grade" placeholder="e.g. A+" style="max-width:80px;" /></td>
              <td><input type="number" step="0.01" min="0" max="4" data-sid="${s.student_profile_id}" class="mk-gpa" placeholder="4.00" style="max-width:80px;" /></td>
            </tr>`).join('') || '<tr><td colspan="5">No verified students in this section</td></tr>'}
        </tbody></table>
        <div style="display:flex;gap:10px;margin-top:14px;">
          <button type="submit" class="btn btn-primary btn-sm">Save Exam Marks</button>
          <button type="button" class="btn btn-outline btn-sm" id="marks-cancel-btn">Cancel</button>
        </div>
      </form>
    </div>`;
    document.getElementById('marks-cancel-btn').onclick = () => loadTab('results');
    document.getElementById('marks-entry-form').onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('marks-save-msg');
      msg.innerHTML = '';
      const marks = [];
      body.querySelectorAll('.mk-score').forEach((inp) => {
        if (inp.value === '') return;
        const sid = inp.dataset.sid;
        const grade = body.querySelector(`.mk-grade[data-sid="${sid}"]`)?.value?.trim() || null;
        const gpaRaw = body.querySelector(`.mk-gpa[data-sid="${sid}"]`)?.value;
        marks.push({
          studentProfileId: sid,
          marksObtained: Number(inp.value),
          gradeLetter: grade,
          gradePoint: gpaRaw ? Number(gpaRaw) : null,
        });
      });
      if (!marks.length) {
        msg.innerHTML = '<div class="alert alert-err" style="margin-bottom:12px;">Enter at least one student mark.</div>';
        return;
      }
      try {
        await api(`exams/${examId}/marks`, { method: 'POST', body: JSON.stringify({ marks }) });
        msg.innerHTML = `<div class="alert alert-ok" style="margin-bottom:12px;">Saved marks for ${marks.length} student(s)!</div>`;
        setTimeout(() => loadTab('results'), 900);
      } catch (err) {
        msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:12px;">${esc(err.message)}</div>`;
      }
    };
  } catch (err) {
    const body = document.getElementById('saic-subpage-body');
    if (body) body.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
};

const portalMessageDrafts = new Map();

window.openPortalThread = async (peerUserId, peerName) => {
  const box = document.getElementById('msg-thread-box');
  box.innerHTML = `<div style="padding:12px;">Loading chat with ${esc(peerName)}...</div>`;
  try {
    const data = await api(`messages/thread/${peerUserId}`);
    refreshPortalUnreadIndicators(false);
    box.innerHTML = `
      <h3 style="margin-bottom:10px;">Chat with ${esc(data.peer.fullName)}</h3>
      <div id="msg-scroll" style="display:flex;flex-direction:column;gap:8px;max-height:340px;overflow-y:auto;padding:8px 2px;margin-bottom:12px;">
        ${data.messages
          .map(
            (m) => `
          <div class="workspace-message ${m.isMine ? 'workspace-message-mine' : ''}">
            <div>${esc(m.body)}</div>
            <div style="font-size:10.5px;opacity:0.75;margin-top:4px;">${esc(String(m.createdAt).slice(0, 16).replace('T', ' '))}</div>
          </div>`,
          )
          .join('') || '<p style="color:var(--saic-muted);">No messages yet. Say hello below!</p>'}
      </div>
      <form id="portal-send-msg-form" class="workspace-compose">
        <input name="body" required placeholder="Write a message..." autocomplete="off" style="flex:1;" />
        <button type="submit" class="btn btn-primary btn-sm">Send</button>
      </form>`;
    const sc = document.getElementById('msg-scroll');
    if (sc) sc.scrollTop = sc.scrollHeight;
    const form = document.getElementById('portal-send-msg-form');
    const input = form.elements.body;
    input.value = portalMessageDrafts.get(peerUserId) || '';
    input.addEventListener('input', () => portalMessageDrafts.set(peerUserId, input.value));
    form.onsubmit = async (e) => {
      e.preventDefault();
      const body = input.value.trim();
      if (!body) return;
      input.readOnly = true;
      const sent = await SaicCore.runFormAction(form, () =>
        api('messages/send', { method: 'POST', body: JSON.stringify({ recipientUserId: peerUserId, body }) }),
        { pending: 'Sending…', success: 'Message sent.' });
      input.readOnly = false;
      if (sent) {
        portalMessageDrafts.delete(peerUserId);
        if (form.isConnected) window.openPortalThread(peerUserId, peerName);
      }
    };
  } catch (err) {
    box.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
};

function getReadNoticeStorageKey() {
  return `saic_read_notices_${currentUser?.id || 'guest'}`;
}

function getReadNoticeIds() {
  try {
    const arr = JSON.parse(localStorage.getItem(getReadNoticeStorageKey()) || '[]');
    return new Set(Array.isArray(arr) ? arr : []);
  } catch {
    return new Set();
  }
}

function markNoticeRead(id) {
  const set = getReadNoticeIds();
  set.add(id);
  localStorage.setItem(getReadNoticeStorageKey(), JSON.stringify([...set]));
}

function setNavRedDot(tabId, hasUnread) {
  const btn = document.querySelector(`#portal-nav .nav-item[data-tab="${tabId}"]`);
  if (!btn) return;
  let dot = btn.querySelector('.saic-red-dot');
  if (hasUnread) {
    if (!dot) {
      dot = document.createElement('span');
      dot.className = 'saic-red-dot';
      dot.style.cssText = 'display:inline-block;width:9px;height:9px;border-radius:50%;background:#ef4444;margin-left:8px;vertical-align:middle;box-shadow:0 0 0 2px rgba(239,68,68,0.3);';
      btn.appendChild(dot);
    }
  } else if (dot) {
    dot.remove();
  }
}

function showNoticePopupModal(notice, onDismiss = null) {
  const isUrgent = notice.priority === 'URGENT';
  const isHigh = notice.priority === 'HIGH';
  const badgeCls = isUrgent ? 'badge-err' : isHigh ? 'badge-warn' : '';
  SaicCore.openModal({
    title: notice.title || 'Institutional Notice',
    subtitle: `Priority: ${notice.priority || 'NORMAL'}${notice.published_at ? ` · ${String(notice.published_at).slice(0, 10)}` : ''}`,
    bodyHtml: `
      <div style="display:flex;gap:8px;align-items:center;margin-bottom:12px;">
        <span class="badge ${badgeCls}">${esc(notice.priority || 'NORMAL')}</span>
        ${isUrgent || isHigh ? '<span class="badge badge-err">Important Announcement</span>' : ''}
      </div>
      <div style="white-space:pre-line;line-height:1.75;font-size:15px;">${esc(notice.body || '')}</div>`,
    footerHtml: `
      ${notice.attachment_storage_key ? `<button type="button" class="btn btn-outline btn-sm" data-portal-act="openSignedDownload" data-endpoint="notices/${esc(notice.id)}/download">Download Attachment</button>` : ''}
      <button type="button" class="btn btn-primary btn-sm" id="saic-notice-popup-ok">Got It (Mark Read)</button>`,
  });
  const okBtn = document.getElementById('saic-notice-popup-ok');
  if (okBtn) {
    okBtn.onclick = () => {
      markNoticeRead(notice.id);
      SaicCore.closeModal();
      refreshPortalUnreadIndicators(false);
      if (typeof onDismiss === 'function') onDismiss();
    };
  }
}

async function refreshPortalUnreadIndicators(autoPopupHighUrgent = false) {
  try {
    const [noticesRes, msgRes, notifRes] = await Promise.all([
      api(isTeacher ? 'teachers/me/notices' : 'students/me/notices').catch(() => ({ items: [] })),
      api('messages/unread-count').catch(() => ({ unreadCount: 0 })),
      api('notifications/unread-count').catch(() => ({ unreadCount: 0 })),
    ]);

    const notices = noticesRes?.items || [];
    window._portalNoticesCache = notices;
    const readIds = getReadNoticeIds();
    const unreadNotices = notices.filter((n) => !readIds.has(n.id));
    setNavRedDot('notices', unreadNotices.length > 0);
    setNavRedDot('messages', Number(msgRes?.unreadCount || 0) > 0);
    setNavRedDot('notifications', Number(notifRes?.unreadCount || 0) > 0);

    if (autoPopupHighUrgent && !window._highUrgentPopupShown) {
      const importantUnread = unreadNotices.filter((n) => n.priority === 'URGENT' || n.priority === 'HIGH');
      if (importantUnread.length > 0) {
        window._highUrgentPopupShown = true;
        const showNext = (idx) => {
          if (idx >= importantUnread.length) return;
          showNoticePopupModal(importantUnread[idx], () => showNext(idx + 1));
        };
        showNext(0);
      }
    }
  } catch {
    // ignore background poll errors
  }
}

window.viewPortalNoticeDetails = (id) => {
  const n = (window._portalNoticesCache || []).find((x) => x.id === id);
  if (!n) return SaicCore.toast('Notice not found.', 'err');
  markNoticeRead(n.id);
  showNoticePopupModal(n, () => {
    const activeNotices = document.querySelector('#portal-nav .nav-item[data-tab="notices"].active');
    if (activeNotices) loadTab('notices', false);
  });
};

window.viewPortalMaterialDetails = (id) => {
  const m = (window._portalMaterialsCache || []).find((x) => x.id === id);
  if (!m) return SaicCore.toast('Study material not found.', 'err');
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: m.title || 'Material Details',
    subtitle: `Subject: ${m.subject_code || '-'} · File: ${m.file_name || '-'}`,
    backLabel: 'Back to Study Materials',
    onBack: () => loadTab('materials'),
    actionsHtml: `<button type="button" class="btn btn-primary btn-sm" data-portal-act="openSignedDownload" data-endpoint="materials/${esc(m.id)}/download">Download File</button>`,
    bodyHtml: `
      <div class="card" style="max-width:740px;">
        <table><tbody>
          <tr><th style="width:180px;">Title</th><td><strong>${esc(m.title)}</strong></td></tr>
          <tr><th>Subject</th><td>${esc(m.subject_code || '-')} ${esc(m.subject_name || '')}</td></tr>
          <tr><th>File Name</th><td>${esc(m.file_name || '-')}</td></tr>
          <tr><th>Description</th><td>${esc(m.description || 'No additional notes provided.')}</td></tr>
        </tbody></table>
      </div>`,
  });
};

window.viewPortalAssignmentDetails = (id) => {
  const a = (window._portalAssignmentsCache || []).find((x) => x.id === id);
  if (!a) return SaicCore.toast('Assignment not found.', 'err');
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: a.title || 'Assignment Details',
    subtitle: `Subject: ${a.subject_code || '-'} · Due: ${String(a.due_at || '').slice(0, 16)} · Max Marks: ${a.max_marks}`,
    backLabel: 'Back to Assignments',
    onBack: () => loadTab('assignments'),
    bodyHtml: `
      <div class="card" style="max-width:760px;">
        <div style="display:flex;gap:8px;flex-wrap:wrap;margin-bottom:14px;">
          <span class="badge">${esc(a.subject_code || 'Subject')}</span>
          <span class="badge">Due: ${esc(String(a.due_at || '').slice(0, 16))}</span>
          <span class="badge badge-ok">Max Marks: ${esc(a.max_marks)}</span>
        </div>
        <h3 style="margin:0 0 8px;">Instructions</h3>
        <p style="white-space:pre-line;line-height:1.7;margin:0 0 18px;">${esc(a.instructions || 'Follow your class teacher instructions.')}</p>
        ${
          !isTeacher
            ? `<div id="asgn-detail-msg"></div>
               <form id="asgn-detail-submit" style="display:grid;gap:12px;">
                 <textarea name="textContent" rows="3" placeholder="Write your submission answer or note..."></textarea>
                 <input type="file" name="file" />
                 <div><button type="submit" class="btn btn-primary btn-sm">Submit Assignment</button></div>
               </form>`
            : `<p style="font-size:14px;">Total Student Submissions: <strong>${esc(a.submission_count ?? 0)}</strong></p>`
        }
      </div>`,
  });
  const form = document.getElementById('asgn-detail-submit');
  if (form) {
    form.onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('asgn-detail-msg');
      msg.innerHTML = '';
      try {
        await api(`students/me/assignments/${a.id}/submit`, { method: 'POST', body: new FormData(form) });
        SaicCore.toast('Assignment submitted!');
        loadTab('assignments');
      } catch (err) {
        msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
      }
    };
  }
};

window.gtCreateAccount = async (studentIdNumber, fullName) => {
  SaicCore.openModal({
    title: 'Create Verified Student Account',
    subtitle: `${fullName} · ID: ${studentIdNumber}`,
    size: 'sm',
    bodyHtml: `
      <div id="gt-acc-msg"></div>
      <form id="gt-acc-modal-form" style="display:grid;gap:12px;">
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Student Email (Gmail)</label>
          <input type="email" name="email" required placeholder="student@gmail.com" />
        </div>
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Initial Password</label>
          <input type="password" name="password" minlength="10" required placeholder="Min 10 characters" />
        </div>
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-portal-act="closeModal">Cancel</button>
      <button type="submit" form="gt-acc-modal-form" class="btn btn-primary btn-sm">Create Account</button>
    `,
  });
  document.getElementById('gt-acc-modal-form').onsubmit = async (e) => {
    e.preventDefault();
    const msg = document.getElementById('gt-acc-msg');
    msg.innerHTML = '';
    const fd = new FormData(e.target);
    try {
      await api('teachers/me/students/create-account', {
        method: 'POST',
        body: JSON.stringify({
          studentIdNumber,
          email: String(fd.get('email') || '').trim(),
          password: String(fd.get('password') || ''),
        }),
      });
      SaicCore.closeModal();
      SaicCore.toast(`Verified account created for ${fullName}!`);
      loadTab('guideStudents');
    } catch (err) {
      msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

function getPortalLayoutPrefs(roleKey) {
  try {
    const raw = JSON.parse(localStorage.getItem(`saic_layout_${roleKey}`) || '{}');
    return {
      density: raw.density === 'compact' ? 'compact' : 'comfortable',
      defaultTab: raw.defaultTab || 'overview',
      showQuickCards: raw.showQuickCards !== false,
    };
  } catch {
    return { density: 'comfortable', defaultTab: 'overview', showQuickCards: true };
  }
}

function applyPortalLayoutPrefs(roleKey) {
  const prefs = getPortalLayoutPrefs(roleKey);
  document.body.classList.toggle('layout-compact', prefs.density === 'compact');
  document.body.classList.toggle('hide-quick-cards', prefs.showQuickCards === false);
  return prefs;
}

window.unlinkGuideStudent = (id) => {
  SaicCore.confirmModal({
    title: 'Unlink Student',
    message: 'Remove this student from your linked students list?',
    confirmLabel: 'Unlink',
    danger: true,
    onConfirm: async () => {
      await api(`teachers/me/assigned-students/${id}`, { method: 'DELETE' });
      SaicCore.toast('Student unlinked.');
      loadTab('specialSettings');
    },
  });
};

function tabFromPathname(pathname) {
  const clean = String(pathname || '').replace(/\/+$/, '');
  const seg = clean.split('/').filter(Boolean);
  const sub = seg[1] || '';
  if (sub === 'routine') return 'routine';
  if (sub === 'attendance') return 'attendance';
  if (sub === 'materials') return 'materials';
  if (sub === 'assignments') return 'assignments';
  if (sub === 'notices') return 'notices';
  if (sub === 'results' || sub === 'exams') return 'results';
  if (sub === 'teachers') return 'teachers';
  if (sub === 'messages') return 'messages';
  if (sub === 'classes') return 'classes';
  if (sub === 'guide-students') return 'guideStudents';
  if (sub === 'notifications') return 'notifications';
  if (sub === 'special-settings') return 'specialSettings';
  if (sub === 'settings') return 'settings';
  if (sub === 'profile') return 'profile';
  return 'overview';
}

function pathForTab(tab) {
  const prefix = isTeacher ? '/teacher' : '/student';
  const map = {
    overview: prefix,
    classes: `${prefix}/classes`,
    guideStudents: `${prefix}/guide-students`,
    routine: `${prefix}/routine`,
    attendance: `${prefix}/attendance`,
    notices: `${prefix}/notices`,
    messages: `${prefix}/messages`,
    materials: `${prefix}/materials`,
    assignments: `${prefix}/assignments`,
    results: isTeacher ? `${prefix}/exams` : `${prefix}/results`,
    teachers: `${prefix}/teachers`,
    notifications: `${prefix}/notifications`,
    specialSettings: `${prefix}/special-settings`,
    settings: `${prefix}/settings`,
    profile: `${prefix}/profile`,
  };
  return map[tab] || prefix;
}

async function loadTab(tab, updateUrl = true) {
  if (tab === 'exams') tab = 'results';
  if (!views[tab]) tab = 'overview';
  content.dataset.view = tab;
  document.querySelectorAll('#portal-nav .nav-item').forEach((item) => {
    if (item.dataset.tab === tab) item.setAttribute('aria-current', 'page');
    else item.removeAttribute('aria-current');
  });
  document.getElementById('sidebar')?.classList.remove('open');
  document.querySelectorAll('#portal-nav .nav-item').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
  if (updateUrl && window.history?.replaceState) {
    window.history.replaceState(null, '', pathForTab(tab));
  }
  content.innerHTML = `<div class="card saic-loading" role="status"><span class="saic-loading-indicator" aria-hidden="true"></span>${currentLang === 'bn' ? 'লোড হচ্ছে…' : 'Loading…'}</div>`;
  try {
    await views[tab]();
  } catch (err) {
    SaicCore.showWorkspaceError(content, err, () => loadTab(tab, false), currentLang);
  }
}

document.getElementById('logout-btn').addEventListener('click', async () => {
  await SaicCore.apiFetch('auth/logout', {
    method: 'POST',
    body: JSON.stringify({}),
    redirectOn401: false,
  }).catch(() => {});
  SaicCore.clearSession();
  window.location.href = SaicCore.basePath + '/login';
});

(async function init() {
  try {
    const me = await api('auth/me');
    currentUser = me.user;
    const isAdminUser = currentUser.roles.includes('SUPER_ADMIN') || currentUser.roles.includes('ADMIN');
    const urlAs = new URLSearchParams(window.location.search).get('as');
    if (isAdminUser && (urlAs === 'teacher' || urlAs === 'student')) {
      isTeacher = urlAs === 'teacher';
    } else {
      isTeacher = currentUser.roles.includes('TEACHER') && !currentUser.roles.includes('STUDENT');
    }
    document.getElementById('workspace-kicker').textContent = currentLang === 'bn'
      ? (isTeacher ? 'শিক্ষক পোর্টাল' : 'শিক্ষার্থী পোর্টাল')
      : (isTeacher ? 'Teacher portal' : 'Student portal');
    const isGuideTeacher = Boolean(currentUser.isGuideTeacher) || (isAdminUser && isTeacher);
    userPill.textContent = `${currentUser.fullName} · ${currentUser.roles.join(', ')}${isGuideTeacher && !isAdminUser ? ' · Guide Teacher' : ''}${isAdminUser ? ` · Preview: ${isTeacher ? 'Teacher' : 'Student'}` : ''}`;

    if (isAdminUser) {
      const adminBox = document.createElement('div');
      adminBox.style.cssText = 'display:flex;flex-direction:column;gap:6px;margin-bottom:10px;padding-bottom:10px;border-bottom:1px solid rgba(255,255,255,0.12);';
      adminBox.innerHTML = `
        <a href="${SaicCore.basePath}/admin" class="btn btn-accent btn-sm" style="width:100%;">← Admin Dashboard</a>
        <div style="display:flex;gap:6px;">
          <a href="${SaicCore.basePath}/portal?as=student" class="btn btn-sm ${!isTeacher ? 'btn-primary' : 'btn-outline'}" style="flex:1;font-size:11.5px;padding:5px 8px;">As Student</a>
          <a href="${SaicCore.basePath}/portal?as=teacher" class="btn btn-sm ${isTeacher ? 'btn-primary' : 'btn-outline'}" style="flex:1;font-size:11.5px;padding:5px 8px;">As Teacher</a>
        </div>`;
      navEl.parentElement?.insertBefore(adminBox, navEl);
    }

    const pubSettings = await api('settings/public').catch(() => ({ specialSettingsEnabled: true }));
    const showTeacherSpecial = isTeacher && pubSettings?.specialSettingsEnabled !== false;
    const roleKey = isTeacher ? 'teacher' : 'student';
    const layoutPrefs = applyPortalLayoutPrefs(roleKey);

    const tabs = [
      ['overview', 'Dashboard'],
      ...(isTeacher ? [['classes', 'My Classes']] : []),
      ...(isTeacher && isGuideTeacher ? [['guideStudents', 'Guide: Students']] : []),
      ['routine', 'Class Routine'],
      ['attendance', isTeacher ? 'Take Attendance' : 'Attendance'],
      ['notices', 'Notices'],
      ['messages', 'Messages'],
      ['materials', 'Study Materials'],
      ['assignments', 'Assignments'],
      ['results', 'Results & Exams'],
      ...(isTeacher ? [] : [['teachers', 'Teachers Directory']]),
      ['notifications', 'Notifications'],
      ...(showTeacherSpecial ? [['specialSettings', 'Special Settings']] : []),
      ['settings', isTeacher ? 'Teacher Layout & Settings' : 'Student Layout & Settings'],
      ['profile', 'My Profile'],
    ];

    navEl.innerHTML = tabs
      .map(
        ([id, label], idx) =>
          `<button class="nav-item ${idx === 0 ? 'active' : ''}" data-tab="${id}">${PORTAL_NAV_ICONS[id] || ''}<span>${currentLang === 'bn' && BN_TABS[id] ? BN_TABS[id] : label}</span></button>`,
      )
      .join('');
    navEl.querySelectorAll('.nav-item').forEach((btn) => {
      btn.addEventListener('click', () => loadTab(btn.dataset.tab));
    });

    const allowedTabIds = new Set(tabs.map(([id]) => id));
    const urlTab = tabFromPathname(window.location.pathname);
    const startTab = urlTab !== 'overview' && allowedTabIds.has(urlTab)
      ? urlTab
      : (allowedTabIds.has(layoutPrefs.defaultTab) ? layoutPrefs.defaultTab : 'overview');
    await loadTab(startTab, false);
    refreshPortalUnreadIndicators(true);
    setInterval(() => {
      if (!document.hidden) refreshPortalUnreadIndicators(false);
    }, 30000);
  } catch (err) {
    content.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
})();

// Delegated click handler prevents inline onclick XSS breakouts on dynamic rows
document.addEventListener('click', (e) => {
  const btn = e.target.closest('[data-portal-act]');
  if (!btn) return;
  const act = btn.dataset.portalAct;
  switch (act) {
    case 'loadTab':
      loadTab(btn.dataset.tab || 'overview');
      break;
    case 'viewNoticeDetails':
      window.viewPortalNoticeDetails?.(btn.dataset.id || '');
      break;
    case 'viewMaterialDetails':
      window.viewPortalMaterialDetails?.(btn.dataset.id || '');
      break;
    case 'viewAssignmentDetails':
      window.viewPortalAssignmentDetails?.(btn.dataset.id || '');
      break;
    case 'openSignedDownload':
      window.openSignedDownload?.(btn.dataset.endpoint || '');
      break;
    case 'unlinkGuideStudent':
      window.unlinkGuideStudent?.(btn.dataset.id || '');
      break;
    case 'closeModal':
      SaicCore.closeModal();
      break;
    case 'openExamMarks':
      window.openExamMarks?.(
        btn.dataset.examId || '',
        btn.dataset.secId || '',
        btn.dataset.title || '',
        Number(btn.dataset.max || 100),
      );
      break;
    case 'loadClassRoster':
      window.loadClassRoster?.(btn.dataset.secId || '', btn.dataset.secCode || '');
      break;
    case 'gtCreateAccount':
      window.gtCreateAccount?.(btn.dataset.sid || '', btn.dataset.name || '');
      break;
    case 'openPortalThread':
      window.openPortalThread?.(btn.dataset.uid || '', btn.dataset.name || '');
      break;
  }
});
