// ريموت الراوتر — web client.
// Video: WebCodecs (hardware, needs HTTPS) → MSE/fMP4 → MJPEG fallback.
// Input: pointer events → normalized coordinates → injected on the phone by the root daemon.
'use strict';

const $ = (id) => document.getElementById(id);
const store = {
  get: (k, d) => { try { const v = localStorage.getItem('rr_' + k); return v === null ? d : JSON.parse(v); } catch { return d; } },
  set: (k, v) => { try { localStorage.setItem('rr_' + k, JSON.stringify(v)); } catch {} },
};

const KEY = {
  BACK: 4, HOME: 3, RECENTS: 187, POWER: 26, VOL_UP: 24, VOL_DOWN: 25, ENTER: 66, DEL: 67, FORWARD_DEL: 112,
  TAB: 61, ESCAPE: 111, UP: 19, DOWN: 20, LEFT: 21, RIGHT: 22, MOVE_HOME: 122, MOVE_END: 123, PAGE_UP: 92,
  PAGE_DOWN: 93, INSERT: 124, WAKEUP: 224, SLEEP: 223, MENU: 82,
};
const DOM_KEYS = {
  Enter: KEY.ENTER, Backspace: KEY.DEL, Delete: KEY.FORWARD_DEL, Tab: KEY.TAB, Escape: KEY.BACK,
  ArrowUp: KEY.UP, ArrowDown: KEY.DOWN, ArrowLeft: KEY.LEFT, ArrowRight: KEY.RIGHT, Home: KEY.MOVE_HOME,
  End: KEY.MOVE_END, PageUp: KEY.PAGE_UP, PageDown: KEY.PAGE_DOWN, Insert: KEY.INSERT, ContextMenu: KEY.MENU,
  AudioVolumeUp: KEY.VOL_UP, AudioVolumeDown: KEY.VOL_DOWN, BrowserBack: KEY.BACK, BrowserHome: KEY.HOME,
};
const META_CTRL = 0x1000 | 0x2000, META_SHIFT = 0x1 | 0x40, META_ALT = 0x2 | 0x10;

const PRESETS = {
  auto: { adaptive: true },
  high: { maxSize: 1600, bitrate: 12000000, fps: 60, adaptive: true },
  medium: { maxSize: 1280, bitrate: 6000000, fps: 60, adaptive: true },
  low: { maxSize: 960, bitrate: 2500000, fps: 30, adaptive: true },
  saver: { maxSize: 720, bitrate: 1000000, fps: 30, adaptive: true },
};

const S = {
  token: store.get('token', null),
  ws: null,
  wsOpen: false,
  reconnectDelay: 500,
  player: null,
  mode: null,
  info: {},
  status: null,
  screenOn: true,
  rtt: 0,
  rxBytes: 0,
  drawn: 0,
  stat: { fps: 0, kbps: 0 },
  failed: new Set(),
};

// ---------------------------------------------------------------- utils
function toast(msg, ms = 2200) {
  const t = $('toast');
  t.textContent = msg;
  t.classList.add('show');
  clearTimeout(toast._t);
  toast._t = setTimeout(() => t.classList.remove('show'), ms);
}

function confirmBox(text) {
  return new Promise((resolve) => {
    $('confirmText').textContent = text;
    $('confirmBox').hidden = false;
    const done = (v) => { $('confirmBox').hidden = true; $('confirmYes').onclick = $('confirmNo').onclick = null; resolve(v); };
    $('confirmYes').onclick = () => done(true);
    $('confirmNo').onclick = () => done(false);
  });
}

