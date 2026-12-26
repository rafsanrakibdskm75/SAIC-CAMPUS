# SAIC CAMPUS backend (PHP)

The API and web pages for SAIC CAMPUS, the campus app for Saic Institute of
Management and Technology. Plain PHP 8.1+ and MySQL. No framework, no Composer
packages to install at runtime.

It serves three things from one folder: the REST API the mobile app talks to
(`/api/v1/...`), the public pages (home, login, register), and the admin and
student/teacher portals.

## Run it locally

You need PHP 8.1+ with `pdo_mysql`, `mbstring`, `curl`, `fileinfo` and
`openssl`, plus MySQL or MariaDB.

```bash
cp .env.example .env        # fill in DB_*, JWT_ACCESS_SECRET, STORAGE_SIGNING_SECRET, BACKUP_ENCRYPTION_KEY, SEED_ADMIN_PASSWORD
php database/setup.php      # creates the database and tables
php database/seed.php       # institution, programs, roles, Super Admin
php -S 0.0.0.0:3001 router.php
```

Then open http://localhost:3001 and check http://localhost:3001/api/v1/health.

Generate each secret on its own:

```bash
php -r "echo bin2hex(random_bytes(32)), PHP_EOL;"
```

`JWT_ACCESS_SECRET`, `STORAGE_SIGNING_SECRET`, and `BACKUP_ENCRYPTION_KEY`
are not optional. If one is missing, short, or still a placeholder, the
dependent feature stops with an error instead of falling back to a known
value. That is deliberate. A site that boots with a guessable secret looks
fine right up until someone forges an admin token. Keep
`BACKUP_ENCRYPTION_KEY` separate from `JWT_ACCESS_SECRET` so rotating the
token secret does not make existing backups unreadable.

## Tests

```bash
php tests/run.php                              # unit tests, no database
BASE_URL=http://127.0.0.1:3001 php tests/smoke.php
BASE_URL=http://127.0.0.1:3001 php tests/integration_rbac_push.php
BASE_URL=http://127.0.0.1:3001 php tests/integration_auth_security.php
composer lint                                  # php -l on every file
composer check:secrets                         # tracked-file secret scan
COVERAGE=1 COVERAGE_MIN=15 php tests/run.php   # line-coverage gate (needs Xdebug)
```

Static analysis runs at PHPStan level 6 (`phpstan.neon`). CI runs the same
checks on PHP 8.1, 8.3 and 8.4 with a real MySQL, seeds the database, boots
the server, runs the smoke/integration/RBAC/auth-security suites, and logs
in as the seeded admin. A separate CI job runs Semgrep (PHP/JS/secrets,
severity ERROR), and the Flutter job checks changed-file formatting, runs
`analyze`/`test`, and builds a release APK with an ephemeral CI signing key.
Dependabot keeps GitHub Actions, pub and Gradle dependencies current.

## Shared hosting, no SSH

1. Upload this folder to the document root.
2. Create the MySQL database in the hosting panel.
3. Put the settings in `.env` (or `config.php`), including a random
   `INSTALL_SECRET` of 32+ characters and `SEED_ADMIN_PASSWORD`.
4. Open `install.php`, enter the install secret, run it.
5. **Delete `install.php` from the server.** Right away, not later. It can
   re-run the schema and seed, so leaving it up is leaving a door open.
6. Set `APP_ENV=production` so session cookies get the `Secure` flag and HSTS
   is sent. (`NODE_ENV` is still accepted as a legacy alias.)
7. Never upload `Archive.zip`, `tests/`, `database/decrypt-backup.php`,
   backups, or `.env.example` to production. Run `decrypt-backup.php`
   offline only. On Nginx, mirror the rules in `docs/nginx.example.conf`.
8. Add the daily cleanup cron so expired sessions, reset codes, old login
   attempts and old audit rows do not grow forever:
   `15 3 * * * /usr/bin/php /path/to/backend-php/scripts/cleanup.php`
   (use `--dry-run` first to see what would be removed).
9. Behind a reverse proxy, list it in `TRUSTED_PROXIES` (or set
   `TRUST_PROXY_PRIVATE=true` only when the proxy is on the same host/private
   network and strips client-supplied `X-Forwarded-For`). Private peers are
   not trusted implicitly, otherwise a LAN client could spoof its IP.
10. Rate limits are configurable in `.env` (`API_RATE_LIMIT_PER_MINUTE`,
    `AUTH_LOGIN_IP_LIMIT`, `AUTH_LOGIN_ACCOUNT_LIMIT`, `AUTH_REGISTER_IP_LIMIT`,
    `AUTH_RECOVERY_IP_LIMIT`) so a campus behind one NAT IP can sign in
    without throttling each other.

## How auth works

The mobile app uses Bearer tokens: a short-lived JWT access token plus an
opaque refresh token that rotates on every use. Reusing an old refresh token
revokes the whole session family.

The web pages use the same tokens, but in `HttpOnly` cookies, so page scripts
cannot read them. Mutating requests made with the cookie also need the
`X-CSRF-Token` header to match the `saic_csrf` cookie. `public/assets/saic-core.js`
handles that, and quietly refreshes the session once when the access cookie
has expired.

