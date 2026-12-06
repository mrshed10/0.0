#!/usr/bin/env node
/* =====================================================================
 * من سيربح 100 ريال — خادم نسخة الكمبيوتر (بدون أي مكتبات خارجية)
 * - يعرض شاشة المسابقة على http://localhost:8100
 * - يستقبل أوامر الجوال عبر الشبكة المحلية ويرسلها لشاشة العرض (SSE)
 * - يرسل حالة الشاشة للجوال لحظياً
 * التشغيل: node server.js   (المنفذ: PORT=8100، بدون فتح المتصفح: NO_OPEN=1)
 * ===================================================================== */
'use strict';
const http = require('http');
const fs = require('fs');
const path = require('path');
const os = require('os');
const { exec } = require('child_process');

const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'application/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.svg': 'image/svg+xml', '.json': 'application/json; charset=utf-8', '.png': 'image/png', '.ico': 'image/x-icon', '.webmanifest': 'application/manifest+json' };

function lanIPs() {
  const out = [];
  for (const list of Object.values(os.networkInterfaces())) {
    for (const a of list || []) if ((a.family === 'IPv4' || a.family === 4) && !a.internal) out.push(a.address);
  }
  // عناوين الشبكات المنزلية أولاً
  return out.sort((a, b) => (/^192\.168\./.test(b) ? 1 : 0) - (/^192\.168\./.test(a) ? 1 : 0));
}

function findRoot(explicit) {
  const cands = [explicit, process.env.QUIZ_WEB, path.join(__dirname, 'web'), path.join(__dirname, '..', 'web')].filter(Boolean);
  for (const c of cands) if (fs.existsSync(path.join(c, 'index.html'))) return c;
  throw new Error('لم يتم العثور على مجلد web');
}