async function api(path, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (S.token) headers.Authorization = 'Bearer ' + S.token;
  const r = await fetch('/api/' + path, {
    method: body === undefined ? 'GET' : 'POST', headers, credentials: 'same-origin',
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let j = {};
  try { j = await r.json(); } catch {}
  j.status = r.status;
  return j;
}

function send(obj) {
  if (S.ws && S.wsOpen) S.ws.send(JSON.stringify(obj));
}

// ---------------------------------------------------------------- login
async function boot() {
  const r = await api('session').catch(() => ({ status: 0 }));
  if (r.status === 200) startApp();
  else showLogin();
}

function showLogin() {
  $('app').hidden = true;
  $('login').hidden = false;
  setTimeout(() => $('password').focus(), 50);
}

$('loginForm').addEventListener('submit', async (e) => {
  e.preventDefault();
  $('loginError').textContent = '';
  const r = await api('login', { password: $('password').value }).catch(() => ({ status: 0 }));
  if (r.ok) {
    S.token = r.token;
    store.set('token', r.token);
    $('password').value = '';
    startApp();
  } else if (r.error === 'locked') {
    $('loginError').textContent = `محاولات كثيرة. حاول بعد ${r.seconds} ثانية.`;
  } else if (r.status === 0) {
    $('loginError').textContent = 'تعذر الاتصال بالجهاز.';
  } else {
    $('loginError').textContent = 'كلمة المرور غير صحيحة.';
  }
});

$('logoutBtn').addEventListener('click', async () => {
  await api('logout', {}).catch(() => {});
  S.token = null;
  store.set('token', null);
  if (S.ws) S.ws.close();
  location.reload();
});

// ---------------------------------------------------------------- app start / websocket
let started = false;
function startApp() {
  $('login').hidden = true;
  $('app').hidden = false;
  if (started) return;
  started = true;
  setupInput();
  setupUi();
  connect();
  setInterval(tickStats, 1000);
  setInterval(() => send({ t: 'ping', ts: performance.now() }), 2000);
  window.addEventListener('resize', layout);
  new ResizeObserver(layout).observe($('stage'));
}

function chooseMode() {
  const pref = store.get('decoder', 'auto');
  if (pref !== 'auto' && !S.failed.has(pref)) return pref;
  if (window.isSecureContext && 'VideoDecoder' in window && !S.failed.has('webcodecs')) return 'webcodecs';
  const MS = window.ManagedMediaSource || window.MediaSource;
  if (MS && MS.isTypeSupported && MS.isTypeSupported('video/mp4; codecs="avc1.42E01F"') && !S.failed.has('mse')) return 'mse';
  return 'mjpeg';
}

function connect() {
  S.mode = chooseMode();
  if (S.player) S.player.destroy();
  S.player = S.mode === 'webcodecs' ? new WebCodecsPlayer() : S.mode === 'mse' ? new MsePlayer() : new MjpegPlayer();
  setOverlay('جارٍ الاتصال…', true);
  const proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
  const url = `${proto}//${location.host}/ws` + (S.token ? `?token=${encodeURIComponent(S.token)}` : '');
  const ws = new WebSocket(url);
  ws.binaryType = 'arraybuffer';
  S.ws = ws;
  ws.onopen = () => {
    S.wsOpen = true;
    S.reconnectDelay = 500;
    ws.send(JSON.stringify({ t: 'hello', mode: S.mode === 'mjpeg' ? 'mjpeg' : 'h264' }));
    setOverlay('بانتظار الصورة…', true);
  };
  ws.onmessage = (ev) => {
    if (typeof ev.data === 'string') return onText(JSON.parse(ev.data));
    const b = new Uint8Array(ev.data);
    S.rxBytes += b.length;
    if (b[0] === 1) {
      const flags = b[1];
      const dv = new DataView(ev.data, 2, 8);
      const pts = Number(dv.getBigUint64(0));
      S.player.pushVideo(flags, pts, b.subarray(10));
    } else if (b[0] === 2) {
      S.player.pushJpeg(b.subarray(1));
    }
  };
  ws.onclose = async () => {
    const wasOpen = S.wsOpen;
    S.wsOpen = false;
    if (S.ws !== ws) return;
    if (!wasOpen) {
      const r = await api('session').catch(() => ({ status: 0 }));
      if (r.status === 401) { started = false; return showLogin(); }
    }
    setOverlay('انقطع الاتصال… إعادة المحاولة', true);
    setTimeout(connect, S.reconnectDelay);
    S.reconnectDelay = Math.min(S.reconnectDelay * 2, 8000);
  };
}

function fallback(reason) {
  console.warn('decoder fallback:', S.mode, reason);
  S.failed.add(S.mode);
  toast('تبديل طريقة فك الترميز…');
  if (S.ws) { const old = S.ws; S.ws = null; old.onclose = null; old.close(); }
  S.wsOpen = false;
  setTimeout(connect, 200);
}

function onText(m) {
  switch (m.t) {
    case 'info':
      S.info = m;
      if (typeof m.screenOn === 'boolean') S.screenOn = m.screenOn;
      if (m.videoW) layout();
      updateOverlay();
      updateStreamInfo();
      break;
    case 'status':
      S.status = m;
      if (typeof m.screenOn === 'boolean') S.screenOn = m.screenOn;
      renderStatus(m);
      updateOverlay();
      break;
    case 'pong':
      S.rtt = Math.round(performance.now() - m.ts);
      break;
  }
}

// ---------------------------------------------------------------- players
function requestKey() { send({ t: 'keyframe' }); }

class WebCodecsPlayer {
  constructor() {
    this.canvas = $('canvas');
    this.ctx = this.canvas.getContext('2d', { alpha: false, desynchronized: true });
    this.canvas.hidden = false;
    $('video').hidden = true;
    this.dec = null; this.config = null; this.codec = null; this.waitKey = true; this.pending = null; this.errors = 0;
  }
  async pushVideo(flags, pts, data) {
    if (flags & 1) {
      this.config = data.slice();
      const { sps } = Fmp4.parameterSets(this.config);
      if (!sps) return;
      const codec = Fmp4.codecString(sps);
      if (codec !== this.codec || !this.dec || this.dec.state === 'closed') await this.configure(codec);
      return;
    }
    if (!this.dec || this.dec.state !== 'configured') return;
    const key = (flags & 2) !== 0;
    if (this.waitKey && !key) return;
    if (this.dec.decodeQueueSize > 6) { this.waitKey = true; requestKey(); return; } // decoder behind: skip to next key frame
    if (key) this.waitKey = false;
    const buf = key && this.config ? Fmp4.concat(this.config, data) : data;
    try {
      this.dec.decode(new EncodedVideoChunk({ type: key ? 'key' : 'delta', timestamp: pts, data: buf }));
    } catch (e) { this.onError(e); }
  }
  pushJpeg() {}
  async configure(codec) {
    this.codec = codec;
    const cfg = { codec, optimizeForLatency: true };
    try {
      const sup = await VideoDecoder.isConfigSupported(cfg);
      if (!sup.supported) return fallback('unsupported ' + codec);
    } catch (e) { return fallback(e); }
    if (this.dec && this.dec.state !== 'closed') try { this.dec.close(); } catch {}
    this.dec = new VideoDecoder({ output: (f) => this.onFrame(f), error: (e) => this.onError(e) });
    this.dec.configure(cfg);
    this.waitKey = true;
    requestKey();
  }
  onFrame(f) {
    if (this.pending) this.pending.close();
    this.pending = f;
    if (!this.raf) this.raf = requestAnimationFrame(() => this.draw());
  }
  draw() {
    this.raf = 0;
    const f = this.pending;
    if (!f) return;
    this.pending = null;
    if (this.canvas.width !== f.displayWidth || this.canvas.height !== f.displayHeight) {
      this.canvas.width = f.displayWidth; this.canvas.height = f.displayHeight;
      S.frameW = f.displayWidth; S.frameH = f.displayHeight; layout();
    }
    this.ctx.drawImage(f, 0, 0);
    f.close();
    S.drawn++;
    gotFrame();
  }
  onError(e) {
    console.warn('VideoDecoder error', e);
    if (++this.errors > 3) return fallback(e);
    this.dec = null;
    if (this.codec) { const c = this.codec; this.codec = null; this.configure(c); }
  }
  destroy() {
    if (this.pending) this.pending.close();
    if (this.dec && this.dec.state !== 'closed') try { this.dec.close(); } catch {}
  }
}

class MsePlayer {
  constructor() {
    this.video = $('video');
    this.video.hidden = false;
    $('canvas').hidden = true;
    this.queue = []; this.sb = null; this.ms = null; this.seq = 1; this.t = 0; this.waitKey = true; this.codec = null;
    this.timescale = 90000; this.dur = 1500; // 1/60 s per frame: we always chase the live edge anyway
    this.timer = setInterval(() => this.chase(), 200);
    this.video.onresize = () => { S.frameW = this.video.videoWidth; S.frameH = this.video.videoHeight; layout(); };
    this.video.onerror = () => fallback(this.video.error && this.video.error.message);
  }
  pushVideo(flags, pts, data) {
    if (flags & 1) {
      const { sps, pps } = Fmp4.parameterSets(data);
      if (!sps || !pps) return;
      const codec = Fmp4.codecString(sps);
      const size = Fmp4.spsSize(sps);
      const key = codec + size.width + 'x' + size.height;
      if (key !== this.codec) { this.codec = key; this.open(codec, Fmp4.initSegment(sps, pps, size.width, size.height, this.timescale)); }
      return;
    }
    const key = (flags & 2) !== 0;
    if (this.waitKey && !key) return;
    if (!this.sb) { if (key) this.waitKey = true; return; }
    if (this.queue.length > 30) { this.queue.length = 0; this.waitKey = true; requestKey(); return; }
    if (key) this.waitKey = false;
    this.queue.push(Fmp4.mediaSegment(this.seq++, this.t, this.dur, Fmp4.toAvcc(data), key));
    this.t += this.dur;
    this.flush();
  }
  pushJpeg() {}
  open(codec, init) {
    const MS = window.ManagedMediaSource || window.MediaSource;
    const mime = `video/mp4; codecs="${codec}"`;
    if (!MS.isTypeSupported(mime)) return fallback('mse unsupported ' + codec);
    this.sb = null; this.queue = [init]; this.waitKey = true; this.t = 0;
    const ms = new MS();
    this.ms = ms;
    if (window.ManagedMediaSource && ms instanceof window.ManagedMediaSource) this.video.disableRemotePlayback = true;
    this.video.src = URL.createObjectURL(ms);
    ms.addEventListener('sourceopen', () => {
      try {
        this.sb = ms.addSourceBuffer(mime);
        this.sb.mode = 'segments';
        this.sb.addEventListener('updateend', () => this.flush());
        this.sb.addEventListener('error', () => fallback('sourcebuffer error'));
        this.flush();
        requestKey();
      } catch (e) { fallback(e); }
    }, { once: true });
  }
  flush() {
    if (!this.sb || this.sb.updating || !this.queue.length) return;
    try { this.sb.appendBuffer(this.queue.shift()); }
    catch (e) {
      if (e.name === 'QuotaExceededError') { this.trim(true); this.waitKey = true; requestKey(); }
      else fallback(e);
    }
  }
  chase() {
    const v = this.video;
    if (!this.sb || !v.buffered.length) return;
    const end = v.buffered.end(v.buffered.length - 1);
    const lag = end - v.currentTime;
    if (lag > 0.35 || v.currentTime < v.buffered.start(0)) v.currentTime = Math.max(0, end - 0.03);
    else v.playbackRate = lag > 0.1 ? 1.1 : 1.0;
    if (v.paused) v.play().catch(() => {});
    if (end > 30 && !this.sb.updating && Date.now() - (this.lastTrim || 0) > 10000) this.trim(false);
  }
  trim(all) {
    try {
      const end = this.video.buffered.end(this.video.buffered.length - 1);
      if (!this.sb.updating) this.sb.remove(0, Math.max(0, end - (all ? 1 : 10)));
      this.lastTrim = Date.now();
    } catch {}
  }
  frameTick() {
    const v = this.video;
    if (v.getVideoPlaybackQuality) {
      const q = v.getVideoPlaybackQuality();
      const n = q.totalVideoFrames - q.droppedVideoFrames;
      if (this.lastFrames !== undefined && n > this.lastFrames) { S.drawn += n - this.lastFrames; gotFrame(); }
      this.lastFrames = n;
    } else if (!v.paused) gotFrame();
  }
  destroy() {
    clearInterval(this.timer);
    try { if (this.ms && this.ms.readyState === 'open') this.ms.endOfStream(); } catch {}
    this.video.removeAttribute('src'); this.video.load();
    this.video.onresize = this.video.onerror = null;
  }
}

class MjpegPlayer {
  constructor() {
    this.canvas = $('canvas');
    this.ctx = this.canvas.getContext('2d', { alpha: false });
    this.canvas.hidden = false;
    $('video').hidden = true;
    this.busy = false; this.next = null;
  }
  pushVideo() {}
  pushJpeg(data) {
    this.next = data.slice();
    if (!this.busy) this.render();
  }
  async render() {
    this.busy = true;
    while (this.next) {
      const d = this.next; this.next = null;
      try {
        const bmp = await createImageBitmap(new Blob([d], { type: 'image/jpeg' }));
        if (this.canvas.width !== bmp.width || this.canvas.height !== bmp.height) {
          this.canvas.width = bmp.width; this.canvas.height = bmp.height;
          S.frameW = bmp.width; S.frameH = bmp.height; layout();
        }
        this.ctx.drawImage(bmp, 0, 0);
        bmp.close && bmp.close();
        S.drawn++;
        gotFrame();
      } catch (e) { console.warn(e); }
    }
    this.busy = false;
  }
  destroy() {}
}

// ---------------------------------------------------------------- layout / overlay / stats
let haveFrame = false;
function gotFrame() {
  if (!haveFrame) { haveFrame = true; updateOverlay(); }
}

function layout() {
  const stage = $('stage').getBoundingClientRect();
  const w = S.info.videoW || S.frameW || 9, h = S.info.videoH || S.frameH || 16;
  const scale = Math.min(stage.width / w, stage.height / h);
  const box = $('screenBox');
  box.style.width = Math.floor(w * scale) + 'px';
  box.style.height = Math.floor(h * scale) + 'px';
}

function setOverlay(text, spinner, wakeBtn = false) {
  $('overlay').hidden = false;
  $('overlayText').textContent = text;
  $('spinner').hidden = !spinner;
  $('overlayWake').hidden = !wakeBtn;
}

function updateOverlay() {
  if (!S.wsOpen) return;
  if (S.info.error && !haveFrame) return setOverlay('تعذر بدء الالتقاط: ' + S.info.error, false);
  if (S.info.daemon === false && !haveFrame) return setOverlay('خدمة الالتقاط تبدأ… (تأكد من منح صلاحية الروت)', true);
  if (!S.screenOn) return setOverlay('شاشة الجوال مطفأة', false, true);
  if (!haveFrame) return setOverlay('بانتظار الصورة…', true);
  $('overlay').hidden = true;
}

function tickStats() {
  if (S.player && S.player.frameTick) S.player.frameTick();
  S.stat.fps = S.drawn; S.drawn = 0;
  S.stat.kbps = Math.round(S.rxBytes * 8 / 1000); S.rxBytes = 0;
  const modeName = { webcodecs: 'WebCodecs', mse: 'MSE', mjpeg: 'MJPEG' }[S.mode] || '';
  $('chipStream').textContent = `⏺ ${S.stat.fps}fps · ${S.stat.kbps >= 1000 ? (S.stat.kbps / 1000).toFixed(1) + 'Mb' : S.stat.kbps + 'kb'} · ${S.rtt}ms`;
  $('chipStream').title = 'فك الترميز: ' + modeName;
  updateStreamInfo();
}

function updateStreamInfo() {
  const i = S.info;
  const parts = [];
  parts.push('فك الترميز: ' + ({ webcodecs: 'WebCodecs (عتادي)', mse: 'MSE', mjpeg: 'MJPEG' }[S.mode] || '—'));
  if (i.videoW) parts.push(`الدقة: ${i.videoW}×${i.videoH}`);
  if (i.currentBitrate) parts.push(`معدل البت: ${(i.currentBitrate / 1e6).toFixed(1)}/${(i.targetBitrate / 1e6).toFixed(1)} Mbps`);
  if (i.method) parts.push('الالتقاط: ' + i.method);
  if (i.viewers) parts.push('المشاهدون: ' + i.viewers);
  if (!window.isSecureContext) parts.push('افتح عبر HTTPS للحصول على أنعم أداء (WebCodecs).');
  $('streamInfo').textContent = parts.join(' • ');
}

function fmtUptime(s) {
  const d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60);
  return (d ? d + 'ي ' : '') + h + 'س ' + m + 'د';
}

function renderStatus(m) {
  const b = m.battery || {}, th = m.thermal || {}, sg = m.signal || {}, net = m.net || {};
  const temp = th.cpuC || th.skinC || b.tempC;
  $('chipBattery').textContent = `${b.charging ? '⚡' : '🔋'} ${b.percent >= 0 ? b.percent + '%' : '--'}`;
  $('chipBattery').classList.toggle('bad', b.percent >= 0 && b.percent < 20 && !b.charging);
  $('chipTemp').textContent = `🌡 ${temp ? Math.round(temp) + '°' : '--'}`;
  $('chipTemp').classList.toggle('bad', (b.tempC || 0) >= 45);
  const rsrp = sg.nrRsrp != null ? sg.nrRsrp : sg.lteRsrp;
  $('chipSignal').textContent = `📶 ${sg.gen || '--'}${rsrp != null ? ' ' + rsrp + 'dBm' : ''}`;
  $('chipNet').textContent = `📡 ${net.hotspotClients ?? 0} · ${net.tailscaleIp || net.localIp || '--'}`;

  const rows = [
    ['البطارية', `${b.percent}% ${b.charging ? '(يشحن)' : b.plugged ? '(موصول)' : ''}`],
    ['حرارة البطارية', b.tempC != null ? b.tempC + '°C' : '--'],
    ['حرارة المعالج', th.cpuC ? th.cpuC + '°C' : '--'],
    ['حرارة الجهاز', th.skinC ? th.skinC + '°C' : '--'],
    ['الشبكة', `${sg.gen || '--'} ${sg.operator || ''}`],
    ['إشارة 5G (RSRP)', sg.nrRsrp != null ? sg.nrRsrp + ' dBm' + (sg.nrSinr != null ? ` · SINR ${sg.nrSinr}` : '') : '--'],
    ['إشارة 4G (RSRP)', sg.lteRsrp != null ? sg.lteRsrp + ' dBm' + (sg.lteRsrq != null ? ` · RSRQ ${sg.lteRsrq}` : '') : '--'],
    ['Tailscale IP', net.tailscaleIp || '--'],
    ['IP المحلي', net.localIp || '--'],
    ['المشاركة النشطة', (net.tethering || []).join(', ') || 'لا يوجد'],
    ['أجهزة متصلة', String(net.hotspotClients ?? 0)],
    ['مدة التشغيل', fmtUptime(m.uptime || 0)],
    ['الجهاز', `${m.model || ''} · Android ${m.android || ''}`],
  ];
  if (m.daemon) {
    const uid = { 0: 'root', 1000: 'system', 2000: 'shell' }[m.daemon.uid] || '—';
    rows.push(['خدمة الالتقاط', m.daemon.connected ? `متصلة (${uid})` : 'غير متصلة']);
    if (m.daemon.error) rows.push(['خطأ', m.daemon.error]);
  }
  const ifs = (net.interfaces || []).map((i) => `${i.name}: ${i.ips.join(' ')}${i.clients ? ` (${i.clients})` : ''}`);
  if (ifs.length) rows.push(['الواجهات', ifs.join('\n')]);
  const dl = $('statusList');
  dl.replaceChildren();
  for (const [k, v] of rows) {
    const dt = document.createElement('dt'); dt.textContent = k;
    const dd = document.createElement('dd'); dd.textContent = v; dd.style.whiteSpace = 'pre-line';
    dl.append(dt, dd);
  }
}

// ---------------------------------------------------------------- input
function normPos(e) {
  const el = S.mode === 'mse' ? $('video') : $('canvas');
  const r = el.getBoundingClientRect();
  return {
    x: Math.min(1, Math.max(0, (e.clientX - r.left) / r.width)),
    y: Math.min(1, Math.max(0, (e.clientY - r.top) / r.height)),
  };
}

function wakeIfNeeded() {
  if (!S.screenOn && $('wakeOnTouch').checked) { send({ t: 'power', on: true }); S.screenOn = true; return true; }
  return false;
}

function setupInput() {
  const box = $('screenBox');
  const active = new Map(); // pointerId -> android pointer id
  let nextId = 0;
  let pinch = null; // desktop ctrl+drag pinch emulation

  const idFor = (pid) => {
    if (!active.has(pid)) { const used = new Set(active.values()); while (used.has(nextId % 10)) nextId++; active.set(pid, nextId++ % 10); }
    return active.get(pid);
  };

  box.addEventListener('contextmenu', (e) => e.preventDefault());

  box.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    if (wakeIfNeeded()) return;
    if (e.pointerType === 'mouse') {
      if (e.button === 2 && $('mouseBack').checked) return send({ t: 'key', a: 'p', k: KEY.BACK });
      if (e.button === 1) return send({ t: 'key', a: 'p', k: KEY.HOME });
      if (e.button !== 0) return;
    }
    box.setPointerCapture(e.pointerId);
    const p = normPos(e);
    if (e.pointerType === 'mouse' && e.ctrlKey) {
      pinch = { pid: e.pointerId };
      send({ t: 'touch', a: 'd', id: 0, x: p.x, y: p.y });
      send({ t: 'touch', a: 'd', id: 1, x: 1 - p.x, y: 1 - p.y });
      return;
    }
    const id = idFor(e.pointerId);
    send({ t: 'touch', a: 'd', id, x: p.x, y: p.y, p: e.pressure || 1 });
    showDot(e);
  });

  box.addEventListener('pointermove', (e) => {
    if (pinch && pinch.pid === e.pointerId) {
      const p = normPos(e);
      send({ t: 'touch', a: 'm', id: 0, x: p.x, y: p.y });
      send({ t: 'touch', a: 'm', id: 1, x: 1 - p.x, y: 1 - p.y });
      return;
    }
    if (!active.has(e.pointerId)) return;
    const evs = e.getCoalescedEvents ? e.getCoalescedEvents() : [e];
    const last = evs.length ? evs[evs.length - 1] : e;
    const p = normPos(last);
    send({ t: 'touch', a: 'm', id: active.get(e.pointerId), x: p.x, y: p.y, p: e.pressure || 1 });
    moveDot(e);
  });

  const end = (e, cancel) => {
    if (pinch && pinch.pid === e.pointerId) {
      const p = normPos(e);
      send({ t: 'touch', a: 'u', id: 1, x: 1 - p.x, y: 1 - p.y });
      send({ t: 'touch', a: 'u', id: 0, x: p.x, y: p.y });
      pinch = null;
      return;
    }
    if (!active.has(e.pointerId)) return;
    const p = normPos(e);
    send({ t: 'touch', a: cancel ? 'c' : 'u', id: active.get(e.pointerId), x: p.x, y: p.y });
    active.delete(e.pointerId);
    hideDot();
  };
  box.addEventListener('pointerup', (e) => end(e, false));
  box.addEventListener('pointercancel', (e) => end(e, true));

  // Wheel / trackpad → scroll events (batched per frame).
  let wheel = null;
  box.addEventListener('wheel', (e) => {
    e.preventDefault();
    const p = normPos(e);
    const k = e.deltaMode === 1 ? 1 / 3 : e.deltaMode === 2 ? 3 : 1 / 100;
    if (!wheel) { wheel = { x: p.x, y: p.y, h: 0, v: 0 }; requestAnimationFrame(() => { send({ t: 'scroll', ...wheel }); wheel = null; }); }
    wheel.v += -e.deltaY * k;
    wheel.h += -e.deltaX * k;
  }, { passive: false });

  // Nav buttons: key down on press, up on release (so long-press works, e.g. power menu).
  for (const btn of document.querySelectorAll('.nav-btn[data-key]')) {
    const code = Number(btn.dataset.key);
    let down = false;
    btn.addEventListener('pointerdown', (e) => {
      e.preventDefault();
      if (code === KEY.POWER && !S.screenOn) { send({ t: 'power', on: true }); return; }
      down = true; btn.classList.add('down');
      send({ t: 'key', a: 'd', k: code });
      if (navigator.vibrate) navigator.vibrate(10);
    });
    const up = () => { if (!down) return; down = false; btn.classList.remove('down'); send({ t: 'key', a: 'u', k: code }); };
    btn.addEventListener('pointerup', up);
    btn.addEventListener('pointerleave', up);
    btn.addEventListener('pointercancel', up);
    btn.addEventListener('contextmenu', (e) => e.preventDefault());
  }

  setupKeyboard();
}

