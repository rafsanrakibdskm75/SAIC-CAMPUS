# SAIC CAMPUS — Production Backend Security & Cleanup Checklist

এই ডকুমেন্টে প্রোডাকশন সার্ভারে (`backend-php/`) কোন ফাইলগুলো **ডিলিট করা উচিত**, কোন API এন্ডপয়েন্টগুলো **অপ্রয়োজনীয়/ঝুঁকিপূর্ণ**, এবং `.htaccess` কীভাবে হার্ডেন করবেন তার সম্পূর্ণ তালিকা সাজিয়ে দেওয়া হলো।

> **নোট:** লাইভ সার্ভার চালানোর জন্য আবশ্যক ফাইলগুলো (`index.php`, `.htaccess`, `src/`, `public/`, `storage/`, `.env`/`config.php`, `database/schema.sql`, `database/migration-*.sql`) এই ডিলিট তালিকায় রাখা **হয়নি**।

---

## ১. প্রোডাকশন সার্ভার থেকে ডিলিটযোগ্য ফাইলসমূহ

### ক) মারাত্মক ঝুঁকিপূর্ণ (Critical — অবশ্যই ডিলিট করুন)

| # | ফাইল পাথ | কেন ঝুঁকিপূর্ণ / ডিলিট করবেন |
|---|---|---|
| 1 | `backend-php/Archive.zip` | `.htaccess` এটি ব্লক করে না। সার্ভারে থাকলে যে কেউ সরাসরি ডাউনলোড করে পুরো সোর্স কোড (এবং ভেতরে `.env` থাকলে সিক্রেট/পাসওয়ার্ড) পেয়ে যাবে। |
| 2 | `backend-php/install.php` | `.htaccess`-এ সরাসরি ওয়েব অ্যাক্সেস অ্যালাউ করা আছে। ইনস্টলেশন শেষ হলে অবশ্যই ডিলিট করতে হবে। |
| 3 | `backend-php/database/decrypt-backup.php` | এনক্রিপ্টেড ব্যাকআপ ডিক্রিপ্ট করার স্ক্রিপ্ট। ব্যাকআপ ও ডিক্রিপ্টর একই সার্ভারে থাকলে এনক্রিপশনের নিরাপত্তা নষ্ট হয়। এটি শুধু নিজের পিসিতে অফলাইনে রাখুন। |
| 4 | `backend-php/database/seed.php` | ডেমো/সিড ডাটা স্ক্রিপ্ট। প্রোডাকশনে কোনো প্রয়োজন নেই। |
| 5 | `backend-php/database/seedupdate.php` | ডেমো/আপডেট সিড স্ক্রিপ্ট। প্রোডাকশনে কোনো প্রয়োজন নেই। |
| 6 | `backend-php/database/rollback-board-results.sql` | এতে `DROP TABLE IF EXISTS board_result_records;` রয়েছে। প্রোডাকশন সার্ভারে কোনো `DROP` স্ক্রিপ্ট রাখা উচিত নয়। |

---

### খ) অপ্রয়োজনীয় Dev / CLI / Info-Leak ফাইল (ডিলিট করুন)

| # | ফাইল / ফোল্ডার পাথ | কেন ডিলিট করবেন |
|---|---|---|
| 7 | `backend-php/tests/` | সম্পূর্ণ ফোল্ডার (`run.php`, `smoke.php`, `integration_rbac_push.php`, `integration_auth_security.php`) — শুধুমাত্র ডেভেলপমেন্ট ও CI টেস্টিং-এর জন্য। |
| 8 | `backend-php/README.md` | `.htaccess`-এ ব্লক করা নেই; আর্কিটেকচার, এন্ডপয়েন্ট ও এনভায়রনমেন্ট ভেরিয়েবলের তথ্য প্রকাশ করে। |
| 9 | `backend-php/phpstan.neon` | `.htaccess`-এ ব্লক করা নেই; ডেভেলপমেন্ট স্ট্যাটিক অ্যানালাইসিস কনফিগ। |
| 10 | `backend-php/router.php` | শুধুমাত্র লোকাল `php -S` ডেভ সার্ভারের জন্য; LiteSpeed/Apache-তে লাগে না। |
| 11 | `backend-php/composer.json` | রানটাইমে কোনো Composer dependency ব্যবহৃত হয় না। |
| 12 | `backend-php/.env.example` | সব এনভায়রনমেন্ট ভেরিয়েবল ও সিক্রেট কী-এর নাম প্রকাশ করে। |
| 13 | `backend-php/database/setup.php` | Admin প্যানেলে **Database & SQL Auto-Sync** থাকায় প্রোডাকশন ওয়েব সার্ভারে এই CLI স্ক্রিপ্টের দরকার নেই। |
| 14 | `backend-php/database/migrate-board-results.php` | CLI মাইগ্রেশন রানার; প্রোডাকশন ওয়েব সার্ভারে দরকার নেই। |
| 15 | `backend-php/.DS_Store` | macOS জাঙ্ক মেটাডাটা ফাইল। |
| 16 | `backend-php/src/.DS_Store` | macOS জাঙ্ক মেটাডাটা ফাইল। |
| 17 | `backend-php/scripts/process-push-queue.php` | সার্ভারে FCM Cron Job সেটআপ **না** থাকলে ডিলিট করুন। রাখলে অবশ্যই `.htaccess`-এ `scripts/` ডিরেক্টরি ব্লক করুন। |

---