## Things worth knowing before you change code

- **SMTP password.** Saved from the admin panel, it is encrypted before it
  goes into `platform_settings`, and the settings endpoint only returns an
  allowlisted set of keys. Keep it that way. If `SMTP_DRIVER=disabled`,
  verification and password-reset mail simply does not send.
- **Sample accounts.** `database/seedupdate.php` only creates the sample
  admin/teacher/student accounts when `SEED_SAMPLE_ACCOUNTS=true`. Their
  passwords are never hardcoded. If those accounts exist on a live site from
  an older seed, change their passwords or delete them.
- **Forwarded headers.** `X-Forwarded-For` and friends are only trusted when
  the direct peer is listed in `TRUSTED_PROXIES`, or when
  `TRUST_PROXY_PRIVATE=true` is explicitly set for a local/private proxy.
  Loopback/private peers are not trusted implicitly, otherwise a LAN client
  could spoof its IP past the rate limits.
- **Uploads.** The stored file extension comes from the validated MIME type,
  and the file contents are checked against that type before saving.
- **Student lookup.** The public lookup endpoint returns masked phone numbers
  only. The full number stays server-side until the student claims the record.

## Blueprint modules (Teacher / Admin / Super Admin)

The implementation blueprint asked for more than the first backend had.
Those pieces now live in `src/Routes/BlueprintRoutes.php`, on top of the
tables that already existed. Branches are campuses, batches and sections
are classes, and the old attendance, exam, notice and audit tables are
reused instead of duplicated.

What was added:

- **Teacher** (`/api/v1/teacher/...`): dashboard counts, assigned classes
  and students, routines, attendance submit and history, correction
  requests, exams, marks with written/MCQ/practical/attendance parts
  (the total and grade are worked out on the server), marks submit,
  assignments, profile, and leave requests.
- **Admin**: fees (categories, structures, invoices, partial payments,
  receipts, refunds, due and collection reports), library (books, issue,
  return with late fine, lost books), transport (vehicles, drivers,
  routes, pickup points, student assignment, maintenance), leave and
  attendance-correction approval, result approve and publish, rooms,
  holidays, student update and promotion with enrollment history, and
  reports by type.
- **Super Admin** (`/api/v1/superadmin/...`): dashboard, campuses with
  pending/active/suspended status, global users (create, activate,
  deactivate, lock, force logout), roles and permissions, security logs,
  audit logs, system health, and a database backup that asks for your
  password again before it runs. Backups land in `storage/backups/`,
  which the web server already refuses to serve.

New permissions: `FEE_MANAGE`, `LIBRARY_MANAGE`, `TRANSPORT_MANAGE`,
`LEAVE_MANAGE`, `REPORT_READ`, `CAMPUS_MANAGE`, `ROLE_MANAGE`,
`BACKUP_MANAGE`. New roles: `ACCOUNTANT`, `LIBRARIAN`, `STAFF`. An
accountant can be given fee access without result publishing, exactly
as the blueprint wanted.

Updating a live install: run `database/migration-blueprint.sql` once
(it only creates tables that are missing), then re-run
`database/seed.php` so the new roles and permissions exist. Fresh
installs get everything from `database/schema.sql` as usual.

Not built, on purpose: the blueprint's Laravel stack (this backend stays
zero-dependency PHP), FCM sending (device tokens are stored; sending
needs Firebase credentials), PDF/Excel export, seat plans, and the
optional subscription/billing module.

## Security hardening (top-web-vulnerabilities audit, 2026-12-17)

- CSP: inline scripts run only with a per-request nonce (`script-src 'self' 'nonce-...'`); inline event-handler attributes still allowed (`script-src-attr 'unsafe-inline'`) because admin/portal templates use them — removing that needs a template refactor.
- Rate-limit and lockout counters update atomically under a file lock (`Cache::mutate`), so parallel requests cannot slip past limits.
- New passwords need 10+ characters with a letter and a number; a small common-password list is rejected. Existing passwords keep working.
- Public `/api/v1/health` returns only status, time and maintenance state — no database/SMTP/storage detail.
- Web fingerprint token lives in an HttpOnly cookie (`saic_bio_token`, path `/api/v1/auth`), never localStorage. Mobile still receives the token in the enroll response for secure storage.
- Every login attempt (success and failure) is written to `login_attempts` for the Super Admin security log; unknown-email logins spend the same bcrypt time as wrong-password ones.

## Maintenance screen

Admin or Super Admin: Special Settings > Maintenance Control. Set the
title, message, "back by" time and animation (orbit, pulse, wave or
none), and upload an image, GIF or short video (PNG/JPG/WebP/GIF/MP4/
WebM, max 10 MB). The file is saved under `public/assets/maintenance/`
and shown on the website maintenance page; the mobile app reads the
same fields from `GET /api/v1/settings/public`
(`maintenanceTitle`, `maintenanceEta`, `maintenanceAnimation`,
`maintenanceMedia`, `maintenanceMediaType`). The web page re-checks
every 30 seconds and reloads itself when maintenance ends.