// Physical keyboard (PC) + on-screen keyboard (phones, via a hidden textarea).
function setupKeyboard() {
  const kbd = $('kbd');
  const SENTINEL = '  ';
  let last = SENTINEL;
  let composing = false;
  const reset = () => { kbd.value = SENTINEL; last = SENTINEL; try { kbd.setSelectionRange(2, 2); } catch {} };

  const typingInUi = (t) => t && t !== kbd && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.tagName === 'SELECT');

  document.addEventListener('keydown', (e) => {
    if (typingInUi(e.target) || $('app').hidden) return;
    if (!$('confirmBox').hidden || $('drawer').classList.contains('open')) return;
    if (e.target === kbd && (e.isComposing || e.keyCode === 229)) return; // IME handles it via input events
    const meta = (e.ctrlKey ? META_CTRL : 0) | (e.shiftKey ? META_SHIFT : 0) | (e.altKey ? META_ALT : 0);
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'v') return; // handled by the paste event
    if (DOM_KEYS[e.key] !== undefined) {
      e.preventDefault();
      send({ t: 'key', a: 'd', k: DOM_KEYS[e.key], m: e.key === 'Escape' ? 0 : meta });
      if (e.target === kbd) reset();
      return;
    }
    if (e.key.length === 1 && (e.ctrlKey || e.altKey) && !e.metaKey) {
      const c = e.key.toLowerCase();
      let code = 0;
      if (c >= 'a' && c <= 'z') code = 29 + c.charCodeAt(0) - 97;
      else if (c >= '0' && c <= '9') code = 7 + c.charCodeAt(0) - 48;
      if (code) { e.preventDefault(); send({ t: 'key', a: 'p', k: code, m: meta }); }
      return;
    }
    if (e.target !== kbd && e.key.length === 1 && !e.metaKey) {
      e.preventDefault();
      send({ t: 'text', s: e.key });
    }
  });
  document.addEventListener('keyup', (e) => {
    if (typingInUi(e.target)) return;
    if (DOM_KEYS[e.key] !== undefined && !(e.target === kbd && e.keyCode === 229)) {
      send({ t: 'key', a: 'u', k: DOM_KEYS[e.key] });
    }
  });
  document.addEventListener('paste', (e) => {
    if (typingInUi(e.target)) return;
    const text = e.clipboardData && e.clipboardData.getData('text');
    if (text) { e.preventDefault(); send({ t: 'paste', s: text }); toast('تم لصق النص'); }
  });

  // Mobile soft keyboard: diff the textarea against its previous value. Two leading spaces let
  // Backspace work even when "empty" (Android keyboards send no key events for it).
  kbd.addEventListener('compositionstart', () => { composing = true; });
  kbd.addEventListener('compositionend', () => { composing = false; diff(); if (kbd.value.length > 40) reset(); });
  kbd.addEventListener('input', () => diff());
  function diff() {
    const v = kbd.value;
    if (v === last) return;
    let i = 0;
    while (i < v.length && i < last.length && v[i] === last[i]) i++;
    const dels = last.length - i;
    const ins = v.slice(i);
    for (let k = 0; k < dels; k++) send({ t: 'key', a: 'p', k: KEY.DEL });
    if (ins) {
      const parts = ins.split('\n');
      parts.forEach((p, idx) => {
        if (p) send({ t: 'text', s: p });
        if (idx < parts.length - 1) send({ t: 'key', a: 'p', k: KEY.ENTER });
      });
    }
    last = v;
    if (!composing && (v.length < 2 || v.indexOf(SENTINEL) !== 0 || v.length > 40)) reset();
  }

  $('kbdBtn').addEventListener('pointerdown', (e) => {
    e.preventDefault();
    if (document.activeElement === kbd) { kbd.blur(); $('kbdBtn').classList.remove('active'); return; }
    reset();
    kbd.focus({ preventScroll: true });
    $('kbdBtn').classList.add('active');
  });
  kbd.addEventListener('blur', () => $('kbdBtn').classList.remove('active'));
}

