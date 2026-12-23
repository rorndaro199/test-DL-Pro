#!/usr/bin/env node
/**
 * Local Web Admin Panel for App Download APK Offline Licensing
 * Runs strictly on 127.0.0.1 (localhost) with zero external dependencies.
 *
 * Start: node admin_keygen/admin_panel.mjs
 */

import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { generateLicense, verifyLicense, PRODUCT_NAME } from './generate_license.mjs';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const HISTORY_PATH = path.join(__dirname, 'issued_licenses.json');
const PORT = Number(process.env.PORT || 8787);

function loadHistory() {
  try {
    if (fs.existsSync(HISTORY_PATH)) {
      const data = JSON.parse(fs.readFileSync(HISTORY_PATH, 'utf8'));
      if (Array.isArray(data)) return data;
    }
  } catch {}
  return [];
}

function saveHistory(list) {
  try {
    fs.writeFileSync(HISTORY_PATH, JSON.stringify(list.slice(0, 200), null, 2), 'utf8');
  } catch {}
}

function readJsonBody(req) {
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', (chunk) => {
      raw += chunk;
      if (raw.length > 1024 * 1024) {
        reject(new Error('Body too large'));
        req.destroy();
      }
    });
    req.on('end', () => {
      try {
        resolve(raw ? JSON.parse(raw) : {});
      } catch {
        reject(new Error('Invalid JSON'));
      }
    });
    req.on('error', reject);
  });
}

