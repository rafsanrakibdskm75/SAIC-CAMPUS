// Session is an HttpOnly cookie; the server already gated this page.
// Wipe any tokens an older version left in localStorage.
localStorage.removeItem('saic_access_token');
localStorage.removeItem('saic_refresh_token');

const content = document.getElementById('content');
const titleEl = document.getElementById('page-title');
const userPill = document.getElementById('admin-user-pill');
let activeTab = 'dashboard';
const workspaceLang = localStorage.getItem('saic_lang') || 'en';
document.documentElement.lang = workspaceLang;
SaicCore.observeWorkspace(content, workspaceLang);
SaicCore.translateWorkspace(document.querySelector('.sidebar'), workspaceLang);
const adminLangButton = document.getElementById('admin-lang-btn');
if (adminLangButton) {
  adminLangButton.textContent = workspaceLang === 'bn' ? 'English' : 'বাংলা';
  adminLangButton.addEventListener('click', () => {
    localStorage.setItem('saic_lang', workspaceLang === 'bn' ? 'en' : 'bn');
    window.location.reload();
  });
}
if (workspaceLang === 'bn') document.getElementById('workspace-kicker').textContent = 'প্রশাসন';


const esc = SaicCore.esc;
const api = (path, options = {}) => SaicCore.apiFetch(path, options);