function start(opts) {
  opts = opts || {};
  const ROOT = findRoot(opts.root);
  const PORT = Number(opts.port || process.env.PORT || 8100);
  const PIN = String(opts.pin || process.env.QUIZ_PIN || Math.floor(1000 + Math.random() * 9000));
  const hosts = new Set();
  const remotes = new Set();
  let lastState = null;
  let lastFull = null;

  const isLocal = req => { const a = req.socket.remoteAddress || ''; return a === '127.0.0.1' || a === '::1' || a === '::ffff:127.0.0.1'; };
  const pinOk = (req, url) => url.searchParams.get('pin') === PIN || req.headers['x-pin'] === PIN;

  function cors(res) {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, X-Pin');
    res.setHeader('Access-Control-Allow-Private-Network', 'true');
  }
  function json(res, code, obj) { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' }); res.end(JSON.stringify(obj)); }
  function send(set, event, data) {
    const msg = 'event: ' + event + '\ndata: ' + (typeof data === 'string' ? data : JSON.stringify(data)) + '\n\n';
    for (const r of set) { try { r.write(msg); } catch (e) { set.delete(r); } }
  }
  function readBody(req, limit) {
    return new Promise((resolve, reject) => {
      let size = 0; const chunks = [];
      req.on('data', c => { size += c.length; if (size > limit) { reject(new Error('too large')); req.destroy(); } else chunks.push(c); });
      req.on('end', () => { try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8') || '{}')); } catch (e) { reject(e); } });
      req.on('error', reject);
    });
  }
  const notifyRemoteCount = () => send(hosts, 'remotes', String(remotes.size));

  const server = http.createServer(async (req, res) => {
    const url = new URL(req.url, 'http://x');
    const p = url.pathname;
    cors(res);
    if (req.method === 'OPTIONS') { res.writeHead(204); res.end(); return; }

    if (p.startsWith('/api/')) {
      try {
        if (p === '/api/info') return json(res, 200, { app: 'quiz100', port: PORT, ips: lanIPs(), isLocal: isLocal(req), pin: isLocal(req) ? PIN : undefined, host: hosts.size > 0, remotes: remotes.size });

        if (p === '/api/events') {
          const role = url.searchParams.get('role');
          res.writeHead(200, { 'Content-Type': 'text/event-stream; charset=utf-8', 'Cache-Control': 'no-store', Connection: 'keep-alive', 'X-Accel-Buffering': 'no' });
          res.write('retry: 2000\n\n');
          if (role === 'host') {
            if (!isLocal(req)) { res.write('event: denied\ndata: "local only"\n\n'); res.end(); return; }
            hosts.add(res);
            res.write('event: remotes\ndata: ' + remotes.size + '\n\n');
            req.on('close', () => hosts.delete(res));
          } else {
            if (!pinOk(req, url)) { res.write('event: denied\ndata: "bad pin"\n\n'); res.end(); return; }
            remotes.add(res); notifyRemoteCount();
            if (lastState) res.write('event: state\ndata: ' + lastState + '\n\n');
            req.on('close', () => { remotes.delete(res); notifyRemoteCount(); });
          }
          return;
        }

        if (p === '/api/cmd' && req.method === 'POST') {
          if (!pinOk(req, url) && !isLocal(req)) return json(res, 403, { ok: false, error: 'رمز PIN غير صحيح' });
          const body = await readBody(req, 8 * 1024 * 1024);
          if (!body || typeof body.cmd !== 'string') return json(res, 400, { ok: false, error: 'أمر غير صالح' });
          send(hosts, 'cmd', { cmd: body.cmd, args: Array.isArray(body.args) ? body.args : [] });
          return json(res, 200, { ok: true, delivered: hosts.size });
        }

        if (p === '/api/state' && req.method === 'POST') {
          if (!isLocal(req)) return json(res, 403, { ok: false });
          const body = await readBody(req, 1024 * 1024);
          lastState = JSON.stringify(body);
          send(remotes, 'state', lastState);
          return json(res, 200, { ok: true });
        }

        if (p === '/api/full') {
          if (req.method === 'POST') {
            if (!isLocal(req)) return json(res, 403, { ok: false });
            lastFull = JSON.stringify(await readBody(req, 16 * 1024 * 1024));
            return json(res, 200, { ok: true });
          }
          if (!pinOk(req, url) && !isLocal(req)) return json(res, 403, { ok: false, error: 'رمز PIN غير صحيح' });
          res.writeHead(200, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' });
          res.end(lastFull || '{}');
          return;
        }
        return json(res, 404, { ok: false });
      } catch (e) {
        return json(res, 400, { ok: false, error: String(e.message || e) });
      }
    }

    // الملفات الثابتة
    let rel = decodeURIComponent(p);
    if (rel === '/' || rel === '') rel = '/index.html';
    if (rel === '/remote') rel = '/index.html';
    const file = path.normalize(path.join(ROOT, rel));
    if (!file.startsWith(ROOT)) { res.writeHead(403); res.end(); return; }
    fs.readFile(file, (err, data) => {
      if (err) { res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' }); res.end('Not found'); return; }
      res.writeHead(200, { 'Content-Type': TYPES[path.extname(file).toLowerCase()] || 'application/octet-stream', 'Cache-Control': 'no-cache' });
      res.end(data);
    });
  });

  // نبضة كل 20 ثانية لإبقاء اتصالات SSE حية
  const ka = setInterval(() => { for (const set of [hosts, remotes]) for (const r of set) { try { r.write(': ping\n\n'); } catch (e) { set.delete(r); } } }, 20000);
  server.on('close', () => clearInterval(ka));

  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(PORT, '0.0.0.0', () => {
      const ips = lanIPs();
      const lines = [
        '',
        '  🏆 من سيربح 100 ريال — نسخة الكمبيوتر',
        '  ─────────────────────────────────────',
        '  شاشة العرض:   http://localhost:' + PORT,
        ...ips.map(ip => '  عنوان الجوال: ' + ip + ':' + PORT),
        '  رمز الاقتران (PIN): ' + PIN,
        '  (اترك هذه النافذة مفتوحة أثناء المسابقة)',
        ''
      ];
      if (!opts.quiet) console.log(lines.join('\n'));
      resolve({ server, port: PORT, pin: PIN, ips, url: 'http://localhost:' + PORT });
    });
  });
}

function openBrowser(url) {
  const cmd = process.platform === 'win32' ? 'start "" "' + url + '"' : process.platform === 'darwin' ? 'open "' + url + '"' : 'xdg-open "' + url + '"';
  exec(cmd, () => {});
}

module.exports = { start, lanIPs };

if (require.main === module) {
  start().then(r => { if (!process.env.NO_OPEN) openBrowser(r.url); }).catch(e => {
    if (e.code === 'EADDRINUSE') console.error('المنفذ مستخدم. ربما البرنامج يعمل مسبقاً — افتح http://localhost:' + (process.env.PORT || 8100));
    else console.error(e);
    process.exit(1);
  });
}