const HTML = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>${PRODUCT_NAME} — Offline Admin Panel</title>
<style>
  :root {
    --bg: #090d16;
    --card: #11192b;
    --border: #1e2d4d;
    --cyan: #22d3ee;
    --green: #22c55e;
    --red: #f43f5e;
    --text: #f1f5f9;
    --muted: #94a3b8;
  }
  * { box-sizing: border-box; font-family: system-ui, -apple-system, Segoe UI, Roboto, sans-serif; }
  body { margin: 0; background: var(--bg); color: var(--text); padding: 24px; }
  .wrap { max-width: 920px; margin: 0 auto; display: grid; gap: 18px; }
  .header { display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; }
  .header h1 { margin: 0; font-size: 22px; color: #fff; }
  .badge { background: rgba(34,211,238,0.14); color: var(--cyan); border: 1px solid rgba(34,211,238,0.35); padding: 4px 12px; border-radius: 999px; font-size: 12px; font-weight: 700; }
  .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 18px; }
  @media (max-width: 780px) { .grid { grid-template-columns: 1fr; } }
  .card { background: var(--card); border: 1px solid var(--border); border-radius: 14px; padding: 18px; }
  h2 { margin: 0 0 12px; font-size: 15px; color: var(--cyan); }
  label { display: block; font-size: 12px; color: var(--muted); margin: 10px 0 4px; font-weight: 600; }
  input, textarea { width: 100%; background: #0a1020; border: 1px solid var(--border); border-radius: 10px; color: #fff; padding: 10px 12px; font-size: 13px; }
  textarea { font-family: ui-monospace, SFMono-Regular, Consolas, monospace; font-size: 12px; resize: vertical; }
  input:focus, textarea:focus { outline: none; border-color: var(--cyan); }
  .presets { display: flex; gap: 6px; flex-wrap: wrap; margin-top: 8px; }
  .preset { background: #16233b; border: 1px solid var(--border); color: var(--text); padding: 5px 10px; border-radius: 8px; font-size: 12px; cursor: pointer; }
  .preset:hover { border-color: var(--cyan); color: var(--cyan); }
  .btn { margin-top: 14px; width: 100%; background: var(--cyan); color: #05131e; border: none; padding: 11px; border-radius: 10px; font-weight: 800; font-size: 14px; cursor: pointer; }
  .btn:hover { filter: brightness(1.08); }
  .btn-row { display: flex; gap: 8px; margin-top: 10px; }
  .btn-sec { flex: 1; background: #16233b; color: var(--cyan); border: 1px solid rgba(34,211,238,0.4); padding: 9px; border-radius: 10px; font-weight: 700; font-size: 12.5px; cursor: pointer; }
  .btn-sec:hover { background: rgba(34,211,238,0.12); }
  .msg { margin-top: 10px; padding: 10px; border-radius: 10px; font-size: 12.5px; display: none; }
  .msg.ok { display: block; background: rgba(34,197,94,0.12); border: 1px solid rgba(34,197,94,0.45); color: #bbf7d0; }
  .msg.err { display: block; background: rgba(244,63,94,0.12); border: 1px solid rgba(244,63,94,0.45); color: #fecdd3; }
  table { width: 100%; border-collapse: collapse; font-size: 12px; }
  th, td { text-align: left; padding: 8px 6px; border-bottom: 1px solid var(--border); }
  th { color: var(--muted); font-weight: 600; }
  .mono { font-family: ui-monospace, SFMono-Regular, Consolas, monospace; }
  .copy-mini { background: transparent; color: var(--cyan); border: 1px solid rgba(34,211,238,0.4); border-radius: 6px; padding: 3px 8px; font-size: 11px; cursor: pointer; }
</style>
</head>
<body>
<div class="wrap">
  <div class="header">
    <h1>🔑 ${PRODUCT_NAME} — Admin Keygen</h1>
    <span class="badge">RSA-2048 Offline Local Panel</span>
  </div>

  <div class="grid">
    <div class="card">
      <h2>1. Generate Offline License</h2>
      <label>Paste User Request (optional — auto-fills Gmail & Machine Code)</label>
      <textarea id="pasteBox" rows="3" placeholder="Tools: App Download APK&#10;Machine Code: XXXX-XXXX-XXXX-XXXX&#10;Gmail: user@gmail.com"></textarea>

      <label>User Gmail</label>
      <input id="email" type="email" placeholder="user@gmail.com" />

      <label>Machine Code (HWID)</label>
      <input id="hwid" class="mono" placeholder="XXXX-XXXX-XXXX-XXXX" />

      <label>Duration (Days)</label>
      <input id="days" type="number" value="30" min="1" />
      <div class="presets">
        <button class="preset" type="button" onclick="setDays(7)">7 Days</button>
        <button class="preset" type="button" onclick="setDays(30)">30 Days</button>
        <button class="preset" type="button" onclick="setDays(90)">90 Days</button>
        <button class="preset" type="button" onclick="setDays(365)">1 Year</button>
        <button class="preset" type="button" onclick="setDays(36500)">Lifetime</button>
      </div>

      <button class="btn" type="button" onclick="generate()">Generate License Key</button>
      <div id="genStatus" class="msg"></div>
    </div>

    <div class="card">
      <h2>2. Generated License Output</h2>
      <label>Ready-to-Send Message (App Paste button auto-fills Gmail too)</label>
      <textarea id="outMessage" rows="7" readonly placeholder="Generated license will appear here..."></textarea>
      <div class="btn-row">
        <button class="btn-sec" type="button" onclick="copyField('outMessage')">Copy Full Message</button>
        <button class="btn-sec" type="button" onclick="copyToken()">Copy Token Only</button>
      </div>

      <h2 style="margin-top:20px;">3. Verify / Inspect License Code</h2>
      <textarea id="verifyInput" rows="3" placeholder="Paste any license code or message to verify..."></textarea>
      <button class="btn-sec" style="width:100%;margin-top:8px;" type="button" onclick="verify()">Verify Token</button>
      <div id="verifyStatus" class="msg"></div>
    </div>
  </div>

  <div class="card">
    <h2>Recent Issued Licenses (Local Only)</h2>
    <div style="overflow-x:auto;">
      <table>
        <thead>
          <tr><th>Issued</th><th>Gmail</th><th>Machine Code</th><th>Expires</th><th>Action</th></tr>
        </thead>
        <tbody id="historyBody"></tbody>
      </table>
    </div>
  </div>
</div>

<script>
let lastToken = '';

document.getElementById('pasteBox').addEventListener('input', (e) => {
  const txt = e.target.value;
  const emailM = txt.match(/([a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,})/);
  const hwidM = txt.match(/([A-Za-z0-9]{4}-[A-Za-z0-9]{4}-[A-Za-z0-9]{4}-[A-Za-z0-9]{4})/);
  if (emailM) document.getElementById('email').value = emailM[1].toLowerCase();
  if (hwidM) document.getElementById('hwid').value = hwidM[1].toUpperCase();
});

function setDays(d) { document.getElementById('days').value = d; }

async function generate() {
  const status = document.getElementById('genStatus');
  status.className = 'msg';
  const email = document.getElementById('email').value.trim();
  const hwid = document.getElementById('hwid').value.trim();
  const days = Number(document.getElementById('days').value);
  try {
    const res = await fetch('/api/generate', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, hwid, days })
    });
    const data = await res.json();
    if (!res.ok) throw new Error(data.error || 'Failed');
    lastToken = data.token;
    document.getElementById('outMessage').value = data.message;
    status.textContent = 'License generated! Expires: ' + data.expiresAtIso.slice(0, 10);
    status.className = 'msg ok';
    loadHistory();
  } catch (err) {
    status.textContent = err.message;
    status.className = 'msg err';
  }
}

async function verify() {
  const status = document.getElementById('verifyStatus');
  status.className = 'msg';
  const token = document.getElementById('verifyInput').value.trim();
  try {
    const res = await fetch('/api/verify', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ token })
    });
    const data = await res.json();
    if (data.ok) {
      status.textContent = 'VALID — Gmail: ' + data.payload.email + ' | HWID: ' + data.payload.hwid + ' | Expires: ' + data.expiresAtIso.slice(0, 10);
      status.className = 'msg ok';
    } else {
      status.textContent = 'INVALID — ' + (data.error || (data.expired ? 'Expired' : 'Mismatch'));
      status.className = 'msg err';
    }
  } catch (err) {
    status.textContent = err.message;
    status.className = 'msg err';
  }
}

