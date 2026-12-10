/* SAIC CAMPUS — Shared Production Web Core (Auth, API, Escaping, Theme, Biometric) */
(function (global) {
  'use strict';

  const SESSION_KEYS = ['saic_access_token', 'saic_refresh_token', 'saic_user'];

  function esc(value) {
    return String(value ?? '').replace(/[&<>"']/g, (m) => ({
      '&': '&amp;',
      '<': '&lt;',
      '>': '&gt;',
      '"': '&quot;',
      "'": '&#39;',
    })[m]);
  }

  function getAccessToken() {
    return localStorage.getItem('saic_access_token') || '';
  }

  function getRefreshToken() {
    return localStorage.getItem('saic_refresh_token') || '';
  }

  function getUser() {
    try {
      return JSON.parse(localStorage.getItem('saic_user') || 'null');
    } catch {
      return null;
    }
  }

  function setSession({ accessToken, refreshToken, user }) {
    if (accessToken) localStorage.setItem('saic_access_token', accessToken);
    if (refreshToken) localStorage.setItem('saic_refresh_token', refreshToken);
    if (user) localStorage.setItem('saic_user', JSON.stringify(user));
  }

  // Preserves saic_remembered_email, saic_bio_cred, saic_theme, saic_lang
  function clearSession() {
    for (const key of SESSION_KEYS) {
      localStorage.removeItem(key);
    }
  }

  async function apiFetch(path, options = {}) {
    const {
      redirectOn401 = true,
      skipAuth = false,
      headers = {},
      ...rest
    } = options;

    const url = path.startsWith('/api/') ? path : `/api/v1/${path.replace(/^\/+/, '')}`;
    const isFormData = rest.body instanceof FormData;
    const reqHeaders = {
      ...(isFormData ? {} : { 'Content-Type': 'application/json' }),
      ...(!skipAuth && getAccessToken() ? { Authorization: `Bearer ${getAccessToken()}` } : {}),
      ...headers,
    };

    const res = await fetch(url, { ...rest, headers: reqHeaders });
    const json = await res.json().catch(() => ({}));

    if (res.status === 401 && redirectOn401) {
      clearSession();
      window.location.href = '/login';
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

  global.SaicCore = Object.freeze({
    esc,
    getAccessToken,
    getRefreshToken,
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
  });
})(window);