## ২. যে API এন্ডপয়েন্টগুলো প্রোডাকশনে অপ্রয়োজনীয় / ঝুঁকিপূর্ণ

| # | Method & Endpoint | ফাইল লোকেশন | ঝুঁকি ও করণীয় |
|---|---|---|---|
| 1 | `GET /api/v1/docs` | `backend-php/src/Routes/MessagesRoutes.php` | মোবাইল অ্যাপ বা ওয়েব পোর্টাল কোথাও ব্যবহৃত হয় না। যেকোনো সাধারণ লগইন করা Student এটি কল করে সব Admin/Super Admin API-এর ম্যাপ পেয়ে যায়। **প্রোডাকশনে বন্ধ করুন অথবা শুধুমাত্র `SUPER_ADMIN`-এ সীমাবদ্ধ করুন।** |
| 2 | `GET /api` ও `GET /api/v1` | `backend-php/index.php` | পাবলিকলি সার্ভার স্ট্যাক (`PHP + MySQL`) ও `/api/v1/docs` লিংক প্রকাশ করে। অ্যাপ/ওয়েবে লাগে না — **রিমুভ বা ডিজেবল করুন।** |
| 3 | `GET /health` ও `GET /health/dns` | `backend-php/src/Routes/HealthRoutes.php` | অ্যাপ `/api/v1/health` ও `/api/v1/health/dns` ব্যবহার করে, তাই রুট লেভেলের ডুপ্লিকেট এলিয়াসগুলোর প্রয়োজন নেই। |
| 4 | `POST /api/v1/board-results/refresh` | `backend-php/src/Routes/BoardResultsRoutes.php` | মোবাইল অ্যাপ `GET /api/v1/board-results/lookup?refresh=1` ব্যবহার করে। চাইলে ডুপ্লিকেট `POST /refresh` রুটটি বাদ দিতে পারেন। |

---

## ৩. `.htaccess` অতিরিক্ত হার্ডেনিং সাজেশন

বর্তমান `backend-php/.htaccess`-এ `scripts/` ফোল্ডার এবং `.zip`, `.md`, `.neon`, `.sql`, `.bak` ফাইলগুলো ব্লক করা নেই। প্রতিরক্ষার বাড়তি স্তর হিসেবে নিচের রুলগুলো যোগ করা ভালো:

```apache
# Block internal folders including scripts/
RewriteRule ^(src|database|storage|tests|scripts)/ - [F,L,NC]

# Block sensitive / dev / archive file extensions in root
RewriteRule \.(zip|tar|gz|sql|bak|md|neon|log|lock)$ - [F,L,NC]

# Remove install.php rule once setup is complete
```

---

## ৩.১ নতুন হার্ডেনিং সেটিংস (Phase 2)

- **Cleanup cron (আবশ্যক):** প্রতিদিন একবার চালান যাতে expired session/token, পুরোনো login attempt ও audit log জমে না থাকে:
  `15 3 * * * /usr/bin/php /path/to/backend-php/scripts/cleanup.php`
  প্রথমে `--dry-run` দিয়ে দেখে নিন। `--audit-days=365`, `--login-days=90` দিয়ে retention বদলানো যায়।
- **Reverse proxy trust:** `TRUSTED_PROXIES` খালি থাকলে loopback/private peer-কে আর বিশ্বাস করা হয় না (LAN client যেন `X-Forwarded-For` spoof করতে না পারে)। লোকাল proxy থাকলে `TRUST_PROXY_PRIVATE=true` দিন, অথবা proxy-র IP `TRUSTED_PROXIES`-এ লিখুন।
- **Shared NAT rate limit:** ক্যাম্পাসের সবাই এক IP হলে ডিফল্ট (`API_RATE_LIMIT_PER_MINUTE=600`, `AUTH_LOGIN_IP_LIMIT=60`, `AUTH_LOGIN_ACCOUNT_LIMIT=12`) ব্যবহার করুন; দরকার হলে `.env`-এ বাড়ান/কমান।
- **Password hashing:** নতুন hash bcrypt cost 12 (`BCRYPT_COST`), পুরোনো cost-10 hash পরের সফল লগইনে নিজে থেকেই upgrade হয়।
- **WAF payload regex:** ডিফল্টে বন্ধ (`WAF_PAYLOAD_FILTER=false`) কারণ prepared statement + output escaping আসল প্রতিরক্ষা; regex বৈধ লেখা ("sleep(8)", "or 1=1") আটকে দেয়। দরকার হলে চালু করুন।
- **`Archive.zip`:** রিপো থেকে সরানো হয়েছে; সার্ভারে যেন কখনো আপলোড না হয়।

## ৪. ডিপ্লয়মেন্টের পর দ্রুত ভেরিফিকেশন চেকলিস্ট

- [ ] `https://server.mytsbd.top/Archive.zip` → `404` বা `403` আসছে কি না চেক করুন
- [ ] `https://server.mytsbd.top/install.php` → `404` আসছে কি না চেক করুন
- [ ] `https://server.mytsbd.top/README.md` → `404` বা `403` আসছে কি না চেক করুন
- [ ] `https://server.mytsbd.top/scripts/process-push-queue.php` → `404` বা `403` আসছে কি না চেক করুন
- [ ] `https://server.mytsbd.top/api/v1/health` → `200 OK` আসছে কি না চেক করুন
- [ ] `https://server.mytsbd.top/admin` → **Database & SQL** ট্যাবে সব টেবিল `PRESENT` দেখাচ্ছে কি না চেক করুন