const views = {
  async dashboard() {
    titleEl.textContent = 'Dashboard Overview';
    const [dash, health] = await Promise.all([api('admin/dashboard'), api('health').catch(() => ({}))]);
    const k = dash.kpis || {};
    const dbOk = dash.system?.database === 'connected' || health.status === 'ok';
    const smtp = dash.system?.smtp || {};
    const currentUser = JSON.parse(localStorage.getItem('saic_user') || 'null');
    const welcomeName = currentUser?.fullName || 'Administrator';
    const todayLabel = new Date().toLocaleDateString('en-US', {
      weekday: 'short',
      month: 'short',
      day: 'numeric',
      year: 'numeric',
    });

    const studentsCount = Number(k.students || 0);
    const teachersCount = Number(k.teachers || 0);
    const pendingCount = Number(k.pendingVerifications || 0);
    const noticesCount = Number(k.publishedNotices || 0);
    const dbPct = dbOk ? 100 : 0;
    const smtpPct = smtp.configured ? 100 : 50;
    const totalVerifPool = studentsCount + pendingCount;
    const verifiedPct = totalVerifPool > 0 ? Math.round((studentsCount / totalVerifPool) * 100) : 100;

    const gauge = (pct, label, color) => {
      const c = 213.63;
      const offset = (c * (1 - Math.max(0, Math.min(100, pct)) / 100)).toFixed(2);
      return `
        <div class="saic-gauge">
          <div class="saic-gauge-ring">
            <svg viewBox="0 0 82 82" aria-hidden="true">
              <circle cx="41" cy="41" r="34" fill="none" stroke="rgba(148,163,184,0.22)" stroke-width="7"></circle>
              <circle cx="41" cy="41" r="34" fill="none" stroke="${color}" stroke-width="7" stroke-linecap="round" stroke-dasharray="${c}" stroke-dashoffset="${offset}"></circle>
            </svg>
            <div class="saic-gauge-val">${pct}%</div>
          </div>
          <div class="saic-gauge-label">${esc(label)}</div>
        </div>`;
    };

    const recentAudit = Array.isArray(dash.recentAudit) ? dash.recentAudit : [];
    const recentNotices = Array.isArray(dash.recentNotices) ? dash.recentNotices : [];
    const activityItems = [
      ...recentAudit.slice(0, 3).map((a) => ({
        title: `${a.action || 'Activity'} · ${a.entity_type || 'System'}`,
        sub: a.actor_name ? `By ${a.actor_name}` : 'System event',
        tone: 'blue',
      })),
      ...recentNotices.slice(0, 2).map((n) => ({
        title: n.title || 'Notice published',
        sub: `${n.priority || 'NORMAL'} · ${n.status || 'PUBLISHED'}`,
        tone: 'amber',
      })),
    ].slice(0, 4);

    const priorityTone = (p) => {
      const up = String(p || '').toUpperCase();
      if (up === 'URGENT') return { pct: 95, color: '#ef4444' };
      if (up === 'HIGH') return { pct: 78, color: '#f59e0b' };
      if (up === 'NORMAL') return { pct: 55, color: '#1565f5' };
      return { pct: 35, color: '#10b981' };
    };

    content.innerHTML = `
      <section class="saic-hero-banner">
        <img class="saic-hero-banner-bg" src="/assets/images/saic-campus-landscape.jpg" alt="" />
        <div class="saic-hero-banner-scrim"></div>
        <div class="saic-hero-banner-content">
          <p class="saic-hero-kicker">Welcome back,</p>
          <h2 class="saic-hero-title">${esc(welcomeName)} 👋</h2>
          <p class="saic-hero-sub">Here's what's happening at SAIC today.</p>
          <div class="saic-hero-date-pill">
            <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="18" rx="2" ry="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>
            <span>${esc(todayLabel)}</span>
          </div>
        </div>
        <div class="saic-hero-tagline">Together<br/>Towards<br/>Excellence</div>
      </section>

      <section class="saic-kpi-grid">
        <div class="saic-kpi-card saic-kpi-card--blue">
          <div class="saic-kpi-top">
            <div class="saic-kpi-icon saic-kpi-icon--blue">
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M23 21v-2a4 4 0 0 0-3-3.87"/><path d="M16 3.13a4 4 0 0 1 0 7.75"/></svg>
            </div>
            <div>
              <p class="saic-kpi-label">Total Students</p>
              <div class="saic-kpi-val-row">
                <p class="saic-kpi-val">${studentsCount}</p>
                <span class="saic-kpi-trend">Enrolled</span>
              </div>
            </div>
          </div>
          <svg class="saic-kpi-spark" viewBox="0 0 180 28" preserveAspectRatio="none" aria-hidden="true">
            <path d="M0,22 C28,20 42,10 68,14 C94,18 118,6 144,9 C160,11 170,5 180,4" fill="none" stroke="#1565f5" stroke-width="2.2" stroke-linecap="round"/>
          </svg>
        </div>

        <div class="saic-kpi-card saic-kpi-card--emerald">
          <div class="saic-kpi-top">
            <div class="saic-kpi-icon saic-kpi-icon--emerald">
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M22 10v6M2 10l10-5 10 5-10 5z"/><path d="M6 12v5c3 3 9 3 12 0v-5"/></svg>
            </div>
            <div>
              <p class="saic-kpi-label">Active Teachers</p>
              <div class="saic-kpi-val-row">
                <p class="saic-kpi-val">${teachersCount}</p>
                <span class="saic-kpi-trend">Faculty</span>
              </div>
            </div>
          </div>
          <svg class="saic-kpi-spark" viewBox="0 0 180 28" preserveAspectRatio="none" aria-hidden="true">
            <path d="M0,20 C30,16 54,18 82,12 C110,6 138,12 162,7 C170,5 175,5 180,4" fill="none" stroke="#10b981" stroke-width="2.2" stroke-linecap="round"/>
          </svg>
        </div>

        <div class="saic-kpi-card saic-kpi-card--violet">
          <div class="saic-kpi-top">
            <div class="saic-kpi-icon saic-kpi-icon--violet">
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 12l2 2 4-4"/><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>
            </div>
            <div>
              <p class="saic-kpi-label">Pending Verifications</p>
              <div class="saic-kpi-val-row">
                <p class="saic-kpi-val">${pendingCount}</p>
                <span class="saic-kpi-trend" style="color:#7c3aed;">Review Queue</span>
              </div>
            </div>
          </div>
          <svg class="saic-kpi-spark" viewBox="0 0 180 28" preserveAspectRatio="none" aria-hidden="true">
            <path d="M0,14 C28,18 56,8 84,13 C112,18 140,9 180,6" fill="none" stroke="#8b5cf6" stroke-width="2.2" stroke-linecap="round"/>
          </svg>
        </div>

        <div class="saic-kpi-card saic-kpi-card--amber">
          <div class="saic-kpi-top">
            <div class="saic-kpi-icon saic-kpi-icon--amber">
              <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>
            </div>
            <div>
              <p class="saic-kpi-label">Published Notices</p>
              <div class="saic-kpi-val-row">
                <p class="saic-kpi-val">${noticesCount}</p>
                <span class="saic-kpi-trend" style="color:#d97706;">Broadcasts</span>
              </div>
            </div>
          </div>
          <svg class="saic-kpi-spark" viewBox="0 0 180 28" preserveAspectRatio="none" aria-hidden="true">
            <path d="M0,21 C25,15 52,19 80,11 C108,4 142,14 180,5" fill="none" stroke="#f59e0b" stroke-width="2.2" stroke-linecap="round"/>
          </svg>
        </div>
      </section>

      <section class="saic-bento-3">
        <div class="card">
          <div class="saic-card-head">
            <h3 class="saic-card-title">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#1565f5" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="22 12 18 12 15 21 9 3 6 12 2 12"/></svg>
              <span>Campus Activity Overview</span>
            </h3>
            <span class="badge ${dbOk ? 'badge-ok' : 'badge-err'}">${dbOk ? 'Live' : 'Check DB'}</span>
          </div>
          <svg viewBox="0 0 420 155" style="width:100%;height:155px;display:block;" aria-hidden="true">
            <defs>
              <linearGradient id="saicActivityGrad" x1="0" y1="0" x2="0" y2="1">
                <stop offset="0%" stop-color="#1565f5" stop-opacity="0.28"/>
                <stop offset="100%" stop-color="#1565f5" stop-opacity="0.01"/>
              </linearGradient>
            </defs>
            <line x1="12" y1="32" x2="408" y2="32" stroke="rgba(148,163,184,0.22)" stroke-dasharray="4 4"/>
            <line x1="12" y1="74" x2="408" y2="74" stroke="rgba(148,163,184,0.22)" stroke-dasharray="4 4"/>
            <line x1="12" y1="116" x2="408" y2="116" stroke="rgba(148,163,184,0.22)" stroke-dasharray="4 4"/>
            <path d="M12,118 C64,104 92,68 144,74 C196,80 228,36 280,44 C332,52 364,24 408,28 L408,136 L12,136 Z" fill="url(#saicActivityGrad)"/>
            <path d="M12,118 C64,104 92,68 144,74 C196,80 228,36 280,44 C332,52 364,24 408,28" fill="none" stroke="#1565f5" stroke-width="3" stroke-linecap="round"/>
            <circle cx="144" cy="74" r="4.5" fill="#ffffff" stroke="#1565f5" stroke-width="2.5"/>
            <circle cx="280" cy="44" r="4.5" fill="#ffffff" stroke="#1565f5" stroke-width="2.5"/>
            <circle cx="408" cy="28" r="4.5" fill="#ffffff" stroke="#1565f5" stroke-width="2.5"/>
            <text x="14" y="150" font-size="10.5" fill="#64748b">Sat</text>
            <text x="80" y="150" font-size="10.5" fill="#64748b">Sun</text>
            <text x="146" y="150" font-size="10.5" fill="#64748b">Mon</text>
            <text x="212" y="150" font-size="10.5" fill="#64748b">Tue</text>
            <text x="278" y="150" font-size="10.5" fill="#64748b">Wed</text>
            <text x="344" y="150" font-size="10.5" fill="#64748b">Thu</text>
            <text x="394" y="150" font-size="10.5" fill="#64748b">Fri</text>
          </svg>
        </div>

        <div class="card">
          <div class="saic-card-head">
            <h3 class="saic-card-title">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#8b5cf6" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polygon points="13 2 3 14 12 14 11 22 21 10 12 10 13 2"/></svg>
              <span>Quick Actions</span>
            </h3>
          </div>
          <div class="saic-quick-grid-6">
            <button type="button" class="saic-quick-action-tile" data-saic-act="loadTab" data-tab="verifications">
              <span class="saic-kpi-icon saic-kpi-icon--violet" style="width:36px;height:36px;border-radius:11px;">
                <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 12l2 2 4-4"/><path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z"/></svg>
              </span>
              <span>Verifications</span>
            </button>
            <button type="button" class="saic-quick-action-tile" data-saic-act="loadTab" data-tab="students">
              <span class="saic-kpi-icon saic-kpi-icon--blue" style="width:36px;height:36px;border-radius:11px;">
                <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M17 21v-2a4 4 0 0 0-4-4H5a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/></svg>
              </span>
              <span>Students</span>
            </button>
            <button type="button" class="saic-quick-action-tile" data-saic-act="loadTab" data-tab="routine">
              <span class="saic-kpi-icon saic-kpi-icon--emerald" style="width:36px;height:36px;border-radius:11px;">
                <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="4" width="18" height="18" rx="2" ry="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>
              </span>
              <span>Routine</span>
            </button>
            <button type="button" class="saic-quick-action-tile" data-saic-act="loadTab" data-tab="notices">
              <span class="saic-kpi-icon saic-kpi-icon--amber" style="width:36px;height:36px;border-radius:11px;">
                <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>
              </span>
              <span>Notices</span>
            </button>
            <button type="button" class="saic-quick-action-tile" data-saic-act="loadTab" data-tab="results">
              <span class="saic-kpi-icon saic-kpi-icon--blue" style="width:36px;height:36px;border-radius:11px;">
                <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><line x1="18" y1="20" x2="18" y2="10"/><line x1="12" y1="20" x2="12" y2="4"/><line x1="6" y1="20" x2="6" y2="14"/></svg>
              </span>
              <span>Results</span>
            </button>
            <button type="button" class="saic-quick-action-tile" data-saic-act="loadTab" data-tab="messages">
              <span class="saic-kpi-icon saic-kpi-icon--emerald" style="width:36px;height:36px;border-radius:11px;">
                <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></svg>
              </span>
              <span>Messages</span>
            </button>
          </div>
        </div>

        <div class="card">
          <div class="saic-card-head">
            <h3 class="saic-card-title">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#10b981" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/></svg>
              <span>Recent Activities</span>
            </h3>
            <button type="button" class="saic-link-btn" data-saic-act="loadTab" data-tab="audit">View All →</button>
          </div>
          <div class="saic-activity-list">
            ${activityItems.length ? activityItems.map((item) => `
              <div class="saic-activity-item">
                <div class="saic-activity-dot saic-kpi-icon--${item.tone}">
                  <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="4"/></svg>
                </div>
                <div>
                  <div class="saic-activity-title">${esc(item.title)}</div>
                  <div class="saic-activity-sub">${esc(item.sub)}</div>
                </div>
              </div>
            `).join('') : '<p style="font-size:13px;color:var(--saic-muted);margin:0;">No recent activity recorded yet.</p>'}
          </div>
        </div>
      </section>

      <section class="saic-bento-bottom">
        <div class="card">
          <div class="saic-card-head">
            <h3 class="saic-card-title">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#f59e0b" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9"/><path d="M13.73 21a2 2 0 0 1-3.46 0"/></svg>
              <span>Recent Notices</span>
            </h3>
            <button type="button" class="saic-link-btn" data-saic-act="loadTab" data-tab="notices">View All →</button>
          </div>
          <div class="saic-progress-list">
            ${recentNotices.length ? recentNotices.slice(0, 4).map((n) => {
              const tone = priorityTone(n.priority);
              return `
                <div class="saic-progress-row">
                  <span style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">${esc(n.title)}</span>
                  <span class="badge">${esc(n.priority || 'NORMAL')}</span>
                  <div class="saic-progress-track">
                    <div class="saic-progress-fill" style="width:${tone.pct}%;background:${tone.color};"></div>
                  </div>
                </div>`;
            }).join('') : '<p style="font-size:13px;color:var(--saic-muted);margin:0;">No notices published yet.</p>'}
          </div>
        </div>

        <div class="card">
          <div class="saic-card-head">
            <h3 class="saic-card-title">
              <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#1565f5" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="3" width="20" height="14" rx="2" ry="2"/><line x1="8" y1="21" x2="16" y2="21"/><line x1="12" y1="17" x2="12" y2="21"/></svg>
              <span>System Overview</span>
            </h3>
            <span class="badge ${dbOk ? 'badge-ok' : 'badge-err'}">${dbOk ? 'Healthy' : 'Attention'}</span>
          </div>
          <div class="saic-gauge-grid">
            ${gauge(dbPct, 'Database', '#10b981')}
            ${gauge(smtpPct, 'SMTP Mail', '#1565f5')}
            ${gauge(verifiedPct, 'Verified', '#8b5cf6')}
          </div>
        </div>

        <div class="saic-promo-card">
          <img src="/assets/images/saic-campus-illustrated.jpg" alt="" />
          <div class="saic-promo-body">
            <h3>SAIC Web Portal</h3>
            <p>Smarter Management. Better Education.</p>
            <a href="/portal" class="btn btn-sm" style="background:#ffffff;color:#0b5be0;font-weight:700;">Open Portal →</a>
          </div>
        </div>
      </section>`;
  },

  async verifications() {
    titleEl.textContent = 'Student ID Verifications';
    const data = await api('admin/verifications');
    window._adminVerifsCache = data.items || [];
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
                <td style="display:flex;gap:6px;flex-wrap:wrap;">
                  <button class="btn btn-sm btn-outline" data-saic-act="viewVerification" data-id="${esc(v.id)}">Details</button>
                  ${['VERIFIED','REJECTED'].includes(v.status)
                    ? `<button class="btn btn-sm btn-primary" disabled style="opacity:.45;cursor:not-allowed;">Approve</button>
                       <button class="btn btn-sm btn-danger" disabled style="opacity:.45;cursor:not-allowed;">Reject</button>`
                    : `<button class="btn btn-sm btn-primary" data-saic-act="decideVerif" data-id="${esc(v.id)}" data-decision="approve">Approve</button>
                       <button class="btn btn-sm btn-danger" data-saic-act="decideVerif" data-id="${esc(v.id)}" data-decision="reject">Reject</button>`}
                </td>
              </tr>`).join('') || '<tr><td colspan="6">No verification requests</td></tr>'}
          </tbody>
        </table>
      </div>`;
  },

  async students() {
    titleEl.textContent = 'Students Directory & Pre-Registration';
    const [data, preData, acad] = await Promise.all([
      api('admin/students?limit=100'),
      api('admin/students/pre-registered'),
      api('admin/academics/overview'),
    ]);

    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Add Student Information / Create Student Account</h3>
        <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 12px;">
          Save student info by College Student ID / Roll so students can auto-fill on signup (just Gmail &amp; Password), or check the box below to create their verified account immediately.
        </p>
        <form id="admin-student-form">
          <div class="form-row">
            <input name="studentIdNumber" placeholder="College Student ID / Roll *" required />
            <input name="fullName" placeholder="Full Name *" required />
            <input name="phone" placeholder="Phone (optional)" />
            <input name="guardianPhone" placeholder="Guardian Phone (optional)" />
          </div>
          <div class="form-row">
            <select name="programId" id="st-prog" required></select>
            <select name="departmentId" id="st-dept" required></select>
            <select name="sessionId" id="st-sess" required></select>
            <select name="batchId" id="st-batch" required></select>
            <select name="sectionId" id="st-sec" required></select>
          </div>
          <label style="display:flex;align-items:center;gap:8px;font-size:13px;font-weight:600;margin:8px 0;">
            <input type="checkbox" id="st-create-acc" name="createAccount" style="width:auto;" />
            Also create verified login account immediately (Email &amp; Password)
          </label>
          <div id="st-acc-fields" class="form-row" style="display:none;">
            <input name="email" type="email" placeholder="Student Gmail / Email" />
            <input name="password" type="password" minlength="10" placeholder="Initial Password (min 10 chars)" />
          </div>
          <div style="display:flex;align-items:center;gap:10px;margin-top:6px;">
            <button type="submit" class="btn btn-primary btn-sm">Save Student</button>
            <span id="st-msg" style="font-size:12.5px;"></span>
          </div>
        </form>
      </div>

      <div class="card" style="margin-bottom:18px;">
        <h3>Pre-Registered Student Records (${preData.items.length})</h3>
        <table>
          <thead><tr><th>Roll / ID</th><th>Name</th><th>Cohort</th><th>Phone</th><th>Account Status</th><th>Actions</th></tr></thead>
          <tbody>
            ${preData.items.map((p) => `
              <tr>
                <td><strong>${esc(p.student_id_number)}</strong></td>
                <td>${esc(p.full_name)}</td>
                <td>${esc(p.program_code)} · ${esc(p.department_code)} · ${esc(p.session_code)} · ${esc(p.batch_code)}/${esc(p.section_code)}</td>
                <td>${esc(p.phone || '-')}</td>
                <td>${p.claimed_by_user_id ? `<span class="badge badge-ok">Claimed (${esc(p.claimed_email || 'Active')})</span>` : '<span class="badge badge-warn">Waiting for Student</span>'}</td>
                <td>
                  ${
                    !p.claimed_by_user_id
                      ? `<button class="btn btn-sm btn-primary" data-saic-act="createPreReg" data-sid="${esc(p.student_id_number)}" data-name="${esc(p.full_name)}">Create Account</button>
                         <button class="btn btn-sm btn-danger" data-saic-act="deletePreReg" data-id="${esc(p.id)}">Delete</button>`
                      : '<span style="font-size:12px;color:#64748b;">—</span>'
                  }
                </td>
              </tr>`).join('') || '<tr><td colspan="6">No pre-registered student records yet</td></tr>'}
          </tbody>
        </table>
      </div>

      <div class="card">
        <h3>Registered Student Accounts (${data.items.length})</h3>
        <table>
          <thead><tr><th>Name</th><th>Email</th><th>Student ID</th><th>Department</th><th>Batch/Sec</th><th>Status</th><th>Actions</th></tr></thead>
          <tbody>
            ${data.items.map((s) => `
              <tr>
                <td>${esc(s.full_name)}</td><td>${esc(s.email)}</td><td>${esc(s.student_id_number)}</td>
                <td>${esc(s.department_code)}</td><td>${esc(s.batch_code)} / ${esc(s.section_code)}</td>
                <td><span class="badge ${s.account_status === 'VERIFIED' ? 'badge-ok' : 'badge-warn'}">${esc(s.account_status)}</span></td>
                <td style="display:flex;gap:6px;flex-wrap:wrap;">
                  <button class="btn btn-sm btn-outline" data-saic-act="viewStudent" data-uid="${esc(s.user_id)}">Details</button>
                  <button class="btn btn-sm btn-outline" data-saic-act="changePw" data-uid="${esc(s.user_id)}" data-name="${esc(s.full_name)}">Change PW</button>
                  <button class="btn btn-sm btn-outline" data-saic-act="editIdCard" data-uid="${esc(s.user_id)}" data-name="${esc(s.full_name)}" data-sid="${esc(s.student_id_number)}">Edit ID Card</button>
                  <a class="btn btn-sm btn-outline" href="${SaicCore.basePath}/api/v1/admin/users/${encodeURIComponent(s.user_id)}/id-card/download">ID Card PDF</a>
                  ${isSuperAdminUser() ? `<button class="btn btn-sm btn-primary" data-saic-act="autoLogin" data-uid="${esc(s.user_id)}" data-name="${esc(s.full_name)}">Auto-Login</button>` : ''}
                </td>
              </tr>`).join('') || '<tr><td colspan="7">No students registered yet</td></tr>'}
          </tbody>
        </table>
      </div>`;
    window._adminStudentsCache = data.items || [];

    const wireCohortSelects = () => {
      const progEl = document.getElementById('st-prog');
      const deptEl = document.getElementById('st-dept');
      const sessEl = document.getElementById('st-sess');
      const batchEl = document.getElementById('st-batch');
      const secEl = document.getElementById('st-sec');
      const fillSel = (el, list, fn, empty) => {
        el.innerHTML = list.length ? list.map((x) => `<option value="${x.id}">${esc(fn(x))}</option>`).join('') : `<option value="">${empty}</option>`;
      };
      const syncSections = () => {
        const secs = acad.sections.filter((s) => s.batch_id === batchEl.value);
        fillSel(secEl, secs, (s) => `${s.code} — ${s.name}`, 'No sections');
      };
      const syncBatches = () => {
        const batches = acad.batches.filter((b) => b.department_id === deptEl.value && b.session_id === sessEl.value);
        fillSel(batchEl, batches.length ? batches : acad.batches.filter((b) => b.department_id === deptEl.value), (b) => `${b.code} — ${b.name}`, 'No batches');
        syncSections();
      };
      const syncDeptsSessions = () => {
        const depts = acad.departments.filter((d) => d.program_id === progEl.value);
        const sess = acad.sessions.filter((s) => s.program_id === progEl.value);
        fillSel(deptEl, depts, (d) => `${d.code} — ${d.name}`, 'No departments');
        fillSel(sessEl, sess, (s) => `${s.code} — ${s.name}`, 'No sessions');
        syncBatches();
      };
      fillSel(progEl, acad.programs, (p) => `${p.code} — ${p.name}`, 'No programs');
      progEl.onchange = syncDeptsSessions;
      deptEl.onchange = syncBatches;
      sessEl.onchange = syncBatches;
      batchEl.onchange = syncSections;
      syncDeptsSessions();
    };
    wireCohortSelects();

    const createAccCb = document.getElementById('st-create-acc');
    const accFields = document.getElementById('st-acc-fields');
    createAccCb.onchange = () => {
      accFields.style.display = createAccCb.checked ? '' : 'none';
      accFields.querySelectorAll('input').forEach((inp) => { inp.required = createAccCb.checked; });
    };

    document.getElementById('admin-student-form').onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('st-msg');
      msg.textContent = 'Saving...';
      try {
        const fd = new FormData(e.target);
        const payload = Object.fromEntries(fd.entries());
        payload.createAccount = createAccCb.checked;
        if (!payload.createAccount) {
          delete payload.email;
          delete payload.password;
        }
        await api('admin/students/pre-register', { method: 'POST', body: JSON.stringify(payload) });
        loadTab('students');
      } catch (err) {
        msg.style.color = '#b91c1c';
        msg.textContent = err.message;
      }
    };
  },

  async teachers() {
    titleEl.textContent = 'Faculty, Pending Approvals & Guide Teachers';
    const [data, acad] = await Promise.all([api('admin/teachers'), api('admin/academics/overview')]);
    const pendingTeachers = data.items.filter((t) => t.account_status === 'PENDING_VERIFICATION');
    const secOptions = `<option value="">No specific section</option>${acad.sections.map((s) => `<option value="${s.id}">${esc(s.code)} - ${esc(s.name)}</option>`).join('')}`;
    const branchOptions = (acad.branches || []).map((b) => `<option value="${b.id}" ${b.is_default ? 'selected' : ''}>${esc(b.name)}</option>`).join('');
    content.innerHTML = `
      ${
        pendingTeachers.length
          ? `<div class="card" style="margin-bottom:18px;border-color:#f59e0b;">
              <h3>Pending Teacher Approvals (${pendingTeachers.length})</h3>
              <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 10px;">These teachers signed up online and are waiting for an administrator to confirm their accounts.</p>
              <table>
                <thead><tr><th>Unique ID</th><th>Name</th><th>Email</th><th>Branch</th><th>Department</th><th>Designation</th><th>Action</th></tr></thead>
                <tbody>
                  ${pendingTeachers.map((t) => `
                    <tr>
                      <td><strong>${esc(t.employee_code || '-')}</strong></td>
                      <td>${esc(t.full_name)}</td>
                      <td>${esc(t.email)}</td>
                      <td>${esc(t.branch_name || 'Mirpur-14')}</td>
                      <td>${esc(t.department_code)}</td>
                      <td>${esc(t.designation)}</td>
                      <td style="display:flex;gap:6px;">
                        <button class="btn btn-sm btn-primary" data-saic-act="decideTeacher" data-id="${esc(t.id)}" data-decision="approve">Confirm</button>
                        <button class="btn btn-sm btn-danger" data-saic-act="decideTeacher" data-id="${esc(t.id)}" data-decision="reject">Reject</button>
                      </td>
                    </tr>`).join('')}
                </tbody>
              </table>
            </div>`
          : ''
      }
      <div class="card" style="margin-bottom:18px;">
        <h3>Add New Teacher</h3>
        <form id="teacher-form">
          <div class="form-row">
            <input name="fullName" placeholder="Full Name *" required />
            <input name="email" type="email" placeholder="Email *" required />
            <input name="password" type="password" placeholder="Initial Password (min 10) *" required />
            <input name="employeeCode" placeholder="Unique Teacher ID (optional)" />
            <input name="designation" placeholder="Designation (e.g. Lecturer)" value="Lecturer" />
          </div>
          <div class="form-row">
            <select name="branchId">${branchOptions || '<option value="">Mirpur-14</option>'}</select>
            <select name="departmentId" required>
              ${acad.departments.map((d) => `<option value="${d.id}">${esc(d.code)} - ${esc(d.name)}</option>`).join('')}
            </select>
            <select name="guideSectionId" id="tf-guide-sec">${secOptions}</select>
          </div>
          <label style="display:flex;align-items:center;gap:8px;font-size:13px;font-weight:600;margin:6px 0 10px;">
            <input type="checkbox" name="isGuideTeacher" id="tf-guide" style="width:auto;" />
            Designate as Guide Teacher (can add student info &amp; create student accounts)
          </label>
          <button type="submit" class="btn btn-primary btn-sm">Create Teacher &amp; Send Email</button>
          <span id="teacher-msg" style="margin-left:10px;font-size:12px;"></span>
        </form>
      </div>
      <div class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap;margin-bottom:10px;">
          <h3 style="margin:0;">All Teachers (${data.items.length})</h3>
          <input id="teacher-filter-input" type="search" placeholder="Filter by Unique ID, name, or email..." style="max-width:280px;padding:6px 10px;font-size:13px;" />
        </div>
        <table>
          <thead><tr><th>Unique ID</th><th>Name</th><th>Email</th><th>Branch</th><th>Department</th><th>Status</th><th>Guide Teacher</th><th>Actions</th></tr></thead>
          <tbody id="teachers-tbody">
            ${data.items.map((t) => `
              <tr data-search="${esc(`${t.employee_code || ''} ${t.full_name} ${t.email} ${t.department_code}`).toLowerCase()}">
                <td><strong>${esc(t.employee_code || '-')}</strong></td>
                <td><strong>${esc(t.full_name)}</strong><br/><small>${esc(t.designation)}</small></td>
                <td>${esc(t.email)}</td>
                <td>${esc(t.branch_name || 'Mirpur-14')}</td>
                <td>${esc(t.department_code)}</td>
                <td><span class="badge ${t.account_status === 'VERIFIED' ? 'badge-ok' : t.account_status === 'REJECTED' ? 'badge-err' : 'badge-warn'}">${esc(t.account_status)}</span></td>
                <td>${t.is_guide_teacher ? `<span class="badge badge-ok">Guide${t.guide_section_code ? ` (${esc(t.guide_section_code)})` : ''}</span>` : '<span class="badge">Regular</span>'}</td>
                <td style="display:flex;gap:6px;flex-wrap:wrap;">
                  <button class="btn btn-sm btn-outline" data-saic-act="viewTeacher" data-id="${esc(t.id)}">Details</button>
                  ${t.account_status === 'PENDING_VERIFICATION' ? `<button class="btn btn-sm btn-primary" data-saic-act="decideTeacher" data-id="${esc(t.id)}" data-decision="approve">Confirm</button>` : ''}
                  <button class="btn btn-sm btn-outline" data-saic-act="toggleGuide" data-id="${esc(t.id)}" data-next="${t.is_guide_teacher ? 'false' : 'true'}">
                    ${t.is_guide_teacher ? 'Remove Guide' : 'Make Guide'}
                  </button>
                  <button class="btn btn-sm btn-primary" data-saic-act="assignOfferings" data-id="${esc(t.id)}" data-name="${esc(t.full_name)}">Classes (${Number(t.assigned_count || 0)})</button>
                  <button class="btn btn-sm btn-outline" data-saic-act="changePw" data-uid="${esc(t.user_id)}" data-name="${esc(t.full_name)}">Change PW</button>
                  ${isSuperAdminUser() ? `<button class="btn btn-sm btn-accent" data-saic-act="autoLogin" data-uid="${esc(t.user_id)}" data-name="${esc(t.full_name)}">Auto-Login</button>` : ''}
                </td>
              </tr>`).join('') || '<tr><td colspan="8">No teachers yet</td></tr>'}
          </tbody>
        </table>
      </div>`;
    window._adminAcademicsCache = acad;
    window._adminTeachersCache = data.items || [];
    document.getElementById('teacher-filter-input').oninput = (e) => {
      const q = e.target.value.trim().toLowerCase();
      document.querySelectorAll('#teachers-tbody tr[data-search]').forEach((tr) => {
        tr.style.display = !q || tr.dataset.search.includes(q) ? '' : 'none';
      });
    };
    document.getElementById('teacher-form').onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('teacher-msg');
      try {
        const body = Object.fromEntries(new FormData(e.target).entries());
        body.isGuideTeacher = document.getElementById('tf-guide').checked;
        if (!body.guideSectionId) delete body.guideSectionId;
        if (!body.branchId) delete body.branchId;
        await api('admin/teachers', { method: 'POST', body: JSON.stringify(body) });
        loadTab('teachers');
      } catch (err) {
        msg.style.color = '#b91c1c';
        msg.textContent = err.message;
      }
    };
  },

  async classes() {
    titleEl.textContent = 'Classes & Guide Teacher Management';
    const [clsData, teachersData, acad] = await Promise.all([
      api('admin/classes'),
      api('admin/teachers'),
      api('admin/academics/overview'),
    ]);
    const verifiedTeachers = (teachersData.items || []).filter((t) => t.account_status === 'VERIFIED');
    const teacherOpts = (selectedId) =>
      `<option value="">— No Guide Teacher —</option>` +
      verifiedTeachers
        .map(
          (t) =>
            `<option value="${t.id}" ${t.id === selectedId ? 'selected' : ''}>${esc(t.full_name)} (${esc(t.employee_code || t.department_code)})</option>`,
        )
        .join('');
    const batchOpts = (acad.batches || [])
      .map((b) => `<option value="${b.id}">${esc(b.code)} - ${esc(b.name)}</option>`)
      .join('');

    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Create New Class</h3>
        <form id="admin-create-class-form">
          <div class="form-row">
            <select name="batchId" required>${batchOpts || '<option value="">Create Batch first</option>'}</select>
            <input name="code" placeholder="Class / Section Code (e.g. A, B, C) *" required />
            <input name="name" placeholder="Class Name (e.g. Section C) *" required />
            <input name="shift" placeholder="Shift (Morning / Day)" />
            <select name="guideTeacherProfileId">${teacherOpts('')}</select>
          </div>
          <button type="submit" class="btn btn-primary btn-sm">Create Class</button>
        </form>
      </div>

      <div class="card" style="margin-bottom:18px;">
        <h3>All Classes (${clsData.items.length})</h3>
        <table>
          <thead><tr><th>Class</th><th>Batch / Dept</th><th>Shift</th><th>Students</th><th>Guide Teacher (Assign / Switch / Remove)</th><th>Actions</th></tr></thead>
          <tbody>
            ${clsData.items
              .map(
                (c) => `
              <tr>
                <td><strong>${esc(c.code)} — ${esc(c.name)}</strong><br/><span class="badge ${c.is_active ? 'badge-ok' : 'badge-warn'}">${c.is_active ? 'Active' : 'Inactive'}</span></td>
                <td>${esc(c.department_code)} · ${esc(c.batch_code)}<br/><small>${esc(c.session_code)}</small></td>
                <td>${esc(c.shift || '-')}</td>
                <td>${Number(c.student_count || 0)}</td>
                <td>
                  <div style="display:flex;gap:6px;align-items:center;flex-wrap:wrap;">
                    <select id="gt-sel-${c.id}" style="min-width:190px;max-width:240px;padding:6px 8px;font-size:12.5px;">
                      ${teacherOpts(c.guide_teacher_profile_id)}
                    </select>
                    <button class="btn btn-sm btn-primary" data-saic-act="saveClassGuideTeacher" data-id="${esc(c.id)}">Save</button>
                    ${c.guide_teacher_profile_id ? `<button class="btn btn-sm btn-danger" data-saic-act="removeClassGuideTeacher" data-id="${esc(c.id)}">Remove</button>` : ''}
                  </div>
                </td>
                <td style="display:flex;gap:6px;flex-wrap:wrap;">
                  <button class="btn btn-sm btn-outline" data-saic-act="viewClass" data-id="${esc(c.id)}">View</button>
                  <button class="btn btn-sm btn-outline" data-saic-act="editClass" data-id="${esc(c.id)}" data-code="${esc(c.code)}" data-name="${esc(c.name)}" data-shift="${esc(c.shift || '')}">Update</button>
                </td>
              </tr>`,
              )
              .join('') || '<tr><td colspan="6">No classes created yet</td></tr>'}
          </tbody>
        </table>
      </div>`;

    document.getElementById('admin-create-class-form').onsubmit = async (e) => {
      e.preventDefault();
      try {
        const body = Object.fromEntries(new FormData(e.target).entries());
        if (!body.guideTeacherProfileId) delete body.guideTeacherProfileId;
        await api('admin/classes', { method: 'POST', body: JSON.stringify(body) });
        loadTab('classes');
      } catch (err) {
        alert(err.message);
      }
    };
  },

  async profile() {
    titleEl.textContent = 'My Profile & Account';
    const me = await api('auth/me');
    const u = me.user;
    localStorage.setItem('saic_user', JSON.stringify(u));
    const avatarHtml = u.avatarUrl
      ? `<img src="${esc(u.avatarUrl)}" alt="Profile Picture" style="width:74px;height:74px;border-radius:50%;object-fit:cover;border:2px solid var(--saic-primary);" />`
      : `<div style="width:74px;height:74px;border-radius:50%;background:var(--saic-primary);color:#fff;display:grid;place-items:center;font-size:26px;font-weight:800;">${esc((u.fullName || 'A')[0].toUpperCase())}</div>`;

    content.innerHTML = `
      <div class="card" style="max-width:720px;">
        <h3>Account Information</h3>
        <div style="display:flex;align-items:center;gap:16px;margin:14px 0 18px;flex-wrap:wrap;">
          ${avatarHtml}
          <div>
            <div style="font-size:17px;font-weight:700;">${esc(u.fullName)}</div>
            <div style="font-size:13px;color:var(--saic-muted);">${esc(u.email)} · ${esc((u.roles || []).join(', '))}</div>
          </div>
        </div>
        <form id="adm-avatar-form" style="margin-bottom:16px;padding:12px;border-radius:10px;background:var(--saic-surface-alt);">
          <label style="font-size:12px;font-weight:600;display:block;margin-bottom:6px;">Profile Picture (JPG, PNG, or WebP)</label>
          <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;">
            <input type="file" name="avatar" accept=".jpg,.jpeg,.png,.webp" required style="flex:1;" />
            <button type="submit" class="btn btn-primary btn-sm">Upload Photo</button>
          </div>
        </form>
        <form id="adm-profile-form" style="display:flex;flex-direction:column;gap:10px;">
          <div class="form-row">
            <div><label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Full Name</label><input name="fullName" value="${esc(u.fullName || '')}" required /></div>
            <div><label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Phone</label><input name="phone" value="${esc(u.phone || '')}" placeholder="01XXXXXXXXX" /></div>
          </div>
          <div class="form-row">
            <div><label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Address</label><input name="address" value="${esc(u.address || '')}" placeholder="Mirpur-14, Dhaka" /></div>
            <div><label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Date of Birth</label><input name="dateOfBirth" type="date" value="${esc(u.dateOfBirth || '')}" /></div>
          </div>
          <div><label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Bio</label><input name="bio" value="${esc(u.bio || '')}" placeholder="Short note..." /></div>
          <button type="submit" class="btn btn-primary btn-sm" style="align-self:flex-start;">Save Account Info</button>
        </form>
      </div>`;

    document.getElementById('adm-avatar-form').onsubmit = async (e) => {
      e.preventDefault();
      await api('auth/me/avatar', { method: 'POST', body: new FormData(e.target) });
      loadTab('profile');
    };
    document.getElementById('adm-profile-form').onsubmit = async (e) => {
      e.preventDefault();
      const payload = Object.fromEntries(new FormData(e.target).entries());
      const res = await api('auth/me/profile', { method: 'PATCH', body: JSON.stringify(payload) });
      localStorage.setItem('saic_user', JSON.stringify(res.user));
      userPill.textContent = `${res.user.fullName} (${(res.user.roles || []).join(', ')})`;
      alert('Account information updated!');
    };
  },

  async academics() {
    titleEl.textContent = 'Academic Structure Management';
    const a = await api('admin/academics/overview');
    const progOpts = a.programs.map((p) => `<option value="${p.id}">${esc(p.code)} — ${esc(p.name)}</option>`).join('');
    const deptOpts = a.departments.map((d) => `<option value="${d.id}">${esc(d.code)} — ${esc(d.name)}</option>`).join('');
    const sessOpts = a.sessions.map((s) => `<option value="${s.id}">${esc(s.code)} — ${esc(s.name)}</option>`).join('');
    const termOpts = a.terms.map((t) => `<option value="${t.id}">${esc(t.name)}</option>`).join('');
    const batchOpts = a.batches.map((b) => `<option value="${b.id}">${esc(b.code)} — ${esc(b.name)}</option>`).join('');
    const secOpts = a.sections.map((s) => `<option value="${s.id}">${esc(s.code)} — ${esc(s.name)}</option>`).join('');
    const subOpts = a.subjects.map((s) => `<option value="${s.id}">${esc(s.code)} — ${esc(s.name)}</option>`).join('');

    const toggleBtn = (entity, item) =>
      `<button class="btn btn-sm btn-outline" data-saic-act="toggleAcademicActive" data-entity="${esc(entity)}" data-id="${esc(item.id)}" data-active="${item.is_active ? 'false' : 'true'}">${item.is_active ? 'Deactivate' : 'Activate'}</button>`;

    content.innerHTML = `
      <div class="grid-4" style="margin-bottom:18px;">
        <div class="card"><p class="stat-lbl">Programs / Depts</p><p class="stat-val">${a.programs.length} / ${a.departments.length}</p></div>
        <div class="card"><p class="stat-lbl">Sessions / Terms</p><p class="stat-val">${a.sessions.length} / ${a.terms.length}</p></div>
        <div class="card"><p class="stat-lbl">Batches / Sections</p><p class="stat-val">${a.batches.length} / ${a.sections.length}</p></div>
        <div class="card"><p class="stat-lbl">Subjects / Offerings</p><p class="stat-val">${a.subjects.length} / ${a.offerings.length}</p></div>
      </div>

      <div class="grid-2" style="margin-bottom:18px;">
        <div class="card">
          <h3>Create Campus Branch</h3>
          <form class="acad-form" data-entity="branches">
            <div class="form-row">
              <input name="code" placeholder="Code (e.g. MIRPUR-14)" required />
              <input name="name" placeholder="Branch Name (e.g. Mirpur-14)" required />
            </div>
            <div class="form-row">
              <input name="address" placeholder="Address (optional)" />
            </div>
            <label style="display:flex;align-items:center;gap:6px;font-size:12.5px;margin-bottom:8px;">
              <input type="checkbox" name="isDefault" style="width:auto;" /> Set as Default Branch
            </label>
            <button type="submit" class="btn btn-primary btn-sm">Add Branch</button>
          </form>
        </div>

        <div class="card">
          <h3>Campus Branches (${(a.branches || []).length})</h3>
          <table><thead><tr><th>Code</th><th>Name</th><th>Default</th><th>Status</th><th></th></tr></thead><tbody>
            ${(a.branches || []).map((b) => `<tr><td>${esc(b.code)}</td><td>${esc(b.name)}</td><td>${b.is_default ? '<span class="badge badge-ok">Default</span>' : 'No'}</td><td><span class="badge ${b.is_active ? 'badge-ok' : 'badge-warn'}">${b.is_active ? 'Active' : 'Inactive'}</span></td><td>${toggleBtn('branches', b)}</td></tr>`).join('') || '<tr><td colspan="5">No branches yet</td></tr>'}
          </tbody></table>
        </div>

        <div class="card">
          <h3>Create Program</h3>
          <form class="acad-form" data-entity="programs">
            <div class="form-row">
              <input name="code" placeholder="Code (e.g. DIPLOMA)" required />
              <input name="name" placeholder="Program Name" required />
            </div>
            <div class="form-row">
              <select name="degreeLevel"><option value="DIPLOMA">DIPLOMA</option><option value="BSC">BSC</option></select>
              <input name="durationTerms" type="number" value="8" min="1" max="16" placeholder="Terms" />
            </div>
            <button type="submit" class="btn btn-primary btn-sm">Create Program</button>
          </form>
        </div>

        <div class="card">
          <h3>Create Department</h3>
          <form class="acad-form" data-entity="departments">
            <div class="form-row">
              <select name="programId" required>${progOpts || '<option value="">Create Program first</option>'}</select>
            </div>
            <div class="form-row">
              <input name="code" placeholder="Code (e.g. CST)" required />
              <input name="name" placeholder="Department Name" required />
            </div>
            <button type="submit" class="btn btn-primary btn-sm">Create Department</button>
          </form>
        </div>

        <div class="card">
          <h3>Create Session</h3>
          <form class="acad-form" data-entity="sessions">
            <div class="form-row">
              <select name="programId" required>${progOpts || '<option value="">Create Program first</option>'}</select>
            </div>
            <div class="form-row">
              <input name="code" placeholder="Code (e.g. 2025-26)" required />
              <input name="name" placeholder="Session Name (e.g. Session 2025-2026)" required />
            </div>
            <label style="display:flex;align-items:center;gap:6px;font-size:12.5px;margin-bottom:8px;">
              <input type="checkbox" name="isCurrent" style="width:auto;" /> Mark as Current Session
            </label>
            <button type="submit" class="btn btn-primary btn-sm">Create Session</button>
          </form>
        </div>

        <div class="card">
          <h3>Create Semester / Term</h3>
          <form class="acad-form" data-entity="terms">
            <div class="form-row">
              <select name="sessionId" required>${sessOpts || '<option value="">Create Session first</option>'}</select>
              <input name="name" placeholder="Term Name (e.g. 1st Semester)" required />
              <input name="sequenceOrder" type="number" value="1" min="1" max="16" style="max-width:90px;" />
            </div>
            <label style="display:flex;align-items:center;gap:6px;font-size:12.5px;margin-bottom:8px;">
              <input type="checkbox" name="isCurrent" style="width:auto;" /> Mark as Current Term
            </label>
            <button type="submit" class="btn btn-primary btn-sm">Create Term</button>
          </form>
        </div>

        <div class="card">
          <h3>Create Batch</h3>
          <form class="acad-form" data-entity="batches">
            <div class="form-row">
              <select name="departmentId" required>${deptOpts || '<option value="">Create Department first</option>'}</select>
              <select name="sessionId" required>${sessOpts || '<option value="">Create Session first</option>'}</select>
            </div>
            <div class="form-row">
              <input name="code" placeholder="Code (e.g. CST-25)" required />
              <input name="name" placeholder="Batch Name (e.g. Batch 2025)" required />
            </div>
            <button type="submit" class="btn btn-primary btn-sm">Create Batch</button>
          </form>
        </div>

        <div class="card">
          <h3>Create Section</h3>
          <form class="acad-form" data-entity="sections">
            <div class="form-row">
              <select name="batchId" required>${batchOpts || '<option value="">Create Batch first</option>'}</select>
            </div>
            <div class="form-row">
              <input name="code" placeholder="Code (e.g. A)" required />
              <input name="name" placeholder="Section Name (e.g. Section A)" required />
              <input name="shift" placeholder="Shift (e.g. Morning / Day)" />
            </div>
            <button type="submit" class="btn btn-primary btn-sm">Create Section</button>
          </form>
        </div>

        <div class="card">
          <h3>Create Subject</h3>
          <form class="acad-form" data-entity="subjects">
            <div class="form-row">
              <select name="departmentId" required>${deptOpts || '<option value="">Create Department first</option>'}</select>
            </div>
            <div class="form-row">
              <input name="code" placeholder="Code (e.g. 66611)" required />
              <input name="name" placeholder="Subject Name" required />
              <input name="creditHours" type="number" step="0.5" value="3.0" style="max-width:90px;" />
            </div>
            <button type="submit" class="btn btn-primary btn-sm">Create Subject</button>
          </form>
        </div>

        <div class="card">
          <h3>Create Subject Offering</h3>
          <form class="acad-form" data-entity="offerings">
            <div class="form-row">
              <select name="subjectId" required>${subOpts || '<option value="">Create Subject first</option>'}</select>
              <select name="termId" required>${termOpts || '<option value="">Create Term first</option>'}</select>
              <select name="sectionId" required>${secOpts || '<option value="">Create Section first</option>'}</select>
            </div>
            <button type="submit" class="btn btn-primary btn-sm">Create Offering</button>
          </form>
        </div>
      </div>

      <div class="grid-2" style="margin-bottom:18px;">
        <div class="card">
          <h3>Programs (${a.programs.length})</h3>
          <table><thead><tr><th>Code</th><th>Name</th><th>Level</th><th>Status</th><th></th></tr></thead><tbody>
            ${a.programs.map((p) => `<tr><td>${esc(p.code)}</td><td>${esc(p.name)}</td><td>${esc(p.degree_level)}</td><td><span class="badge ${p.is_active ? 'badge-ok' : 'badge-warn'}">${p.is_active ? 'Active' : 'Inactive'}</span></td><td>${toggleBtn('programs', p)}</td></tr>`).join('') || '<tr><td colspan="5">None</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <h3>Departments (${a.departments.length})</h3>
          <table><thead><tr><th>Code</th><th>Name</th><th>Status</th><th></th></tr></thead><tbody>
            ${a.departments.map((d) => `<tr><td>${esc(d.code)}</td><td>${esc(d.name)}</td><td><span class="badge ${d.is_active ? 'badge-ok' : 'badge-warn'}">${d.is_active ? 'Active' : 'Inactive'}</span></td><td>${toggleBtn('departments', d)}</td></tr>`).join('') || '<tr><td colspan="4">None</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <h3>Sessions (${a.sessions.length})</h3>
          <table><thead><tr><th>Code</th><th>Name</th><th>Current</th><th>Status</th><th></th></tr></thead><tbody>
            ${a.sessions.map((s) => `<tr><td>${esc(s.code)}</td><td>${esc(s.name)}</td><td>${s.is_current ? 'Yes' : 'No'}</td><td><span class="badge ${s.is_active ? 'badge-ok' : 'badge-warn'}">${s.is_active ? 'Active' : 'Inactive'}</span></td><td>${toggleBtn('sessions', s)}</td></tr>`).join('') || '<tr><td colspan="5">None</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <h3>Batches (${a.batches.length})</h3>
          <table><thead><tr><th>Code</th><th>Name</th><th>Status</th><th></th></tr></thead><tbody>
            ${a.batches.map((b) => `<tr><td>${esc(b.code)}</td><td>${esc(b.name)}</td><td><span class="badge ${b.is_active ? 'badge-ok' : 'badge-warn'}">${b.is_active ? 'Active' : 'Inactive'}</span></td><td>${toggleBtn('batches', b)}</td></tr>`).join('') || '<tr><td colspan="4">None</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <h3>Sections (${a.sections.length})</h3>
          <table><thead><tr><th>Code</th><th>Name</th><th>Shift</th><th>Status</th><th></th></tr></thead><tbody>
            ${a.sections.map((s) => `<tr><td>${esc(s.code)}</td><td>${esc(s.name)}</td><td>${esc(s.shift || '-')}</td><td><span class="badge ${s.is_active ? 'badge-ok' : 'badge-warn'}">${s.is_active ? 'Active' : 'Inactive'}</span></td><td>${toggleBtn('sections', s)}</td></tr>`).join('') || '<tr><td colspan="5">None</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <h3>Subjects &amp; Offerings (${a.subjects.length} / ${a.offerings.length})</h3>
          <table><thead><tr><th>Subject</th><th>Term</th><th>Section</th><th>Status</th><th></th></tr></thead><tbody>
            ${a.offerings.map((o) => `<tr><td>${esc(o.subject_code)} ${esc(o.subject_name)}</td><td>${esc(o.term_name)}</td><td>${esc(o.section_code)}</td><td><span class="badge ${o.is_active ? 'badge-ok' : 'badge-warn'}">${o.is_active ? 'Active' : 'Inactive'}</span></td><td>${toggleBtn('offerings', o)}</td></tr>`).join('') || '<tr><td colspan="5">No offerings yet</td></tr>'}
          </tbody></table>
        </div>
      </div>`;

    document.querySelectorAll('.acad-form').forEach((form) => {
      form.onsubmit = async (e) => {
        e.preventDefault();
        const entity = form.dataset.entity;
        const body = Object.fromEntries(new FormData(form).entries());
        const curCb = form.querySelector('input[name="isCurrent"]');
        if (curCb) body.isCurrent = curCb.checked;
        const defCb = form.querySelector('input[name="isDefault"]');
        if (defCb) body.isDefault = defCb.checked;
        try {
          await api(`admin/academics/${entity}`, { method: 'POST', body: JSON.stringify(body) });
          loadTab('academics');
        } catch (err) {
          alert(err.message);
        }
      };
    });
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
    const prioClass = (p) => (p === 'URGENT' ? 'badge-err' : p === 'HIGH' ? 'badge-warn' : '');
    const statusClass = (s) => (s === 'PUBLISHED' ? 'badge-ok' : 'badge-warn');
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Publish New Notice</h3>
        <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 10px;">
          <strong>HIGH / URGENT</strong> notices automatically pop up for students &amp; teachers. <strong>NORMAL / LOW</strong> notices show an unread red dot badge.
        </p>
        <form id="notice-form">
          <div class="form-row">
            <input name="title" placeholder="Notice Title *" required />
            <select name="priority"><option value="NORMAL">NORMAL (Red Dot)</option><option value="HIGH">HIGH (Auto Pop-Up)</option><option value="URGENT">URGENT (Auto Pop-Up + Email)</option><option value="LOW">LOW (Red Dot)</option></select>
            <select name="status"><option value="PUBLISHED">Publish Immediately</option><option value="DRAFT">Save as Draft</option></select>
          </div>
          <textarea name="body" rows="3" placeholder="Notice content..." required style="margin-bottom:10px;"></textarea>
          <button type="submit" class="btn btn-primary btn-sm">Publish Notice</button>
        </form>
      </div>
      <div class="card">
        <h3>All Notices (${data.items.length})</h3>
        <table><thead><tr><th>Title</th><th>Priority</th><th>Audience</th><th>Status</th><th>Author</th><th>Actions</th></tr></thead><tbody>
          ${data.items.map((n) => `
            <tr>
              <td><strong>${esc(n.title)}</strong></td>
              <td><span class="badge ${prioClass(n.priority)}">${esc(n.priority)}</span></td>
              <td>${esc(n.audience_type)}</td>
              <td><span class="badge ${statusClass(n.status)}">${n.status === 'ARCHIVED' ? 'DEACTIVATED' : esc(n.status)}</span></td>
              <td>${esc(n.author_name)}</td>
              <td style="display:flex;gap:6px;flex-wrap:wrap;">
                <button class="btn btn-sm btn-outline" data-saic-act="viewNoticeDetails" data-id="${esc(n.id)}">View</button>
                <button class="btn btn-sm btn-outline" data-saic-act="editNoticeModal" data-id="${esc(n.id)}">Edit</button>
                ${
                  n.status === 'PUBLISHED'
                    ? `<button class="btn btn-sm btn-outline" data-saic-act="toggleNoticeStatus" data-id="${esc(n.id)}" data-action="deactivate">Deactivate</button>`
                    : `<button class="btn btn-sm btn-primary" data-saic-act="toggleNoticeStatus" data-id="${esc(n.id)}" data-action="publish">Publish</button>`
                }
                <button class="btn btn-sm btn-danger" data-saic-act="deleteNotice" data-id="${esc(n.id)}">Delete</button>
              </td>
            </tr>`).join('') || '<tr><td colspan="6">No notices yet</td></tr>'}
        </tbody></table>
      </div>`;
    window._adminNoticesCache = data.items || [];
    document.getElementById('notice-form').onsubmit = async (e) => {
      e.preventDefault();
      const form = e.currentTarget;
      const saved = await SaicCore.runFormAction(form, async () => {
        const body = Object.fromEntries(new FormData(form).entries());
        await api('admin/notices', { method: 'POST', body: JSON.stringify(body) });
      }, { success: 'Notice saved.' });
      if (saved) { SaicCore.toast('Notice saved!'); loadTab('notices'); }
    };
  },

  async messages() {
    titleEl.textContent = 'Campus Messages (Web & Mobile)';
    const data = await api('messages/contacts');
    const contacts = data.contacts || [];
    content.innerHTML = `
      <div class="grid-2" style="align-items:start;">
        <div class="card">
          <h3>Students &amp; Teachers (${contacts.length})</h3>
          <input id="adm-msg-search" type="search" placeholder="Search by Unique ID, Roll, or Name..." style="margin:8px 0 12px;" />
          <div id="adm-msg-list" style="display:flex;flex-direction:column;gap:6px;max-height:430px;overflow-y:auto;">
            ${contacts
              .map(
                (c) => `
              <button type="button" class="btn btn-outline" data-search="${esc(`${c.uniqueId} ${c.fullName} ${c.subtitle}`).toLowerCase()}"
                style="justify-content:space-between;border-radius:10px;text-align:left;padding:10px 12px;"
                data-saic-act="openAdminThread" data-uid="${esc(c.userId)}" data-name="${esc(c.fullName)}">
                <span>
                  <strong style="display:block;font-size:13.5px;">${esc(c.fullName)}</strong>
                  <small style="color:var(--saic-muted);font-weight:500;">${esc(c.subtitle)}${c.uniqueId ? ` · ${esc(c.uniqueId)}` : ''}</small>
                </span>
                ${c.unreadCount ? `<span style="display:inline-flex;align-items:center;gap:5px;"><span style="width:9px;height:9px;border-radius:50%;background:#ef4444;display:inline-block;"></span><span class="badge badge-err">${c.unreadCount} new</span></span>` : ''}
              </button>`,
              )
              .join('') || '<p>No verified users to message yet.</p>'}
          </div>
        </div>
        <div class="card" id="adm-thread-box">
          <h3>Conversation</h3>
          <p style="margin-top:8px;">Select any student or teacher on the left to message them directly across the website and mobile app.</p>
        </div>
      </div>`;
    document.getElementById('adm-msg-search').oninput = (e) => {
      const q = e.target.value.trim().toLowerCase();
      document.querySelectorAll('#adm-msg-list button[data-search]').forEach((b) => {
        b.style.display = !q || b.dataset.search.includes(q) ? 'flex' : 'none';
      });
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

  async specialSettings() {
    titleEl.textContent = 'Special Settings & Student Assignment';
    const [sp, tsaRes, studentsRes, teachersRes] = await Promise.all([
      api('special-settings/me'),
      api('admin/student-teacher-assignments').catch(() => ({ items: [] })),
      api('admin/students?limit=200').catch(() => ({ items: [] })),
      api('admin/teachers').catch(() => ({ items: [] })),
    ]);

    if (!sp.specialSettingsEnabled) {
      content.innerHTML = `
        <div class="card" style="border-color:#f59e0b;">
          <h3>Special Settings Currently Removed</h3>
          <p style="margin-top:8px;">The Special Settings module is currently disabled/removed by Super Admin.</p>
          ${sp.canRemoveSpecialSettings ? `<button type="button" class="btn btn-primary btn-sm" style="margin-top:12px;" data-saic-act="toggleSpecialSettingsVisibility" data-enabled="true">Restore Special Settings</button>` : ''}
        </div>`;
      return;
    }

    const d = sp.details || {};
    const assignments = tsaRes.items || [];
    const students = studentsRes.items || [];
    const teachers = (teachersRes.items || []).filter((t) => t.account_status === 'VERIFIED');

    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;border-color:var(--saic-primary);">
        <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:12px;flex-wrap:wrap;">
          <div>
            <span class="badge badge-ok" style="margin-bottom:6px;">Role Scope: ${esc(sp.roleScope)}</span>
            <h3 style="margin:4px 0 4px;">${sp.roleScope === 'SUPER_ADMIN' ? 'Super Admin Special Settings Details' : 'Admin Special Settings Details'}</h3>
            <p style="font-size:12.5px;color:var(--saic-muted);margin:0;">Strictly isolated to ${esc(sp.roleScope)} — other roles cannot see these settings.</p>
          </div>
          ${
            sp.canRemoveSpecialSettings
              ? `<button type="button" class="btn btn-danger btn-sm" data-saic-act="toggleSpecialSettingsVisibility" data-enabled="false">Remove Special Settings</button>`
              : ''
          }
        </div>
        <div class="grid-3" style="margin-top:14px;">
          <div class="card" style="background:var(--saic-surface-alt);"><p class="stat-lbl">Institution</p><p style="font-weight:700;font-size:13.5px;margin:4px 0 0;">${esc(d.institutionName || 'SIMT')}</p></div>
          <div class="card" style="background:var(--saic-surface-alt);"><p class="stat-lbl">Default Branch</p><p style="font-weight:700;font-size:15px;margin:4px 0 0;">${esc(d.defaultBranchCode || 'MIRPUR-14')}</p></div>
          <div class="card" style="background:var(--saic-surface-alt);"><p class="stat-lbl">Student-Teacher Links</p><p class="stat-val">${Number(d.assignedStudentLinksCount || assignments.length)}</p></div>
        </div>
        <div style="margin-top:12px;">
          <strong style="font-size:12.5px;color:var(--saic-muted);text-transform:uppercase;letter-spacing:.06em;">Role Permissions &amp; Capabilities</strong>
          <ul style="margin:6px 0 0 18px;font-size:13.5px;line-height:1.7;">
            ${(d.capabilities || []).map((c) => `<li>${esc(c)}</li>`).join('')}
          </ul>
        </div>
      </div>

      <div class="card" style="margin-bottom:18px;border-color:${d.maintenanceMode ? '#dc2626' : 'var(--saic-border)'};background:${d.maintenanceMode ? 'rgba(220,38,38,.05)' : 'var(--saic-surface)'};">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:12px;flex-wrap:wrap;">
          <div>
            <span class="badge ${d.maintenanceMode ? 'badge-err' : 'badge-ok'}" style="margin-bottom:6px;">Maintenance Mode: ${d.maintenanceMode ? 'ACTIVE' : 'INACTIVE'}</span>
            <h3 style="margin:4px 0 4px;">Website &amp; Mobile App Maintenance Control</h3>
            <p style="font-size:12.5px;color:var(--saic-muted);margin:0;">When active, both the Website and Mobile App show the Maintenance Screen immediately (Admin Console remains accessible).</p>
          </div>
          <button type="button" class="btn ${d.maintenanceMode ? 'btn-primary' : 'btn-danger'} btn-sm" id="special-maintenance-toggle-btn" data-saic-act="toggleMaintenanceMode" data-enabled="${d.maintenanceMode ? 'false' : 'true'}">
            ${d.maintenanceMode ? 'Deactivate Maintenance Mode' : 'Activate Maintenance Mode'}
          </button>
        </div>
        <div style="margin-top:12px;display:flex;flex-direction:column;gap:8px;">
          <div style="display:flex;gap:8px;flex-wrap:wrap;">
            <input id="special-maintenance-title" value="${esc(d.maintenanceTitle || 'Scheduled Maintenance')}" placeholder="Title" style="flex:1;min-width:200px;" />
            <input id="special-maintenance-eta" value="${esc(d.maintenanceEta || '')}" placeholder="Back by, e.g. tonight 10 PM" style="flex:1;min-width:200px;" />
            <select id="special-maintenance-animation" style="min-width:150px;">
              ${['orbit','pulse','wave','none'].map((a) => `<option value="${a}" ${d.maintenanceAnimation === a ? 'selected' : ''}>Animation: ${a}</option>`).join('')}
            </select>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap;">
            <input id="special-maintenance-message" value="${esc(d.maintenanceMessage || 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.')}" placeholder="Maintenance screen message" style="flex:1;min-width:240px;" />
            <button type="button" class="btn btn-outline btn-sm" data-saic-act="toggleMaintenanceMode" data-enabled="${d.maintenanceMode ? 'true' : 'false'}">Save Screen</button>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
            <input type="file" id="special-maintenance-media" accept="image/png,image/jpeg,image/webp,image/gif,video/mp4,video/webm" style="flex:1;min-width:240px;" />
            <button type="button" class="btn btn-outline btn-sm" data-saic-act="uploadMaintenanceMedia">Upload Animation / Image / Video</button>
            ${d.maintenanceMedia ? `<button type="button" class="btn btn-outline btn-sm" data-saic-act="removeMaintenanceMedia">Remove Media</button>` : ''}
          </div>
          ${d.maintenanceMedia ? (d.maintenanceMediaType === 'video'
            ? `<video src="${esc(d.maintenanceMedia)}" autoplay muted loop playsinline style="max-width:420px;width:100%;border-radius:12px;"></video>`
            : `<img src="${esc(d.maintenanceMedia)}" alt="Maintenance media preview" style="max-width:420px;width:100%;border-radius:12px;" />`) : '<p style="font-size:12.5px;color:var(--saic-muted);margin:0;">No media uploaded. The animation above shows on the maintenance screen. Upload a GIF, image or short video to show that instead, on website and mobile.</p>'}
        </div>
      </div>

      <div class="card" style="margin-bottom:18px;">
        <h3>Assign Student to Specific Teacher</h3>
        <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 12px;">Assign any student under a specific Teacher or Guide Teacher. Select from the dropdown or enter a Student ID / Roll.</p>
        <form id="assign-student-teacher-form">
          <div class="form-row">
            <select name="teacherProfileId" required>
              <option value="">Select Teacher *</option>
              ${teachers.map((t) => `<option value="${t.id}">${esc(t.full_name)} (${esc(t.employee_code || t.department_code)})${t.is_guide_teacher ? ' · Guide' : ''}</option>`).join('')}
            </select>
            <select name="studentProfileId">
              <option value="">Select Registered Student (or type ID →)</option>
              ${students.map((s) => `<option value="${s.id}">${esc(s.student_id_number)} — ${esc(s.full_name)} (${esc(s.department_code)})</option>`).join('')}
            </select>
            <input name="studentIdNumber" placeholder="Or enter Student ID / Roll" />
          </div>
          <div class="form-row">
            <input name="notes" placeholder="Optional note (e.g. Mentor / Project Supervisor)" />
            <button type="submit" class="btn btn-primary btn-sm" style="max-width:210px;">Assign Student to Teacher</button>
          </div>
        </form>
      </div>

      <div class="card">
        <h3>Assigned Students by Teacher (${assignments.length})</h3>
        <table>
          <thead><tr><th>Student ID</th><th>Student Name</th><th>Dept</th><th>Assigned Teacher</th><th>Type</th><th>Notes</th><th>Action</th></tr></thead>
          <tbody>
            ${assignments.map((a) => `
              <tr>
                <td><strong>${esc(a.student_id_number)}</strong></td>
                <td>${esc(a.student_name)}<br/><small style="color:var(--saic-muted);">${esc(a.student_email)}</small></td>
                <td>${esc(a.student_department_code)}</td>
                <td><strong>${esc(a.teacher_name)}</strong><br/><small style="color:var(--saic-muted);">${esc(a.teacher_code || a.teacher_designation)}</small></td>
                <td><span class="badge ${a.assignment_type === 'GUIDE_LINKED' ? 'badge-ok' : ''}">${a.assignment_type === 'GUIDE_LINKED' ? 'Guide Linked' : 'Admin Assigned'}</span></td>
                <td>${esc(a.notes || '-')}</td>
                <td><button type="button" class="btn btn-sm btn-danger" data-saic-act="removeStudentTeacherAssignment" data-id="${esc(a.id)}">Unassign</button></td>
              </tr>`).join('') || '<tr><td colspan="7">No students assigned to specific teachers yet.</td></tr>'}
          </tbody>
        </table>
      </div>`;

    document.getElementById('assign-student-teacher-form').onsubmit = async (e) => {
      e.preventDefault();
      const body = Object.fromEntries(new FormData(e.target).entries());
      if (!body.studentProfileId && !body.studentIdNumber) {
        return SaicCore.toast('Select a student or enter a Student ID / Roll.', 'err');
      }
      try {
        await api('admin/student-teacher-assignments', { method: 'POST', body: JSON.stringify(body) });
        SaicCore.toast('Student assigned to teacher!');
        loadTab('specialSettings');
      } catch (err) {
        SaicCore.toast(err.message, 'err');
      }
    };
  },

  async audit() {
    titleEl.textContent = 'Audit Logs';
    const data = await api('admin/audit-logs?limit=100');
    content.innerHTML = `<div class="card"><table><thead><tr><th>Time (UTC)</th><th>Action</th><th>Entity</th><th>Actor</th></tr></thead><tbody>
      ${data.items.map((a) => `<tr><td>${esc(a.created_at)}</td><td>${esc(a.action)}</td><td>${esc(a.entity_type)}</td><td>${esc(a.actor_name || 'System')}</td></tr>`).join('') || '<tr><td colspan="4">No logs yet</td></tr>'}
    </tbody></table></div>`;
  },

  async settings() {
    titleEl.textContent = 'Super Admin Settings & Mail';
    const me = await api('auth/me');
    const isSuperAdmin = (me.user.roles || []).includes('SUPER_ADMIN');
    if (!isSuperAdmin) {
      const setData = await api('admin/settings').catch(() => ({ settings: {} }));
      const st = setData.settings || {};
      content.innerHTML = `
        <div class="card" style="margin-bottom:18px;border-color:#f59e0b;">
          <h3>Platform Settings (Read-Only for Campus Admin)</h3>
          <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 12px;">
            Only <strong>Super Admin</strong> can edit global registration settings, SMTP server config, email templates, or use Auto-Login.
          </p>
          <table><tbody>
            <tr><th style="width:260px;">Institution Name</th><td><strong>${esc(st.institution_name || 'Saic Institute of Management and Technology (SIMT)')}</strong></td></tr>
            <tr><th>Default Branch</th><td>${esc(st.default_branch_code || 'MIRPUR-14')}</td></tr>
            <tr><th>Student Self-Registration</th><td><span class="badge ${st.allow_student_registration !== 'false' ? 'badge-ok' : 'badge-warn'}">${st.allow_student_registration !== 'false' ? 'Enabled' : 'Disabled'}</span></td></tr>
            <tr><th>Teacher Self-Registration</th><td><span class="badge ${st.allow_teacher_registration !== 'false' ? 'badge-ok' : 'badge-warn'}">${st.allow_teacher_registration !== 'false' ? 'Enabled' : 'Disabled'}</span></td></tr>
            <tr><th>Require Admin Confirmation for Teachers</th><td><span class="badge">${st.require_teacher_admin_approval !== 'false' ? 'Required' : 'Auto-Verify'}</span></td></tr>
            <tr><th>Require College ID Photo</th><td><span class="badge">${st.require_student_college_id !== 'false' ? 'Required' : 'Optional'}</span></td></tr>
          </tbody></table>
          <div style="display:flex;gap:10px;flex-wrap:wrap;margin-top:14px;">
            <a href="${SaicCore.basePath}/portal?as=student" class="btn btn-outline btn-sm">Preview Portal as Student →</a>
            <a href="${SaicCore.basePath}/portal?as=teacher" class="btn btn-outline btn-sm">Preview Portal as Teacher →</a>
          </div>
        </div>`;
      return;
    }
    const [setData, smtp, tplData] = await Promise.all([
      api('admin/settings'),
      api('admin/smtp/status'),
      api('admin/mail-templates').catch(() => ({ items: [] })),
    ]);
    const st = setData.settings || {};
    const templates = tplData.items || [];
    window._adminMailTemplatesCache = templates;
    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <h3>Global Platform Settings (Super Admin)</h3>
        <p style="font-size:12.5px;color:var(--saic-muted);margin:4px 0 12px;">Changes here apply across the website and mobile app immediately.</p>
        <form id="platform-settings-form" style="display:flex;flex-direction:column;gap:12px;">
          <div class="form-row">
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">College / Institution Name (Auto-set on Registration)</label>
              <input name="institution_name" value="${esc(st.institution_name || 'Saic Institute of Management and Technology (SIMT)')}" required />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Default Branch Code</label>
              <input name="default_branch_code" value="${esc(st.default_branch_code || 'MIRPUR-14')}" required />
            </div>
          </div>
          <div class="form-row">
            <label style="display:flex;align-items:center;gap:8px;font-size:13px;">
              <input type="checkbox" name="allow_student_registration" ${st.allow_student_registration !== 'false' ? 'checked' : ''} style="width:auto;" />
              Allow Student Self-Registration
            </label>
            <label style="display:flex;align-items:center;gap:8px;font-size:13px;">
              <input type="checkbox" name="allow_teacher_registration" ${st.allow_teacher_registration !== 'false' ? 'checked' : ''} style="width:auto;" />
              Allow Teacher Self-Registration
            </label>
          </div>
          <div class="form-row">
            <label style="display:flex;align-items:center;gap:8px;font-size:13px;">
              <input type="checkbox" name="require_teacher_admin_approval" ${st.require_teacher_admin_approval !== 'false' ? 'checked' : ''} style="width:auto;" />
              Require Admin Confirmation for New Teachers
            </label>
            <label style="display:flex;align-items:center;gap:8px;font-size:13px;">
              <input type="checkbox" name="require_student_college_id" ${st.require_student_college_id !== 'false' ? 'checked' : ''} style="width:auto;" />
              Require College ID Photo for Unlisted Students
            </label>
          </div>
          <div class="form-row">
            <label style="display:flex;align-items:center;gap:8px;font-size:13px;">
              <input type="checkbox" name="special_settings_enabled" ${st.special_settings_enabled !== 'false' ? 'checked' : ''} style="width:auto;" />
              Show Special Settings Module (Super Admin, Admin &amp; Teacher Panels)
            </label>
          </div>
          <div style="border:1px solid ${st.maintenance_mode === 'true' ? '#dc2626' : 'var(--saic-border)'};background:${st.maintenance_mode === 'true' ? 'rgba(220,38,38,.08)' : 'transparent'};border-radius:10px;padding:12px;display:flex;flex-direction:column;gap:8px;">
            <label style="display:flex;align-items:center;gap:8px;font-size:13.5px;font-weight:700;color:${st.maintenance_mode === 'true' ? '#b91c1c' : 'var(--saic-text)'};">
              <input type="checkbox" name="maintenance_mode" ${st.maintenance_mode === 'true' ? 'checked' : ''} style="width:auto;" />
              Enable Maintenance Mode (Shows Maintenance Screen on BOTH Website &amp; Mobile App)
            </label>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Maintenance Screen Message</label>
              <input name="maintenance_message" value="${esc(st.maintenance_message || 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.')}" placeholder="Maintenance message shown to students &amp; teachers" />
            </div>
          </div>
          <div style="display:flex;align-items:center;gap:10px;">
            <button type="submit" class="btn btn-primary btn-sm">Save Platform Settings</button>
            <span id="platform-settings-msg" style="font-size:12.5px;"></span>
          </div>
        </form>
      </div>

      <div class="card" style="margin-bottom:18px;">
        <h3>SMTP &amp; Email Driver Configuration</h3>
        <p style="margin:8px 0;">
          <strong>Driver:</strong> ${esc(String(smtp.driver || 'disabled').toUpperCase())} &nbsp;|&nbsp;
          <strong>Server:</strong> ${smtp.host ? `${esc(smtp.host)}:${smtp.port}` : 'Not configured'} &nbsp;|&nbsp;
          <strong>Default From:</strong> ${esc(smtp.fromName)} &lt;${esc(smtp.from)}&gt;
        </p>
        <p style="margin-bottom:14px;">
          <span class="badge ${smtp.connectionOk ? 'badge-ok' : 'badge-warn'}">${esc(smtp.connectionMessage)}</span>
        </p>
        <form id="smtp-config-form" style="display:flex;flex-direction:column;gap:10px;padding-top:12px;border-top:1px solid var(--saic-border);">
          <div class="form-row">
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Email Driver</label>
              <select name="driver">
                <option value="smtp" ${smtp.driver === 'smtp' ? 'selected' : ''}>SMTP Server (Gmail / Brevo / Hostinger / cPanel)</option>
                <option value="mail" ${smtp.driver === 'mail' ? 'selected' : ''}>PHP Native mail()</option>
                <option value="console" ${smtp.driver === 'console' ? 'selected' : ''}>Console / Log Mode (Testing)</option>
                <option value="disabled" ${smtp.driver === 'disabled' ? 'selected' : ''}>Disabled</option>
              </select>
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">SMTP Host</label>
              <input name="host" value="${esc(smtp.host || '')}" placeholder="e.g. smtp.gmail.com" />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">Port</label>
              <input name="port" type="number" value="${Number(smtp.port || 587)}" placeholder="587 or 465" />
            </div>
          </div>
          <div class="form-row">
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">SMTP Username / Email</label>
              <input name="user" value="${esc(smtp.user || '')}" placeholder="yourname@gmail.com" />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">SMTP Password / App Password</label>
              <input name="pass" type="password" placeholder="${smtp.hasAuth ? '•••••••• (leave blank to keep)' : 'Enter SMTP password'}" />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">From Email</label>
              <input name="from" type="email" value="${esc(smtp.from || 'noreply@saiccampus.edu.bd')}" />
            </div>
            <div>
              <label style="font-size:12px;font-weight:600;display:block;margin-bottom:4px;">From Name</label>
              <input name="fromName" value="${esc(smtp.fromName || 'SAIC CAMPUS')}" />
            </div>
          </div>
          <label style="display:flex;align-items:center;gap:8px;font-size:13px;">
            <input type="checkbox" name="secure" ${smtp.secure ? 'checked' : ''} style="width:auto;" />
            Use SSL/TLS (check for port 465; uncheck for STARTTLS port 587)
          </label>
          <div style="display:flex;align-items:center;gap:10px;">
            <button type="submit" class="btn btn-primary btn-sm">Save &amp; Enable Email Driver</button>
            <span id="smtp-config-msg" style="font-size:12.5px;"></span>
          </div>
        </form>
      </div>

      <div class="card" style="margin-bottom:18px;">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:10px;flex-wrap:wrap;margin-bottom:10px;">
          <div>
            <h3 style="margin:0;">Email Templates Manager (${templates.length})</h3>
            <p style="font-size:12.5px;color:var(--saic-muted);margin:3px 0 0;">View, add, edit, remove, or load any template into the mail sender below.</p>
          </div>
          <button type="button" class="btn btn-primary btn-sm" data-saic-act="openMailTemplateModal" data-id="">+ Add New Template</button>
        </div>
        <table>
          <thead><tr><th>Template Name</th><th>Category</th><th>Type</th><th>Subject</th><th>Status</th><th>Actions</th></tr></thead>
          <tbody>
            ${templates.map((t) => `
              <tr>
                <td><strong>${esc(t.name)}</strong><br/><small style="color:var(--saic-muted);">${esc(t.slug)}${t.is_system ? ' · System' : ''}</small></td>
                <td><span class="badge">${esc(t.category)}</span></td>
                <td>${esc(t.message_type)}</td>
                <td>${esc(String(t.subject || '').slice(0, 60))}</td>
                <td><span class="badge ${t.is_active ? 'badge-ok' : 'badge-warn'}">${t.is_active ? 'Active' : 'Inactive'}</span></td>
                <td style="display:flex;gap:6px;flex-wrap:wrap;">
                  <button type="button" class="btn btn-sm btn-primary" data-saic-act="useMailTemplate" data-id="${esc(t.id)}">Use</button>
                  <button type="button" class="btn btn-sm btn-outline" data-saic-act="openMailTemplateModal" data-id="${esc(t.id)}">Edit</button>
                  <button type="button" class="btn btn-sm btn-danger" data-saic-act="deleteMailTemplate" data-id="${esc(t.id)}">Remove</button>
                </td>
              </tr>`).join('') || '<tr><td colspan="6">No templates yet. Click "+ Add New Template".</td></tr>'}
          </tbody>
        </table>
      </div>

      <div class="card" style="margin-bottom:18px;">
        <h3>Custom Mail Sender</h3>
        <p style="margin-bottom:14px;">Send custom institutional emails — choose message type (Branded Template, Custom HTML, or Plain Text) or load any template above.</p>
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
        <h3>Signed-In Administrator &amp; Portal Preview</h3>
        <p style="margin-bottom:12px;"><strong>${esc(me.user.fullName)}</strong> (${esc(me.user.email)}) · Roles: ${esc(me.user.roles.join(', '))}</p>
        <div style="display:flex;gap:10px;flex-wrap:wrap;">
          <a href="${SaicCore.basePath}/portal?as=student" class="btn btn-outline btn-sm">Preview Portal as Student →</a>
          <a href="${SaicCore.basePath}/portal?as=teacher" class="btn btn-outline btn-sm">Preview Portal as Teacher →</a>
        </div>
      </div>`;

    const psForm = document.getElementById('platform-settings-form');
    if (psForm) {
      psForm.onsubmit = async (e) => {
        e.preventDefault();
        const msg = document.getElementById('platform-settings-msg');
        msg.textContent = 'Saving...';
        try {
          const settingsPayload = {
            institution_name: psForm.querySelector('[name="institution_name"]').value.trim(),
            default_branch_code: psForm.querySelector('[name="default_branch_code"]').value.trim().toUpperCase(),
            allow_student_registration: String(psForm.querySelector('[name="allow_student_registration"]').checked),
            allow_teacher_registration: String(psForm.querySelector('[name="allow_teacher_registration"]').checked),
            require_teacher_admin_approval: String(psForm.querySelector('[name="require_teacher_admin_approval"]').checked),
            require_student_college_id: String(psForm.querySelector('[name="require_student_college_id"]').checked),
            special_settings_enabled: String(psForm.querySelector('[name="special_settings_enabled"]').checked),
            maintenance_mode: String(psForm.querySelector('[name="maintenance_mode"]').checked),
            maintenance_message: psForm.querySelector('[name="maintenance_message"]').value.trim() || 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.',
          };
          await api('admin/settings', { method: 'PUT', body: JSON.stringify({ settings: settingsPayload }) });
          syncSpecialSettingsNavVisibility(psForm.querySelector('[name="special_settings_enabled"]').checked);
          msg.style.color = '#15803d';
          msg.textContent = 'Settings saved and live.';
          SaicCore.toast('Platform settings saved!');
        } catch (err) {
          msg.style.color = '#b91c1c';
          msg.textContent = err.message;
        }
      };
    }

    const smtpCfgForm = document.getElementById('smtp-config-form');
    if (smtpCfgForm) {
      smtpCfgForm.onsubmit = async (e) => {
        e.preventDefault();
        const msg = document.getElementById('smtp-config-msg');
        msg.textContent = 'Saving & testing connection...';
        const fd = new FormData(smtpCfgForm);
        const payload = {
          driver: String(fd.get('driver') || 'smtp'),
          host: String(fd.get('host') || '').trim(),
          port: Number(fd.get('port') || 587),
          user: String(fd.get('user') || '').trim(),
          pass: String(fd.get('pass') || ''),
          from: String(fd.get('from') || '').trim(),
          fromName: String(fd.get('fromName') || '').trim(),
          secure: fd.get('secure') === 'on',
        };
        try {
          const res = await api('admin/smtp/config', { method: 'PUT', body: JSON.stringify(payload) });
          SaicCore.toast(res.connectionOk ? 'Email driver enabled & connected!' : res.connectionMessage, res.connectionOk ? 'ok' : 'warn');
          loadTab('settings');
        } catch (err) {
          msg.style.color = '#b91c1c';
          msg.textContent = err.message;
        }
      };
    }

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

function isSuperAdminUser() {
  const u = JSON.parse(localStorage.getItem('saic_user') || 'null');
  return Boolean(u && Array.isArray(u.roles) && u.roles.includes('SUPER_ADMIN'));
}

window.adminEditIdCard = async (userId, currentName, currentIdNo) => {
  const returnTab = activeTab || 'students';
  const bloodGroups = ['', 'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
  SaicCore.openModal({
    title: 'Edit Digital ID Card',
    subtitle: `${currentName} (${currentIdNo || 'No ID set'})`,
    bodyHtml: `
      <div id="adm-idcard-msg"></div>
      <form id="adm-idcard-form" style="display:grid;gap:12px;">
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Full Name on ID Card</label>
          <input name="fullName" value="${esc(currentName || '')}" required />
        </div>
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Student / Teacher ID No / Roll</label>
          <input name="studentIdNumber" value="${esc(currentIdNo || '')}" placeholder="e.g. SIMT-2025-001 or Board Roll" />
        </div>
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Blood Group (optional update)</label>
          <select name="bloodGroup">
            ${bloodGroups.map((bg) => `<option value="${bg}">${bg || 'Keep existing blood group'}</option>`).join('')}
          </select>
        </div>
        <label style="display:flex;align-items:center;gap:8px;font-size:13px;cursor:pointer;">
          <input type="checkbox" name="idCardLocked" checked style="width:auto;" />
          Keep ID Card permanently locked (uncheck to unlock for user)
        </label>
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="adm-idcard-form" class="btn btn-primary btn-sm">Save Changes</button>
    `,
  });
  document.getElementById('adm-idcard-form').onsubmit = async (e) => {
    e.preventDefault();
    const msg = document.getElementById('adm-idcard-msg');
    msg.innerHTML = '';
    const fd = new FormData(e.target);
    const payload = { idCardLocked: fd.get('idCardLocked') === 'on' };
    const fn = String(fd.get('fullName') || '').trim();
    const sid = String(fd.get('studentIdNumber') || '').trim();
    const bg = String(fd.get('bloodGroup') || '').trim();
    if (fn) payload.fullName = fn;
    if (sid) payload.studentIdNumber = sid;
    if (bg) payload.bloodGroup = bg.toUpperCase();
    try {
      await api(`admin/users/${userId}/id-card`, { method: 'PATCH', body: JSON.stringify(payload) });
      SaicCore.closeModal();
      SaicCore.toast('ID Card updated successfully!');
      loadTab(returnTab);
    } catch (err) {
      msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

window.adminChangeUserPassword = async (userId, fullName) => {
  SaicCore.openModal({
    title: 'Reset User Password',
    subtitle: `${fullName} · Signs out all active sessions`,
    size: 'sm',
    bodyHtml: `
      <div id="adm-pw-msg"></div>
      <form id="adm-pw-form" style="display:grid;gap:12px;">
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">New Password</label>
          <input type="password" name="newPassword" minlength="10" required placeholder="Min 10 chars, letters & numbers" />
        </div>
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Confirm Password</label>
          <input type="password" name="confirmPassword" minlength="10" required placeholder="Re-enter password" />
        </div>
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="adm-pw-form" class="btn btn-primary btn-sm">Update Password</button>
    `,
  });
  document.getElementById('adm-pw-form').onsubmit = async (e) => {
    e.preventDefault();
    const msg = document.getElementById('adm-pw-msg');
    msg.innerHTML = '';
    const fd = new FormData(e.target);
    const newPassword = String(fd.get('newPassword') || '');
    const confirmPassword = String(fd.get('confirmPassword') || '');
    if (newPassword !== confirmPassword) {
      msg.innerHTML = '<div class="alert alert-err" style="margin-bottom:10px;">Passwords do not match.</div>';
      return;
    }
    try {
      await api(`admin/users/${userId}/reset-password`, {
        method: 'POST',
        body: JSON.stringify({ newPassword }),
      });
      SaicCore.closeModal();
      SaicCore.toast(`Password updated for ${fullName}.`);
    } catch (err) {
      msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

window.superAdminAutoLogin = async (userId, fullName) => {
  SaicCore.confirmModal({
    title: 'Super Admin Auto-Login',
    message: `Switch your active browser session into ${fullName}'s account?`,
    confirmLabel: 'Auto-Login Now',
    onConfirm: async () => {
      const res = await api(`admin/users/${userId}/impersonate`, { method: 'POST' });
      SaicCore.setSession({
        accessToken: res.accessToken,
        refreshToken: res.refreshToken,
        user: res.user,
      });
      window.location.href = res.redirectTo || '/portal';
    },
  });
};

