#!/usr/bin/env node
/**
 * Offline Admin License Generator for App Download APK (app_download_apk)
 * Zero external dependencies — uses Node.js built-in crypto module.
 *
 * Usage (CLI):
 *   node admin_keygen/generate_license.mjs --email user@gmail.com --hwid XXXX-XXXX-XXXX-XXXX --days 30
 *   node admin_keygen/generate_license.mjs --email user@gmail.com --hwid XXXX-XXXX-XXXX-XXXX --exp 2027-12-31
 *   node admin_keygen/generate_license.mjs --verify "<token>"
 *
 * Usage (Interactive):
 *   node admin_keygen/generate_license.mjs
 */

import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import readline from 'node:readline/promises';
import { fileURLToPath } from 'node:url';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

export const PRODUCT_ID = 'app_download_apk';
export const PRODUCT_NAME = 'App Download APK';
export const PRIVATE_KEY_PATH = path.join(__dirname, 'keys', 'private.pem');
export const PUBLIC_KEY_PATH = path.join(__dirname, 'keys', 'public.pem');

export function normalizeMachineCode(value) {
  const raw = String(value || '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  if (raw.length !== 16) return '';
  return `${raw.slice(0, 4)}-${raw.slice(4, 8)}-${raw.slice(8, 12)}-${raw.slice(12, 16)}`;
}

export function normalizeEmail(value) {
  const clean = String(value || '').trim().toLowerCase();
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(clean)) return '';
  return clean;
}

export function extractLicenseToken(rawText) {
  const text = String(rawText || '').trim();
  if (!text) return '';
  const regex = /([A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{100,})/;
  const direct = text.match(regex);
  if (direct) return direct[1];
  const compact = text.replace(/\s+/g, '').match(regex);
  if (compact) return compact[1];
  return text;
}

export function generateLicense({ email, hwid, days, expUnix, privateKeyPath = PRIVATE_KEY_PATH }) {
  const cleanEmail = normalizeEmail(email);
  if (!cleanEmail) {
    throw new Error('Invalid email address (example: user@gmail.com).');
  }

  const cleanHwid = normalizeMachineCode(hwid);
  if (!cleanHwid) {
    throw new Error('Invalid Machine Code (must be 16 alphanumeric chars, e.g. XXXX-XXXX-XXXX-XXXX).');
  }

  const nowUnix = Math.floor(Date.now() / 1000);
  let targetExp = Number(expUnix);
  if (!Number.isFinite(targetExp) || targetExp <= 0) {
    const numDays = Number(days);
    if (!Number.isFinite(numDays) || numDays <= 0) {
      throw new Error('Days must be a positive number (e.g. 30, 365, 36500).');
    }
    targetExp = nowUnix + Math.round(numDays * 86400);
  }
  if (targetExp <= nowUnix) {
    throw new Error('Expiry date must be in the future.');
  }

  if (!fs.existsSync(privateKeyPath)) {
    throw new Error(`Private key not found at ${privateKeyPath}`);
  }
  const privateKeyPem = fs.readFileSync(privateKeyPath, 'utf8');

  const payload = {
    tool: PRODUCT_ID,
    email: cleanEmail,
    hwid: cleanHwid,
    iat: nowUnix,
    exp: Math.floor(targetExp),
  };

  // Matches lib/services/license_service.dart:
  // payloadBytes = base64UrlDecode(parts[0])
  // verifyRsaSha256Signature(payloadBytes, sigBytes) -> RSASSA-PKCS1-v1_5 SHA-256
  const payloadBytes = Buffer.from(JSON.stringify(payload), 'utf8');
  const signatureBytes = crypto.sign('RSA-SHA256', payloadBytes, privateKeyPem);

  const token = `${payloadBytes.toString('base64url')}.${signatureBytes.toString('base64url')}`;
  const expiresAtIso = new Date(payload.exp * 1000).toISOString();
  const expiresDateOnly = expiresAtIso.slice(0, 10);

  const message = [
    `=== ${PRODUCT_NAME} License ===`,
    `Gmail: ${cleanEmail}`,
    `Machine Code: ${cleanHwid}`,
    `Expires: ${expiresDateOnly}`,
    `License Code:`,
    token,
  ].join('\n');

  return {
    token,
    payload,
    expiresAtIso,
    message,
  };
}

export function verifyLicense(rawToken, { publicKeyPath = PUBLIC_KEY_PATH } = {}) {
  const token = extractLicenseToken(rawToken);
  const parts = token.split('.');
  if (parts.length !== 2) {
    return { ok: false, error: 'Invalid token format (expected payload.signature).' };
  }
  const payloadBytes = Buffer.from(parts[0], 'base64url');
  const sigBytes = Buffer.from(parts[1], 'base64url');

  const publicKeyPem = fs.readFileSync(publicKeyPath, 'utf8');
  const validSig = crypto.verify('RSA-SHA256', payloadBytes, publicKeyPem, sigBytes);
  if (!validSig) {
    return { ok: false, error: 'RSA-2048 signature verification failed.' };
  }

  let payload;
  try {
    payload = JSON.parse(payloadBytes.toString('utf8'));
  } catch {
    return { ok: false, error: 'Payload is not valid JSON.' };
  }

  const nowUnix = Math.floor(Date.now() / 1000);
  const expired = typeof payload.exp !== 'number' || nowUnix >= payload.exp;

  return {
    ok: !expired && payload.tool === PRODUCT_ID,
    signatureValid: true,
    expired,
    payload,
    expiresAtIso: typeof payload.exp === 'number' ? new Date(payload.exp * 1000).toISOString() : null,
  };
}

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--email' || arg === '-e') out.email = argv[++i];
    else if (arg === '--hwid' || arg === '-m') out.hwid = argv[++i];
    else if (arg === '--days' || arg === '-d') out.days = argv[++i];
    else if (arg === '--exp') out.exp = argv[++i];
    else if (arg === '--verify' || arg === '-v') out.verify = argv[++i];
    else if (arg === '--help' || arg === '-h') out.help = true;
  }
  return out;
}