// Touch feedback dot.
let dot = null;
function showDot(e) {
  if (e.pointerType === 'mouse') return;
  if (!dot) { dot = document.createElement('div'); dot.className = 'touch-dot'; }
  $('stage').appendChild(dot);
  moveDot(e);
}
function moveDot(e) {
  if (!dot || !dot.isConnected) return;
  const r = $('stage').getBoundingClientRect();
  dot.style.left = e.clientX - r.left + 'px';
  dot.style.top = e.clientY - r.top + 'px';
}
function hideDot() { if (dot) dot.remove(); }

// ---------------------------------------------------------------- drawer / actions
function setupUi() {
  const open = (v) => { $('drawer').classList.toggle('open', v); $('scrim').hidden = !v; };
  $('menuBtn').onclick = () => open(true);
  $('closeDrawer').onclick = () => open(false);
  $('scrim').onclick = () => open(false);

  const fsOk = document.fullscreenEnabled || document.webkitFullscreenEnabled;
  $('fsBtn').hidden = !fsOk;
  $('fsBtn').onclick = () => {
    const d = document;
    if (d.fullscreenElement || d.webkitFullscreenElement) (d.exitFullscreen || d.webkitExitFullscreen).call(d);
    else { const el = d.documentElement; (el.requestFullscreen || el.webkitRequestFullscreen).call(el); }
  };

  for (const b of document.querySelectorAll('.act[data-action]')) {
    b.addEventListener('click', async () => {
      if (b.dataset.confirm && !(await confirmBox(b.dataset.confirm))) return;
      b.disabled = true;
      const r = await api('action', { name: b.dataset.action }).catch(() => ({ ok: false, message: 'تعذر الاتصال' }));
      b.disabled = false;
      toast(r.message || (r.ok ? 'تم' : 'فشل'), 3500);
    });
  }

  // Pull down the notification shade with a synthetic swipe.
  $('notifBtn').onclick = () => {
    open(false);
    wakeIfNeeded();
    const steps = 12;
    send({ t: 'touch', a: 'd', id: 9, x: 0.5, y: 0.003 });
    for (let i = 1; i <= steps; i++) {
      setTimeout(() => {
        const y = 0.003 + (0.65 * i) / steps;
        send({ t: 'touch', a: i === steps ? 'u' : 'm', id: 9, x: 0.5, y });
      }, i * 16);
    }
  };

  const sendText = () => {
    const v = $('sendText').value;
    if (!v) return;
    wakeIfNeeded();
    send({ t: 'paste', s: v });
    if ($('sendEnter').checked) setTimeout(() => send({ t: 'key', a: 'p', k: KEY.ENTER }), 150);
    $('sendText').value = '';
    toast('تم الإرسال');
  };
  $('sendTextBtn').onclick = sendText;
  $('sendText').addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); sendText(); } });

  const preset = store.get('preset', 'auto');
  const markPreset = (p) => { for (const b of document.querySelectorAll('#presetSeg button')) b.classList.toggle('on', b.dataset.preset === p); };
  markPreset(preset);
  for (const b of document.querySelectorAll('#presetSeg button')) {
    b.onclick = () => {
      store.set('preset', b.dataset.preset);
      markPreset(b.dataset.preset);
      send({ t: 'quality', ...PRESETS[b.dataset.preset] });
      toast('تم تطبيق الجودة');
    };
  }

  $('decoderSel').value = store.get('decoder', 'auto');
  $('decoderSel').onchange = () => {
    store.set('decoder', $('decoderSel').value);
    S.failed.clear();
    haveFrame = false;
    if (S.ws) { const old = S.ws; S.ws = null; old.onclose = null; old.close(); }
    S.wsOpen = false;
    connect();
  };

  $('overlayWake').onclick = () => { send({ t: 'power', on: true }); S.screenOn = true; updateOverlay(); };
  $('wakeOnTouch').checked = store.get('wakeOnTouch', true);
  $('wakeOnTouch').onchange = () => store.set('wakeOnTouch', $('wakeOnTouch').checked);
  $('mouseBack').checked = store.get('mouseBack', true);
  $('mouseBack').onchange = () => store.set('mouseBack', $('mouseBack').checked);

  document.addEventListener('visibilitychange', () => { if (!document.hidden) requestKey(); });
}

boot();