window.saveClassGuideTeacher = async (sectionId) => {
  const sel = document.getElementById(`gt-sel-${sectionId}`);
  const teacherProfileId = sel?.value || null;
  try {
    await api(`admin/classes/${sectionId}/guide-teacher`, {
      method: 'PUT',
      body: JSON.stringify({ teacherProfileId }),
    });
    SaicCore.toast(teacherProfileId ? 'Guide Teacher assigned!' : 'Guide Teacher removed.');
    loadTab('classes');
  } catch (err) {
    SaicCore.toast(err.message, 'err');
  }
};

window.removeClassGuideTeacher = async (sectionId) => {
  SaicCore.confirmModal({
    title: 'Remove Guide Teacher',
    message: 'Remove the currently assigned Guide Teacher from this class?',
    confirmLabel: 'Remove',
    danger: true,
    onConfirm: async () => {
      await api(`admin/classes/${sectionId}/guide-teacher`, {
        method: 'PUT',
        body: JSON.stringify({ teacherProfileId: null }),
      });
      SaicCore.toast('Guide Teacher removed from class.');
      loadTab('classes');
    },
  });
};

window.editClassPrompt = async (sectionId, currentCode, currentName, currentShift) => {
  SaicCore.openModal({
    title: `Update Class — ${currentCode}`,
    subtitle: 'Modify class code, name, or shift timing',
    size: 'sm',
    bodyHtml: `
      <div id="edit-class-msg"></div>
      <form id="edit-class-form" style="display:grid;gap:12px;">
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Class / Section Code</label>
          <input name="code" value="${esc(currentCode || '')}" required />
        </div>
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Class Name</label>
          <input name="name" value="${esc(currentName || '')}" required />
        </div>
        <div>
          <label style="display:block;font-size:13px;font-weight:600;margin-bottom:5px;">Shift</label>
          <input name="shift" value="${esc(currentShift || '')}" placeholder="e.g. 1st Shift / Morning / Day" />
        </div>
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="edit-class-form" class="btn btn-primary btn-sm">Save Updates</button>
    `,
  });
  document.getElementById('edit-class-form').onsubmit = async (e) => {
    e.preventDefault();
    const msg = document.getElementById('edit-class-msg');
    msg.innerHTML = '';
    const fd = new FormData(e.target);
    try {
      await api(`admin/classes/${sectionId}`, {
        method: 'PATCH',
        body: JSON.stringify({
          code: String(fd.get('code') || '').trim(),
          name: String(fd.get('name') || '').trim(),
          shift: String(fd.get('shift') || '').trim(),
        }),
      });
      SaicCore.closeModal();
      SaicCore.toast('Class updated successfully!');
      loadTab('classes');
    } catch (err) {
      msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

window.viewClassDetails = async (sectionId) => {
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: 'Class Details',
    subtitle: 'Loading class roster and offerings...',
    backLabel: 'Back to Classes',
    onBack: () => loadTab('classes'),
    bodyHtml: '<div class="card">Loading class details...</div>',
  });
  try {
    const data = await api(`admin/classes/${sectionId}/details`);
    const c = data.cls;
    SaicCore.renderSubPage({
      titleEl,
      contentEl: content,
      title: `Class ${c.code} — ${c.name}`,
      subtitle: `${c.department_code} · Batch ${c.batch_code} · Shift: ${c.shift || 'Standard'}`,
      backLabel: 'Back to Classes',
      onBack: () => loadTab('classes'),
      actionsHtml: `<button type="button" class="btn btn-primary btn-sm" data-saic-act="editClass" data-id="${esc(c.id)}" data-code="${esc(c.code)}" data-name="${esc(c.name)}" data-shift="${esc(c.shift || '')}">Update Class</button>`,
      bodyHtml: `
        <div class="grid-3" style="margin-bottom:18px;">
          <div class="card"><p class="stat-lbl">Guide Teacher</p><p style="font-size:15px;font-weight:700;margin:6px 0 0;">${c.guide_teacher_name ? `${esc(c.guide_teacher_name)} (${esc(c.guide_teacher_code || 'Faculty')})` : 'Not assigned'}</p></div>
          <div class="card"><p class="stat-lbl">Enrolled Students</p><p class="stat-val">${data.students.length}</p></div>
          <div class="card"><p class="stat-lbl">Subject Offerings</p><p class="stat-val">${data.offerings.length}</p></div>
        </div>
        <div class="grid-2">
          <div class="card">
            <h3>Students (${data.students.length})</h3>
            <table><thead><tr><th>Roll / ID</th><th>Name</th><th>Email</th><th>Status</th></tr></thead><tbody>
              ${data.students.map((s) => `<tr><td><strong>${esc(s.student_id_number)}</strong></td><td>${esc(s.full_name)}</td><td>${esc(s.email)}</td><td><span class="badge ${s.account_status === 'VERIFIED' ? 'badge-ok' : 'badge-warn'}">${esc(s.account_status)}</span></td></tr>`).join('') || '<tr><td colspan="4">No students enrolled in this class yet</td></tr>'}
            </tbody></table>
          </div>
          <div class="card">
            <h3>Subject Offerings (${data.offerings.length})</h3>
            <table><thead><tr><th>Subject</th><th>Semester</th><th>Assigned Teachers</th></tr></thead><tbody>
              ${data.offerings.map((o) => `<tr><td>${esc(o.subject_code)} ${esc(o.subject_name)}</td><td>${esc(o.term_name)}</td><td>${esc(o.teachers || 'Unassigned')}</td></tr>`).join('') || '<tr><td colspan="3">No subject offerings for this class yet</td></tr>'}
            </tbody></table>
          </div>
        </div>`,
    });
  } catch (err) {
    const body = document.getElementById('saic-subpage-body');
    if (body) body.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
};

window.viewStudentDetails = (userId) => {
  const s = (window._adminStudentsCache || []).find((x) => x.user_id === userId);
  if (!s) return SaicCore.toast('Student details not found.', 'err');
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: s.full_name || 'Student Details',
    subtitle: `Student ID / Roll: ${s.student_id_number || '-'} · ${s.email}`,
    backLabel: 'Back to Students',
    onBack: () => loadTab('students'),
    actionsHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="editIdCard" data-uid="${esc(s.user_id)}" data-name="${esc(s.full_name)}" data-sid="${esc(s.student_id_number)}">Edit ID Card</button>
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="changePw" data-uid="${esc(s.user_id)}" data-name="${esc(s.full_name)}">Reset Password</button>
      ${isSuperAdminUser() ? `<button type="button" class="btn btn-primary btn-sm" data-saic-act="autoLogin" data-uid="${esc(s.user_id)}" data-name="${esc(s.full_name)}">Auto-Login</button>` : ''}
    `,
    bodyHtml: `
      <div class="grid-3" style="margin-bottom:18px;">
        <div class="card"><p class="stat-lbl">Account Status</p><p style="margin:6px 0 0;"><span class="badge ${s.account_status === 'VERIFIED' ? 'badge-ok' : 'badge-warn'}">${esc(s.account_status)}</span></p></div>
        <div class="card"><p class="stat-lbl">Department</p><p style="font-size:16px;font-weight:700;margin:6px 0 0;">${esc(s.department_code || '-')}</p></div>
        <div class="card"><p class="stat-lbl">Batch &amp; Section</p><p style="font-size:16px;font-weight:700;margin:6px 0 0;">${esc(s.batch_code || '-')} / ${esc(s.section_code || '-')}</p></div>
      </div>
      <div class="card">
        <h3>Student Record</h3>
        <table><tbody>
          <tr><th style="width:200px;">Full Name</th><td><strong>${esc(s.full_name)}</strong></td></tr>
          <tr><th>Email Address</th><td>${esc(s.email)}</td></tr>
          <tr><th>Student ID / Board Roll</th><td>${esc(s.student_id_number || '-')}</td></tr>
          <tr><th>Program / Session</th><td>${esc(s.program_code || 'Diploma')} · ${esc(s.session_code || '-')}</td></tr>
          <tr><th>Campus Branch</th><td>${esc(s.branch_name || 'Mirpur-14')}</td></tr>
        </tbody></table>
      </div>`,
  });
};

window.viewTeacherDetails = (teacherId) => {
  const t = (window._adminTeachersCache || []).find((x) => x.id === teacherId);
  if (!t) return SaicCore.toast('Teacher details not found.', 'err');
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: t.full_name || 'Teacher Details',
    subtitle: `${t.employee_code || 'Faculty'} · ${t.designation || 'Instructor'} · ${t.email}`,
    backLabel: 'Back to Teachers',
    onBack: () => loadTab('teachers'),
    actionsHtml: `
      <button type="button" class="btn btn-primary btn-sm" data-saic-act="assignOfferings" data-id="${esc(t.id)}" data-name="${esc(t.full_name)}">Assign Classes (${Number(t.assigned_count || 0)})</button>
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="changePw" data-uid="${esc(t.user_id)}" data-name="${esc(t.full_name)}">Reset Password</button>
      ${isSuperAdminUser() ? `<button type="button" class="btn btn-accent btn-sm" data-saic-act="autoLogin" data-uid="${esc(t.user_id)}" data-name="${esc(t.full_name)}">Auto-Login</button>` : ''}
    `,
    bodyHtml: `
      <div class="grid-3" style="margin-bottom:18px;">
        <div class="card"><p class="stat-lbl">Status</p><p style="margin:6px 0 0;"><span class="badge ${t.account_status === 'VERIFIED' ? 'badge-ok' : 'badge-warn'}">${esc(t.account_status)}</span></p></div>
        <div class="card"><p class="stat-lbl">Department</p><p style="font-size:16px;font-weight:700;margin:6px 0 0;">${esc(t.department_code || '-')}</p></div>
        <div class="card"><p class="stat-lbl">Guide Teacher</p><p style="font-size:15px;font-weight:700;margin:6px 0 0;">${t.is_guide_teacher ? `Yes (${esc(t.guide_section_code || 'Assigned')})` : 'Regular Faculty'}</p></div>
      </div>
      <div class="card">
        <h3>Faculty Profile</h3>
        <table><tbody>
          <tr><th style="width:200px;">Full Name</th><td><strong>${esc(t.full_name)}</strong></td></tr>
          <tr><th>Employee Code</th><td>${esc(t.employee_code || '-')}</td></tr>
          <tr><th>Designation</th><td>${esc(t.designation || '-')}</td></tr>
          <tr><th>Email</th><td>${esc(t.email)}</td></tr>
          <tr><th>Branch</th><td>${esc(t.branch_name || 'Mirpur-14')}</td></tr>
          <tr><th>Assigned Offerings</th><td>${Number(t.assigned_count || 0)} class offering(s)</td></tr>
        </tbody></table>
      </div>`,
  });
};

window.viewVerificationDetails = (id) => {
  const v = (window._adminVerifsCache || []).find((x) => x.id === id);
  if (!v) return SaicCore.toast('Verification record not found.', 'err');
  SaicCore.renderSubPage({
    titleEl,
    contentEl: content,
    title: `Verification — ${v.full_name}`,
    subtitle: `Submitted ID: ${v.submitted_student_id} · Status: ${v.status}`,
    backLabel: 'Back to Verifications',
    onBack: () => loadTab('verifications'),
    actionsHtml: ['VERIFIED', 'REJECTED'].includes(v.status)
      ? `<span class="badge ${v.status === 'VERIFIED' ? 'badge-ok' : 'badge-err'}" style="padding:7px 12px;">Already ${esc(v.status)}</span>`
      : `
      <button type="button" class="btn btn-primary btn-sm" data-saic-act="decideVerif" data-id="${esc(v.id)}" data-decision="approve">Approve Student</button>
      <button type="button" class="btn btn-danger btn-sm" data-saic-act="decideVerif" data-id="${esc(v.id)}" data-decision="reject">Reject</button>
    `,
    bodyHtml: `
      <div class="grid-2">
        <div class="card">
          <h3>Applicant Details</h3>
          <table><tbody>
            <tr><th style="width:170px;">Full Name</th><td><strong>${esc(v.full_name)}</strong></td></tr>
            <tr><th>Email</th><td>${esc(v.email)}</td></tr>
            <tr><th>Submitted ID / Roll</th><td><strong>${esc(v.submitted_student_id)}</strong></td></tr>
            <tr><th>Cohort</th><td>${esc(v.department_code)} · ${esc(v.batch_code)} · ${esc(v.section_code)}</td></tr>
            <tr><th>Status</th><td><span class="badge">${esc(v.status)}</span></td></tr>
          </tbody></table>
        </div>
        <div class="card">
          <h3>Submitted College ID Document</h3>
          <p style="font-size:13px;color:var(--saic-muted);margin:0 0 12px;">Inspect the uploaded College ID before approving or rejecting.</p>
          <a href="${esc(v.collegeIdDownloadUrl)}" target="_blank" class="btn btn-primary btn-sm">Open Signed College ID ↗</a>
        </div>
      </div>`,
  });
};

window.viewNoticeDetails = (id) => {
  const n = (window._adminNoticesCache || []).find((x) => x.id === id);
  if (!n) return SaicCore.toast('Notice not found.', 'err');
  SaicCore.openModal({
    title: n.title || 'Notice Details',
    subtitle: `Priority: ${n.priority} · Status: ${n.status} · By ${n.author_name || 'Admin'}`,
    bodyHtml: `
      <div style="display:flex;gap:8px;flex-wrap:wrap;margin-bottom:14px;">
        <span class="badge ${n.priority === 'URGENT' ? 'badge-err' : n.priority === 'HIGH' ? 'badge-warn' : ''}">${esc(n.priority)}</span>
        <span class="badge">${esc(n.audience_type)}</span>
        <span class="badge ${n.status === 'PUBLISHED' ? 'badge-ok' : 'badge-warn'}">${n.status === 'ARCHIVED' ? 'DEACTIVATED' : esc(n.status)}</span>
      </div>
      <div style="white-space:pre-wrap;line-height:1.7;font-size:15px;">${esc(n.body || '')}</div>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeAndEditNotice" data-id="${esc(n.id)}">Edit</button>
      <button type="button" class="btn btn-primary btn-sm" data-saic-act="closeModal">Close</button>`,
  });
};

window.editNoticeModal = (id) => {
  const n = (window._adminNoticesCache || []).find((x) => x.id === id);
  if (!n) return SaicCore.toast('Notice not found.', 'err');
  SaicCore.openModal({
    title: 'Edit Notice',
    subtitle: 'Update title, priority, status, or message body',
    bodyHtml: `
      <div id="edit-notice-msg"></div>
      <form id="edit-notice-form" style="display:grid;gap:12px;">
        <div>
          <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Title</label>
          <input name="title" value="${esc(n.title || '')}" required />
        </div>
        <div class="form-row">
          <div>
            <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Priority</label>
            <select name="priority">
              ${['NORMAL', 'HIGH', 'URGENT', 'LOW'].map((p) => `<option value="${p}" ${n.priority === p ? 'selected' : ''}>${p}</option>`).join('')}
            </select>
          </div>
          <div>
            <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Status</label>
            <select name="status">
              <option value="PUBLISHED" ${n.status === 'PUBLISHED' ? 'selected' : ''}>PUBLISHED (Active)</option>
              <option value="ARCHIVED" ${n.status === 'ARCHIVED' ? 'selected' : ''}>ARCHIVED (Deactivated)</option>
              <option value="DRAFT" ${n.status === 'DRAFT' ? 'selected' : ''}>DRAFT</option>
            </select>
          </div>
        </div>
        <div>
          <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Notice Body</label>
          <textarea name="body" rows="5" required>${esc(n.body || '')}</textarea>
        </div>
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="edit-notice-form" class="btn btn-primary btn-sm">Save Changes</button>`,
  });
  document.getElementById('edit-notice-form').onsubmit = async (e) => {
    e.preventDefault();
    const msg = document.getElementById('edit-notice-msg');
    msg.innerHTML = '';
    try {
      const payload = Object.fromEntries(new FormData(e.target).entries());
      await api(`admin/notices/${id}`, { method: 'PATCH', body: JSON.stringify(payload) });
      SaicCore.closeModal();
      SaicCore.toast('Notice updated!');
      loadTab('notices');
    } catch (err) {
      msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

window.toggleNoticeStatus = async (id, action) => {
  try {
    await api(`admin/notices/${id}/${action}`, { method: 'POST' });
    SaicCore.toast(action === 'deactivate' ? 'Notice deactivated.' : 'Notice published!');
    loadTab('notices');
  } catch (err) {
    SaicCore.toast(err.message, 'err');
  }
};

window.deleteNotice = (id) => {
  SaicCore.confirmModal({
    title: 'Delete Notice',
    message: 'Are you sure you want to permanently delete this notice?',
    confirmLabel: 'Delete Notice',
    danger: true,
    onConfirm: async () => {
      await api(`admin/notices/${id}`, { method: 'DELETE' });
      SaicCore.toast('Notice deleted.');
      loadTab('notices');
    },
  });
};

window.useMailTemplate = (id) => {
  const t = (window._adminMailTemplatesCache || []).find((x) => x.id === id);
  if (!t) return;
  const typeEl = document.getElementById('smtp-type');
  const subjEl = document.getElementById('smtp-subject');
  const bodyEl = document.getElementById('smtp-body');
  if (typeEl) typeEl.value = t.message_type || 'template';
  if (subjEl) subjEl.value = t.subject || '';
  if (bodyEl) bodyEl.value = t.body || '';
  subjEl?.scrollIntoView({ behavior: 'smooth', block: 'center' });
  SaicCore.toast(`Loaded template "${t.name}" into composer.`);
};

window.openMailTemplateModal = (id) => {
  const t = id ? (window._adminMailTemplatesCache || []).find((x) => x.id === id) : null;
  const isEdit = Boolean(t);
  SaicCore.openModal({
    title: isEdit ? `Edit Email Template` : 'Add New Email Template',
    subtitle: isEdit ? `Slug: ${t.slug}` : 'Create a reusable email template for SAIC CAMPUS',
    size: 'lg',
    bodyHtml: `
      <div id="tpl-modal-msg"></div>
      <form id="tpl-modal-form" style="display:grid;gap:12px;">
        <div class="form-row">
          <div>
            <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Template Name *</label>
            <input name="name" value="${esc(t?.name || '')}" placeholder="e.g. Exam Schedule Reminder" required />
          </div>
          <div>
            <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Category</label>
            <input name="category" value="${esc(t?.category || 'GENERAL')}" placeholder="GENERAL / SECURITY / NOTICE / ACADEMICS" />
          </div>
          <div>
            <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Message Type</label>
            <select name="messageType">
              <option value="template" ${(t?.message_type || 'template') === 'template' ? 'selected' : ''}>Branded Template</option>
              <option value="html" ${t?.message_type === 'html' ? 'selected' : ''}>Custom HTML</option>
              <option value="text" ${t?.message_type === 'text' ? 'selected' : ''}>Plain Text</option>
            </select>
          </div>
        </div>
        <div>
          <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Subject *</label>
          <input name="subject" value="${esc(t?.subject || '')}" placeholder="SAIC CAMPUS: ..." required />
        </div>
        <div>
          <label style="display:block;font-size:12.5px;font-weight:600;margin-bottom:4px;">Body * (supports {{fullName}}, {{code}}, {{title}}, etc.)</label>
          <textarea name="body" rows="7" required>${esc(t?.body || '')}</textarea>
        </div>
        ${
          isEdit
            ? `<label style="display:flex;align-items:center;gap:8px;font-size:13px;">
                <input type="checkbox" name="isActive" ${t.is_active ? 'checked' : ''} style="width:auto;" /> Active Template
               </label>`
            : ''
        }
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="tpl-modal-form" class="btn btn-primary btn-sm">${isEdit ? 'Save Template' : 'Create Template'}</button>`,
  });
  document.getElementById('tpl-modal-form').onsubmit = async (e) => {
    e.preventDefault();
    const msg = document.getElementById('tpl-modal-msg');
    msg.innerHTML = '';
    const fd = new FormData(e.target);
    const payload = {
      name: String(fd.get('name') || '').trim(),
      category: String(fd.get('category') || 'GENERAL').trim(),
      messageType: String(fd.get('messageType') || 'template'),
      subject: String(fd.get('subject') || '').trim(),
      body: String(fd.get('body') || ''),
      ...(isEdit ? { isActive: fd.get('isActive') === 'on' } : {}),
    };
    try {
      if (isEdit) {
        await api(`admin/mail-templates/${id}`, { method: 'PUT', body: JSON.stringify(payload) });
      } else {
        await api('admin/mail-templates', { method: 'POST', body: JSON.stringify(payload) });
      }
      SaicCore.closeModal();
      SaicCore.toast(isEdit ? 'Template updated!' : 'Template created!');
      loadTab('settings');
    } catch (err) {
      msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

window.deleteMailTemplate = (id) => {
  SaicCore.confirmModal({
    title: 'Remove Email Template',
    message: 'Are you sure you want to delete this email template?',
    confirmLabel: 'Remove Template',
    danger: true,
    onConfirm: async () => {
      await api(`admin/mail-templates/${id}`, { method: 'DELETE' });
      SaicCore.toast('Template removed.');
      loadTab('settings');
    },
  });
};

window.decideVerif = async (id, action) => {
  if (action === 'approve') {
    SaicCore.confirmModal({
      title: 'Approve Student Verification',
      message: 'Confirm approval and unlock full Student Portal access for this student?',
      confirmLabel: 'Approve',
      onConfirm: async () => {
        await api(`admin/verifications/${id}/approve`, { method: 'POST', body: JSON.stringify({ notes: null }) });
        SaicCore.toast('Student verified successfully!');
        loadTab('verifications');
      },
    });
    return;
  }
  SaicCore.openModal({
    title: 'Reject Student Verification',
    subtitle: 'Provide a clear reason so the student can fix and resubmit',
    size: 'sm',
    bodyHtml: `
      <div id="verif-rej-msg"></div>
      <form id="verif-rej-form">
        <textarea name="notes" rows="3" required placeholder="e.g. College ID card photo is blurry or cropped..."></textarea>
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="verif-rej-form" class="btn btn-danger btn-sm">Reject Verification</button>
    `,
  });
  document.getElementById('verif-rej-form').onsubmit = async (e) => {
    e.preventDefault();
    const notes = String(new FormData(e.target).get('notes') || '').trim();
    try {
      await api(`admin/verifications/${id}/reject`, { method: 'POST', body: JSON.stringify({ notes }) });
      SaicCore.closeModal();
      SaicCore.toast('Verification rejected.', 'warn');
      loadTab('verifications');
    } catch (err) {
      document.getElementById('verif-rej-msg').innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

const adminMessageDrafts = new Map();

window.openAdminThread = async (peerUserId, peerName) => {
  const box = document.getElementById('adm-thread-box');
  box.innerHTML = `<div style="padding:12px;">Loading conversation with ${esc(peerName)}...</div>`;
  try {
    const data = await api(`messages/thread/${peerUserId}`);
    box.innerHTML = `
      <h3 style="margin-bottom:10px;">Chat with ${esc(data.peer.fullName)}</h3>
      <div id="adm-msg-scroll" style="display:flex;flex-direction:column;gap:8px;max-height:340px;overflow-y:auto;padding:8px 2px;margin-bottom:12px;">
        ${data.messages
          .map(
            (m) => `
          <div class="workspace-message ${m.isMine ? 'workspace-message-mine' : ''}">
            <div>${esc(m.body)}</div>
            <div style="font-size:10.5px;opacity:0.75;margin-top:4px;">${esc(String(m.createdAt).slice(0, 16).replace('T', ' '))}</div>
          </div>`,
          )
          .join('') || '<p style="color:var(--saic-muted);">No messages yet.</p>'}
      </div>
      <form id="adm-send-msg-form" class="workspace-compose">
        <input name="body" required placeholder="Type a message..." autocomplete="off" style="flex:1;" />
        <button type="submit" class="btn btn-primary btn-sm">Send</button>
      </form>`;
    const sc = document.getElementById('adm-msg-scroll');
    if (sc) sc.scrollTop = sc.scrollHeight;
    const form = document.getElementById('adm-send-msg-form');
    const input = form.elements.body;
    input.value = adminMessageDrafts.get(peerUserId) || '';
    input.addEventListener('input', () => adminMessageDrafts.set(peerUserId, input.value));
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
        adminMessageDrafts.delete(peerUserId);
        if (form.isConnected) window.openAdminThread(peerUserId, peerName);
      }
    };
  } catch (err) {
    box.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
};

window.decideTeacher = async (id, action) => {
  if (action === 'approve') {
    SaicCore.confirmModal({
      title: 'Confirm Teacher Account',
      message: 'Approve this teacher account and send their activation confirmation email?',
      confirmLabel: 'Confirm Teacher',
      onConfirm: async () => {
        await api(`admin/teachers/${id}/approve`, { method: 'POST', body: JSON.stringify({ notes: null }) });
        SaicCore.toast('Teacher account confirmed!');
        loadTab('teachers');
      },
    });
    return;
  }
  SaicCore.openModal({
    title: 'Reject Teacher Application',
    size: 'sm',
    bodyHtml: `
      <div id="teach-rej-msg"></div>
      <form id="teach-rej-form">
        <textarea name="notes" rows="3" placeholder="Reason for rejection (optional)..."></textarea>
      </form>`,
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="teach-rej-form" class="btn btn-danger btn-sm">Reject Application</button>
    `,
  });
  document.getElementById('teach-rej-form').onsubmit = async (e) => {
    e.preventDefault();
    const notes = String(new FormData(e.target).get('notes') || '').trim() || null;
    try {
      await api(`admin/teachers/${id}/reject`, { method: 'POST', body: JSON.stringify({ notes }) });
      SaicCore.closeModal();
      SaicCore.toast('Teacher registration rejected.', 'warn');
      loadTab('teachers');
    } catch (err) {
      document.getElementById('teach-rej-msg').innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

const globalSearchForm = document.getElementById('global-id-search-form');
if (globalSearchForm) {
  globalSearchForm.addEventListener('submit', async (e) => {
    e.preventDefault();
    const q = document.getElementById('global-id-search-input').value.trim();
    if (!q) return;
    document.querySelectorAll('.nav-item').forEach((b) => b.classList.remove('active'));
    titleEl.textContent = `Search Results for "${q}"`;
    content.innerHTML = '<div class="card">Searching...</div>';
    try {
      const data = await api(`admin/search?q=${encodeURIComponent(q)}`);
      content.innerHTML = `
        <div class="card" style="margin-bottom:18px;">
          <h3>Registered Students (${data.students.length})</h3>
          <table><thead><tr><th>Unique ID / Roll</th><th>Name</th><th>Email</th><th>Branch</th><th>Cohort</th><th>Status</th></tr></thead><tbody>
            ${data.students.map((s) => `<tr><td><strong>${esc(s.student_id_number)}</strong></td><td>${esc(s.full_name)}</td><td>${esc(s.email)}</td><td>${esc(s.branch_name || 'Mirpur-14')}</td><td>${esc(s.department_code)} · ${esc(s.batch_code)}/${esc(s.section_code)}</td><td><span class="badge ${s.account_status === 'VERIFIED' ? 'badge-ok' : 'badge-warn'}">${esc(s.account_status)}</span></td></tr>`).join('') || '<tr><td colspan="6">No registered students matched</td></tr>'}
          </tbody></table>
        </div>
        <div class="card" style="margin-bottom:18px;">
          <h3>Pre-Registered Students (${data.preRegistered.length})</h3>
          <table><thead><tr><th>Unique ID / Roll</th><th>Name</th><th>Phone</th><th>Branch</th><th>Cohort</th><th>Action</th></tr></thead><tbody>
            ${data.preRegistered.map((p) => `<tr><td><strong>${esc(p.student_id_number)}</strong></td><td>${esc(p.full_name)}</td><td>${esc(p.phone || '-')}</td><td>${esc(p.branch_name || 'Mirpur-14')}</td><td>${esc(p.department_code)} · ${esc(p.batch_code)}/${esc(p.section_code)}</td><td>${p.claimed_by_user_id ? '<span class="badge badge-ok">Claimed</span>' : `<button class="btn btn-sm btn-primary" data-saic-act="createPreReg" data-sid="${esc(p.student_id_number)}" data-name="${esc(p.full_name)}">Create Account</button>`}</td></tr>`).join('') || '<tr><td colspan="6">No pre-registered records matched</td></tr>'}
          </tbody></table>
        </div>
        <div class="card">
          <h3>Teachers (${data.teachers.length})</h3>
          <table><thead><tr><th>Unique Teacher ID</th><th>Name</th><th>Email</th><th>Branch</th><th>Department</th><th>Status</th><th>Action</th></tr></thead><tbody>
            ${data.teachers.map((t) => `<tr><td><strong>${esc(t.employee_code || '-')}</strong></td><td>${esc(t.full_name)}</td><td>${esc(t.email)}</td><td>${esc(t.branch_name || 'Mirpur-14')}</td><td>${esc(t.department_code)}</td><td><span class="badge ${t.account_status === 'VERIFIED' ? 'badge-ok' : 'badge-warn'}">${esc(t.account_status)}</span></td><td>${t.account_status === 'PENDING_VERIFICATION' ? `<button class="btn btn-sm btn-primary" data-saic-act="decideTeacher" data-id="${esc(t.id)}" data-decision="approve">Confirm</button>` : '—'}</td></tr>`).join('') || '<tr><td colspan="7">No teachers matched</td></tr>'}
          </tbody></table>
        </div>`;
    } catch (err) {
      content.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
    }
  });
}

window.toggleAcademicActive = async (entity, id, isActive) => {
  try {
    await api(`admin/academics/${entity}/${id}`, { method: 'PATCH', body: JSON.stringify({ isActive }) });
    loadTab('academics');
  } catch (err) {
    alert(err.message);
  }
};

window.createAccountForPreReg = async (studentIdNumber, fullName) => {
  SaicCore.openModal({
    title: 'Create Verified Student Account',
    subtitle: `${fullName} · ID: ${studentIdNumber}`,
    size: 'sm',
    bodyHtml: `
      <div id="prereg-acc-msg"></div>
      <form id="prereg-acc-form" style="display:grid;gap:12px;">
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
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="prereg-acc-form" class="btn btn-primary btn-sm">Create Account</button>
    `,
  });
  document.getElementById('prereg-acc-form').onsubmit = async (e) => {
    e.preventDefault();
    const msg = document.getElementById('prereg-acc-msg');
    msg.innerHTML = '';
    const fd = new FormData(e.target);
    try {
      await api('admin/students/create-account', {
        method: 'POST',
        body: JSON.stringify({
          studentIdNumber,
          email: String(fd.get('email') || '').trim(),
          password: String(fd.get('password') || ''),
        }),
      });
      SaicCore.closeModal();
      SaicCore.toast(`Verified account created for ${fullName}!`);
      loadTab('students');
    } catch (err) {
      msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
    }
  };
};

window.deletePreReg = async (id) => {
  SaicCore.confirmModal({
    title: 'Delete Pre-Registered Student',
    message: 'Are you sure you want to permanently delete this pre-registered student record?',
    confirmLabel: 'Delete Record',
    danger: true,
    onConfirm: async () => {
      await api(`admin/students/pre-registered/${id}`, { method: 'DELETE' });
      SaicCore.toast('Pre-registered record deleted.');
      loadTab('students');
    },
  });
};

window.toggleGuideTeacher = async (teacherId, isGuideTeacher) => {
  try {
    await api(`admin/teachers/${teacherId}/guide-teacher`, {
      method: 'PATCH',
      body: JSON.stringify({ isGuideTeacher }),
    });
    SaicCore.toast(isGuideTeacher ? 'Marked as Guide Teacher.' : 'Removed Guide Teacher role.');
    loadTab('teachers');
  } catch (err) {
    SaicCore.toast(err.message, 'err');
  }
};

window.assignOfferingsPrompt = async (teacherId, fullName) => {
  SaicCore.openModal({
    title: `Assign Subject Offerings`,
    subtitle: `Teacher: ${fullName}`,
    size: 'lg',
    bodyHtml: '<div id="assign-off-wrap">Loading subject offerings...</div>',
    footerHtml: `
      <button type="button" class="btn btn-outline btn-sm" data-saic-act="closeModal">Cancel</button>
      <button type="submit" form="assign-off-form" class="btn btn-primary btn-sm">Save Assignments</button>
    `,
  });
  try {
    const acad = window._adminAcademicsCache || (await api('admin/academics/overview'));
    const teacherRec = (window._adminTeachersCache || []).find((t) => String(t.id) === String(teacherId));
    const currentSet = new Set(
      String(teacherRec?.assigned_offering_ids || '')
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean)
    );
    const wrap = document.getElementById('assign-off-wrap');
    if (!acad.offerings.length) {
      wrap.innerHTML = '<div class="alert alert-err">No subject offerings exist yet. Create Subjects &amp; Subject Offerings in the Academics tab first.</div>';
      return;
    }
    wrap.innerHTML = `
      <div id="assign-off-msg"></div>
      <form id="assign-off-form">
        <div style="display:grid;gap:8px;max-height:360px;overflow:auto;padding-right:4px;">
          ${acad.offerings.map((o) => `
            <label style="display:flex;align-items:center;gap:10px;padding:10px 12px;border:1px solid var(--saic-border);border-radius:10px;cursor:pointer;">
              <input type="checkbox" name="offeringId" value="${esc(o.id)}" ${currentSet.has(String(o.id)) ? 'checked' : ''} style="width:auto;" />
              <span><strong>${esc(o.subject_code)} ${esc(o.subject_name)}</strong> <span style="color:var(--saic-muted);font-size:12.5px;">(${esc(o.section_code)} · ${esc(o.term_name)})</span></span>
            </label>
          `).join('')}
        </div>
      </form>`;
    document.getElementById('assign-off-form').onsubmit = async (e) => {
      e.preventDefault();
      const msg = document.getElementById('assign-off-msg');
      msg.innerHTML = '';
      const subjectOfferingIds = [...e.target.querySelectorAll('input[name="offeringId"]:checked')].map((i) => i.value);
      try {
        await api(`admin/teachers/${teacherId}/assignments`, {
          method: 'PUT',
          body: JSON.stringify({ subjectOfferingIds }),
        });
        SaicCore.closeModal();
        SaicCore.toast(`Assigned ${subjectOfferingIds.length} offering(s) to ${fullName}.`);
        loadTab('teachers');
      } catch (err) {
        msg.innerHTML = `<div class="alert alert-err" style="margin-bottom:10px;">${esc(err.message)}</div>`;
      }
    };
  } catch (err) {
    const wrap = document.getElementById('assign-off-wrap');
    if (wrap) wrap.innerHTML = `<div class="alert alert-err">${esc(err.message)}</div>`;
  }
};

// Delegated click handler prevents inline onclick XSS breakouts on dynamic rows
document.addEventListener('click', (e) => {
  const btn = e.target.closest('[data-saic-act]');
  if (!btn) return;
  const act = btn.dataset.saicAct;
  switch (act) {
    case 'loadTab':
      loadTab(btn.dataset.tab || 'dashboard');
      break;
    case 'viewVerification':
      window.viewVerificationDetails?.(btn.dataset.id || '');
      break;
    case 'decideVerif':
      window.decideVerif?.(btn.dataset.id || '', btn.dataset.decision || 'approve');
      break;
    case 'saveClassGuideTeacher':
      window.saveClassGuideTeacher?.(btn.dataset.id || '');
      break;
    case 'removeClassGuideTeacher':
      window.removeClassGuideTeacher?.(btn.dataset.id || '');
      break;
    case 'toggleAcademicActive':
      window.toggleAcademicActive?.(btn.dataset.entity || '', btn.dataset.id || '', btn.dataset.active === 'true');
      break;
    case 'viewNoticeDetails':
      window.viewNoticeDetails?.(btn.dataset.id || '');
      break;
    case 'editNoticeModal':
      window.editNoticeModal?.(btn.dataset.id || '');
      break;
    case 'toggleNoticeStatus':
      window.toggleNoticeStatus?.(btn.dataset.id || '', btn.dataset.action || 'publish');
      break;
    case 'deleteNotice':
      window.deleteNotice?.(btn.dataset.id || '');
      break;
    case 'useMailTemplate':
      window.useMailTemplate?.(btn.dataset.id || '');
      break;
    case 'openMailTemplateModal':
      window.openMailTemplateModal?.(btn.dataset.id || null);
      break;
    case 'deleteMailTemplate':
      window.deleteMailTemplate?.(btn.dataset.id || '');
      break;
    case 'toggleSpecialSettingsVisibility':
      window.toggleSpecialSettingsVisibility?.(btn.dataset.enabled === 'true');
      break;
    case 'toggleMaintenanceMode':
      window.toggleMaintenanceMode?.(btn.dataset.enabled === 'true');
      break;
    case 'uploadMaintenanceMedia':
      window.uploadMaintenanceMedia?.();
      break;
    case 'removeMaintenanceMedia':
      window.removeMaintenanceMedia?.();
      break;
    case 'removeStudentTeacherAssignment':
      window.removeStudentTeacherAssignment?.(btn.dataset.id || '');
      break;
    case 'closeModal':
      SaicCore.closeModal();
      break;
    case 'closeAndEditNotice':
      SaicCore.closeModal();
      window.editNoticeModal?.(btn.dataset.id || '');
      break;
    case 'createPreReg':
      window.createAccountForPreReg?.(btn.dataset.sid || '', btn.dataset.name || '');
      break;
    case 'deletePreReg':
      window.deletePreReg?.(btn.dataset.id || '');
      break;
    case 'viewStudent':
      window.viewStudentDetails?.(btn.dataset.uid || '');
      break;
    case 'changePw':
      window.adminChangeUserPassword?.(btn.dataset.uid || '', btn.dataset.name || '');
      break;
    case 'editIdCard':
      window.adminEditIdCard?.(btn.dataset.uid || '', btn.dataset.name || '', btn.dataset.sid || '');
      break;
    case 'autoLogin':
      window.superAdminAutoLogin?.(btn.dataset.uid || '', btn.dataset.name || '');
      break;
    case 'viewTeacher':
      window.viewTeacherDetails?.(btn.dataset.id || '');
      break;
    case 'decideTeacher':
      window.decideTeacher?.(btn.dataset.id || '', btn.dataset.decision || 'approve');
      break;
    case 'toggleGuide':
      window.toggleGuideTeacher?.(btn.dataset.id || '', btn.dataset.next === 'true');
      break;
    case 'assignOfferings':
      window.assignOfferingsPrompt?.(btn.dataset.id || '', btn.dataset.name || '');
      break;
    case 'viewClass':
      window.viewClassDetails?.(btn.dataset.id || '');
      break;
    case 'editClass':
      window.editClassPrompt?.(btn.dataset.id || '', btn.dataset.code || '', btn.dataset.name || '', btn.dataset.shift || '');
      break;
    case 'openAdminThread':
      window.openAdminThread?.(btn.dataset.uid || '', btn.dataset.name || '');
      break;
  }
});

async function loadTab(tab) {
  if (!views[tab]) tab = 'dashboard';
  activeTab = tab;
  content.dataset.view = tab;
  document.querySelectorAll('.nav-item').forEach((item) => {
    if (item.dataset.tab === tab) item.setAttribute('aria-current', 'page');
    else item.removeAttribute('aria-current');
  });
  document.getElementById('sidebar')?.classList.remove('open');
  document.querySelectorAll('.nav-item').forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
  content.innerHTML = '<div class="card">Loading...</div>';
  try {
    await views[tab]();
  } catch (err) {
    SaicCore.showWorkspaceError(content, err, () => loadTab(tab), workspaceLang);
  }
}

document.querySelectorAll('.nav-item').forEach((btn) => {
  btn.addEventListener('click', () => loadTab(btn.dataset.tab));
});

document.getElementById('logout-btn').addEventListener('click', async () => {
  await SaicCore.apiFetch('auth/logout', {
    method: 'POST',
    body: JSON.stringify({}),
    redirectOn401: false,
  }).catch(() => {});
  SaicCore.clearSession();
  window.location.href = SaicCore.basePath + '/login';
});

const savedUser = JSON.parse(localStorage.getItem('saic_user') || 'null');
if (savedUser) {
  userPill.textContent = `${savedUser.fullName} (${(savedUser.roles || []).join(', ')})`;
}

function applyAdminTheme(theme) {
  const isDark = theme === 'dark';
  document.body.classList.toggle('dark', isDark);
  localStorage.setItem('saic_theme', isDark ? 'dark' : 'light');
  const btn = document.getElementById('admin-theme-btn');
  if (btn) btn.textContent = isDark ? 'Light' : 'Dark';
}
applyAdminTheme(localStorage.getItem('saic_theme') || 'light');
document.getElementById('admin-theme-btn')?.addEventListener('click', () => {
  applyAdminTheme(document.body.classList.contains('dark') ? 'light' : 'dark');
});

async function refreshAdminUnreadDot() {
  try {
    const res = await api('messages/unread-count');
    const count = Number(res?.unreadCount || 0);
    const btn = document.querySelector('.nav-item[data-tab="messages"]');
    if (!btn) return;
    let dot = btn.querySelector('.saic-red-dot');
    if (count > 0) {
      if (!dot) {
        dot = document.createElement('span');
        dot.className = 'saic-red-dot';
        dot.style.cssText = 'display:inline-block;width:9px;height:9px;border-radius:50%;background:#ef4444;margin-left:8px;vertical-align:middle;box-shadow:0 0 0 2px rgba(239,68,68,0.28);';
        btn.appendChild(dot);
      }
    } else if (dot) {
      dot.remove();
    }
  } catch {
    // ignore
  }
}

window.toggleSpecialSettingsVisibility = (enabled) => {
  SaicCore.confirmModal({
    title: enabled ? 'Restore Special Settings' : 'Remove Special Settings',
    message: enabled
      ? 'Show the Special Settings option again in Super Admin, Admin, and Teacher panels?'
      : 'Remove/hide the Special Settings option from Super Admin, Admin, and Teacher panels? You can restore it anytime from SMTP & Settings.',
    confirmLabel: enabled ? 'Restore' : 'Remove Option',
    danger: !enabled,
    onConfirm: async () => {
      await api('admin/special-settings/visibility', { method: 'PUT', body: JSON.stringify({ enabled }) });
      syncSpecialSettingsNavVisibility(enabled);
      SaicCore.toast(enabled ? 'Special Settings restored!' : 'Special Settings removed.');
      loadTab(enabled ? 'specialSettings' : 'dashboard');
    },
  });
};

window.removeStudentTeacherAssignment = (id) => {
  SaicCore.confirmModal({
    title: 'Unassign Student',
    message: 'Remove this student assignment from the teacher?',
    confirmLabel: 'Unassign',
    danger: true,
    onConfirm: async () => {
      await api(`admin/student-teacher-assignments/${id}`, { method: 'DELETE' });
      SaicCore.toast('Student unassigned.');
      loadTab('specialSettings');
    },
  });
};

window.toggleMaintenanceMode = async (enabled) => {
  try {
    const val = (id) => document.getElementById(id)?.value.trim() || '';
    await api('admin/maintenance', { method: 'PUT', body: JSON.stringify({
      enabled: Boolean(enabled),
      message: val('special-maintenance-message'),
      title: val('special-maintenance-title'),
      eta: val('special-maintenance-eta'),
      animation: document.getElementById('special-maintenance-animation')?.value || 'orbit',
    }) });
    SaicCore.toast(enabled ? 'Maintenance Mode ACTIVATED (Website + Mobile).' : 'Maintenance Mode DEACTIVATED.');
    loadTab('specialSettings');
  } catch (err) {
    SaicCore.toast(err.message, 'err');
  }
};

window.uploadMaintenanceMedia = async () => {
  const input = document.getElementById('special-maintenance-media');
  if (!input?.files?.length) { SaicCore.toast('Choose a file first', 'err'); return; }
  const form = new FormData();
  form.append('media', input.files[0]);
  try {
    await SaicCore.apiFetch('admin/maintenance/media', { method: 'POST', body: form });
    SaicCore.toast('Maintenance media uploaded. It now shows on the maintenance screen.');
    loadTab('specialSettings');
  } catch (err) { SaicCore.toast(err.message, 'err'); }
};

window.removeMaintenanceMedia = async () => {
  try {
    await api('admin/maintenance/media', { method: 'DELETE' });
    SaicCore.toast('Maintenance media removed.');
    loadTab('specialSettings');
  } catch (err) { SaicCore.toast(err.message, 'err'); }
};

function syncSpecialSettingsNavVisibility(enabled) {
  const btn = document.getElementById('nav-special-settings');
  if (btn) btn.style.display = enabled ? '' : 'none';
}

async function initSpecialSettingsNav() {
  try {
    const pub = await api('settings/public');
    syncSpecialSettingsNavVisibility(pub?.specialSettingsEnabled !== false);
  } catch {
    // keep visible by default
  }
}

// ───────────────────── PHASE 5/6 CAMPUS OPERATIONS & PUSH QUEUE VIEWS ─────────────────────

views.fees = async () => {
  titleEl.textContent = 'Fees & Student Invoices';
  const [feesData, reportData, studentsData] = await Promise.all([
    api('admin/fees').catch(() => ({ invoices: [] })),
    api('admin/fees/reports').catch(() => ({ summary: {} })),
    api('admin/students?limit=200').catch(() => ({ items: [] })),
  ]);
  const invoices = feesData?.invoices || feesData?.items || [];
  const students = studentsData?.items || studentsData?.students || [];
  const summary = reportData?.summary || {};
  const totalBilled = Number(summary.total_billed ?? summary.totalBilled ?? 0);
  const totalPaid = Number(summary.total_paid ?? summary.totalPaid ?? 0);
  const totalDue = Math.max(0, totalBilled - totalPaid);

  content.innerHTML = `
    <div class="grid-4" style="margin-bottom:20px;">
      <div class="card"><p class="stat-lbl">Total Invoices</p><p class="stat-val">${invoices.length}</p></div>
      <div class="card"><p class="stat-lbl">Total Billed</p><p class="stat-val">৳${esc(totalBilled.toFixed(0))}</p></div>
      <div class="card"><p class="stat-lbl">Total Collected</p><p class="stat-val">৳${esc(totalPaid.toFixed(0))}</p></div>
      <div class="card"><p class="stat-lbl">Outstanding Due</p><p class="stat-val">৳${esc(totalDue.toFixed(0))}</p></div>
    </div>
    <div class="card" style="margin-bottom:20px;">
      <h3>Create Student Invoice</h3>
      <form id="admin-fee-invoice-form" class="form-grid" style="margin-top:12px;">
        <select name="studentProfileId" required>
          <option value="">Select Verified Student...</option>
          ${students.map((s) => `<option value="${esc(s.student_profile_id || s.id)}">${esc(s.full_name)} (${esc(s.student_id_number || s.email || '')})</option>`).join('')}
        </select>
        <input name="title" placeholder="Invoice title (e.g. Fall 2026 Tuition)" required />
        <input name="totalAmount" type="number" step="0.01" min="1" placeholder="Amount (BDT)" required />
        <input name="dueDate" type="date" />
        <button type="submit" class="btn btn-primary">Create Invoice</button>
      </form>
    </div>
    <div class="card">
      <h3>Student Invoices</h3>
      <table>
        <thead><tr><th>Invoice #</th><th>Student</th><th>Title</th><th>Total</th><th>Paid</th><th>Status</th><th>Action</th></tr></thead>
        <tbody>
          ${invoices.map((inv) => `
            <tr>
              <td><code>${esc(inv.invoice_number || inv.invoiceNumber || '')}</code></td>
              <td>${esc(inv.student_name || inv.full_name || inv.student_profile_id || '')}</td>
              <td>${esc(inv.title || '')}</td>
              <td>৳${esc(inv.total_amount ?? inv.totalAmount ?? 0)}</td>
              <td>৳${esc(inv.paid_amount ?? inv.paidAmount ?? 0)}</td>
              <td><span class="badge">${esc(inv.status || 'UNPAID')}</span></td>
              <td>
                ${inv.status !== 'PAID' && inv.status !== 'CANCELLED'
                  ? `<button type="button" class="btn btn-sm btn-primary" data-ops-act="record-payment" data-id="${esc(inv.id)}">Record Payment</button>`
                  : '<span class="muted">—</span>'}
              </td>
            </tr>`).join('') || '<tr><td colspan="7">No invoices found.</td></tr>'}
        </tbody>
      </table>
    </div>`;

  document.getElementById('admin-fee-invoice-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const fd = new FormData(e.target);
    try {
      await api('admin/fees/invoices', {
        method: 'POST',
        body: JSON.stringify({
          studentProfileId: fd.get('studentProfileId'),
          title: fd.get('title'),
          totalAmount: Number(fd.get('totalAmount')),
          dueDate: fd.get('dueDate') || undefined,
        }),
      });
      SaicCore.toast('Invoice created.');
      loadTab('fees');
    } catch (err) {
      SaicCore.toast(err.message || 'Failed to create invoice', 'err');
    }
  });

  content.querySelectorAll('[data-ops-act="record-payment"]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const invoiceId = btn.getAttribute('data-id');
      const amtStr = window.prompt('Enter payment amount (BDT):');
      if (!amtStr) return;
      const amount = Number(amtStr);
      if (!Number.isFinite(amount) || amount <= 0) {
        SaicCore.toast('Enter a valid positive amount', 'err');
        return;
      }
      const method = (window.prompt('Payment method (CASH, BANK, BKASH, NAGAD):', 'CASH') || 'CASH').toUpperCase();
      try {
        await api('admin/fees/payments', {
          method: 'POST',
          body: JSON.stringify({ invoiceId, amount, method }),
        });
        SaicCore.toast('Payment recorded.');
        loadTab('fees');
      } catch (err) {
        SaicCore.toast(err.message || 'Failed to record payment', 'err');
      }
    });
  });
};