async function copyField(id) {
  const v = document.getElementById(id).value;
  if (!v) return;
  await navigator.clipboard.writeText(v);
}

async function copyToken() {
  if (!lastToken) return;
  await navigator.clipboard.writeText(lastToken);
}

async function copyText(t) {
  await navigator.clipboard.writeText(t);
}

async function loadHistory() {
  const res = await fetch('/api/history');
  const items = await res.json();
  const tbody = document.getElementById('historyBody');
  tbody.innerHTML = '';
  for (const item of items) {
    const tr = document.createElement('tr');
    tr.innerHTML =
      '<td>' + item.createdAt.slice(0, 16).replace('T', ' ') + '</td>' +
      '<td>' + item.email + '</td>' +
      '<td class="mono">' + item.hwid + '</td>' +
      '<td>' + item.expiresAt.slice(0, 10) + '</td>' +
      '<td></td>';
    const btn = document.createElement('button');
    btn.className = 'copy-mini';
    btn.textContent = 'Copy Msg';
    btn.onclick = () => copyText(item.message);
    tr.lastChild.appendChild(btn);
    tbody.appendChild(tr);
  }
}
loadHistory();
</script>
</body>
</html>`;

const server = http.createServer(async (req, res) => {
  try {
    if (req.method === 'GET' && req.url === '/') {
      res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end(HTML);
      return;
    }

    if (req.method === 'GET' && req.url === '/api/history') {
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(loadHistory()));
      return;
    }

    if (req.method === 'POST' && req.url === '/api/generate') {
      const body = await readJsonBody(req);
      const result = generateLicense({
        email: body.email,
        hwid: body.hwid,
        days: body.days,
        expUnix: body.expUnix,
      });
      const history = loadHistory();
      history.unshift({
        createdAt: new Date().toISOString(),
        email: result.payload.email,
        hwid: result.payload.hwid,
        expiresAt: result.expiresAtIso,
        token: result.token,
        message: result.message,
      });
      saveHistory(history);
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(result));
      return;
    }

    if (req.method === 'POST' && req.url === '/api/verify') {
      const body = await readJsonBody(req);
      const result = verifyLicense(body.token);
      res.writeHead(200, { 'Content-Type': 'application/json' });
      res.end(JSON.stringify(result));
      return;
    }

    res.writeHead(404, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: 'Not found' }));
  } catch (err) {
    res.writeHead(400, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({ error: err.message }));
  }
});

server.listen(PORT, '127.0.0.1', () => {
  console.log(`Admin Keygen Panel running at http://127.0.0.1:${PORT}`);
  console.log('Press Ctrl+C to stop.');
});
