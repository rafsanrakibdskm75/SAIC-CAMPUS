(function initSaicPasswordStrength() {
  const LEVELS = [
    { label: 'Too Weak', color: '#dc2626', pct: 20, hint: 'Use at least 8 characters with letters and numbers.' },
    { label: 'Weak', color: '#ea580c', pct: 40, hint: 'Add uppercase letters and numbers to strengthen it.' },
    { label: 'Medium', color: '#d97706', pct: 60, hint: 'Add uppercase letters and a special symbol (!@#$).' },
    { label: 'Strong', color: '#5e7337', pct: 80, hint: 'Great password. Make it 12+ chars with a symbol for Ultra Strong.' },
    { label: 'Ultra Strong', color: '#15803d', pct: 100, hint: 'Excellent password strength.' },
  ];

  function scorePassword(pw) {
    if (!pw) return -1;
    const len = pw.length;
    const hasLower = /[a-z]/.test(pw);
    const hasUpper = /[A-Z]/.test(pw);
    const hasDigit = /\d/.test(pw);
    const hasSymbol = /[^A-Za-z0-9]/.test(pw);
    const kinds = [hasLower, hasUpper, hasDigit, hasSymbol].filter(Boolean).length;

    if (len < 6 || (len < 8 && kinds <= 1)) return 0; // Too Weak
    if (len < 8 || kinds <= 1) return 1; // Weak
    if (len >= 12 && hasLower && hasUpper && hasDigit && hasSymbol) return 4; // Ultra Strong
    if ((len >= 10 && kinds >= 3) || (len >= 8 && kinds === 4)) return 3; // Strong
    return 2; // Medium
  }

  function attachMeter(input) {
    if (!input || input.dataset.saicMeterAttached) return;
    input.dataset.saicMeterAttached = '1';

    const wrap = document.createElement('div');
    wrap.style.marginTop = '7px';
    wrap.style.display = 'none';
    wrap.innerHTML = `
      <div style="display:flex;gap:4px;margin-bottom:5px;">
        <span class="pw-seg" style="flex:1;height:5px;border-radius:99px;background:#e2e8f0;transition:background .18s ease;"></span>
        <span class="pw-seg" style="flex:1;height:5px;border-radius:99px;background:#e2e8f0;transition:background .18s ease;"></span>
        <span class="pw-seg" style="flex:1;height:5px;border-radius:99px;background:#e2e8f0;transition:background .18s ease;"></span>
        <span class="pw-seg" style="flex:1;height:5px;border-radius:99px;background:#e2e8f0;transition:background .18s ease;"></span>
        <span class="pw-seg" style="flex:1;height:5px;border-radius:99px;background:#e2e8f0;transition:background .18s ease;"></span>
      </div>
      <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;font-size:11.5px;">
        <strong class="pw-lbl"></strong>
        <span class="pw-hint" style="color:var(--saic-muted);text-align:right;"></span>
      </div>`;

    input.insertAdjacentElement('afterend', wrap);
    const segs = wrap.querySelectorAll('.pw-seg');
    const lbl = wrap.querySelector('.pw-lbl');
    const hint = wrap.querySelector('.pw-hint');

    const update = () => {
      const idx = scorePassword(input.value);
      if (idx < 0) {
        wrap.style.display = 'none';
        return;
      }
      wrap.style.display = 'block';
      const info = LEVELS[idx];
      segs.forEach((s, i) => {
        s.style.background = i <= idx ? info.color : '#e2e8f0';
      });
      lbl.textContent = info.label;
      lbl.style.color = info.color;
      hint.textContent = info.hint;
    };

    input.addEventListener('input', update);
  }

  function scan() {
    document
      .querySelectorAll('input[type="password"][name="password"], input[type="password"][name="newPassword"], input[type="password"]#newPassword, input[type="password"]#password')
      .forEach(attachMeter);
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', scan);
  } else {
    scan();
  }
})();