views.library = async () => {
  titleEl.textContent = 'Library Catalog & Loans';
  const [booksData, issuesData, studentsData] = await Promise.all([
    api('admin/library/books').catch(() => ({ books: [] })),
    api('admin/library/issues').catch(() => ({ issues: [] })),
    api('admin/students?limit=200').catch(() => ({ items: [] })),
  ]);
  const books = booksData?.books || booksData?.items || [];
  const issues = issuesData?.issues || issuesData?.items || [];
  const students = studentsData?.items || studentsData?.students || [];
  const activeIssues = issues.filter((i) => i.status === 'ISSUED').length;

  content.innerHTML = `
    <div class="grid-4" style="margin-bottom:20px;">
      <div class="card"><p class="stat-lbl">Catalog Titles</p><p class="stat-val">${books.length}</p></div>
      <div class="card"><p class="stat-lbl">Active Loans</p><p class="stat-val">${activeIssues}</p></div>
      <div class="card"><p class="stat-lbl">Total Issue Records</p><p class="stat-val">${issues.length}</p></div>
      <div class="card"><p class="stat-lbl">Available Copies</p><p class="stat-val">${books.reduce((s, b) => s + Number(b.available_copies || 0), 0)}</p></div>
    </div>
    <div class="grid-2" style="margin-bottom:20px;">
      <div class="card">
        <h3>Add Book to Catalog</h3>
        <form id="admin-lib-book-form" class="form-grid" style="margin-top:12px;">
          <input name="title" placeholder="Book title" required />
          <input name="author" placeholder="Author" />
          <input name="isbn" placeholder="ISBN" />
          <input name="totalCopies" type="number" min="1" value="1" required />
          <button type="submit" class="btn btn-primary">Add Book</button>
        </form>
      </div>
      <div class="card">
        <h3>Issue Book to Student</h3>
        <form id="admin-lib-issue-form" class="form-grid" style="margin-top:12px;">
          <select name="bookId" required>
            <option value="">Select Available Book...</option>
            ${books.filter((b) => Number(b.available_copies || 0) > 0).map((b) => `<option value="${esc(b.id)}">${esc(b.title)} (${esc(b.available_copies)} avail)</option>`).join('')}
          </select>
          <select name="userId" required>
            <option value="">Select Student...</option>
            ${students.map((s) => `<option value="${esc(s.user_id || s.userId || s.id)}">${esc(s.full_name)} (${esc(s.student_id_number || s.email || '')})</option>`).join('')}
          </select>
          <input name="dueDate" type="date" />
          <button type="submit" class="btn btn-primary">Issue Book</button>
        </form>
      </div>
    </div>
    <div class="card" style="margin-bottom:20px;">
      <h3>Book Loans</h3>
      <table>
        <thead><tr><th>Book</th><th>Borrower</th><th>Due Date</th><th>Fine</th><th>Status</th><th>Action</th></tr></thead>
        <tbody>
          ${issues.map((iss) => `
            <tr>
              <td>${esc(iss.book_title || '')}</td>
              <td>${esc(iss.borrower_name || '')}</td>
              <td>${esc(iss.due_date || '')}</td>
              <td>৳${esc(iss.fine_amount || 0)}</td>
              <td><span class="badge">${esc(iss.status || '')}</span></td>
              <td>
                ${iss.status === 'ISSUED'
                  ? `<button type="button" class="btn btn-sm btn-primary" data-ops-act="return-book" data-id="${esc(iss.id)}">Mark Returned</button>`
                  : '<span class="muted">—</span>'}
              </td>
            </tr>`).join('') || '<tr><td colspan="6">No book issues yet.</td></tr>'}
        </tbody>
      </table>
    </div>
    <div class="card">
      <h3>Book Catalog</h3>
      <table>
        <thead><tr><th>Title</th><th>Author</th><th>ISBN</th><th>Copies</th></tr></thead>
        <tbody>
          ${books.map((b) => `<tr><td>${esc(b.title)}</td><td>${esc(b.author || '—')}</td><td>${esc(b.isbn || '—')}</td><td>${esc(b.available_copies)} / ${esc(b.total_copies)}</td></tr>`).join('') || '<tr><td colspan="4">No books in catalog.</td></tr>'}
        </tbody>
      </table>
    </div>`;

  document.getElementById('admin-lib-book-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const fd = new FormData(e.target);
    try {
      await api('admin/library/books', {
        method: 'POST',
        body: JSON.stringify({
          title: fd.get('title'),
          author: fd.get('author'),
          isbn: fd.get('isbn'),
          totalCopies: Number(fd.get('totalCopies') || 1),
        }),
      });
      SaicCore.toast('Book added to catalog.');
      loadTab('library');
    } catch (err) {
      SaicCore.toast(err.message || 'Failed to add book', 'err');
    }
  });

  document.getElementById('admin-lib-issue-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const fd = new FormData(e.target);
    try {
      await api('admin/library/issue', {
        method: 'POST',
        body: JSON.stringify({
          bookId: fd.get('bookId'),
          userId: fd.get('userId'),
          dueDate: fd.get('dueDate') || undefined,
        }),
      });
      SaicCore.toast('Book issued.');
      loadTab('library');
    } catch (err) {
      SaicCore.toast(err.message || 'Failed to issue book', 'err');
    }
  });

  content.querySelectorAll('[data-ops-act="return-book"]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      try {
        await api('admin/library/return', {
          method: 'POST',
          body: JSON.stringify({ issueId: btn.getAttribute('data-id') }),
        });
        SaicCore.toast('Book marked returned.');
        loadTab('library');
      } catch (err) {
        SaicCore.toast(err.message || 'Failed to return book', 'err');
      }
    });
  });
};

