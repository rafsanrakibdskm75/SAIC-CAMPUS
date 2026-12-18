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

    // Access cookie expired: rotate once through the HttpOnly refresh
    // cookie, then retry the original request.
    if (res.status === 401 && !skipAuth && !url.includes('/auth/refresh') && !url.includes('/auth/login')) {
      const refreshed = await fetch(BASE_PATH + '/api/v1/auth/refresh', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: '{}',
        credentials: 'same-origin',
      }).catch(() => null);
      if (refreshed && refreshed.ok) {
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
    window.scrollTo({ top: 0, behavior: 'smooth' });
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
              <button type="button" onclick="window.location.reload()" style="background:#fec868;color:#1f2912;border:none;border-radius:10px;padding:10px 20px;font-weight:700;font-size:14px;cursor:pointer;">Check Again</button>
            </div>
          </div>
        `;
        document.body.appendChild(overlay);
      }
    } catch {}
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', checkMaintenanceMode);
  } else {
    checkMaintenanceMode();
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
    verifyPlatformBiometric,
    renderSubPage,
    openModal,
    closeModal,
    confirmModal,
    toast,
    checkMaintenanceMode,
  });
})(window);