async function runCli() {
  const args = parseArgs(process.argv.slice(2));

  if (args.help) {
    console.log(`
App Download APK - Offline Admin License Generator

Examples:
  node admin_keygen/generate_license.mjs --email user@gmail.com --hwid XXXX-XXXX-XXXX-XXXX --days 30
  node admin_keygen/generate_license.mjs --email user@gmail.com --hwid XXXX-XXXX-XXXX-XXXX --exp 2028-01-01
  node admin_keygen/generate_license.mjs --verify "<license_token>"
  node admin_keygen/generate_license.mjs   (interactive mode)
`);
    return;
  }

  if (args.verify) {
    const res = verifyLicense(args.verify);
    console.log(JSON.stringify(res, null, 2));
    process.exitCode = res.ok ? 0 : 1;
    return;
  }

  let { email, hwid, days, exp } = args;

  if (!email || !hwid || (!days && !exp)) {
    const rl = readline.createInterface({ input: process.stdin, output: process.stdout });
    try {
      console.log('=== App Download APK - Offline Admin License Generator ===\n');
      if (!email) email = await rl.question('User Gmail (e.g. user@gmail.com): ');
      if (!hwid) hwid = await rl.question('Machine Code (e.g. XXXX-XXXX-XXXX-XXXX): ');
      if (!days && !exp) {
        const d = await rl.question('Duration in days (default 30, or 36500 for lifetime): ');
        days = d.trim() || '30';
      }
    } finally {
      rl.close();
    }
  }

  let expUnix;
  if (exp) {
    const parsed = Date.parse(exp.includes('T') ? exp : `${exp}T23:59:59Z`);
    if (Number.isNaN(parsed)) {
      throw new Error(`Invalid --exp date format: ${exp}. Use YYYY-MM-DD.`);
    }
    expUnix = Math.floor(parsed / 1000);
  }

  const result = generateLicense({ email, hwid, days, expUnix });
  console.log('\n' + result.message + '\n');
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === path.resolve(__filename);
if (isMain) {
  runCli().catch((err) => {
    console.error(`Error: ${err.message}`);
    process.exitCode = 1;
  });
}