views.transport = async () => {
  titleEl.textContent = 'Transport Routes, Vehicles & Assignments';
  const [vehData, drvData, rtData, asnData, studentsData] = await Promise.all([
    api('admin/transport/vehicles').catch(() => ({ vehicles: [] })),
    api('admin/transport/drivers').catch(() => ({ drivers: [] })),
    api('admin/transport/routes').catch(() => ({ routes: [] })),
    api('admin/transport/assignments').catch(() => ({ assignments: [] })),
    api('admin/students?limit=200').catch(() => ({ items: [] })),
  ]);
  const vehicles = vehData?.vehicles || [];
  const drivers = drvData?.drivers || [];
  const routes = rtData?.routes || [];
  const assignments = asnData?.assignments || [];
  const students = studentsData?.items || studentsData?.students || [];

  content.innerHTML = `
    <div class="grid-4" style="margin-bottom:20px;">
      <div class="card"><p class="stat-lbl">Vehicles</p><p class="stat-val">${vehicles.length}</p></div>
      <div class="card"><p class="stat-lbl">Drivers</p><p class="stat-val">${drivers.length}</p></div>
      <div class="card"><p class="stat-lbl">Routes</p><p class="stat-val">${routes.length}</p></div>
      <div class="card"><p class="stat-lbl">Assigned Students</p><p class="stat-val">${assignments.length}</p></div>
    </div>
    <div class="grid-2" style="margin-bottom:20px;">
      <div class="card">
        <h3>Add Transport Route</h3>
        <form id="admin-tr-route-form" class="form-grid" style="margin-top:12px;">
          <input name="name" placeholder="Route name (e.g. Mirpur 10 - Campus)" required />
          <select name="vehicleId">
            <option value="">Vehicle (optional)</option>
            ${vehicles.map((v) => `<option value="${esc(v.id)}">${esc(v.name)} (${esc(v.registration_number)})</option>`).join('')}
          </select>
          <select name="driverId">
            <option value="">Driver (optional)</option>
            ${drivers.map((d) => `<option value="${esc(d.id)}">${esc(d.full_name)}</option>`).join('')}
          </select>
          <input name="monthlyFee" type="number" min="0" step="1" placeholder="Monthly Fee (BDT)" value="0" />
          <button type="submit" class="btn btn-primary">Create Route</button>
        </form>
      </div>
      <div class="card">
        <h3>Assign Student to Route</h3>
        <form id="admin-tr-assign-form" class="form-grid" style="margin-top:12px;">
          <select name="studentProfileId" required>
            <option value="">Select Student...</option>
            ${students.map((s) => `<option value="${esc(s.student_profile_id || s.id)}">${esc(s.full_name)} (${esc(s.student_id_number || '')})</option>`).join('')}
          </select>
          <select name="routeId" required>
            <option value="">Select Route...</option>
            ${routes.map((r) => `<option value="${esc(r.id)}">${esc(r.name)}</option>`).join('')}
          </select>
          <button type="submit" class="btn btn-primary">Assign Route</button>
        </form>
      </div>
    </div>
    <div class="card" style="margin-bottom:20px;">
      <h3>Active Routes</h3>
      <table>
        <thead><tr><th>Route</th><th>Monthly Fee</th></tr></thead>
        <tbody>
          ${routes.map((r) => `<tr><td>${esc(r.name)}</td><td>৳${esc(r.monthly_fee || 0)}</td></tr>`).join('') || '<tr><td colspan="2">No routes configured.</td></tr>'}
        </tbody>
      </table>
    </div>
    <div class="card">
      <h3>Student Transport Assignments</h3>
      <table>
        <thead><tr><th>Student</th><th>Route</th><th>Pickup Point</th></tr></thead>
        <tbody>
          ${assignments.map((a) => `<tr><td>${esc(a.student_name)}</td><td>${esc(a.route_name)}</td><td>${esc(a.pickup_point || '—')}</td></tr>`).join('') || '<tr><td colspan="3">No student assignments yet.</td></tr>'}
        </tbody>
      </table>
    </div>`;

  document.getElementById('admin-tr-route-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const fd = new FormData(e.target);
    try {
      await api('admin/transport/routes', {
        method: 'POST',
        body: JSON.stringify({
          name: fd.get('name'),
          vehicleId: fd.get('vehicleId') || undefined,
          driverId: fd.get('driverId') || undefined,
          monthlyFee: Number(fd.get('monthlyFee') || 0),
        }),
      });
      SaicCore.toast('Transport route created.');
      loadTab('transport');
    } catch (err) {
      SaicCore.toast(err.message || 'Failed to create route', 'err');
    }
  });

  document.getElementById('admin-tr-assign-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const fd = new FormData(e.target);
    try {
      await api('admin/transport/assignments', {
        method: 'POST',
        body: JSON.stringify({
          studentProfileId: fd.get('studentProfileId'),
          routeId: fd.get('routeId'),
        }),
      });
      SaicCore.toast('Student assigned to route.');
      loadTab('transport');
    } catch (err) {
      SaicCore.toast(err.message || 'Failed to assign student', 'err');
    }
  });
};

