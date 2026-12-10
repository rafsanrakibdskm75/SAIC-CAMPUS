import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..');

function collectJsFiles(dir) {
  const results = [];
  if (!fs.existsSync(dir)) return results;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      results.push(...collectJsFiles(full));
    } else if (entry.name.endsWith('.js')) {
      results.push(full);
    }
  }
  return results;
}

const files = [
  ...collectJsFiles(path.join(root, 'src')),
  ...collectJsFiles(path.join(root, 'database')),
  ...collectJsFiles(path.join(root, 'public', 'assets')),
];

for (const file of files) {
  execFileSync(process.execPath, ['--check', file], { stdio: 'inherit' });
}

const requiredPages = [
  'index.html',
  'about.html',
  'department.html',
  'login.html',
  'register.html',
  'register-teacher.html',
  'portal.html',
  'admin.html',
  'board-results.html',
  'security.html',
  'forgot-password.html',
  'reset-password.html',
  'verify-email.html',
  'privacy.html',
  'terms.html',
];

for (const page of requiredPages) {
  const p = path.join(root, 'public', page);
  if (!fs.existsSync(p)) {
    throw new Error(`Missing required public page: public/${page}`);
  }
}

console.log(`[build] Verified ${files.length} JS files and ${requiredPages.length} HTML pages cleanly. Ready for production.`);
