import rateLimit from 'express-rate-limit';
import { cache } from '../services/cache.service.js';
import { fail } from './response.js';

const FORBIDDEN_KEYS = new Set(['__proto__', 'constructor', 'prototype']);

const SCANNER_UA_REGEX =
  /(sqlmap|nikto|acunetix|nessus|masscan|nmap|wpscan|dirbuster|gobuster|ffuf|havij|netsparker|appscan|zgrab)/i;

const PROBE_PATH_REGEX =
  /(\/\.(env|git|htaccess|htpasswd|DS_Store)|wp-login\.php|wp-admin|xmlrpc\.php|phpmyadmin|adminer\.php|\/etc\/passwd|\.\.%2f|\.\.\/|\.\.\\)/i;

const SQLI_QUERY_REGEX =
  /(\bunion\b\s+\bselect\b|\bor\b\s+['"]?\d+['"]?\s*=\s*['"]?\d+['"]?\s*(--|#|\/\*)|\bsleep\s*\(|\bbenchmark\s*\(|\bwaitfor\s+delay\b|\bload_file\s*\(|\binto\s+(out|dump)file\b|;\s*(drop|truncate|alter|delete)\s+table\b)/i;

const XSS_PATTERN_REGEX = /(<\s*script\b|javascript\s*:|on(error|load|click|mouseover)\s*=)/i;

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function sanitizeValue(value, depth = 0) {
  if (depth > 10 || value === null || value === undefined) return value;
  if (typeof value === 'string') {
    return value.replace(/\0/g, '');
  }
  if (Array.isArray(value)) {
    return value.map((item) => sanitizeValue(item, depth + 1));
  }
  if (typeof value === 'object') {
    const clean = Object.create(null);
    for (const [k, v] of Object.entries(value)) {
      if (FORBIDDEN_KEYS.has(k)) continue;
      clean[k] = sanitizeValue(v, depth + 1);
    }
    return clean;
  }
  return value;
}

function inspectForAttackPayload(value, depth = 0) {
  if (depth > 8 || value === null || value === undefined) return null;
  if (typeof value === 'string') {
    if (SQLI_QUERY_REGEX.test(value)) return 'SQLI_PATTERN';
    if (XSS_PATTERN_REGEX.test(value)) return 'XSS_PATTERN';
    return null;
  }
  if (Array.isArray(value)) {
    for (const item of value) {
      const hit = inspectForAttackPayload(item, depth + 1);
      if (hit) return hit;
    }
    return null;
  }
  if (typeof value === 'object') {
    for (const v of Object.values(value)) {
      const hit = inspectForAttackPayload(v, depth + 1);
      if (hit) return hit;
    }
  }
  return null;
}

/**
 * Defense-in-depth WAF middleware:
 * - Blocks known automated exploit/scanner User-Agents (sqlmap, nikto, etc.)
 * - Blocks path traversal and sensitive dotfile/CMS probes
 * - Prevents prototype pollution & strips null bytes
 * - Mitigates HTTP Parameter Pollution (HPP)
 * - Rejects obvious SQLi / XSS attack payloads in query & API body
 */
export function securityShield(req, res, next) {
  const ua = String(req.headers['user-agent'] || '');
  if (SCANNER_UA_REGEX.test(ua)) {
    return fail(res, 403, 'SECURITY_BLOCKED', 'Automated vulnerability scanner traffic is not permitted');
  }

  const rawUrl = req.originalUrl || req.url || '';
  if (PROBE_PATH_REGEX.test(rawUrl)) {
    return fail(res, 403, 'SECURITY_BLOCKED', 'Suspicious path probe blocked');
  }

  // Collapse duplicate query parameters (HTTP Parameter Pollution guard)
  if (req.query && typeof req.query === 'object') {
    for (const [k, v] of Object.entries(req.query)) {
      if (FORBIDDEN_KEYS.has(k)) {
        delete req.query[k];
        continue;
      }
      if (Array.isArray(v)) {
        req.query[k] = v[v.length - 1];
      }
    }
    req.query = sanitizeValue(req.query);
  }

  if (req.body && typeof req.body === 'object') {
    req.body = sanitizeValue(req.body);
  }

  // Inspect query string and JSON body (skip password fields from SQLi/XSS false positives)
  const queryHit = inspectForAttackPayload(req.query);
  if (queryHit) {
    return fail(res, 400, 'MALICIOUS_INPUT', 'Request blocked by security filter');
  }

  if (req.body && typeof req.body === 'object') {
    const bodyCopy = { ...req.body };
    delete bodyCopy.password;
    delete bodyCopy.currentPassword;
    delete bodyCopy.newPassword;
    const bodyHit = inspectForAttackPayload(bodyCopy);
    if (bodyHit) {
      return fail(res, 400, 'MALICIOUS_INPUT', 'Request payload blocked by security filter');
    }
  }

  return next();
}

/**
 * Validates UUID format on route parameters ending in `Id` or named `id`.
 */
export function validateUuidParams(req, res, next) {
  for (const [key, value] of Object.entries(req.params || {})) {
    if (key === 'id' || key.endsWith('Id')) {
      if (typeof value === 'string' && !UUID_REGEX.test(value)) {
        return fail(res, 400, 'INVALID_ID', `Parameter '${key}' must be a valid UUID`);
      }
    }
  }
  return next();
}

// Strict endpoint-specific rate limiters
export const authLoginLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 12,
  standardHeaders: true,
  legacyHeaders: false,
  message: {
    success: false,
    error: { code: 'TOO_MANY_ATTEMPTS', message: 'Too many login attempts. Please wait 15 minutes.' },
  },
});

export const authRecoveryLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  max: 6,
  standardHeaders: true,
  legacyHeaders: false,
  message: {
    success: false,
    error: { code: 'TOO_MANY_ATTEMPTS', message: 'Too many recovery attempts. Please wait 15 minutes.' },
  },
});

export const registerLimiter = rateLimit({
  windowMs: 60 * 60 * 1000,
  max: 10,
  standardHeaders: true,
  legacyHeaders: false,
  message: {
    success: false,
    error: { code: 'TOO_MANY_REGISTRATIONS', message: 'Too many registration requests from this IP.' },
  },
});

// Per-email brute-force lockout (5 consecutive failures -> 15 min lock)
const MAX_FAILED_LOGINS = 5;
const LOCKOUT_MS = 15 * 60 * 1000;

export function checkAccountLockout(email) {
  const key = `lockout:${email}`;
  const state = cache.get(key);
  if (state && state.count >= MAX_FAILED_LOGINS) {
    return true;
  }
  return false;
}

export function recordFailedLogin(email) {
  const key = `lockout:${email}`;
  const prev = cache.get(key) || { count: 0 };
  cache.set(key, { count: prev.count + 1 }, LOCKOUT_MS);
}

export function clearFailedLogins(email) {
  cache.delete(`lockout:${email}`);
}