views.requests = async () => {
  titleEl.textContent = 'Leave Applications & Attendance Corrections';
  const [leaveData, corrData] = await Promise.all([
    api('admin/leave-requests').catch(() => ({ leaveRequests: [] })),
    api('admin/attendance/corrections').catch(() => ({ corrections: [] })),
  ]);
  const leaves = leaveData?.leaveRequests || [];
  const corrections = corrData?.corrections || [];

  content.innerHTML = `
    <div class="card" style="margin-bottom:20px;">
      <h3>Leave Applications</h3>
      <table>
        <thead><tr><th>Applicant</th><th>Type</th><th>Dates</th><th>Reason</th><th>Status</th><th>Action</th></tr></thead>
        <tbody>
          ${leaves.map((l) => `
            <tr>
              <td><strong>${esc(l.full_name || '')}</strong><br/><small>${esc(l.email || '')}</small></td>
              <td>${esc(l.leave_type || '')}</td>
              <td>${esc(l.from_date || '')} → ${esc(l.to_date || '')}</td>
              <td>${esc(l.reason || '')}</td>
              <td><span class="badge">${esc(l.status || '')}</span></td>
              <td style="display:flex;gap:6px;flex-wrap:wrap;">
                ${l.status === 'PENDING'
                  ? `<button type="button" class="btn btn-sm btn-primary" data-ops-act="leave-approve" data-id="${esc(l.id)}">Approve</button>
                     <button type="button" class="btn btn-sm btn-danger" data-ops-act="leave-reject" data-id="${esc(l.id)}">Reject</button>`
                  : '<span class="muted">Reviewed</span>'}
              </td>
            </tr>`).join('') || '<tr><td colspan="6">No leave applications.</td></tr>'}
        </tbody>
      </table>
    </div>
    <div class="card">
      <h3>Attendance Corrections</h3>
      <table>
        <thead><tr><th>Student</th><th>Date</th><th>Change</th><th>Requested By</th><th>Status</th><th>Action</th></tr></thead>
        <tbody>
          ${corrections.map((c) => `
            <tr>
              <td>${esc(c.student_name || '')}</td>
              <td>${esc(c.session_date || '')}</td>
              <td>${esc(c.old_status || '')} → <strong>${esc(c.new_status || '')}</strong></td>
              <td>${esc(c.requested_by_name || '')}</td>
              <td><span class="badge">${esc(c.status || '')}</span></td>
              <td style="display:flex;gap:6px;flex-wrap:wrap;">
                ${c.status === 'PENDING'
                  ? `<button type="button" class="btn btn-sm btn-primary" data-ops-act="corr-approve" data-id="${esc(c.id)}">Approve</button>
                     <button type="button" class="btn btn-sm btn-danger" data-ops-act="corr-reject" data-id="${esc(c.id)}">Reject</button>`
                  : '<span class="muted">Reviewed</span>'}
              </td>
            </tr>`).join('') || '<tr><td colspan="6">No attendance correction requests.</td></tr>'}
        </tbody>
      </table>
    </div>`;

  const handleDecision = (selector, urlBuilder) => {
    content.querySelectorAll(selector).forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = btn.getAttribute('data-id');
        const note = window.prompt('Optional review note:') || '';
        try {
          await api(urlBuilder(id), {
            method: 'POST',
            body: JSON.stringify({ note }),
          });
          SaicCore.toast('Decision recorded.');
          loadTab('requests');
        } catch (err) {
          SaicCore.toast(err.message || 'Action failed', 'err');
        }
      });
    });
  };
  handleDecision('[data-ops-act="leave-approve"]', (id) => `admin/leave-requests/${id}/approve`);
  handleDecision('[data-ops-act="leave-reject"]', (id) => `admin/leave-requests/${id}/reject`);
  handleDecision('[data-ops-act="corr-approve"]', (id) => `admin/attendance/corrections/${id}/approve`);
  handleDecision('[data-ops-act="corr-reject"]', (id) => `admin/attendance/corrections/${id}/reject`);
};

