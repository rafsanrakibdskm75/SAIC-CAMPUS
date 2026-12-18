(() => {
  const labels = {
    home: ['Home', 'হোম'], about: ['About', 'পরিচিতি'],
    programs: ['Departments', 'বিভাগসমূহ'], results: ['Board Results', 'বোর্ড ফলাফল'],
    platform: ['Digital Campus', 'ডিজিটাল ক্যাম্পাস'], contact: ['Contact', 'যোগাযোগ'],
    student: ['Student Registration', 'শিক্ষার্থী নিবন্ধন'], teacher: ['Teacher Registration', 'শিক্ষক নিবন্ধন'],
    portal: ['Web Portal', 'ওয়েব পোর্টাল'], signin: ['Sign In', 'সাইন ইন'],
    learn: ['Learn by doing.', 'কাজের মাধ্যমে শিখুন।'],
    lead: ['Lead by making.', 'সৃষ্টির মাধ্যমে নেতৃত্ব দিন।'],
    roll: ['BTEB Roll Number (6–10 digits)', 'BTEB রোল নম্বর (৬–১০ সংখ্যা)'],
    exam: ['Exam / Curriculum', 'পরীক্ষা / পাঠ্যক্রম'], reg: ['Regulation', 'প্রবিধান'],
    lookup: ['Get Board Result', 'বোর্ড ফলাফল দেখুন'],
    more: ['More', 'আরও'], menu: ['Menu', 'মেনু'], privacy: ['Privacy', 'গোপনীয়তা'],
    terms: ['Terms', 'শর্তাবলি'], security: ['Security Center', 'নিরাপত্তা কেন্দ্র']
  };
  const headings = {
    'Find your engineering & management path.': 'আপনার প্রকৌশল ও ব্যবস্থাপনার পথ বেছে নিন।',
    'Web + Mobile App — Built for Everyone.': 'সবার জন্য ওয়েব ও মোবাইল অ্যাপ',
    'Modern Labs & Practical Campus Life': 'আধুনিক ল্যাব ও ব্যবহারিক ক্যাম্পাস জীবন',
    'Ready to access SAIC CAMPUS?': 'SAIC CAMPUS ব্যবহার করতে প্রস্তুত?',
    'Explore our academic departments': 'আমাদের একাডেমিক বিভাগসমূহ দেখুন',
    'Visit Mirpur-14 Campus': 'মিরপুর-১৪ ক্যাম্পাসে আসুন',
    'How to get started at SAIC CAMPUS': 'SAIC CAMPUS ব্যবহার শুরু করবেন যেভাবে',
    'Everything students and teachers need in one place.': 'শিক্ষার্থী ও শিক্ষকদের প্রয়োজনীয় সবকিছু এক জায়গায়',
    'Live Diploma Board Results & Official BTEB Portal': 'লাইভ ডিপ্লোমা বোর্ড ফলাফল ও অফিসিয়াল BTEB পোর্টাল',
    'Instant BTEB Result Lookup': 'তাৎক্ষণিক BTEB ফলাফল অনুসন্ধান',
    'Program Summary': 'প্রোগ্রামের সারসংক্ষেপ',
    '8-Semester Curriculum Highlights': '৮ সেমিস্টারের পাঠ্যক্রম',
    'Dedicated Labs & Workshops': 'ল্যাব ও ওয়ার্কশপ',
    'Quick Facts': 'সংক্ষিপ্ত তথ্য',
    'Data Protection & Student Privacy': 'তথ্য সুরক্ষা ও শিক্ষার্থীর গোপনীয়তা',
    'Acceptable Use & Platform Security Terms': 'গ্রহণযোগ্য ব্যবহার ও প্ল্যাটফর্মের শর্তাবলি'
  };
  const originals = new Map();
  document.querySelectorAll('main h1, main h2, main h3').forEach(el => {
    const text = el.textContent.trim();
    if (!el.children.length && headings[text]) originals.set(el, text);
  });
  const get = key => { try { return localStorage.getItem(key); } catch { return null; } };
  const put = (key, value) => { try { localStorage.setItem(key, value); } catch {} };
  let language = get('saic_lang') === 'bn' ? 'bn' : 'en';
  window.publicLabel = key => labels[key][language === 'bn' ? 1 : 0];
  const languageButton = document.getElementById('public-language');
  function setLanguage() {
    document.documentElement.lang = language;
    document.querySelectorAll('[data-public-i18n]').forEach(el => {
      const pair = labels[el.dataset.publicI18n];
      if (pair) { el.textContent = pair[language === 'bn' ? 1 : 0]; el.lang = language; }
    });
    originals.forEach((original, el) => {
      el.textContent = language === 'bn' ? headings[original] : original;
      el.lang = language;
    });
    languageButton.textContent = language === 'bn' ? 'EN' : 'বাংলা';
    languageButton.setAttribute('aria-label', language === 'bn' ? 'Switch to English' : 'Switch to Bangla');
  }
  languageButton.addEventListener('click', () => {
    language = language === 'bn' ? 'en' : 'bn';
    put('saic_lang', language);
    setLanguage();
  });
  setLanguage();
  const themeButton = document.getElementById('public-theme');
  function setTheme(dark) {
    document.body.classList.toggle('dark', dark);
    themeButton.setAttribute('aria-pressed', String(dark));
    themeButton.setAttribute('aria-label', dark ? 'Use light theme' : 'Use dark theme');
  }
  setTheme(get('saic_theme') === 'dark');
  themeButton.addEventListener('click', () => {
    const dark = !document.body.classList.contains('dark');
    setTheme(dark);
    put('saic_theme', dark ? 'dark' : 'light');
  });
  const menus = [...document.querySelectorAll('.public-more, .public-menu')];
  menus.forEach(menu => {
    menu.addEventListener('toggle', () => {
      if (menu.open) menus.forEach(other => { if (other !== menu) other.open = false; });
    });
    menu.addEventListener('keydown', event => {
      if (event.key === 'Escape' && menu.open) {
        menu.open = false;
        menu.querySelector('summary').focus();
      }
    });
    menu.addEventListener('click', event => {
      if (event.target.closest('a')) menu.open = false;
    });
  });
  document.addEventListener('click', event => {
    menus.forEach(menu => { if (!menu.contains(event.target)) menu.open = false; });
  });
  const path = location.pathname.replace(/\.html$/, '');
  document.querySelectorAll('.public-primary-nav a').forEach(link => {
    const href = link.getAttribute('href');
    if ((href === '/' && (path === '/' || path === '/index')) ||
        (href === '/about' && path === '/about') ||
        (href === '/board-results' && path === '/board-results') ||
        (href === '/#programs' && path.startsWith('/departments/'))) {
      link.setAttribute('aria-current', 'page');
    }
  });
  document.getElementById('year').textContent = new Date().getFullYear();
})();
