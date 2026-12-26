/* SAIC CAMPUS — Shared Production Web Core (Auth, API, Escaping, Theme, Biometric) */
(function (global) {
  'use strict';

  // Access/refresh tokens live in HttpOnly cookies now. These keys only
  // remain here so old browsers get their stored copies wiped.
  const SESSION_KEYS = ['saic_access_token', 'saic_refresh_token', 'saic_user'];
  // '' at domain root, '/Backend' in a subfolder install. Derived from
  // this script's own URL (.../assets/saic-core.js).
  const BASE_PATH = (() => {
    try {
      const src = document.currentScript?.src || '';
      const path = new URL(src, window.location.href).pathname;
      return path.replace(/\/assets\/saic-core\.js.*$/, '');
    } catch { return ''; }
  })();
  const LEGACY_TOKEN_KEYS = ['saic_access_token', 'saic_refresh_token'];

  function esc(value) {
    return String(value ?? '').replace(/[&<>"']/g, (m) => ({
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      '"': '&quot;',
      "'": '&#39;',
    })[m]);
  }

  // Kept for call-site compatibility. Tokens are HttpOnly cookies and
  // page scripts cannot (and must not) read them.
  function getAccessToken() {
    return '';
  }

  function getRefreshToken() {
    return '';
  }

  function getCsrfToken() {
    const match = document.cookie.match(/(?:^|;\s*)saic_csrf=([^;]*)/);
    return match ? decodeURIComponent(match[1]) : '';
  }

  function wipeLegacyTokens() {
    for (const key of LEGACY_TOKEN_KEYS) localStorage.removeItem(key);
  }

  function getUser() {
    try {
      return JSON.parse(localStorage.getItem('saic_user') || 'null');
    } catch {
      return null;
    }
  }

  function setSession({ user } = {}) {
    wipeLegacyTokens();
    if (user) localStorage.setItem('saic_user', JSON.stringify(user));
  }

  // Preserves saic_remembered_email, saic_bio_cred, saic_theme, saic_lang
  function clearSession() {
    for (const key of SESSION_KEYS) {
      localStorage.removeItem(key);
    }
  }

  async function rawApiFetch(url, rest, headers, isFormData) {
    const method = String(rest.method || 'GET').toUpperCase();
    const reqHeaders = {
      ...(isFormData ? {} : { 'Content-Type': 'application/json' }),
      ...(method !== 'GET' && method !== 'HEAD' && getCsrfToken()
        ? { 'X-CSRF-Token': getCsrfToken() }
        : {}),
      ...headers,
    };
    return fetch(url, { ...rest, headers: reqHeaders, credentials: 'same-origin' });
  }

  let refreshInFlight = null;

  async function refreshSessionOnce() {
    if (refreshInFlight) return refreshInFlight;
    const csrf = getCsrfToken();
    refreshInFlight = fetch(BASE_PATH + '/api/v1/auth/refresh', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(csrf ? { 'X-CSRF-Token': csrf } : {}),
      },
      body: '{}',
      credentials: 'same-origin',
    })
      .then((r) => Boolean(r && r.ok))
      .catch(() => false)
      .finally(() => {
        refreshInFlight = null;
      });
    return refreshInFlight;
  }

  async function apiFetch(path, options = {}) {
    const {
      redirectOn401 = true,
      skipAuth = false,
      headers = {},
      ...rest
    } = options;

    const url = path.startsWith('/api/') ? BASE_PATH + path : `${BASE_PATH}/api/v1/${path.replace(/^\/+/, '')}`;
    const isFormData = rest.body instanceof FormData;
    let res = await rawApiFetch(url, rest, headers, isFormData);

    // Access cookie expired: single-flight rotate through the HttpOnly refresh
    // cookie (with CSRF header), then retry the original request.
    if (res.status === 401 && !skipAuth && !url.includes('/auth/refresh') && !url.includes('/auth/login')) {
      const ok = await refreshSessionOnce();
      if (ok) {
        res = await rawApiFetch(url, rest, headers, isFormData);
      }
    }

    const json = await res.json().catch(() => ({}));
    if (res.status === 401 && redirectOn401) {
      clearSession();
      window.location.href = BASE_PATH + '/login';
      throw new Error('Session expired');
    }
    if (!res.ok || json.success === false) {
      const err = new Error(json?.error?.message || `Request failed (${res.status})`);
      err.status = res.status;
      err.code = json?.error?.code;
      err.details = json?.error?.details;
      throw err;
    }
    return json.data;
  }

  function applyTheme(theme) {
    const isDark = theme === 'dark';
    document.body.classList.toggle('dark', isDark);
    localStorage.setItem('saic_theme', isDark ? 'dark' : 'light');
    const btn = document.getElementById('theme-toggle-btn');
    if (btn) btn.textContent = isDark ? 'Light' : 'Dark';
  }

  function bindThemeToggle(buttonId = 'theme-toggle-btn') {
    applyTheme(localStorage.getItem('saic_theme') || 'light');
    document.getElementById(buttonId)?.addEventListener('click', () => {
      applyTheme(document.body.classList.contains('dark') ? 'light' : 'dark');
    });
  }

  function randomBytes(len = 32) {
    const buf = new Uint8Array(len);
    crypto.getRandomValues(buf);
    return buf;
  }

  async function verifyPlatformBiometric({ mode = 'enroll', email = 'user@saic.local', displayName = 'SAIC User' } = {}) {
    if (!window.PublicKeyCredential || !navigator.credentials) return false;
    try {
      const available = await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable();
      if (!available) return false;
      if (mode === 'enroll') {
        await navigator.credentials.create({
          publicKey: {
            challenge: randomBytes(32),
            rp: { name: 'SAIC CAMPUS', id: window.location.hostname },
            user: {
              id: new TextEncoder().encode(email),
              name: email,
              displayName,
            },
            pubKeyCredParams: [{ alg: -7, type: 'public-key' }, { alg: -257, type: 'public-key' }],
            authenticatorSelection: { authenticatorAttachment: 'platform', userVerification: 'required' },
            timeout: 45000,
          },
        });
        return true;
      }
      await navigator.credentials.get({
        publicKey: {
          challenge: randomBytes(32),
          rpId: window.location.hostname,
          userVerification: 'required',
          timeout: 45000,
        },
      });
      return true;
    } catch {
      return false;
    }
  }

  function setInlineFeedback(element, message = '', tone = 'info') {
    if (!element) return;
    const state = ['ok', 'err', 'info'].includes(tone) ? tone : 'info';
    element.className = 'saic-inline-feedback';
    element.dataset.tone = state;
    element.setAttribute('role', state === 'err' ? 'alert' : 'status');
    element.textContent = message;
    element.hidden = !message;
  }

  const fieldNames = {
    subjectOfferingId: ['Subject offering', 'বিষয় ও সেকশন'],
    dueAtUtc: ['Due date and time', 'জমার তারিখ ও সময়'],
    studentIdNumber: ['Student ID / roll', 'শিক্ষার্থী আইডি / রোল'],
    fullName: ['Full name', 'পূর্ণ নাম'],
    programId: ['Program', 'প্রোগ্রাম'],
    departmentId: ['Department', 'বিভাগ'],
    sessionId: ['Session', 'সেশন'],
    termId: ['Term', 'পর্ব'],
    batchId: ['Batch', 'ব্যাচ'],
    sectionId: ['Section', 'সেকশন'],
    maxMarks: ['Maximum marks', 'সর্বোচ্চ নম্বর'],
    file: ['Attachment', 'সংযুক্তি'],
    title: ['Title', 'শিরোনাম'],
    body: ['Content', 'বিষয়বস্তু'],
    status: ['Status', 'অবস্থা'],
    priority: ['Priority', 'অগ্রাধিকার'],
    description: ['Description', 'বিবরণ'],
    textContent: ['Submission notes', 'জমার নোট'],
    density: ['Density / spacing', 'বিন্যাসের ঘনত্ব'],
    defaultTab: ['Default home tab', 'ডিফল্ট হোম ট্যাব'],
  };

  const workspaceBn = {
    'Dashboard': 'ড্যাশবোর্ড', 'Dashboard Overview': 'ড্যাশবোর্ড সংক্ষিপ্ত বিবরণ',
    'Student Dashboard': 'শিক্ষার্থী ড্যাশবোর্ড', 'Teacher Dashboard': 'শিক্ষক ড্যাশবোর্ড',
    'Student overview': 'শিক্ষার্থীর সংক্ষিপ্ত বিবরণ', 'Quick actions': 'দ্রুত অ্যাকশন',
    'Students': 'শিক্ষার্থী', 'Teachers': 'শিক্ষক', 'Verifications': 'যাচাই',
    'Classes & Guide Teachers': 'ক্লাস ও গাইড শিক্ষক', 'Academics': 'একাডেমিক',
    'Routine': 'রুটিন', 'Class Routine': 'ক্লাস রুটিন', 'Attendance': 'উপস্থিতি',
    'Notices': 'নোটিশ', 'Messages': 'বার্তা', 'Assignments': 'অ্যাসাইনমেন্ট',
    'Assignments & Materials': 'অ্যাসাইনমেন্ট ও উপকরণ', 'Study Materials': 'স্টাডি উপকরণ',
    'Exams & Results': 'পরীক্ষা ও ফলাফল', 'Results & Exams': 'ফলাফল ও পরীক্ষা',
    'Notifications': 'বিজ্ঞপ্তি', 'My Profile': 'আমার প্রোফাইল', 'Profile': 'প্রোফাইল',
    'My Classes': 'আমার ক্লাস', 'Take Attendance': 'উপস্থিতি নিন',
    'Guide: Students': 'গাইড: শিক্ষার্থী', 'Teachers Directory': 'শিক্ষক তালিকা',
    'Audit Logs': 'কার্যক্রম লগ', 'Special Settings': 'বিশেষ সেটিংস',
    'SMTP & Settings': 'SMTP ও সেটিংস', 'Title': 'শিরোনাম', 'Status': 'অবস্থা',
    'Subject': 'বিষয়', 'Section': 'সেকশন', 'Date': 'তারিখ', 'Name': 'নাম',
    'Actions': 'অ্যাকশন', 'Priority': 'অগ্রাধিকার', 'File': 'ফাইল',
    'Student': 'শিক্ষার্থী', 'Cohort': 'কোহর্ট', 'Category': 'বিভাগ',
    'Publish New Notice': 'নতুন নোটিশ প্রকাশ', 'Recent Notices': 'সাম্প্রতিক নোটিশ',
    'Notification Preferences': 'বিজ্ঞপ্তির পছন্দ', 'Conversation': 'কথোপকথন',
    'Upload Study Material': 'স্টাডি উপকরণ আপলোড', 'Create New Assignment': 'নতুন অ্যাসাইনমেন্ট',
  };

  function translateWorkspace(root, lang) {
    if (lang !== 'bn' || !root) return;
    root.querySelectorAll('h2, h3, th, .nav-item').forEach((el) => {
      if (el.children.length) return;
      const translation = workspaceBn[el.textContent.trim()];
      if (translation) el.textContent = translation;
    });
  }

  function enhanceWorkspace(root, lang = 'en') {
    if (!root) return;
    const bn = lang === 'bn';
    translateWorkspace(root, lang);
    root.querySelectorAll('table').forEach((table) => {
      let region = table.closest('.saic-table-region, .table-wrap');
      if (!region) {
        region = document.createElement('div');
        region.className = 'saic-table-region';
        region.setAttribute('role', 'region');
        region.setAttribute('aria-label', table.closest('.card')?.querySelector('h3')?.textContent || (bn ? 'তথ্য তালিকা' : 'Data table'));
        region.tabIndex = 0;
        table.before(region);
        region.append(table);
      }
      const rows = [...table.tBodies].flatMap((body) => [...body.rows]);
      const headings = [...(table.tHead?.rows[0]?.cells || [])];
      if (headings.length > 0 && headings.length <= 4 &&
          !table.querySelector('input, select, textarea') &&
          rows.every((row) => row.cells.length === headings.length)) {
        table.dataset.mobileStack = 'true';
        table.setAttribute('role', 'table');
        headings.forEach((cell) => cell.setAttribute('role', 'columnheader'));
        rows.forEach((row) => {
          row.setAttribute('role', 'row');
          [...row.cells].forEach((cell, index) => {
            cell.dataset.label = headings[index].textContent.trim();
            cell.setAttribute('role', 'cell');
          });
        });
      }
      if (rows.length < 8 || table.querySelector('input, select, textarea') || table.dataset.filterReady) return;
      table.dataset.filterReady = 'true';
      const tools = document.createElement('div');
      tools.className = 'saic-table-tools';
      const label = document.createElement('label');
      label.className = 'saic-field';
      const caption = document.createElement('span');
      caption.textContent = bn ? 'তালিকায় খুঁজুন' : 'Filter this table';
      const search = document.createElement('input');
      search.type = 'search';
      search.placeholder = bn ? 'লেখা লিখুন' : 'Search rows';
      const count = document.createElement('span');
      count.className = 'saic-table-count';
      count.setAttribute('role', 'status');
      label.append(caption, search);
      tools.append(label, count);
      region.before(tools);
      search.addEventListener('input', () => {
        const query = search.value.trim().toLocaleLowerCase();
        let visible = 0;
        rows.forEach((row) => {
          const match = !query || row.textContent.toLocaleLowerCase().includes(query);
          row.hidden = !match;
          if (match) visible++;
        });
        count.textContent = bn ? `দেখানো হচ্ছে ${visible} / ${rows.length}` : `Showing ${visible} of ${rows.length}`;
      });
    });
    root.querySelectorAll('#content > .quick-grid').forEach((grid) => {
      if (grid.previousElementSibling?.classList.contains('workspace-section-title')) return;
      const title = document.createElement('h2');
      title.className = 'workspace-section-title';
      title.textContent = bn ? 'দ্রুত অ্যাকশন' : 'Quick actions';
      grid.before(title);
    });
    root.querySelectorAll('form input, form select, form textarea').forEach((field) => {
      if (['hidden', 'checkbox', 'radio', 'submit', 'button'].includes(field.type) ||
          field.closest('label') || (field.id && document.querySelector('label[for="' + CSS.escape(field.id) + '"]'))) return;
      const names = fieldNames[field.name];
      const labelText = names ? names[bn ? 1 : 0] : (field.getAttribute('placeholder') || field.getAttribute('aria-label') ||
        (field.name || '').replace(/([a-z])([A-Z])/g, '$1 $2').replace(/[_-]/g, ' '));
      if (!labelText) return;
      const wrapper = document.createElement('label');
      wrapper.className = 'saic-field';
      const label = document.createElement('span');
      label.textContent = labelText.replace(/\s*\*$/, '');
      field.before(wrapper);
      wrapper.append(label, field);
    });
    root.querySelectorAll('table input[type="checkbox"], table select').forEach((field) => {
      if (field.getAttribute('aria-label')) return;
      const cell = field.closest('td');
      const row = cell?.parentElement;
      const heading = cell && field.closest('table')?.tHead?.rows[0]?.cells[cell.cellIndex]?.textContent;
      const rowName = row?.cells[0]?.textContent?.trim();
      if (heading) field.setAttribute('aria-label', [rowName, heading.trim()].filter(Boolean).join(' · '));
    });
  }

  function observeWorkspace(root, lang = 'en') {
    if (!root) return;
    let scheduled = false;
    const update = () => {
      if (scheduled) return;
      scheduled = true;
      requestAnimationFrame(() => {
        scheduled = false;
        enhanceWorkspace(root, lang);
      });
    };
    enhanceWorkspace(root, lang);
    new MutationObserver(update).observe(root, { childList: true, subtree: true });
  }

  function showWorkspaceError(root, error, retry, lang = 'en') {
    root.replaceChildren();
    const box = document.createElement('div');
    setInlineFeedback(box, error?.message || String(error), 'err');
    const button = document.createElement('button');
    button.type = 'button';
    button.className = 'btn btn-outline btn-sm';
    button.textContent = lang === 'bn' ? 'আবার চেষ্টা করুন' : 'Retry';
    button.addEventListener('click', retry);
    root.append(box, button);
  }

  async function runFormAction(form, action, { success = 'Saved successfully.', pending = 'Saving…' } = {}) {
    if (form.dataset.busy === 'true') return false;
    form.dataset.busy = 'true';
    const buttons = [...form.querySelectorAll('[type="submit"], button:not([type])')];
    const disabled = buttons.map((button) => button.disabled);
    buttons.forEach((button) => { button.disabled = true; });
    let feedback = form.querySelector('[data-form-feedback]');
    if (!feedback) {
      feedback = document.createElement('div');
      feedback.dataset.formFeedback = 'true';
      form.append(feedback);
    }
    setInlineFeedback(feedback, pending);
    try {
      await action();
      setInlineFeedback(feedback, success, 'ok');
      return true;
    } catch (error) {
      setInlineFeedback(feedback, error?.message || String(error), 'err');
      return false;
    } finally {
      form.dataset.busy = 'false';
      buttons.forEach((button, index) => { button.disabled = disabled[index]; });
    }
  }

  function setupWorkspaceNavigation() {
    const sidebar = document.getElementById('sidebar');
    const toggle = document.querySelector('.mobile-nav-toggle');
    if (!sidebar || !toggle) return;
    toggle.setAttribute('aria-controls', 'sidebar');
    const sync = () => toggle.setAttribute('aria-expanded', String(sidebar.classList.contains('open')));
    const close = () => { sidebar.classList.remove('open'); sync(); };
    toggle.addEventListener('click', () => {
      sidebar.classList.toggle('open');
      sync();
    });
    const closeButton = document.createElement('button');
    closeButton.type = 'button';
    closeButton.className = 'saic-sidebar-close';
    closeButton.textContent = 'Close menu';
    closeButton.addEventListener('click', () => { close(); toggle.focus(); });
    sidebar.querySelector('.brand-title')?.after(closeButton);
    new MutationObserver(() => {
      sync();
      if (sidebar.classList.contains('open')) closeButton.focus();
    }).observe(sidebar, { attributes: true, attributeFilter: ['class'] });
    document.addEventListener('click', (event) => {
      if (sidebar.classList.contains('open') && !sidebar.contains(event.target) && !toggle.contains(event.target)) close();
    });
    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && sidebar.classList.contains('open')) { close(); toggle.focus(); }
    });
    window.matchMedia('(min-width: 961px)').addEventListener('change', (event) => { if (event.matches) close(); });
    sync();
  }

  function renderSubPage({
    titleEl,
    contentEl,
    title,
    subtitle = '',
    backLabel = 'Back',
    onBack,
    actionsHtml = '',
    bodyHtml = '',
  }) {
    if (titleEl) titleEl.textContent = title;
    if (!contentEl) return;
    contentEl.innerHTML = `
      <div class="subpage-bar" style="display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;margin-bottom:18px;padding-bottom:14px;border-bottom:1px solid var(--saic-border);">
        <div style="display:flex;align-items:center;gap:12px;flex-wrap:wrap;">
          <button type="button" class="btn btn-outline btn-sm" id="saic-subpage-back">← ${esc(backLabel)}</button>
          <div>
            <div style="font-size:17px;font-weight:700;color:var(--saic-text);">${esc(title)}</div>
            ${subtitle ? `<div style="font-size:12.5px;color:var(--saic-muted);margin-top:2px;">${esc(subtitle)}</div>` : ''}
          </div>
        </div>
        ${actionsHtml ? `<div style="display:flex;gap:8px;flex-wrap:wrap;">${actionsHtml}</div>` : ''}
      </div>
      <div id="saic-subpage-body">${bodyHtml}</div>
    `;
    document.getElementById('saic-subpage-back')?.addEventListener('click', () => {
      if (typeof onBack === 'function') onBack();
    });
    window.scrollTo({
      top: 0,
      behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth',
    });
  }

  function closeModal() {
    document.getElementById('saic-modal-root')?.remove();
    document.removeEventListener('keydown', _onModalEsc);
  }

  function _onModalEsc(e) {
    if (e.key === 'Escape') closeModal();
  }

  function openModal({ title = '', subtitle = '', bodyHtml = '', footerHtml = '', size = 'md' } = {}) {
    closeModal();
    const wrap = document.createElement('div');
    wrap.id = 'saic-modal-root';
    wrap.className = 'saic-modal-backdrop';
    wrap.innerHTML = `
      <div class="saic-modal ${size === 'lg' ? 'saic-modal-lg' : size === 'sm' ? 'saic-modal-sm' : ''}" role="dialog" aria-modal="true">
        <div class="saic-modal-header">
          <div>
            <h3 class="saic-modal-title">${esc(title)}</h3>
            ${subtitle ? `<p class="saic-modal-sub">${esc(subtitle)}</p>` : ''}
          </div>
          <button type="button" class="saic-modal-close" id="saic-modal-close-btn" aria-label="Close">×</button>
        </div>
        <div class="saic-modal-body" id="saic-modal-body">${bodyHtml}</div>
        ${footerHtml ? `<div class="saic-modal-footer">${footerHtml}</div>` : ''}
      </div>
    `;
    document.body.appendChild(wrap);
    wrap.addEventListener('click', (e) => {
      if (e.target === wrap) closeModal();
    });
    document.getElementById('saic-modal-close-btn')?.addEventListener('click', closeModal);
    document.addEventListener('keydown', _onModalEsc);
    return wrap;
  }

  function confirmModal({
    title = 'Confirm Action',
    message = 'Are you sure you want to proceed?',
    confirmLabel = 'Confirm',
    cancelLabel = 'Cancel',
    danger = false,
    onConfirm,
  } = {}) {
    openModal({
      title,
      size: 'sm',
      bodyHtml: `<p style="margin:0;font-size:14.5px;line-height:1.6;color:var(--saic-text);">${esc(message)}</p><div id="saic-confirm-err" style="margin-top:10px;"></div>`,
      footerHtml: `
        <button type="button" class="btn btn-outline btn-sm" id="saic-confirm-cancel">${esc(cancelLabel)}</button>
        <button type="button" class="btn btn-sm ${danger ? 'btn-danger' : 'btn-primary'}" id="saic-confirm-ok">${esc(confirmLabel)}</button>
      `,
    });
    document.getElementById('saic-confirm-cancel')?.addEventListener('click', closeModal);
    document.getElementById('saic-confirm-ok')?.addEventListener('click', async () => {
      const btn = document.getElementById('saic-confirm-ok');
      const errBox = document.getElementById('saic-confirm-err');
      if (btn) btn.disabled = true;
      try {
        if (typeof onConfirm === 'function') await onConfirm();
        closeModal();
      } catch (err) {
        if (btn) btn.disabled = false;
        if (errBox) errBox.innerHTML = `<div class="alert alert-err">${esc(err?.message || 'Action failed')}</div>`;
      }
    });
  }

  function toast(message, type = 'ok') {
    let stack = document.getElementById('saic-toast-stack');
    if (!stack) {
      stack = document.createElement('div');
      stack.id = 'saic-toast-stack';
      stack.className = 'saic-toast-stack';
      document.body.appendChild(stack);
    }
    const item = document.createElement('div');
    item.className = `saic-toast ${type}`;
    item.textContent = message;
    stack.appendChild(item);
    setTimeout(() => item.remove(), 3400);
  }

  async function checkMaintenanceMode() {
    try {
      const path = (global.location?.pathname || '').toLowerCase();
      const params = new URLSearchParams(global.location?.search || '');
      // Always allow Admin Console and ?admin=1 login so Super Admin / Admin can turn maintenance off
      if (
        path === '/admin' ||
        path.startsWith('/admin/') ||
        path.endsWith('/admin.html') ||
        path === '/dashboard' ||
        ((path === '/login' || path.endsWith('/login.html')) && params.get('admin') === '1')
      ) {
        return;
      }
      const user = getUser();
      const roles = Array.isArray(user?.roles) ? user.roles : [];
      if (roles.includes('SUPER_ADMIN') || roles.includes('ADMIN')) {
        return;
      }
      const res = await fetch(BASE_PATH + '/api/v1/settings/public', { cache: 'no-store' });
      if (!res.ok) return;
      const json = await res.json();
      const data = json?.data || {};
      if (data.maintenanceMode === true) {
        if (document.getElementById('saic-maintenance-overlay')) return;
        const msg = esc(data.maintenanceMessage || 'SAIC CAMPUS is undergoing scheduled maintenance. Please check back shortly.');
        const overlay = document.createElement('div');
        overlay.id = 'saic-maintenance-overlay';
        overlay.style.cssText = 'position:fixed;inset:0;z-index:999999;background:linear-gradient(135deg,#2f3c1a 0%,#465728 50%,#1f2912 100%);color:#fff;display:flex;align-items:center;justify-content:center;padding:24px;font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;';
        overlay.innerHTML = `
          <div style="max-width:480px;width:100%;background:rgba(255,255,255,0.09);backdrop-filter:blur(12px);border:1px solid rgba(255,255,255,0.18);border-radius:20px;padding:32px 28px;text-align:center;box-shadow:0 24px 60px rgba(0,0,0,0.35);">
            <div style="width:68px;height:68px;margin:0 auto 18px;border-radius:18px;background:rgba(254,200,104,0.18);display:flex;align-items:center;justify-content:center;"><svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="#fec868" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M14.7 6.3a4.5 4.5 0 0 0-6 6L3 18l3 3 5.7-5.7a4.5 4.5 0 0 0 6-6L14 13l-3-3 3.7-3.7z"/></svg></div>
            <div style="font-size:12px;letter-spacing:2px;text-transform:uppercase;color:#fec868;font-weight:700;margin-bottom:8px;">SAIC CAMPUS</div>
            <h1 style="margin:0 0 12px;font-size:24px;font-weight:800;line-height:1.25;">Scheduled Maintenance</h1>
            <p style="margin:0 0 24px;font-size:14.5px;line-height:1.6;color:rgba(255,255,255,0.88);">${msg}</p>
            <div style="display:flex;gap:10px;justify-content:center;flex-wrap:wrap;">
              <button type="button" id="saic-maintenance-retry" style="background:#fec868;color:#1f2912;border:none;border-radius:10px;padding:10px 20px;font-weight:700;font-size:14px;cursor:pointer;">Check Again</button>
            </div>
          </div>
        `;
        overlay.querySelector('#saic-maintenance-retry')?.addEventListener('click', () => window.location.reload());
        document.body.appendChild(overlay);
      }
    } catch {}
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', checkMaintenanceMode);
    document.addEventListener('DOMContentLoaded', setupWorkspaceNavigation);
  } else {
    checkMaintenanceMode();
    setupWorkspaceNavigation();
  }

  global.SaicCore = Object.freeze({
    basePath: BASE_PATH,
    esc,
    getAccessToken,
    getRefreshToken,
    getCsrfToken,
    getUser,
    setSession,
    clearSession,
    apiFetch,
    applyTheme,
    bindThemeToggle,
    setInlineFeedback,
    translateWorkspace,
    enhanceWorkspace,
    observeWorkspace,
    showWorkspaceError,
    runFormAction,
    verifyPlatformBiometric,
    renderSubPage,
    openModal,
    closeModal,
    confirmModal,
    toast,
    checkMaintenanceMode,
  });
})(window);