views.pushQueue = async () => {
  titleEl.textContent = 'FCM Push Notification Queue';
  const stats = await api('admin/notifications/push-queue');
  const counts = stats?.counts || {};
  const configured = Boolean(stats?.fcmConfigured);
  const tableReady = stats?.tableReady !== false;

  content.innerHTML = `
    <div class="card" style="margin-bottom:20px;">
      <h3>FCM Delivery Status</h3>
      <p style="margin-top:8px;display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
        <span class="badge ${configured ? 'badge-ok' : 'badge-warn'}">FCM Credentials: ${configured ? 'Configured' : 'Not Configured'}</span>
        <span class="badge ${tableReady ? 'badge-ok' : 'badge-err'}">Queue Table: ${tableReady ? 'Ready' : 'Migration Required'}</span>
      </p>
      <p style="margin-top:8px;font-size:13px;opacity:0.85;">
        ${configured
          ? 'FCM HTTP v1 service account is configured. Jobs can be drained by cron (scripts/process-push-queue.php) or manually below.'
          : 'Configure FCM_PROJECT_ID and FCM_SERVICE_ACCOUNT_JSON (or FCM_SERVICE_ACCOUNT_PATH) on the server to enable push delivery. Queued jobs remain safely PENDING.'}
      </p>
      <div style="margin-top:12px;">
        <button type="button" class="btn btn-primary" id="admin-push-process-btn">Process Due Jobs Now (Batch 50)</button>
      </div>
    </div>
    <div class="grid-4">
      <div class="card"><p class="stat-lbl">Pending</p><p class="stat-val">${Number(counts.PENDING || 0)}</p></div>
      <div class="card"><p class="stat-lbl">Processing</p><p class="stat-val">${Number(counts.PROCESSING || 0)}</p></div>
      <div class="card"><p class="stat-lbl">Sent</p><p class="stat-val">${Number(counts.SENT || 0)}</p></div>
      <div class="card"><p class="stat-lbl">Failed / Skipped</p><p class="stat-val">${Number(counts.FAILED || 0)} / ${Number(counts.SKIPPED || 0)}</p></div>
    </div>`;

  document.getElementById('admin-push-process-btn')?.addEventListener('click', async () => {
    try {
      const res = await api('admin/notifications/push-queue/process', {
        method: 'POST',
        body: JSON.stringify({ limit: 50 }),
      });
      if (res?.status === 'FCM_NOT_CONFIGURED') {
        SaicCore.toast('FCM is not configured on the server; jobs remain queued.', 'warn');
      } else {
        SaicCore.toast(`Processed ${res?.processed ?? 0}: ${res?.sent ?? 0} sent, ${res?.retried ?? 0} retried, ${res?.failed ?? 0} failed.`);
      }
      loadTab('pushQueue');
    } catch (err) {
      SaicCore.toast(err.message || 'Failed to process queue', 'err');
    }
  });
};

views.database = async () => {
  titleEl.textContent = 'Database Schema & SQL Analyzer';
  let data;
  try {
    data = await api('superadmin/database/inspect');
  } catch (err) {
    content.innerHTML = `<div class="card"><div class="alert alert-err">${esc(err.message || 'Super Admin access is required to inspect or sync the database.')}</div></div>`;
    return;
  }

  const fmtBytes = (bytes) => {
    const n = Number(bytes || 0);
    if (n < 1024) return `${n} B`;
    if (n < 1024 * 1024) return `${(n / 1024).toFixed(1)} KB`;
    return `${(n / (1024 * 1024)).toFixed(2)} MB`;
  };

  let activeFilter = 'ALL';
  let searchTerm = '';
  let lastAnalyzeReport = null;

  const render = () => {
    const s = data?.summary || {};
    const sqlFiles = Array.isArray(data?.sqlFiles) ? data.sqlFiles : [];
    const tables = Array.isArray(data?.tables) ? data.tables : [];
    const needsSync = Number(s.missingTables || 0) > 0 || Number(s.missingColumnsTables || 0) > 0;

    const filteredTables = tables.filter((t) => {
      if (activeFilter !== 'ALL' && t.status !== activeFilter) return false;
      if (searchTerm) {
        const hay = `${t.name} ${t.primarySourceFile || ''} ${(t.missingColumns || []).join(' ')}`.toLowerCase();
        if (!hay.includes(searchTerm.toLowerCase())) return false;
      }
      return true;
    });

    const statusBadge = (status) => {
      switch (status) {
        case 'OK':
          return '<span class="badge badge-ok">PRESENT</span>';
        case 'MISSING':
          return '<span class="badge badge-err">MISSING</span>';
        case 'MISSING_COLUMNS':
          return '<span class="badge badge-warn">MISSING COLUMNS</span>';
        case 'EXTRA':
          return '<span class="badge">EXTRA</span>';
        default:
          return `<span class="badge">${esc(status)}</span>`;
      }
    };

    const fileBadge = (status) => {
      switch (status) {
        case 'APPLIED':
          return '<span class="badge badge-ok">APPLIED</span>';
        case 'PARTIAL':
          return '<span class="badge badge-warn">PARTIAL</span>';
        case 'PENDING':
          return '<span class="badge badge-err">PENDING</span>';
        case 'ROLLBACK_ONLY':
          return '<span class="badge">ROLLBACK ONLY</span>';
        default:
          return `<span class="badge">${esc(status)}</span>`;
      }
    };

    const analyzeHtml = lastAnalyzeReport
      ? `<div class="card" style="margin-bottom:20px;">
          <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px;margin-bottom:10px;">
            <h3 style="margin:0;">Table Analysis Report</h3>
            <span class="badge ${lastAnalyzeReport.warningCount ? 'badge-warn' : 'badge-ok'}">
              Analyzed: ${Number(lastAnalyzeReport.analyzedCount || 0)} · OK: ${Number(lastAnalyzeReport.okCount || 0)} · Warnings: ${Number(lastAnalyzeReport.warningCount || 0)}
            </span>
          </div>
          <div class="table-wrap" style="max-height:260px;overflow:auto;">
            <table>
              <thead><tr><th>Table</th><th>Type</th><th>Result</th></tr></thead>
              <tbody>
                ${(lastAnalyzeReport.results || []).map((r) => `<tr>
                  <td><code>${esc(r.table)}</code></td>
                  <td>${esc(r.msgType)}</td>
                  <td><span class="badge ${r.ok ? 'badge-ok' : 'badge-warn'}">${esc(r.msgText)}</span></td>
                </tr>`).join('')}
              </tbody>
            </table>
          </div>
        </div>`
      : '';

    content.innerHTML = `
      <div class="card" style="margin-bottom:18px;">
        <div style="display:flex;justify-content:space-between;align-items:flex-start;flex-wrap:wrap;gap:12px;">
          <div>
            <h3 style="margin:0;">Database: <code>${esc(data?.databaseName || 'MySQL')}</code></h3>
            <p style="margin:4px 0 0;font-size:13px;color:var(--saic-muted);">
              ${s.isHealthy
                ? 'All expected tables and columns from your SQL files exist in the database.'
                : `Detected ${Number(s.missingTables || 0)} missing table(s) and ${Number(s.missingColumnsTables || 0)} table(s) with missing columns. Click Auto-Create to sync safely without dropping any data.`}
            </p>
          </div>
          <div style="display:flex;gap:8px;flex-wrap:wrap;">
            <button type="button" class="btn btn-primary" id="db-auto-sync-btn" ${needsSync ? '' : 'disabled'}>
              ${needsSync ? 'Auto-Create Missing Tables & Columns' : 'All Tables Up to Date'}
            </button>
            <button type="button" class="btn btn-outline" id="db-analyze-all-btn">Analyze All Tables</button>
            <button type="button" class="btn btn-outline" id="db-rescan-btn">Re-scan</button>
          </div>
        </div>
      </div>

      <div class="grid-4" style="margin-bottom:20px;">
        <div class="card"><p class="stat-lbl">Expected Tables</p><p class="stat-val">${Number(s.expectedTables || 0)}</p></div>
        <div class="card"><p class="stat-lbl">Present (Complete)</p><p class="stat-val" style="color:var(--saic-ok,#16a34a);">${Number(s.okTables || 0)}</p></div>
        <div class="card"><p class="stat-lbl">Missing Tables</p><p class="stat-val" style="color:${Number(s.missingTables || 0) > 0 ? 'var(--saic-err,#dc2626)' : 'inherit'};">${Number(s.missingTables || 0)}</p></div>
        <div class="card"><p class="stat-lbl">Missing Columns / Extra</p><p class="stat-val">${Number(s.missingColumnsTables || 0)} / ${Number(s.extraTables || 0)}</p></div>
      </div>

      ${analyzeHtml}

      <div class="card" style="margin-bottom:20px;">
        <h3 style="margin-bottom:10px;">SQL Files Check (<code>backend-php/database/*.sql</code>)</h3>
        <div class="table-wrap">
          <table>
            <thead>
              <tr><th>SQL File</th><th>Size</th><th>Tables (Present / Total)</th><th>Status</th><th>Action</th></tr>
            </thead>
            <tbody>
              ${sqlFiles.map((f) => `<tr>
                <td><code>${esc(f.fileName)}</code></td>
                <td>${fmtBytes(f.sizeBytes)}</td>
                <td>${f.isRollback ? '—' : `${Number(f.presentTables || 0)} / ${Number(f.totalTables || 0)}`}</td>
                <td>${fileBadge(f.status)}</td>
                <td>
                  ${!f.isRollback && Number(f.missingTables || 0) > 0
                    ? `<button type="button" class="btn btn-primary btn-sm" data-db-sync-file="${esc(f.fileName)}">Create Missing (${Number(f.missingTables)})</button>`
                    : '<span style="font-size:12px;color:var(--saic-muted);">—</span>'}
                </td>
              </tr>`).join('') || '<tr><td colspan="5">No SQL files found.</td></tr>'}
            </tbody>
          </table>
        </div>
      </div>

      <div class="card">
        <div style="display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:10px;margin-bottom:12px;">
          <h3 style="margin:0;">All Database Tables (${filteredTables.length} / ${tables.length})</h3>
          <div style="display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
            <input type="search" id="db-table-search" value="${esc(searchTerm)}" placeholder="Filter table name..." style="width:200px;padding:6px 10px;font-size:13px;" />
            ${[
              ['ALL', 'All'],
              ['MISSING', `Missing (${Number(s.missingTables || 0)})`],
              ['MISSING_COLUMNS', `Missing Cols (${Number(s.missingColumnsTables || 0)})`],
              ['OK', `Present (${Number(s.okTables || 0)})`],
              ['EXTRA', `Extra (${Number(s.extraTables || 0)})`],
            ].map(([key, label]) => `<button type="button" class="btn btn-sm ${activeFilter === key ? 'btn-primary' : 'btn-outline'}" data-db-filter="${key}">${label}</button>`).join('')}
          </div>
        </div>
        <div class="table-wrap">
          <table>
            <thead>
              <tr>
                <th>Table Name</th>
                <th>Status</th>
                <th>Source SQL</th>
                <th>Columns</th>
                <th>Rows / Size</th>
                <th>Action</th>
              </tr>
            </thead>
            <tbody>
              ${filteredTables.map((t) => {
                const missCols = Array.isArray(t.missingColumns) && t.missingColumns.length
                  ? `<div style="font-size:11.5px;color:var(--saic-err,#dc2626);margin-top:3px;">Missing: ${t.missingColumns.map((c) => `<code>${esc(c)}</code>`).join(', ')}</div>`
                  : '';
                const actionBtn = t.status === 'MISSING'
                  ? `<button type="button" class="btn btn-primary btn-sm" data-db-sync-table="${esc(t.name)}">Auto-Create</button>`
                  : t.status === 'MISSING_COLUMNS'
                    ? `<button type="button" class="btn btn-primary btn-sm" data-db-sync-table="${esc(t.name)}">Add Missing Cols</button>`
                    : `<button type="button" class="btn btn-outline btn-sm" data-db-analyze-table="${esc(t.name)}">Analyze</button>`;
                return `<tr>
                  <td><code>${esc(t.name)}</code>${missCols}</td>
                  <td>${statusBadge(t.status)}</td>
                  <td>${t.primarySourceFile ? `<code>${esc(t.primarySourceFile)}</code>` : '<span style="color:var(--saic-muted);">—</span>'}</td>
                  <td>${t.exists ? `${Number(t.actualColumnCount || 0)} / ${Number(t.expectedColumnCount || 0)}` : `0 / ${Number(t.expectedColumnCount || 0)}`}</td>
                  <td>${t.exists ? `${Number(t.rows || 0)} rows · ${fmtBytes(t.sizeBytes)}` : '—'}</td>
                  <td>${actionBtn}</td>
                </tr>`;
              }).join('') || '<tr><td colspan="6">No tables match this filter.</td></tr>'}
            </tbody>
          </table>
        </div>
      </div>`;

    const runSync = async (payload, btn) => {
      if (btn) {
        btn.disabled = true;
        btn.textContent = 'Syncing...';
      }
      try {
        const res = await api('superadmin/database/sync', {
          method: 'POST',
          body: JSON.stringify(payload || {}),
        });
        const created = (res?.createdTables || []).length;
        const cols = (res?.addedColumns || []).length;
        const errs = (res?.errors || []).length;
        if (errs > 0) {
          SaicCore.toast(`Sync finished with ${errs} error(s): ${res.errors[0]}`, 'err');
        } else if (created > 0 || cols > 0) {
          SaicCore.toast(`Synced! Created ${created} table(s) and added ${cols} column(s).`);
        } else {
          SaicCore.toast('Everything is already up to date.');
        }
        if (res?.inspection) {
          data = res.inspection;
          render();
        } else {
          loadTab('database');
        }
      } catch (err) {
        SaicCore.toast(err.message || 'Database sync failed', 'err');
        render();
      }
    };

    const runAnalyze = async (tableName, btn) => {
      if (btn) {
        btn.disabled = true;
        btn.textContent = 'Analyzing...';
      }
      try {
        lastAnalyzeReport = await api('superadmin/database/analyze', {
          method: 'POST',
          body: JSON.stringify(tableName ? { table: tableName } : {}),
        });
        SaicCore.toast(`Analyzed ${lastAnalyzeReport.analyzedCount} table(s) — ${lastAnalyzeReport.okCount} OK.`);
        render();
      } catch (err) {
        SaicCore.toast(err.message || 'Table analysis failed', 'err');
        render();
      }
    };

    document.getElementById('db-auto-sync-btn')?.addEventListener('click', (e) => runSync({}, e.currentTarget));
    document.getElementById('db-analyze-all-btn')?.addEventListener('click', (e) => runAnalyze(null, e.currentTarget));
    document.getElementById('db-rescan-btn')?.addEventListener('click', () => loadTab('database'));
    document.getElementById('db-table-search')?.addEventListener('input', (e) => {
      searchTerm = e.target.value || '';
      render();
      const el = document.getElementById('db-table-search');
      if (el) {
        el.focus();
        el.setSelectionRange(searchTerm.length, searchTerm.length);
      }
    });
    content.querySelectorAll('[data-db-filter]').forEach((btn) => {
      btn.addEventListener('click', () => {
        activeFilter = btn.dataset.dbFilter || 'ALL';
        render();
      });
    });
    content.querySelectorAll('[data-db-sync-file]').forEach((btn) => {
      btn.addEventListener('click', () => runSync({ sqlFile: btn.dataset.dbSyncFile }, btn));
    });
    content.querySelectorAll('[data-db-sync-table]').forEach((btn) => {
      btn.addEventListener('click', () => runSync({ table: btn.dataset.dbSyncTable }, btn));
    });
    content.querySelectorAll('[data-db-analyze-table]').forEach((btn) => {
      btn.addEventListener('click', () => runAnalyze(btn.dataset.dbAnalyzeTable, btn));
    });
  };

  render();
};

views.profileRequests = async () => {
  titleEl.textContent = 'Profile Update Requests';
  let activeStatus = window._profileReqFilter || 'PENDING';

  const loadAndRender = async () => {
    window._profileReqFilter = activeStatus;
    const data = await api(`admin/profile-update-requests?status=${encodeURIComponent(activeStatus)}`);
    const items = data.items || [];
    const counts = data.counts || { pending: 0, approved: 0, rejected: 0, total: 0 };

    const statusBadgeClass = (s) => {
      if (s === 'APPROVED') return 'badge-ok';
      if (s === 'REJECTED') return 'badge-err';
      if (s === 'PENDING') return 'badge-warn';
      return '';
    };

    const filterBtn = (code, label, cnt) =>
      `<button type="button" class="btn btn-sm ${activeStatus === code ? 'btn-primary' : 'btn-outline'}" data-pr-filter="${code}">${esc(label)} (${cnt})</button>`;

    content.innerHTML = `
      <div class="grid-4" style="margin-bottom:18px;">
        <div class="card"><p class="stat-lbl">Pending Review</p><p class="stat-val">${counts.pending}</p></div>
        <div class="card"><p class="stat-lbl">Approved</p><p class="stat-val">${counts.approved}</p></div>
        <div class="card"><p class="stat-lbl">Rejected</p><p class="stat-val">${counts.rejected}</p></div>
        <div class="card"><p class="stat-lbl">Total Requests</p><p class="stat-val">${counts.total}</p></div>
      </div>

      <div class="card" style="margin-bottom:16px;display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap;">
        <div style="display:flex;gap:8px;flex-wrap:wrap;">
          ${filterBtn('PENDING', 'Pending', counts.pending)}
          ${filterBtn('APPROVED', 'Approved', counts.approved)}
          ${filterBtn('REJECTED', 'Rejected', counts.rejected)}
          ${filterBtn('ALL', 'All', counts.total)}
        </div>
        <button type="button" class="btn btn-sm btn-outline" id="pr-refresh-btn">Refresh</button>
      </div>

      ${items.length === 0
        ? `<div class="card"><p style="color:var(--saic-muted);margin:0;">No ${esc(activeStatus.toLowerCase())} profile update requests found.</p></div>`
        : items.map((req) => {
            const u = req.user || {};
            const diff = req.diff || [];
            const isPending = req.status === 'PENDING';
            return `
              <div class="card" style="margin-bottom:14px;">
                <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:12px;flex-wrap:wrap;margin-bottom:12px;">
                  <div>
                    <div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;">
                      <strong style="font-size:15px;">${esc(u.fullName || 'Unknown User')}</strong>
                      <span class="badge">${esc(req.roleType)}</span>
                      <span class="badge ${statusBadgeClass(req.status)}">${esc(req.status)}</span>
                    </div>
                    <div style="font-size:12.5px;color:var(--saic-muted);margin-top:4px;">
                      ${esc(u.email || '')}${u.uniqueId ? ` · ID: <strong>${esc(u.uniqueId)}</strong>` : ''} · Submitted: ${esc(String(req.createdAt || '').slice(0, 16).replace('T', ' '))}
                    </div>
                    ${req.reason ? `<div style="margin-top:6px;font-size:13px;"><strong>User Note:</strong> ${esc(req.reason)}</div>` : ''}
                  </div>
                  ${isPending
                    ? `<div style="display:flex;gap:8px;flex-wrap:wrap;">
                         <button type="button" class="btn btn-sm btn-primary" data-pr-act="approve" data-id="${esc(req.id)}">✓ Approve &amp; Update</button>
                         <button type="button" class="btn btn-sm btn-danger" data-pr-act="reject" data-id="${esc(req.id)}">✕ Reject</button>
                       </div>`
                    : `<div style="font-size:12px;color:var(--saic-muted);text-align:right;">
                         ${req.reviewerName ? `Reviewed by <strong>${esc(req.reviewerName)}</strong><br/>` : ''}
                         ${req.reviewedAt ? esc(String(req.reviewedAt).slice(0, 16).replace('T', ' ')) : ''}
                         ${req.reviewNotes ? `<div style="margin-top:4px;color:var(--saic-ink);">Note: ${esc(req.reviewNotes)}</div>` : ''}
                       </div>`}
                </div>

                <table>
                  <thead>
                    <tr><th style="width:26%;">Field</th><th style="width:37%;">Current Value</th><th style="width:37%;">Requested Value</th></tr>
                  </thead>
                  <tbody>
                    ${diff.map((d) => `
                      <tr>
                        <td><strong>${esc(d.label || d.field)}</strong></td>
                        <td style="color:var(--saic-muted);">${d.oldValue ? esc(d.oldValue) : '<em>Empty</em>'}</td>
                        <td><strong style="color:var(--saic-primary, #1d4ed8);">${d.newValue ? esc(d.newValue) : '<em>Clear</em>'}</strong></td>
                      </tr>`).join('') || '<tr><td colspan="3">No field changes recorded</td></tr>'}
                  </tbody>
                </table>
              </div>`;
          }).join('')}
    `;

    document.getElementById('pr-refresh-btn')?.addEventListener('click', () => loadAndRender());
    content.querySelectorAll('[data-pr-filter]').forEach((btn) => {
      btn.addEventListener('click', () => {
        activeStatus = btn.getAttribute('data-pr-filter') || 'PENDING';
        loadAndRender();
      });
    });

    content.querySelectorAll('[data-pr-act="approve"]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = btn.getAttribute('data-id');
        if (!window.confirm('Approve these profile changes and update the user account immediately?')) return;
        btn.disabled = true;
        btn.textContent = 'Approving...';
        try {
          await api(`admin/profile-update-requests/${encodeURIComponent(id)}/approve`, {
            method: 'POST',
            body: JSON.stringify({}),
          });
          SaicCore.toast('Profile changes approved and applied.');
          loadAndRender();
        } catch (err) {
          SaicCore.toast(err.message || 'Failed to approve request', 'err');
          loadAndRender();
        }
      });
    });

    content.querySelectorAll('[data-pr-act="reject"]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const id = btn.getAttribute('data-id');
        const reviewNotes = window.prompt('Reason for rejecting this profile update (optional):');
        if (reviewNotes === null) return;
        btn.disabled = true;
        btn.textContent = 'Rejecting...';
        try {
          await api(`admin/profile-update-requests/${encodeURIComponent(id)}/reject`, {
            method: 'POST',
            body: JSON.stringify({ reviewNotes: reviewNotes.trim() || null }),
          });
          SaicCore.toast('Profile update request rejected.');
          loadAndRender();
        } catch (err) {
          SaicCore.toast(err.message || 'Failed to reject request', 'err');
          loadAndRender();
        }
      });
    });
  };

  await loadAndRender();
};

document.addEventListener('keydown', (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
    const searchInput = document.getElementById('global-id-search-input');
    if (searchInput) {
      e.preventDefault();
      searchInput.focus();
      searchInput.select?.();
    }
  }
});

loadTab('dashboard');
initSpecialSettingsNav();
refreshAdminUnreadDot();
setInterval(() => {
  if (!document.hidden) refreshAdminUnreadDot();
}, 30000);
