/* =====================================================================
 * من سيربح 100 ريال — المنطق المشترك
 * نفس الملف يعمل في: نسخة الكمبيوتر (شاشة العرض + لوحة التحكم)
 *                    ونسخة الأندرويد (تشغيل كامل أو تحكم عن بعد)
 * ===================================================================== */
(function () {
  'use strict';

  // ---------------------------------------------------------------- ثوابت
  const APP_ID = 'quiz100';
  const FORMAT = 1;
  const STORE_KEY = 'quiz100.data.v1';
  const BACKUP_KEY = 'quiz100.backup.v1';
  const MODE_KEY = 'quiz100.mode';
  const REMOTE_KEY = 'quiz100.remote';
  const Bridge = window.AndroidBridge || null; // متوفر فقط داخل تطبيق الأندرويد
  const LETTERS = ['أ', 'ب', 'ج', 'د', 'هـ', 'و', 'ز', 'ح'];
  const PATTERNS = { solid: 'سادة', gradient: 'متدرّج', stripes: 'مخطّط', dots: 'منقّط', coins: 'عملات', bills: 'أوراق نقدية', glass: 'زجاجي', neon: 'نيون' };
  const THEMES = {
    gold:  { label: 'ذهبي كلاسيكي', pattern: 'coins',    palette: ['#ffc93c', '#ffb020', '#f7d154', '#e9a400', '#ffd86b', '#f0b429', '#ffcf3f', '#e6a817'] },
    rainbow: { label: 'ألوان زاهية', pattern: 'gradient', palette: ['#7b5cff', '#ff5d8f', '#2ec4b6', '#ff9f1c', '#3a86ff', '#8ac926', '#ff595e', '#c77dff'] },
    neon:  { label: 'نيون',        pattern: 'neon',     palette: ['#00f5d4', '#f15bb5', '#fee440', '#00bbf9', '#9b5de5', '#adff2f', '#ff6b6b', '#4cc9f0'] },
    money: { label: 'أوراق نقدية',  pattern: 'bills',    palette: ['#2fa36b', '#3cb77a', '#1f8f5a', '#5bc48f', '#279e66', '#48b07e', '#178a52', '#66cc99'] },
    ocean: { label: 'محيطي',        pattern: 'stripes',  palette: ['#0096c7', '#48cae4', '#0077b6', '#00b4d8', '#90e0ef', '#023e8a', '#4895ef', '#56cfe1'] },
    candy: { label: 'حلوى',         pattern: 'dots',     palette: ['#ff6fb5', '#ffa6c9', '#c084fc', '#f472b6', '#fb7185', '#e879f9', '#f9a8d4', '#a78bfa'] },
    glass: { label: 'زجاجي',        pattern: 'glass',    palette: ['#a5b4fc', '#67e8f9', '#f0abfc', '#86efac', '#fde68a', '#fca5a5', '#93c5fd', '#c4b5fd'] }
  };
  const SFX_NAMES = { correct: 'إجابة صحيحة', wrong: 'إجابة خاطئة', win: 'فوز', lose: 'خسارة' };

  // ---------------------------------------------------------------- أدوات
  const $ = (s, r) => (r || document).querySelector(s);
  const $$ = (s, r) => Array.from((r || document).querySelectorAll(s));
  const uid = () => Math.random().toString(36).slice(2, 10);
  const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
  const fmtTime = s => { s = Math.max(0, Math.ceil(s)); const m = Math.floor(s / 60); return m + ':' + String(s % 60).padStart(2, '0'); };
  const fmtDur = s => { s = Math.round(s); const m = Math.floor(Math.abs(s) / 60), r = Math.abs(s) % 60; return (s < 0 ? '-' : '') + (m ? m + ' د' : '') + (m && r ? ' و ' : '') + (r || !m ? r + ' ث' : ''); };
  const riyal = n => '\u2066' + n + '\u2069 ريال'; // عزل الرقم حتى تظهر الإشارة السالبة صحيحة في RTL
  const shuffle = a => { a = a.slice(); for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };

  function toast(msg, kind) {
    const el = document.createElement('div');
    el.className = 'toast ' + (kind || '');
    el.textContent = msg;
    $('#toasts').appendChild(el);
    setTimeout(() => { el.style.transition = 'opacity .4s'; el.style.opacity = '0'; setTimeout(() => el.remove(), 400); }, 2600);
  }

  // ---------------------------------------------------------------- البيانات
  function defaultSettings() {
    return {
      timerDefault: 60,          // المدة الأساسية لكل سؤال (ثانية)
      keepExtra: false,          // تثبيت الوقت المضاف للأسئلة القادمة
      persistentExtra: 0,        // مجموع الوقت المضاف المثبّت (ثانية)
      restartTimerOnPick: true,  // إعادة تشغيل المؤقت عند سحب كل مجيب
      correctPoints: 1, wrongPoints: 1, startScore: 0, target: 100,
      shuffleOptions: false,
      sound: { enabled: true, volume: 0.8, correct: true, wrong: true, win: true, lose: true, pick: true, tick: true, timeup: true },
      tts: { voice: '', rate: 1, autoRead: false, readOptions: true },
      theme: 'gold',
      panelOpen: true,
      remoteShowAnswer: true
    };
  }
  function defaultData() {
    const s = defaultSettings();
    return {
      app: APP_ID, format: FORMAT,
      questions: (window.DEFAULT_QUESTIONS || []).map(q => ({ id: q.id, cat: q.cat, q: q.q, options: q.options.slice(), answer: q.answer })),
      contestants: [1, 2, 3, 4, 5].map(i => ({ id: uid(), name: 'المتسابق ' + i, score: s.startScore, style: null })),
      settings: s,
      session: emptySession()
    };
  }
  function emptySession() {
    return { used: [], currentId: null, order: null, answered: [], eliminated: [], revealed: false, current: null, round: 0, questionExtra: 0 };
  }
  function deepMerge(base, over) {
    if (!over || typeof over !== 'object' || Array.isArray(over)) return base;
    const out = Array.isArray(base) ? base.slice() : Object.assign({}, base);
    for (const k of Object.keys(over)) {
      if (base && base[k] && typeof base[k] === 'object' && !Array.isArray(base[k])) out[k] = deepMerge(base[k], over[k]);
      else out[k] = over[k];
    }
    return out;
  }
  // يقبل: ملف التصدير الكامل {app,format,data} أو كائن البيانات مباشرة
  function normalize(input) {
    let d = input && input.data && input.app === APP_ID ? input.data : input;
    if (!d || typeof d !== 'object') throw new Error('ملف غير صالح');
    if (!Array.isArray(d.questions) || !Array.isArray(d.contestants)) throw new Error('الملف لا يحتوي على أسئلة ومتسابقين');
    const out = {
      app: APP_ID, format: FORMAT,
      questions: d.questions.filter(q => q && q.q && Array.isArray(q.options) && q.options.length >= 2).map(q => ({
        id: String(q.id || uid()), cat: String(q.cat || 'عام'), q: String(q.q),
        options: q.options.map(String), answer: clamp(parseInt(q.answer, 10) || 0, 0, q.options.length - 1)
      })),
      contestants: d.contestants.filter(c => c && c.name != null).map(c => ({
        id: String(c.id || uid()), name: String(c.name), score: Number(c.score) || 0,
        style: c.style && typeof c.style === 'object' ? { color: c.style.color || null, pattern: c.style.pattern || null } : null
      })),
      settings: deepMerge(defaultSettings(), d.settings || {}),
      session: deepMerge(emptySession(), d.session || {})
    };
    const ids = new Set(out.contestants.map(c => c.id));
    const qids = new Set(out.questions.map(q => q.id));
    out.session.answered = (out.session.answered || []).filter(id => ids.has(id));
    out.session.used = (out.session.used || []).filter(id => qids.has(id));
    if (!ids.has(out.session.current)) out.session.current = null;
    if (!qids.has(out.session.currentId)) { out.session.currentId = null; out.session.order = null; }
    return out;
  }
  function load() {
    try { const raw = localStorage.getItem(STORE_KEY); if (raw) return normalize(JSON.parse(raw)); } catch (e) { console.warn(e); }
    return defaultData();
  }
  let D = load();
  let saveTimer = 0;
  function save() {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(() => {
      try { localStorage.setItem(STORE_KEY, JSON.stringify(D)); } catch (e) { console.warn(e); }
      Link.pushFull();
    }, 150);
  }
  function exportPayload() {
    return { app: APP_ID, format: FORMAT, exportedAt: new Date().toISOString(), data: JSON.parse(JSON.stringify(D)) };
  }

  // ---------------------------------------------------------------- الصوت (مولَّد برمجياً، بدون ملفات)
  const SFX = {
    ctx: null,
    ensure() {
      if (!this.ctx) { const AC = window.AudioContext || window.webkitAudioContext; if (!AC) return null; this.ctx = new AC(); }
      if (this.ctx.state === 'suspended') this.ctx.resume();
      return this.ctx;
    },
    tone(f, t0, dur, type, vol, f2) {
      const c = this.ctx, o = c.createOscillator(), g = c.createGain();
      o.type = type || 'sine'; o.frequency.setValueAtTime(f, t0);
      if (f2) o.frequency.exponentialRampToValueAtTime(f2, t0 + dur);
      const v = (vol || 0.3) * D.settings.sound.volume;
      g.gain.setValueAtTime(0.0001, t0);
      g.gain.exponentialRampToValueAtTime(Math.max(v, 0.0002), t0 + 0.015);
      g.gain.exponentialRampToValueAtTime(0.0001, t0 + dur);
      o.connect(g).connect(c.destination); o.start(t0); o.stop(t0 + dur + 0.05);
    },
    play(name, force) {
      const s = D.settings.sound;
      if (!force && (!s.enabled || s[name] === false)) return;
      const c = this.ensure(); if (!c) return;
      const t = c.currentTime + 0.02;
      switch (name) {
        case 'correct': [523, 659, 784, 1047].forEach((f, i) => { this.tone(f, t + i * 0.09, 0.35, 'triangle', 0.35); this.tone(f * 2, t + i * 0.09, 0.2, 'sine', 0.08); }); break;
        case 'wrong': this.tone(160, t, 0.55, 'sawtooth', 0.25); this.tone(166, t, 0.55, 'square', 0.12); this.tone(120, t + 0.28, 0.5, 'sawtooth', 0.2); break;
        case 'win': {
          const seq = [[392, 0, .18], [523, .18, .18], [659, .36, .18], [784, .54, .4], [659, .96, .16], [784, 1.12, .7]];
          seq.forEach(([f, d, l]) => { this.tone(f, t + d, l + 0.1, 'triangle', 0.33); this.tone(f / 2, t + d, l + 0.1, 'sine', 0.15); });
          for (let i = 0; i < 10; i++) this.tone(1500 + Math.random() * 1500, t + 1.2 + i * 0.07, 0.15, 'sine', 0.05);
          break;
        }
        case 'lose': [392, 370, 349, 330].forEach((f, i) => this.tone(f, t + i * 0.38, i === 3 ? 1.1 : 0.36, 'sawtooth', 0.18, i === 3 ? 300 : 0)); break;
        case 'timeup': this.tone(880, t, 0.18, 'square', 0.18); this.tone(880, t + 0.25, 0.18, 'square', 0.18); this.tone(660, t + 0.5, 0.6, 'square', 0.2); break;
        case 'tick': this.tone(1300, t, 0.04, 'square', 0.08); break;
        case 'warn': this.tone(1000, t, 0.08, 'sine', 0.2); break;
        case 'pick': [784, 988, 1319].forEach((f, i) => this.tone(f, t + i * 0.08, 0.5, 'sine', 0.25)); break;
        case 'whoosh': this.tone(300, t, 0.35, 'sine', 0.15, 1200); break;
      }
    }
  };

  // ---------------------------------------------------------------- القراءة الصوتية (TTS)
  const TTS = {
    speaking: false,
    supported() { return !!Bridge || 'speechSynthesis' in window; },
    voices() {
      let list = [];
      if (Bridge && Bridge.ttsVoices) { try { list = JSON.parse(Bridge.ttsVoices() || '[]'); } catch (e) { list = []; } }
      else if ('speechSynthesis' in window) list = speechSynthesis.getVoices().map(v => ({ name: v.name, lang: v.lang }));
      return list.sort((a, b) => (String(b.lang).startsWith('ar') ? 1 : 0) - (String(a.lang).startsWith('ar') ? 1 : 0) || String(a.name).localeCompare(String(b.name)));
    },
    speak(text) {
      this.stop();
      if (!text) return;
      const t = D.settings.tts;
      if (Bridge && Bridge.ttsSpeak) { Bridge.ttsSpeak(text, Number(t.rate) || 1, t.voice || ''); this.speaking = true; Link.pushState(); return; }
      if (!('speechSynthesis' in window)) { toast('القراءة الصوتية غير مدعومة على هذا الجهاز', 'bad'); return; }
      const u = new SpeechSynthesisUtterance(text);
      const v = speechSynthesis.getVoices().find(x => x.name === t.voice) || speechSynthesis.getVoices().find(x => /^ar/i.test(x.lang));
      if (v) { u.voice = v; u.lang = v.lang; } else u.lang = 'ar-SA';
      u.rate = Number(t.rate) || 1;
      u.onend = u.onerror = () => { this.speaking = false; Link.pushState(); };
      this.speaking = true;
      speechSynthesis.speak(u);
      Link.pushState();
    },
    stop() {
      if (Bridge && Bridge.ttsStop) Bridge.ttsStop();
      else if ('speechSynthesis' in window) speechSynthesis.cancel();
      this.speaking = false;
    }
  };
  window.__ttsDone = function () { TTS.speaking = false; Link.pushState(); };
  if ('speechSynthesis' in window) speechSynthesis.onvoiceschanged = () => { if (UI.tab === 'settings') renderPanel(true); };

  // ---------------------------------------------------------------- المؤقت
  const Timer = {
    total: 60, remaining: 60, running: false, timeUp: false, last: 0, iv: 0, lastWhole: -1,
    questionDuration() { return D.settings.timerDefault + (D.settings.keepExtra ? D.settings.persistentExtra : 0); },
    reset(start) {
      this.total = this.questionDuration() + (D.session.questionExtra || 0);
      this.remaining = this.total; this.timeUp = false;
      start ? this.start() : this.pause();
      renderTimer();
    },
    start() {
      if (this.remaining <= 0) { this.remaining = this.total; this.timeUp = false; }
      this.running = true; this.last = performance.now();
      clearInterval(this.iv); this.iv = setInterval(() => this.tick(), 200);
      renderTimer(); Link.pushState();
    },
    pause() { this.running = false; clearInterval(this.iv); renderTimer(); Link.pushState(); },
    toggle() { this.running ? this.pause() : this.start(); },
    tick() {
      const now = performance.now(); this.remaining -= (now - this.last) / 1000; this.last = now;
      const whole = Math.ceil(this.remaining);
      if (whole !== this.lastWhole) {
        this.lastWhole = whole;
        if (whole <= 5 && whole > 0) SFX.play('tick');
        Link.pushState();
      }
      if (this.remaining <= 0) {
        this.remaining = 0; this.timeUp = true; this.pause();
        SFX.play('timeup');
        toast('⏰ انتهى الوقت!', 'bad');
        const el = $('.timer'); if (el) { el.classList.remove('up'); void el.offsetWidth; el.classList.add('up'); }
      }
      renderTimer();
    },
    add(sec) {
      sec = Number(sec) || 0; if (!sec) return;
      this.total = Math.max(5, this.total + sec);
      this.remaining = Math.max(0, this.remaining + sec);
      if (this.remaining > 0) this.timeUp = false;
      D.session.questionExtra = (D.session.questionExtra || 0) + sec;
      if (D.settings.keepExtra) { D.settings.persistentExtra = Math.max(0, D.settings.persistentExtra + sec); D.session.questionExtra -= sec; }
      save(); renderTimer();
      toast((sec > 0 ? '⏱️ أُضيف ' : '⏱️ نُقص ') + fmtDur(Math.abs(sec)) + (D.settings.keepExtra ? ' (مثبّت للأسئلة القادمة)' : ' (لهذا السؤال فقط)'));
    }
  };

  // ---------------------------------------------------------------- منطق اللعبة
  const UI = { tab: 'play', picking: false, lit: null, editQ: null, qFilter: '', qCat: '', panelDirty: false, mode: null };

  const curQ = () => D.questions.find(q => q.id === D.session.currentId) || null;
  const byId = id => D.contestants.find(c => c.id === id) || null;
  const themeOf = () => THEMES[D.settings.theme] || THEMES.gold;
  function styleOf(c) {
    const th = themeOf(), i = Math.max(0, D.contestants.indexOf(c));
    return { color: (c.style && c.style.color) || th.palette[i % th.palette.length], pattern: (c.style && c.style.pattern) || th.pattern };
  }
  function eligible() { return D.contestants.filter(c => !D.session.answered.includes(c.id)); }

  const A = {}; // جميع الأوامر — تُستدعى من الواجهة أو من الجوال

  A.newQuestion = function (qid) {
    if (UI.picking) return;
    let pool = D.questions.filter(q => !D.session.used.includes(q.id));
    let q = qid ? D.questions.find(x => x.id === qid) : null;
    if (!q) {
      if (!pool.length) { toast('انتهت جميع الأسئلة في هذه الجلسة — اضغط «تصفير الجلسة» لإعادتها', 'bad'); return; }
      q = pool[Math.floor(Math.random() * pool.length)];
    }
    const s = D.session;
    if (!s.used.includes(q.id)) s.used.push(q.id);
    s.currentId = q.id; s.answered = []; s.eliminated = []; s.revealed = false; s.current = null; s.round++; s.questionExtra = 0;
    s.order = D.settings.shuffleOptions ? shuffle(q.options.map((_, i) => i)) : null;
    TTS.stop();
    Timer.reset(false);
    SFX.play('whoosh');
    save(); render(true);
    if (D.settings.tts.autoRead) setTimeout(() => A.speak(), 350);
  };

  A.pick = function () {
    if (UI.picking) return;
    const pool = eligible();
    if (!D.contestants.length) { toast('أضف متسابقين أولاً', 'bad'); return; }
    if (!pool.length) { toast('جميع المتسابقين أجابوا على هذا السؤال — انتقل لسؤال جديد', 'bad'); return; }
    UI.picking = true; Link.pushState();
    const winner = pool[Math.floor(Math.random() * pool.length)];
    const ov = document.createElement('div');
    ov.className = 'overlay'; ov.id = 'pickOverlay';
    ov.innerHTML = '<div class="box"><h2>🎲 من سيجيب ' + (D.session.answered.length ? 'الآن' : 'أولاً') + '؟</h2><div class="roulette">' +
      D.contestants.map(c => '<div class="rchip ' + (pool.includes(c) ? '' : 'out') + '" data-id="' + c.id + '" style="--c:' + styleOf(c).color + '">' + esc(c.name) + '</div>').join('') +
      '</div><p class="sub" id="pickSub">&nbsp;</p></div>';
    document.body.appendChild(ov);
    // عدد خطوات يجعل الدوران ينتهي عند الفائز
    const ids = pool.map(c => c.id);
    const steps = ids.length * (pool.length > 1 ? 4 : 1) + ids.indexOf(winner.id) + 1;
    let i = 0, delay = 55;
    const step = () => {
      const id = ids[i % ids.length];
      $$('.rchip', ov).forEach(el => el.classList.toggle('hot', el.dataset.id === id));
      UI.lit = id; renderColumns();
      SFX.play('tick');
      i++;
      if (i < steps) { delay = delay * (i > steps - 8 ? 1.28 : 1.04); setTimeout(step, delay); }
      else finish();
    };
    const finish = () => {
      const el = $('.rchip[data-id="' + winner.id + '"]', ov);
      if (el) el.classList.add('final');
      $('#pickSub', ov).textContent = '🎤 ' + winner.name + ' — تفضّل بالإجابة!';
      SFX.play('pick');
      Confetti.burst(60);
      D.session.current = winner.id; UI.lit = null;
      if (D.settings.restartTimerOnPick) Timer.reset(true);
      save(); render();
      setTimeout(() => { ov.style.transition = 'opacity .35s'; ov.style.opacity = '0'; setTimeout(() => { ov.remove(); UI.picking = false; Link.pushState(); }, 350); }, 1500);
    };
    ov.addEventListener('click', () => { /* لا شيء: ننتظر نهاية الدوران */ });
    step();
  };

  function finishAnswer(ok) {
    const s = D.session, c = byId(s.current);
    Timer.pause();
    if (c) {
      c.score += ok ? D.settings.correctPoints : -D.settings.wrongPoints;
      if (!s.answered.includes(c.id)) s.answered.push(c.id);
      bumpScore(c.id);
    }
    s.current = null;
    SFX.play(ok ? 'correct' : 'wrong');
    if (ok) { s.revealed = true; Confetti.burst(90); }
    toast(ok ? '✅ إجابة صحيحة' + (c ? ' +' + D.settings.correctPoints + ' ريال لـ ' + c.name : '') : '❌ إجابة خاطئة' + (c ? ' −' + D.settings.wrongPoints + ' ريال من ' + c.name : ''), ok ? 'ok' : 'bad');
    save(); render();
    if (ok && c) checkTarget(c);
  }
  A.correct = function () { if (!UI.picking) finishAnswer(true); };
  A.wrong = function () { if (!UI.picking) finishAnswer(false); };
  A.choose = function (i) {
    const q = curQ(); if (!q || UI.picking) return;
    i = Number(i);
    if (D.session.revealed || D.session.eliminated.includes(i)) return;
    if (i === q.answer) finishAnswer(true);
    else { D.session.eliminated.push(i); finishAnswer(false); }
  };
  A.reveal = function () { if (!curQ()) return; D.session.revealed = true; Timer.pause(); save(); render(); };
  A.timerToggle = () => Timer.toggle();
  A.timerStart = () => Timer.start();
  A.timerPause = () => Timer.pause();
  A.timerReset = () => { D.session.questionExtra = 0; Timer.reset(false); save(); };
  A.addTime = sec => { Timer.add(sec); Link.pushState(); };
  A.setKeepExtra = v => {
    D.settings.keepExtra = !!v;
    if (!v) D.settings.persistentExtra = 0;
    save(); render();
    toast(v ? '📌 الوقت المضاف سيبقى للأسئلة القادمة' : '↩️ الوقت المضاف للسؤال الحالي فقط');
  };
  A.clearExtra = () => { D.settings.persistentExtra = 0; save(); render(); toast('تم إلغاء الوقت المضاف المثبّت'); };
  A.speak = function () {
    const q = curQ(); if (!q) { toast('لا يوجد سؤال حالي'); return; }
    let text = q.q;
    if (D.settings.tts.readOptions) text += ' . ' + orderOf(q).map((oi, k) => 'الخيار ' + LETTERS[k] + ': ' + q.options[oi]).join(' . ');
    TTS.speak(text);
  };
  A.stopSpeak = () => { TTS.stop(); Link.pushState(); };
  A.sfx = name => { SFX.play(name, true); if (name === 'win') Confetti.burst(200); };
  A.score = (id, delta) => { const c = byId(id); if (!c) return; c.score += Number(delta) || 0; bumpScore(id); save(); render(); checkTarget(c); };
  A.setScore = (id, val) => { const c = byId(id); if (!c) return; c.score = Number(val) || 0; save(); render(); checkTarget(c); };
  A.addContestant = function (name) {
    name = String(name || '').trim() || ('المتسابق ' + (D.contestants.length + 1));
    D.contestants.push({ id: uid(), name: name, score: D.settings.startScore, style: null });
    save(); render(); toast('➕ انضم ' + name);
  };
  A.removeContestant = function (id) {
    const c = byId(id); if (!c) return;
    D.contestants = D.contestants.filter(x => x.id !== id);
    D.session.answered = D.session.answered.filter(x => x !== id);
    if (D.session.current === id) D.session.current = null;
    save(); render(); toast('➖ انسحب ' + c.name);
  };
  A.renameContestant = (id, name) => { const c = byId(id); if (c && String(name).trim()) { c.name = String(name).trim(); save(); render(); } };
  A.togglePanel = () => { D.settings.panelOpen = !D.settings.panelOpen; save(); render(); };
  A.toggleSound = () => { D.settings.sound.enabled = !D.settings.sound.enabled; if (!D.settings.sound.enabled) TTS.stop(); save(); render(); };
  A.endGame = function () {
    if (!D.contestants.length) return;
    const top = D.contestants.slice().sort((a, b) => b.score - a.score)[0];
    showWinner(top, false);
  };
  A.resetSession = function () {
    D.session = emptySession(); TTS.stop(); Timer.reset(false); save(); render(true);
    toast('🔄 تم تصفير الجلسة — كل الأسئلة متاحة من جديد');
  };
  A.resetScores = function () { D.contestants.forEach(c => { c.score = D.settings.startScore; }); save(); render(); toast('تم تصفير النقاط'); };
  A.importData = function (payload) {
    try {
      const nd = normalize(payload);
      try { localStorage.setItem(BACKUP_KEY, JSON.stringify(D)); } catch (e) { /* ignore */ }
      D = nd; TTS.stop(); Timer.reset(false); save(); render(true);
      toast('📥 تم استيراد البيانات بنجاح (' + D.questions.length + ' سؤال، ' + D.contestants.length + ' متسابق)', 'ok');
    } catch (e) { toast('تعذّر الاستيراد: ' + e.message, 'bad'); }
  };
  A.syncFull = () => Link.pushFull(true); // الجوال يطلب نسخة محدّثة من البيانات الكاملة
  A.closeOverlay = () => { const o = $('#winOverlay'); if (o) o.remove(); };

  const wonOnce = new Set(); // لا نكرر احتفال الوصول للهدف لنفس المتسابق
  function checkTarget(c) {
    if (D.settings.target > 0 && c.score >= D.settings.target && !wonOnce.has(c.id)) { wonOnce.add(c.id); setTimeout(() => showWinner(c, true), 900); }
  }
  function bumpScore(id) { UI.bump = id; }
  function orderOf(q) { const o = D.session.order; return o && o.length === q.options.length && q.id === D.session.currentId ? o : q.options.map((_, i) => i); }

  function showWinner(c, reached) {
    A.closeOverlay();
    Timer.pause();
    SFX.play('win');
    Confetti.burst(260); setTimeout(() => Confetti.burst(200), 700);
    const rank = D.contestants.slice().sort((a, b) => b.score - a.score);
    const losers = rank.filter(x => x.score < 0);
    const ov = document.createElement('div');
    ov.className = 'overlay'; ov.id = 'winOverlay';
    ov.innerHTML = '<div class="box"><div class="trophy">🏆</div><div class="sub">' + (reached ? 'وصل إلى ' + riyal(D.settings.target) + '!' : 'الفائز في المسابقة') + '</div>' +
      '<div class="winner-name">' + esc(c.name) + '</div><div class="sub">الرصيد: <b>' + riyal(c.score) + '</b></div>' +
      '<div class="rank">' + rank.map((x, i) => '<div>' + (i + 1) + '. ' + esc(x.name) + ' — ' + riyal(x.score) + '</div>').join('') + '</div>' +
      '<button class="btn gold big" data-close>متابعة</button></div>';
    document.body.appendChild(ov);
    $('[data-close]', ov).onclick = A.closeOverlay;
    if (losers.length) setTimeout(() => SFX.play('lose'), 2600);
  }

  // ---------------------------------------------------------------- القصاصات الاحتفالية
  const Confetti = {
    parts: [], raf: 0,
    burst(n) {
      const cv = $('#confetti'); if (!cv) return;
      cv.width = innerWidth; cv.height = innerHeight;
      const colors = ['#ffcf3f', '#ff5d8f', '#2ec4b6', '#7b5cff', '#ffffff', '#19c37d'];
      for (let i = 0; i < n; i++) this.parts.push({ x: innerWidth / 2 + (Math.random() - .5) * innerWidth * .6, y: innerHeight * .35, vx: (Math.random() - .5) * 14, vy: -Math.random() * 14 - 4, r: Math.random() * 6 + 4, c: colors[i % colors.length], a: Math.random() * 6, va: (Math.random() - .5) * .3, life: 1 });
      if (!this.raf) this.loop();
    },
    loop() {
      const cv = $('#confetti'), ctx = cv.getContext('2d');
      ctx.clearRect(0, 0, cv.width, cv.height);
      this.parts.forEach(p => { p.x += p.vx; p.y += p.vy; p.vy += 0.35; p.vx *= 0.99; p.a += p.va; p.life -= 0.006; ctx.save(); ctx.globalAlpha = Math.max(0, p.life); ctx.translate(p.x, p.y); ctx.rotate(p.a); ctx.fillStyle = p.c; ctx.fillRect(-p.r / 2, -p.r / 4, p.r, p.r / 2); ctx.restore(); });
      this.parts = this.parts.filter(p => p.life > 0 && p.y < cv.height + 20);
      this.raf = this.parts.length ? requestAnimationFrame(() => this.loop()) : (ctx.clearRect(0, 0, cv.width, cv.height), 0);
    }
  };

  // ---------------------------------------------------------------- الاتصال بالشبكة المحلية (مضيف)
  // الكمبيوتر يشغّل desktop/server.js ← الجوال يرسل أوامر ← الشاشة تنفّذها وترسل حالتها.
  const Link = {
    active: false, info: null, es: null, remotes: 0, pushT: 0, fullT: 0,
    async init() {
      if (!/^https?:$/.test(location.protocol) || UI.mode !== 'host') return;
      try {
        const r = await fetch('/api/info', { cache: 'no-store' });
        const info = await r.json();
        if (info.app !== APP_ID || !info.isLocal) return;
        this.info = info; this.active = true;
        this.connect();
      } catch (e) { /* يعمل بدون خادم */ }
    },
    connect() {
      this.es = new EventSource('/api/events?role=host');
      this.es.addEventListener('cmd', e => {
        try { const m = JSON.parse(e.data); run(m.cmd, m.args || [], true); } catch (err) { console.warn(err); }
      });
      this.es.addEventListener('remotes', e => { this.remotes = Number(e.data) || 0; renderTop(); if (UI.tab === 'data') renderPanel(); });
      this.es.onopen = () => { this.pushState(true); this.pushFull(true); renderTop(); };
      this.es.onerror = () => { renderTop(); };
    },
    post(path, body) { return fetch(path, { method: 'POST', headers: { 'Content-Type': 'text/plain;charset=utf-8' }, body: JSON.stringify(body) }).catch(() => {}); },
    pushState(now) {
      if (!this.active) return;
      clearTimeout(this.pushT);
      this.pushT = setTimeout(() => this.post('/api/state', snapshot()), now ? 0 : 80);
    },
    pushFull(now) {
      if (!this.active) return;
      clearTimeout(this.fullT);
      this.fullT = setTimeout(() => this.post('/api/full', exportPayload()), now ? 0 : 300);
    }
  };

  function snapshot() {
    const q = curQ(), s = D.session;
    return {
      t: Date.now(),
      q: q ? { id: q.id, cat: q.cat, text: q.q, options: orderOf(q).map(i => ({ i: i, t: q.options[i] })), answer: q.answer, eliminated: s.eliminated, revealed: s.revealed } : null,
      contestants: D.contestants.map(c => ({ id: c.id, name: c.name, score: c.score, color: styleOf(c).color, answered: s.answered.includes(c.id), current: s.current === c.id })),
      current: s.current, picking: UI.picking,
      timer: { remaining: Math.ceil(Timer.remaining), total: Math.round(Timer.total), running: Timer.running, timeUp: Timer.timeUp },
      keepExtra: D.settings.keepExtra, persistentExtra: D.settings.persistentExtra, timerDefault: D.settings.timerDefault, nextDuration: Timer.questionDuration(),
      sound: D.settings.sound.enabled, speaking: TTS.speaking, panelOpen: D.settings.panelOpen,
      used: s.used.length, totalQ: D.questions.length, showAnswer: D.settings.remoteShowAnswer, target: D.settings.target
    };
  }

  function run(cmd, args, fromRemote) {
    const fn = A[cmd];
    if (typeof fn !== 'function') return;
    SFX.ensure();
    fn.apply(null, args || []);
    Link.pushState();
  }

  // ================================================================ الواجهة: شاشة العرض
  function render(qChanged) {
    if (UI.mode !== 'host') return;
    renderTop(); renderStage(qChanged); renderColumns(); renderTimer();
    renderPanel();
    Link.pushState();
  }

  function buildHost() {
    if (innerWidth < 900) D.settings.panelOpen = false; // على الجوال: تبدأ الشاشة نظيفة واللوحة بزر ☰
    const app = $('#app');
    app.className = 'host';
    app.innerHTML =
      '<main class="stage">' +
      '  <header class="topbar">' +
      '    <div class="brand"><img class="logo" src="icon.svg" alt=""><span>من سيربح <b>100 ريال</b></span></div>' +
      '    <span class="spacer"></span>' +
      '    <span class="chip hide-sm" id="qCount"></span>' +
      '    <span class="chip hide-sm" id="linkChip"></span>' +
      '    <button class="icon-btn" id="btnSound" title="كتم/تشغيل الصوت"></button>' +
      '    <button class="icon-btn" id="btnFull" title="ملء الشاشة">⛶</button>' +
      '    <button class="icon-btn" id="btnPanel" title="إظهار/إخفاء لوحة التحكم (H)">☰</button>' +
      '  </header>' +
      '  <section class="qarea" id="qarea"></section>' +
      '  <section class="columns" id="columns"></section>' +
      '</main>' +
      '<aside class="panel" id="panel">' +
      '  <div class="panel-head"><h3>🎛️ لوحة التحكم</h3><button class="btn sm" id="btnHide">إخفاء ✕</button></div>' +
      '  <nav class="tabs" id="tabs"></nav>' +
      '  <div class="panel-body" id="panelBody"></div>' +
      '</aside>';
    $('#btnSound').onclick = () => run('toggleSound');
    $('#btnPanel').onclick = () => run('togglePanel');
    $('#btnHide').onclick = () => run('togglePanel');
    $('#btnFull').onclick = () => { if (document.fullscreenElement) document.exitFullscreen(); else document.documentElement.requestFullscreen && document.documentElement.requestFullscreen().catch(() => {}); };
    const tabs = [['play', '🎮', 'اللعب'], ['people', '👥', 'المتسابقون'], ['questions', '❓', 'الأسئلة'], ['settings', '⚙️', 'الإعدادات'], ['look', '🎨', 'المظهر'], ['data', '💾', 'البيانات']];
    $('#tabs').innerHTML = tabs.map(t => '<button class="tab" data-tab="' + t[0] + '"><span>' + t[1] + '</span>' + t[2] + '</button>').join('');
    $('#tabs').onclick = e => { const b = e.target.closest('[data-tab]'); if (b) { UI.tab = b.dataset.tab; renderPanel(true); } };
    $('#panel').addEventListener('focusout', () => setTimeout(() => { if (UI.panelDirty && !panelBusy()) renderPanel(); }, 50));
    // تفويض الأحداث العامة: أي عنصر يحمل data-a ينفّذ أمراً
    document.addEventListener('click', e => {
      const b = e.target.closest('[data-a]'); if (!b || UI.mode !== 'host') return;
      const args = b.dataset.args ? JSON.parse(b.dataset.args) : [];
      run(b.dataset.a, args);
    });
    document.addEventListener('keydown', onKey);
    render(true);
  }

  function onKey(e) {
    if (UI.mode !== 'host') return;
    if (e.target.matches('input, textarea, select')) return;
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    const k = e.key.toLowerCase();
    const map = { n: 'newQuestion', 'ى': 'newQuestion', r: 'pick', 'ق': 'pick', c: 'correct', 'ؤ': 'correct', w: 'wrong', 'ص': 'wrong', h: 'togglePanel', 'ا': 'togglePanel', s: 'speak', 'س': 'speak', a: 'reveal', 'ش': 'reveal', m: 'toggleSound', 'ة': 'toggleSound' };
    if (k === ' ') { e.preventDefault(); run('timerToggle'); return; }
    if (k === 'escape') { A.closeOverlay(); TTS.stop(); return; }
    if (/^[1-8]$/.test(k)) { const q = curQ(); if (q) { const ord = orderOf(q); const i = Number(k) - 1; if (ord[i] != null) run('choose', [ord[i]]); } return; }
    if (k === '+' || k === '=') { run('addTime', [60]); return; }
    if (map[k]) { e.preventDefault(); run(map[k]); }
  }

  function renderTop() {
    if (UI.mode !== 'host' || !$('#qCount')) return;
    $('#qCount').textContent = '❓ ' + D.session.used.length + ' / ' + D.questions.length;
    const lc = $('#linkChip');
    if (Link.active) { lc.className = 'chip hide-sm link-on'; lc.textContent = '📱 ' + (Link.remotes ? 'جوال متصل (' + Link.remotes + ')' : 'بانتظار الجوال'); lc.title = 'PIN: ' + (Link.info && Link.info.pin); }
    else { lc.className = 'chip hide-sm'; lc.textContent = '💻 وضع محلي'; }
    const bs = $('#btnSound');
    bs.textContent = D.settings.sound.enabled ? '🔊' : '🔇';
    bs.classList.toggle('off', !D.settings.sound.enabled);
    $('#panel').classList.toggle('closed', !D.settings.panelOpen);
    $('#btnPanel').classList.toggle('off', !D.settings.panelOpen);
  }

  function renderStage(qChanged) {
    const el = $('#qarea'); if (!el) return;
    const q = curQ(), s = D.session, cur = byId(s.current);
    const timerHtml = '<div class="timer" id="timer"><svg viewBox="0 0 100 100"><circle class="trk" cx="50" cy="50" r="44" fill="none" stroke-width="9"/><circle class="prog" cx="50" cy="50" r="44" fill="none" stroke-width="9" stroke-dasharray="276.46" stroke-dashoffset="0"/></svg><div class="num" id="timerNum"></div></div>';
    if (!q) {
      el.innerHTML = '<div class="qmeta">' + timerHtml + '</div>' +
        '<div class="question empty qanim">اضغط «سؤال جديد» لبدء المسابقة 🎉<br><small style="font-size:.6em">الاختصارات: N سؤال · R سحب متسابق · C صح · W خطأ · مسافة للمؤقت · H إخفاء اللوحة</small></div>' +
        '<div class="stage-actions"><button class="btn gold big" data-a="newQuestion">▶ سؤال جديد</button></div>';
      return;
    }
    const ord = orderOf(q);
    const optsHtml = ord.map((oi, k) => {
      let cls = 'opt';
      if (s.revealed && oi === q.answer) cls += ' correct';
      else if (s.eliminated.includes(oi)) cls += ' wrong';
      else if (s.revealed) cls += ' dim';
      return '<button class="' + cls + '" data-a="choose" data-args="[' + oi + ']"><span class="L">' + LETTERS[k] + '</span><span>' + esc(q.options[oi]) + '</span></button>';
    }).join('');
    const who = cur ? '<span class="who" style="--who:' + styleOf(cur).color + '">🎤 يجيب الآن: ' + esc(cur.name) + '</span>'
      : '<span class="hint">' + (eligible().length ? (s.answered.length ? 'اسحب المجيب التالي 🎲' : 'اسحب متسابقاً للإجابة 🎲') : 'أجاب الجميع على هذا السؤال') + '</span>';
    el.innerHTML =
      '<div class="qmeta"><span class="cat">' + esc(q.cat) + '</span>' + timerHtml + '<span class="cat">السؤال ' + s.used.length + '</span></div>' +
      '<div class="question' + (qChanged ? ' qanim' : '') + '">' + esc(q.q) + '</div>' +
      '<div class="options' + (q.options.length > 4 ? ' many' : '') + '">' + optsHtml + '</div>' +
      '<div class="answering">' + who + '</div>' +
      (D.settings.panelOpen ? '' : '<div class="stage-actions"><button class="btn sm" data-a="pick">🎲 سحب</button><button class="btn sm ok" data-a="correct">✓ صح</button><button class="btn sm bad" data-a="wrong">✗ خطأ</button><button class="btn sm" data-a="newQuestion">⏭ التالي</button></div>');
  }

  function renderTimer() {
    const t = Timer;
    const num = $('#timerNum'), box = $('#timer');
    if (num && box) {
      num.textContent = fmtTime(t.remaining);
      const frac = t.total > 0 ? clamp(t.remaining / t.total, 0, 1) : 0;
      $('.prog', box).setAttribute('stroke-dashoffset', String(276.46 * (1 - frac)));
      box.classList.toggle('danger', t.remaining <= 10 && t.remaining > 0);
      box.classList.toggle('warn', t.remaining <= 20 && t.remaining > 10);
      box.classList.toggle('paused', !t.running && t.remaining > 0);
    }
    const pt = $('#pTimer'); if (pt) pt.textContent = fmtTime(t.remaining) + ' / ' + fmtTime(t.total);
    const pb = $('#pTimerBtn'); if (pb) pb.textContent = t.running ? '⏸ إيقاف مؤقت' : '▶ تشغيل';
  }

  function renderColumns() {
    const wrap = $('#columns'); if (!wrap) return;
    wrap.className = 'columns th-' + D.settings.theme;
    if (!D.contestants.length) { wrap.innerHTML = '<div class="empty-cols">لا يوجد متسابقون — أضفهم من لوحة التحكم 👥</div>'; return; }
    const empty = $('.empty-cols', wrap); if (empty) empty.remove();
    const maxAbs = Math.max(5, ...D.contestants.map(c => Math.abs(c.score)));
    const scale = maxAbs * 1.12;
    const existing = new Map($$('.col', wrap).filter(n => !n.classList.contains('leave')).map(n => [n.dataset.id, n]));
    D.contestants.forEach((c, idx) => {
      let n = existing.get(c.id);
      if (!n) {
        n = document.createElement('div');
        n.className = 'col enter'; n.dataset.id = c.id;
        n.innerHTML = '<div class="well"><div class="amt"></div><div class="adj"><button data-a="score" title="+1">+</button><button data-a="score" title="-1">−</button></div><div class="bar" style="height:0"></div></div><div class="name"></div>';
        wrap.appendChild(n);
        setTimeout(() => n.classList.remove('enter'), 500);
      }
      existing.delete(c.id);
      if (wrap.children[idx] !== n) wrap.insertBefore(n, wrap.children[idx] || null);
      const st = styleOf(c);
      const bar = $('.bar', n), amt = $('.amt', n);
      bar.className = 'bar p-' + st.pattern + (c.score < 0 ? ' negative' : '');
      n.style.setProperty('--c', st.color);
      const h = c.score > 0 ? clamp(c.score / scale * 86, 4, 86) : 3;
      requestAnimationFrame(() => { bar.style.height = h + '%'; });
      const txt = riyal(c.score);
      if (amt.textContent !== txt) { amt.textContent = txt; if (UI.bump === c.id) { amt.classList.remove('bump'); void amt.offsetWidth; amt.classList.add('bump'); } }
      amt.classList.toggle('neg', c.score < 0);
      $('.name', n).textContent = c.name;
      const adj = $$('.adj button', n);
      adj[0].dataset.args = JSON.stringify([c.id, 1]); adj[1].dataset.args = JSON.stringify([c.id, -1]);
      n.classList.toggle('answered', D.session.answered.includes(c.id));
      n.classList.toggle('current', D.session.current === c.id);
      n.classList.toggle('lit', UI.lit === c.id);
    });
    existing.forEach(n => { n.classList.add('leave'); setTimeout(() => n.remove(), 380); });
    UI.bump = null;
  }

  // ---------------------------------------------------------------- لوحة التحكم
  function panelBusy() {
    const a = document.activeElement;
    return a && $('#panel') && $('#panel').contains(a) && a.matches('input[type=text], input[type=number], input[type=search], textarea');
  }
  function renderPanel(force) {
    const body = $('#panelBody'); if (!body) return;
    if (!force && panelBusy()) { UI.panelDirty = true; return; }
    UI.panelDirty = false;
    $$('#tabs .tab').forEach(t => t.classList.toggle('active', t.dataset.tab === UI.tab));
    const scroll = body.scrollTop;
    const fn = { play: panelPlay, people: panelPeople, questions: panelQuestions, settings: panelSettings, look: panelLook, data: panelData }[UI.tab];
    body.innerHTML = fn();
    body.scrollTop = scroll;
    bindPanel(body);
    renderTimer();
  }

  function panelPlay() {
    const s = D.session, st = D.settings, q = curQ();
    const elig = eligible().length;
    return '' +
      '<div class="sec"><h4>🎮 سير المسابقة</h4>' +
      '<div class="grid2"><button class="btn gold big" data-a="newQuestion">⏭ سؤال جديد</button><button class="btn info big" data-a="pick"' + (q ? '' : '') + '>🎲 سحب ' + (s.answered.length ? 'التالي' : 'متسابق') + '</button>' +
      '<button class="btn ok big" data-a="correct">✓ صح (+' + st.correctPoints + ')</button><button class="btn bad big" data-a="wrong">✗ خطأ (−' + st.wrongPoints + ')</button></div>' +
      '<div class="grid3" style="margin-top:8px"><button class="btn sm" data-a="reveal">👁 إظهار الإجابة</button><button class="btn sm" data-a="speak">🔈 قراءة</button><button class="btn sm" data-a="stopSpeak">⏹ إيقاف القراءة</button></div>' +
      '<p class="note">متاح للسحب: <b>' + elig + '</b> من ' + D.contestants.length + (s.answered.length ? ' — أجاب: ' + s.answered.map(id => esc((byId(id) || {}).name)).join('، ') : '') + '<br>اضغط على أي خيار في الشاشة لتسجيل إجابة المتسابق الحالي تلقائياً.</p></div>' +

      '<div class="sec"><h4>⏱️ المؤقت <span id="pTimer" style="margin-inline-start:auto;font-variant-numeric:tabular-nums;direction:ltr"></span></h4>' +
      '<div class="grid2"><button class="btn" id="pTimerBtn" data-a="timerToggle"></button><button class="btn" data-a="timerReset">↺ إعادة</button></div>' +
      '<div class="grid4" style="margin-top:8px"><button class="btn sm" data-a="addTime" data-args="[30]">+30ث</button><button class="btn sm" data-a="addTime" data-args="[60]">+1د</button><button class="btn sm" data-a="addTime" data-args="[300]">+5د</button><button class="btn sm" data-a="addTime" data-args="[-30]">−30ث</button></div>' +
      '<div class="row" style="margin-top:8px"><input type="number" id="customMin" min="1" step="1" value="2" class="grow" style="max-width:90px"><span>دقيقة</span><button class="btn sm" id="btnAddCustom">➕ إضافة</button></div>' +
      '<label class="chk" style="margin-top:8px"><input type="checkbox" id="keepExtra" ' + (st.keepExtra ? 'checked' : '') + '><b>📌 تثبيت الوقت المضاف للأسئلة القادمة</b></label>' +
      '<div class="big-info">' + (st.keepExtra ? 'الإضافة <b>مستمرة</b>: كل وقت تضيفه يبقى في الأسئلة القادمة.' : 'الإضافة <b>للسؤال الحالي فقط</b>: تعود المدة للأساس في السؤال التالي.') +
      '<br>مدة السؤال القادم: <b>' + fmtDur(Timer.questionDuration()) + '</b> (الأساس ' + fmtDur(st.timerDefault) + (st.keepExtra && st.persistentExtra ? ' + مثبّت ' + fmtDur(st.persistentExtra) : '') + ')' +
      (st.persistentExtra ? ' <button class="btn xs" data-a="clearExtra">إلغاء المثبّت</button>' : '') + '</div></div>' +

      '<div class="sec"><h4>🔊 المؤثرات</h4><div class="grid2">' +
      Object.keys(SFX_NAMES).map(k => '<button class="btn sm" data-a="sfx" data-args=\'["' + k + '"]\'>' + ({ correct: '✅', wrong: '❌', win: '🏆', lose: '💔' }[k]) + ' ' + SFX_NAMES[k] + '</button>').join('') +
      '</div><div class="grid2" style="margin-top:8px"><button class="btn sm" data-a="toggleSound">' + (st.sound.enabled ? '🔇 كتم الكل' : '🔊 تشغيل الصوت') + '</button><button class="btn sm gold" data-a="endGame">🏁 إعلان الفائز</button></div></div>' +

      '<div class="sec"><h4>⌨️ الاختصارات</h4><p class="note"><span class="kbd">N</span> سؤال جديد · <span class="kbd">R</span> سحب · <span class="kbd">C</span> صح · <span class="kbd">W</span> خطأ · <span class="kbd">1-8</span> اختيار خيار · <span class="kbd">A</span> إظهار الإجابة · <span class="kbd">Space</span> المؤقت · <span class="kbd">+</span> دقيقة · <span class="kbd">S</span> قراءة · <span class="kbd">M</span> كتم · <span class="kbd">H</span> إخفاء اللوحة</p>' +
      '<div class="grid2"><button class="btn sm" data-a="resetSession">🔄 تصفير الجلسة</button><button class="btn sm" data-a="resetScores">0️⃣ تصفير النقاط</button></div></div>';
  }

  function panelPeople() {
    const s = D.session;
    return '<div class="sec"><h4>➕ إضافة متسابق (حتى أثناء اللعب)</h4><div class="row"><input type="text" id="newName" class="grow" placeholder="اسم المتسابق"><button class="btn gold" id="btnAddC">إضافة</button></div></div>' +
      '<div class="sec"><h4>👥 المتسابقون (' + D.contestants.length + ')</h4><div class="clist">' +
      D.contestants.map(c => {
        const st = styleOf(c);
        return '<div class="citem' + (s.answered.includes(c.id) ? ' answered' : '') + '" data-id="' + c.id + '">' +
          '<input type="color" data-f="color" value="' + st.color + '" title="لون العمود">' +
          '<input type="text" data-f="name" value="' + esc(c.name) + '">' +
          '<button class="btn xs bad" data-a="removeContestant" data-args=\'["' + c.id + '"]\' title="إزالة">✕</button>' +
          '<div class="sub"><div class="sc"><button class="btn xs" data-a="score" data-args=\'["' + c.id + '",-1]\'>−</button><input type="number" data-f="score" value="' + c.score + '"><button class="btn xs" data-a="score" data-args=\'["' + c.id + '",1]\'>+</button></div>' +
          '<select data-f="pattern">' + Object.keys(PATTERNS).map(p => '<option value="' + p + '"' + (st.pattern === p ? ' selected' : '') + '>' + PATTERNS[p] + '</option>').join('') + '</select>' +
          (c.style ? '<button class="btn xs" data-f="unstyle" title="العودة لثيم الأعمدة">↺ ثيم</button>' : '') +
          (s.current === c.id ? '<span class="chip">🎤 يجيب</span>' : s.answered.includes(c.id) ? '<span class="chip">✓ أجاب</span>' : '') +
          '</div></div>';
      }).join('') + '</div>' +
      '<p class="note">الإضافة والإزالة فورية ولا تؤثر على المؤقت أو السؤال الحالي. المتسابق الجديد يدخل السحب العشوائي مباشرة.</p>' +
      '<button class="btn sm" data-a="resetScores">0️⃣ تصفير كل النقاط</button></div>';
  }

  function panelQuestions() {
    const e = UI.editQ || { id: null, cat: '', q: '', options: ['', '', '', ''], answer: 0, link: false };
    UI.editQ = e;
    const cats = Array.from(new Set(D.questions.map(q => q.cat)));
    const f = UI.qFilter.trim(), fc = UI.qCat;
    const list = D.questions.filter(q => (!fc || q.cat === fc) && (!f || (q.q + ' ' + q.options.join(' ')).includes(f)));
    return '<div class="sec"><h4>' + (e.id ? '✏️ تعديل سؤال' : '➕ إضافة سؤال جديد') + '</h4>' +
      '<div class="field"><span>التصنيف</span><input type="text" id="qeCat" list="catList" value="' + esc(e.cat) + '" placeholder="مثال: العلوم"><datalist id="catList">' + cats.map(c => '<option value="' + esc(c) + '">').join('') + '</datalist></div>' +
      '<div class="field"><span>نص السؤال</span><textarea id="qeText" rows="2" placeholder="اكتب السؤال هنا">' + esc(e.q) + '</textarea></div>' +
      '<div class="row" style="margin-bottom:8px"><span class="note">عدد الخيارات</span><select id="qeCount" style="width:auto">' + [2, 3, 4, 5, 6, 7, 8].map(n => '<option' + (n === e.options.length ? ' selected' : '') + '>' + n + '</option>').join('') + '</select>' +
      '<label class="chk"><input type="checkbox" id="qeLink"' + (e.link ? ' checked' : '') + '>ربط بعدد المتسابقين (' + D.contestants.length + ')</label></div>' +
      '<div id="qeOpts">' + e.options.map((o, i) => '<div class="optrow"><input type="radio" name="qeAns" value="' + i + '"' + (i === e.answer ? ' checked' : '') + ' title="الإجابة الصحيحة"><span class="L">' + LETTERS[i] + '</span><input type="text" data-opt="' + i + '" value="' + esc(o) + '" placeholder="الخيار ' + LETTERS[i] + '"><span class="note">' + (i === e.answer ? '✓ صحيح' : '') + '</span></div>').join('') + '</div>' +
      '<p class="note">حدّد الدائرة بجانب الإجابة الصحيحة. يمكنك تفعيل «خلط ترتيب الخيارات» من الإعدادات لتوزيع الخيارات عشوائياً عند العرض.</p>' +
      '<div class="grid2"><button class="btn gold" id="qeSave">' + (e.id ? '💾 حفظ التعديل' : '➕ إضافة السؤال') + '</button><button class="btn" id="qeClear">' + (e.id ? 'إلغاء' : 'مسح الحقول') + '</button></div></div>' +

      '<div class="sec"><h4>📚 بنك الأسئلة (' + D.questions.length + ' — استُخدم ' + D.session.used.length + ')</h4>' +
      '<div class="row" style="margin-bottom:8px"><input type="search" id="qFilter" class="grow" placeholder="بحث..." value="' + esc(UI.qFilter) + '"><select id="qCat" style="width:auto"><option value="">كل التصنيفات</option>' + cats.map(c => '<option' + (c === fc ? ' selected' : '') + '>' + esc(c) + '</option>').join('') + '</select></div>' +
      '<div class="qlist">' + list.map(q => '<div class="qitem' + (D.session.used.includes(q.id) ? ' used' : '') + (q.id === D.session.currentId ? ' cur' : '') + '">' + esc(q.q) +
        '<div class="qa">✓ ' + esc(q.options[q.answer]) + '</div><div class="qtools"><span class="c">' + esc(q.cat) + (D.session.used.includes(q.id) ? ' · مستخدم' : '') + '</span>' +
        '<button class="btn xs" data-a="newQuestion" data-args=\'["' + q.id + '"]\'>▶ عرض</button><button class="btn xs" data-q-edit="' + q.id + '">✏️</button><button class="btn xs bad" data-q-del="' + q.id + '">🗑</button></div></div>').join('') +
      (list.length ? '' : '<p class="note">لا توجد نتائج</p>') + '</div>' +
      '<div class="grid2" style="margin-top:8px"><button class="btn sm" data-a="resetSession">🔄 تصفير الأسئلة المستخدمة</button><button class="btn sm" id="qRestore">↺ استعادة الـ100 الافتراضية</button></div></div>';
  }

  function panelSettings() {
    const st = D.settings, voices = TTS.voices();
    return '<div class="sec"><h4>⏱️ المؤقت</h4>' +
      '<div class="grid2"><label class="field"><span>المدة الأساسية (ثانية)</span><input type="number" min="5" data-set="timerDefault" value="' + st.timerDefault + '"></label>' +
      '<label class="field"><span>الوقت المثبّت الحالي</span><input type="text" disabled value="' + fmtDur(st.persistentExtra) + '"></label></div>' +
      '<label class="chk"><input type="checkbox" data-set="keepExtra"' + (st.keepExtra ? ' checked' : '') + '>تثبيت الوقت المضاف للأسئلة القادمة</label>' +
      '<label class="chk"><input type="checkbox" data-set="restartTimerOnPick"' + (st.restartTimerOnPick ? ' checked' : '') + '>بدء المؤقت تلقائياً عند سحب كل مجيب</label></div>' +

      '<div class="sec"><h4>💰 النقاط</h4><div class="grid2">' +
      '<label class="field"><span>الإجابة الصحيحة (+ريال)</span><input type="number" min="0" data-set="correctPoints" value="' + st.correctPoints + '"></label>' +
      '<label class="field"><span>الإجابة الخاطئة (−ريال)</span><input type="number" min="0" data-set="wrongPoints" value="' + st.wrongPoints + '"></label>' +
      '<label class="field"><span>الرصيد الابتدائي</span><input type="number" data-set="startScore" value="' + st.startScore + '"></label>' +
      '<label class="field"><span>هدف الفوز (0 = بلا هدف)</span><input type="number" min="0" data-set="target" value="' + st.target + '"></label></div>' +
      '<label class="chk"><input type="checkbox" data-set="shuffleOptions"' + (st.shuffleOptions ? ' checked' : '') + '>خلط ترتيب الخيارات عشوائياً عند عرض كل سؤال</label></div>' +

      '<div class="sec"><h4>🔊 المؤثرات الصوتية</h4>' +
      '<label class="chk"><input type="checkbox" data-set="sound.enabled"' + (st.sound.enabled ? ' checked' : '') + '><b>تشغيل المؤثرات</b></label>' +
      '<div class="grid2">' + [['correct', 'الإجابة الصحيحة'], ['wrong', 'الإجابة الخاطئة'], ['win', 'الفوز'], ['lose', 'الخسارة'], ['timeup', 'انتهاء الوقت'], ['tick', 'تكتكة السحب والعد'], ['pick', 'اختيار المتسابق']].map(x => '<label class="chk"><input type="checkbox" data-set="sound.' + x[0] + '"' + (st.sound[x[0]] !== false ? ' checked' : '') + '>' + x[1] + '</label>').join('') + '</div>' +
      '<label class="field"><span>مستوى الصوت</span><input type="range" min="0" max="1" step="0.05" data-set="sound.volume" value="' + st.sound.volume + '"></label></div>' +

      '<div class="sec"><h4>🗣️ قراءة الأسئلة</h4>' +
      (TTS.supported() ? '' : '<p class="note">⚠️ هذا المتصفح لا يدعم القراءة الصوتية.</p>') +
      '<label class="field"><span>الصوت (' + voices.length + ' متاح على هذا الجهاز)</span><select data-set="tts.voice"><option value="">تلقائي (عربي إن وُجد)</option>' +
      voices.map(v => '<option value="' + esc(v.name) + '"' + (v.name === st.tts.voice ? ' selected' : '') + '>' + esc(v.name) + ' — ' + esc(v.lang) + (String(v.lang).startsWith('ar') ? ' ⭐' : '') + '</option>').join('') + '</select></label>' +
      '<label class="field"><span>سرعة القراءة: <b id="rateVal">' + st.tts.rate + '×</b></span><input type="range" min="0.5" max="2" step="0.1" data-set="tts.rate" value="' + st.tts.rate + '"></label>' +
      '<label class="chk"><input type="checkbox" data-set="tts.autoRead"' + (st.tts.autoRead ? ' checked' : '') + '>قراءة كل سؤال جديد تلقائياً</label>' +
      '<label class="chk"><input type="checkbox" data-set="tts.readOptions"' + (st.tts.readOptions ? ' checked' : '') + '>قراءة الخيارات مع السؤال</label>' +
      '<div class="grid3"><button class="btn sm" data-a="speak">🔈 قراءة</button><button class="btn sm" data-a="speak">🔁 إعادة</button><button class="btn sm" data-a="stopSpeak">⏹ إيقاف</button></div>' +
      '<button class="btn sm wide" id="ttsTest" style="margin-top:6px">🎧 تجربة الصوت</button></div>' +

      '<div class="sec"><h4>📱 الجوال</h4><label class="chk"><input type="checkbox" data-set="remoteShowAnswer"' + (st.remoteShowAnswer ? ' checked' : '') + '>إظهار الإجابة الصحيحة على جوال المقدّم</label></div>';
  }

  function panelLook() {
    const cur = D.settings.theme;
    return '<div class="sec"><h4>🎨 ثيم الأعمدة (للجميع)</h4><div class="themes">' +
      Object.keys(THEMES).map(k => {
        const th = THEMES[k];
        return '<button class="theme-card' + (k === cur ? ' active' : '') + '" data-theme="' + k + '"><div class="pv">' +
          [40, 70, 55, 90].map((h, i) => '<div class="bar p-' + th.pattern + '" style="--c:' + th.palette[i] + ';height:' + h + '%"></div>').join('') + '</div>' + th.label + '</button>';
      }).join('') + '</div>' +
      '<button class="btn sm wide" id="clearStyles" style="margin-top:10px">↺ تطبيق الثيم على الجميع (إزالة التخصيص الفردي)</button></div>' +
      '<div class="sec"><h4>🧍 تخصيص عمود كل متسابق</h4><p class="note">من تبويب «المتسابقون» اختر لوناً ونمطاً مختلفاً لكل متسابق (سادة، متدرّج، مخطّط، منقّط، عملات، أوراق نقدية، زجاجي، نيون).</p>' +
      '<div class="grid2"><button class="btn sm" id="randStyles">🎲 أنماط عشوائية للجميع</button><button class="btn sm" data-tab-go="people">👥 فتح المتسابقين</button></div></div>';
  }

  function panelData() {
    const info = Link.info;
    let conn;
    if (Link.active && info) {
      conn = '<div class="big-info">✅ الخادم المحلي يعمل. افتح على الجوال تطبيق الأندرويد ← «تحكم عن بعد» وأدخل:<br>' +
        info.ips.map(ip => '📡 <b dir="ltr">' + ip + ':' + info.port + '</b>').join('<br>') +
        '<br>🔑 رمز الاقتران (PIN): <b style="font-size:20px;letter-spacing:3px">' + info.pin + '</b>' +
        '<br>أو من متصفح الجوال: <b dir="ltr">http://' + (info.ips[0] || 'IP') + ':' + info.port + '/?mode=remote</b>' +
        '<br>الأجهزة المتصلة الآن: <b>' + Link.remotes + '</b></div>';
    } else {
      conn = '<p class="note">للتحكم من الجوال شغّل نسخة الكمبيوتر عبر <b>start-windows.bat</b> أو تطبيق سطح المكتب (يشغّل خادماً محلياً تلقائياً)، ثم اتصل من الجوال بنفس شبكة الواي فاي.</p>';
    }
    return '<div class="sec"><h4>💾 تصدير واستيراد (ملف موحّد للكمبيوتر والأندرويد)</h4>' +
      '<p class="note">يشمل الملف: الأسئلة (' + D.questions.length + ')، المتسابقين والنتائج (' + D.contestants.length + ')، والإعدادات والثيمات وحالة الجلسة. استورده على الجهاز الآخر ليظهر مطابقاً تماماً.</p>' +
      '<div class="grid2"><button class="btn gold" id="btnExport">📤 تصدير</button><button class="btn info" id="btnImport">📥 استيراد</button></div>' +
      '<div class="grid2" style="margin-top:8px"><button class="btn sm" id="btnUndoImport">↶ التراجع عن آخر استيراد</button><button class="btn sm bad" id="btnFactory">⚠️ ضبط المصنع</button></div></div>' +
      '<div class="sec"><h4>📱 التحكم من الجوال (الشبكة المحلية)</h4>' + conn + '</div>' +
      '<div class="sec"><h4>🔀 وضع هذا الجهاز</h4><p class="note">الوضع الحالي: شاشة العرض والتحكم الكامل.</p><button class="btn sm wide" id="toRemote">📱 التحويل إلى «تحكم عن بعد» بجهاز آخر</button></div>';
  }

  function setPath(obj, path, val) { const p = path.split('.'); let o = obj; for (let i = 0; i < p.length - 1; i++) o = o[p[i]]; o[p[p.length - 1]] = val; }

  function bindPanel(body) {
    // إعدادات عامة
    $$('[data-set]', body).forEach(inp => {
      const ev = inp.type === 'range' ? 'input' : 'change';
      inp.addEventListener(ev, () => {
        const key = inp.dataset.set;
        let v = inp.type === 'checkbox' ? inp.checked : inp.type === 'number' || inp.type === 'range' ? Number(inp.value) : inp.value;
        if (key === 'keepExtra') { A.setKeepExtra(v); return; }
        if (key === 'timerDefault') v = Math.max(5, v || 60);
        setPath(D.settings, key, v);
        if (key === 'tts.rate') { const rv = $('#rateVal'); if (rv) rv.textContent = v + '×'; }
        save();
        if (key === 'timerDefault' && !Timer.running && !curQ()) Timer.reset(false);
        if (inp.type !== 'range') render();
      });
    });
    const keep = $('#keepExtra', body); if (keep) keep.onchange = () => A.setKeepExtra(keep.checked);
    const bc = $('#btnAddCustom', body); if (bc) bc.onclick = () => run('addTime', [Math.round((Number($('#customMin').value) || 0) * 60)]);
    const tt = $('#ttsTest', body); if (tt) tt.onclick = () => TTS.speak('مرحباً بكم في مسابقة من سيربح مئة ريال');

    // المتسابقون
    const addC = () => { const i = $('#newName'); run('addContestant', [i.value]); i.value = ''; i.focus(); };
    const ba = $('#btnAddC', body); if (ba) { ba.onclick = addC; $('#newName').onkeydown = e => { if (e.key === 'Enter') addC(); }; }
    $$('.citem', body).forEach(row => {
      const id = row.dataset.id, c = byId(id);
      $$('[data-f]', row).forEach(inp => {
        const f = inp.dataset.f;
        if (f === 'unstyle') { inp.onclick = () => { c.style = null; save(); render(); }; return; }
        inp.addEventListener(f === 'color' ? 'input' : 'change', () => {
          if (f === 'name') A.renameContestant(id, inp.value);
          else if (f === 'score') A.setScore(id, inp.value);
          else {
            const st = styleOf(c);
            c.style = { color: f === 'color' ? inp.value : (c.style && c.style.color) || null, pattern: f === 'pattern' ? inp.value : (c.style && c.style.pattern) || null };
            if (f === 'color') { renderColumns(); save(); } else { save(); render(); }
            void st;
          }
        });
      });
    });

    // الأسئلة
    if (UI.tab === 'questions') bindQuestionForm(body);

    // المظهر
    $$('[data-theme]', body).forEach(b => b.onclick = () => { D.settings.theme = b.dataset.theme; save(); render(); });
    const cs = $('#clearStyles', body); if (cs) cs.onclick = () => { D.contestants.forEach(c => c.style = null); save(); render(); };
    const rs = $('#randStyles', body); if (rs) rs.onclick = () => {
      const pats = Object.keys(PATTERNS), pal = THEMES.rainbow.palette.concat(THEMES.neon.palette);
      D.contestants.forEach(c => c.style = { color: pal[Math.floor(Math.random() * pal.length)], pattern: pats[Math.floor(Math.random() * pats.length)] });
      save(); render();
    };
    $$('[data-tab-go]', body).forEach(b => b.onclick = () => { UI.tab = b.dataset.tabGo; renderPanel(true); });

    // البيانات
    const be = $('#btnExport', body); if (be) be.onclick = exportFile;
    const bi = $('#btnImport', body); if (bi) bi.onclick = () => $('#fileInput').click();
    const bu = $('#btnUndoImport', body); if (bu) bu.onclick = () => {
      const raw = localStorage.getItem(BACKUP_KEY); if (!raw) { toast('لا توجد نسخة سابقة'); return; }
      if (confirm('استعادة البيانات كما كانت قبل آخر استيراد؟')) A.importData(JSON.parse(raw));
    };
    const bf = $('#btnFactory', body); if (bf) bf.onclick = () => {
      if (!confirm('سيتم حذف كل البيانات والعودة للإعدادات الافتراضية. متابعة؟ (يُنصح بالتصدير أولاً)')) return;
      try { localStorage.setItem(BACKUP_KEY, JSON.stringify(D)); } catch (e) { /* */ }
      D = defaultData(); Timer.reset(false); save(); render(true); toast('تمت إعادة الضبط');
    };
    const tr = $('#toRemote', body); if (tr) tr.onclick = () => setMode('remote');
  }

  function bindQuestionForm(body) {
    const e = UI.editQ;
    const sync = () => {
      e.cat = $('#qeCat').value; e.q = $('#qeText').value;
      $$('[data-opt]', body).forEach(i => { e.options[Number(i.dataset.opt)] = i.value; });
      const r = $('input[name=qeAns]:checked', body); if (r) e.answer = Number(r.value);
    };
    const setCount = n => {
      sync(); n = clamp(n, 2, 8);
      while (e.options.length < n) e.options.push('');
      e.options.length = n; if (e.answer >= n) e.answer = 0;
      renderPanel(true);
    };
    $('#qeCount').onchange = () => { e.link = false; setCount(Number($('#qeCount').value)); };
    $('#qeLink').onchange = ev => { e.link = ev.target.checked; if (e.link) setCount(D.contestants.length); else renderPanel(true); };
    $$('input[name=qeAns]', body).forEach(r => r.onchange = () => { sync(); renderPanel(true); });
    ['#qeCat', '#qeText'].forEach(s => $(s).addEventListener('input', sync));
    $$('[data-opt]', body).forEach(i => i.addEventListener('input', sync));
    $('#qeSave').onclick = () => {
      sync();
      const opts = e.options.map(o => o.trim());
      if (!e.q.trim()) { toast('اكتب نص السؤال', 'bad'); return; }
      if (opts.some(o => !o)) { toast('املأ جميع الخيارات', 'bad'); return; }
      const rec = { id: e.id || ('u' + uid()), cat: e.cat.trim() || 'عام', q: e.q.trim(), options: opts, answer: e.answer };
      const idx = D.questions.findIndex(q => q.id === e.id);
      if (idx >= 0) D.questions[idx] = rec; else D.questions.push(rec);
      UI.editQ = { id: null, cat: rec.cat, q: '', options: Array(opts.length).fill(''), answer: 0, link: e.link };
      save(); render(); renderPanel(true);
      toast(idx >= 0 ? '💾 تم حفظ التعديل' : '➕ أُضيف السؤال (' + D.questions.length + ')', 'ok');
      setTimeout(() => { const t = $('#qeText'); if (t) t.focus(); }, 30);
    };
    $('#qeClear').onclick = () => { UI.editQ = null; renderPanel(true); };
    $('#qFilter').oninput = ev => { UI.qFilter = ev.target.value; const pos = ev.target.selectionStart; renderPanel(true); const f = $('#qFilter'); f.focus(); f.setSelectionRange(pos, pos); };
    $('#qCat').onchange = ev => { UI.qCat = ev.target.value; renderPanel(true); };
    $$('[data-q-edit]', body).forEach(b => b.onclick = () => {
      const q = D.questions.find(x => x.id === b.dataset.qEdit);
      UI.editQ = { id: q.id, cat: q.cat, q: q.q, options: q.options.slice(), answer: q.answer, link: false };
      renderPanel(true); $('#panelBody').scrollTop = 0;
    });
    $$('[data-q-del]', body).forEach(b => b.onclick = () => {
      const q = D.questions.find(x => x.id === b.dataset.qDel);
      if (!confirm('حذف السؤال: «' + q.q + '»؟')) return;
      D.questions = D.questions.filter(x => x.id !== q.id);
      D.session.used = D.session.used.filter(x => x !== q.id);
      if (D.session.currentId === q.id) { D.session.currentId = null; D.session.order = null; }
      save(); render();
    });
    $('#qRestore').onclick = () => {
      const have = new Set(D.questions.map(q => q.id));
      const missing = (window.DEFAULT_QUESTIONS || []).filter(q => !have.has(q.id));
      missing.forEach(q => D.questions.push({ id: q.id, cat: q.cat, q: q.q, options: q.options.slice(), answer: q.answer }));
      save(); render(); toast(missing.length ? 'أُعيد ' + missing.length + ' سؤال افتراضي' : 'جميع الأسئلة الافتراضية موجودة');
    };
  }

  // ---------------------------------------------------------------- تصدير/استيراد الملفات
  function exportFile() {
    const json = JSON.stringify(exportPayload(), null, 2);
    const d = new Date();
    const name = 'quiz100-' + d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0') + '-' + String(d.getHours()).padStart(2, '0') + String(d.getMinutes()).padStart(2, '0') + '.json';
    if (Bridge && Bridge.saveFile) { Bridge.saveFile(name, json); return; }
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([json], { type: 'application/json' }));
    a.download = name; document.body.appendChild(a); a.click();
    setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
    toast('📤 تم تصدير الملف: ' + name, 'ok');
  }
  // يُستدعى من الأندرويد عند فتح ملف .json من مدير الملفات
  window.__importText = function (text) {
    let obj;
    try { obj = JSON.parse(text); } catch (e) { toast('الملف ليس JSON صالحاً', 'bad'); return; }
    if (UI.mode === 'remote') R.importLocal(obj);
    else if (UI.mode === 'host') { if (confirm('استيراد الملف المفتوح واستبدال البيانات الحالية؟')) A.importData(obj); }
    else { localStorage.setItem(MODE_KEY, 'host'); start(); if (confirm('استيراد الملف المفتوح؟')) A.importData(obj); }
  };
  window.__fileSaved = function (ok) { toast(ok ? '📤 تم حفظ ملف التصدير' : 'لم يُحفظ الملف', ok ? 'ok' : 'bad'); };
  function onFilePicked(ev) {
    const f = ev.target.files && ev.target.files[0]; ev.target.value = '';
    if (!f) return;
    const rd = new FileReader();
    rd.onload = () => {
      let obj;
      try { obj = JSON.parse(rd.result); } catch (e) { toast('الملف ليس JSON صالحاً', 'bad'); return; }
      if (UI.mode === 'remote') { R.importLocal(obj); return; }
      if (confirm('سيتم استبدال البيانات الحالية بمحتوى الملف. متابعة؟')) A.importData(obj);
    };
    rd.readAsText(f, 'utf-8');
  }

  // ================================================================ وضع التحكم عن بعد (الجوال)
  const R = {
    cfg: (() => { try { return JSON.parse(localStorage.getItem(REMOTE_KEY)) || {}; } catch (e) { return {}; } })(),
    es: null, state: null, online: false, base: '', revealMine: true,
    saveCfg() { localStorage.setItem(REMOTE_KEY, JSON.stringify(this.cfg)); },
    normBase(addr) {
      addr = String(addr || '').trim(); if (!addr) return '';
      if (!/^https?:\/\//i.test(addr)) addr = 'http://' + addr;
      if (!/:\d+(\/|$)/.test(addr.replace(/^https?:\/\//, ''))) addr = addr.replace(/\/$/, '') + ':8100';
      return addr.replace(/\/$/, '');
    },
    connect() {
      this.disconnect();
      this.base = this.normBase(this.cfg.addr) || (/^https?:$/.test(location.protocol) ? location.origin : '');
      if (!this.base) { renderRemote(); return; }
      const url = this.base + '/api/events?role=remote&pin=' + encodeURIComponent(this.cfg.pin || '');
      this.es = new EventSource(url);
      this.es.onopen = () => { this.online = true; renderRemote(); };
      this.es.onerror = () => { this.online = false; renderRemoteStatus(); };
      this.es.addEventListener('state', e => { try { this.state = JSON.parse(e.data); } catch (err) { return; } this.online = true; renderRemote(); });
      this.es.addEventListener('denied', () => { this.disconnect(); toast('رمز PIN غير صحيح', 'bad'); renderRemote(); });
    },
    disconnect() { if (this.es) { this.es.close(); this.es = null; } this.online = false; },
    async send(cmd, args) {
      if (!this.base) return;
      SFX.ensure();
      try {
        const r = await fetch(this.base + '/api/cmd?pin=' + encodeURIComponent(this.cfg.pin || ''), { method: 'POST', headers: { 'Content-Type': 'text/plain;charset=utf-8' }, body: JSON.stringify({ cmd: cmd, args: args || [] }) });
        const j = await r.json();
        if (!j.ok) toast(j.error || 'لم يُنفَّذ الأمر', 'bad');
        else if (!j.delivered) toast('شاشة العرض غير مفتوحة على الكمبيوتر', 'bad');
        if (navigator.vibrate) navigator.vibrate(15);
      } catch (e) { toast('تعذّر الاتصال بالكمبيوتر', 'bad'); }
    },
    async pullFull() {
      try {
        await this.send('syncFull', []);
        await new Promise(res => setTimeout(res, 700));
        const r = await fetch(this.base + '/api/full?pin=' + encodeURIComponent(this.cfg.pin || ''), { cache: 'no-store' });
        const j = await r.json();
        if (!j || !j.data) { toast('لا توجد بيانات على الكمبيوتر بعد', 'bad'); return; }
        const nd = normalize(j);
        if (!confirm('نسخ بيانات الكمبيوتر (' + nd.questions.length + ' سؤال، ' + nd.contestants.length + ' متسابق) إلى هذا الجهاز؟ ستُستبدل بياناته المحلية.')) return;
        try { localStorage.setItem(BACKUP_KEY, JSON.stringify(D)); } catch (e) { /* */ }
        D = nd; localStorage.setItem(STORE_KEY, JSON.stringify(D));
        toast('📥 أصبحت بيانات الجوال مطابقة للكمبيوتر', 'ok');
      } catch (e) { toast('تعذّر جلب البيانات: ' + e.message, 'bad'); }
    },
    pushFull() {
      if (!confirm('إرسال بيانات هذا الجهاز (' + D.questions.length + ' سؤال، ' + D.contestants.length + ' متسابق) لتحل محل بيانات الكمبيوتر؟')) return;
      this.send('importData', [exportPayload()]);
    },
    importLocal(obj) {
      try {
        const nd = normalize(obj);
        if (!confirm('استيراد الملف إلى هذا الجهاز؟')) return;
        D = nd; localStorage.setItem(STORE_KEY, JSON.stringify(D));
        toast('📥 تم الاستيراد إلى الجوال', 'ok');
        if (this.online && confirm('هل تريد أيضاً إرسال البيانات المستوردة إلى الكمبيوتر الآن؟')) this.send('importData', [exportPayload()]);
      } catch (e) { toast('تعذّر الاستيراد: ' + e.message, 'bad'); }
    }
  };

  function buildRemote() {
    const app = $('#app');
    app.className = 'remote';
    app.innerHTML = '<div class="r-wrap"><div class="r-head"><div class="brand"><img class="logo" src="icon.svg" alt=""><span>تحكم <b>100 ريال</b></span></div><span id="rStatus" class="chip"></span></div>' +
      '<div class="sec" id="rConn"><h4>🔗 الاتصال بالكمبيوتر</h4>' +
      '<label class="field"><span>عنوان الكمبيوتر (يظهر في تبويب «البيانات» على الكمبيوتر)</span><input type="text" id="rAddr" dir="ltr" placeholder="192.168.1.10:8100" value="' + esc(R.cfg.addr || (/^https?:$/.test(location.protocol) ? location.host : '')) + '"></label>' +
      '<label class="field"><span>رمز الاقتران PIN</span><input type="number" id="rPin" dir="ltr" inputmode="numeric" placeholder="1234" value="' + esc(R.cfg.pin || '') + '"></label>' +
      '<div class="grid2"><button class="btn gold" id="rGo">اتصال</button><button class="btn" id="rToggleConn">إخفاء</button></div></div>' +
      '<div id="rDyn"></div>' +
      '<div class="sec"><h4>💾 البيانات</h4><div class="grid1"><button class="btn sm" id="rPull">⬇️ نسخ بيانات الكمبيوتر للجوال</button><button class="btn sm" id="rPush">⬆️ إرسال بيانات الجوال للكمبيوتر</button>' +
      '<button class="btn sm" id="rExport">📤 تصدير ملف</button><button class="btn sm" id="rImport">📥 استيراد ملف</button></div>' +
      '<p class="note">نفس صيغة الملف على الكمبيوتر والأندرويد.</p><button class="btn sm wide" id="rToHost">🖥️ التشغيل الكامل على هذا الجهاز (بدون كمبيوتر)</button></div></div>';
    $('#rGo').onclick = () => {
      R.cfg.addr = $('#rAddr').value.trim(); R.cfg.pin = $('#rPin').value.trim(); R.saveCfg();
      R.connect(); toast('جارٍ الاتصال...');
    };
    $('#rToggleConn').onclick = () => $('#rConn').classList.add('hidden');
    $('#rPull').onclick = () => R.pullFull();
    $('#rPush').onclick = () => R.pushFull();
    $('#rExport').onclick = exportFile;
    $('#rImport').onclick = () => $('#fileInput').click();
    $('#rToHost').onclick = () => setMode('host');
    $('#rDyn').addEventListener('click', e => {
      const b = e.target.closest('[data-r]'); if (!b) return;
      const args = b.dataset.args ? JSON.parse(b.dataset.args) : [];
      if (b.dataset.r === 'removeContestant' && !confirm('إزالة ' + b.dataset.name + '؟')) return;
      if (b.dataset.r === 'local:add') { const n = $('#rNewName'); R.send('addContestant', [n.value]); n.value = ''; return; }
      if (b.dataset.r === 'local:custom') { R.send('addTime', [Math.round((Number($('#rCustom').value) || 0) * 60)]); return; }
      if (b.dataset.r === 'local:conn') { $('#rConn').classList.toggle('hidden'); return; }
      R.send(b.dataset.r, args);
    });
    $('#rDyn').addEventListener('change', e => { if (e.target.id === 'rKeep') R.send('setKeepExtra', [e.target.checked]); });
    if (R.cfg.pin && (R.cfg.addr || /^https?:$/.test(location.protocol))) R.connect();
    renderRemote();
  }

  function renderRemoteStatus() {
    const s = $('#rStatus'); if (!s) return;
    s.innerHTML = '<span class="status-dot' + (R.online ? ' on' : '') + '"></span> ' + (R.online ? 'متصل' : 'غير متصل');
  }

  function renderRemote() {
    renderRemoteStatus();
    const dyn = $('#rDyn'); if (!dyn) return;
    const a = document.activeElement;
    if (a && dyn.contains(a) && a.matches('input[type=text], input[type=number]')) return; // لا نقاطع الكتابة
    const st = R.state;
    if (R.online && st) $('#rConn').classList.add('hidden');
    if (!st) { dyn.innerHTML = '<div class="sec"><p class="note">' + (R.base ? 'بانتظار بيانات شاشة العرض... تأكد أن شاشة المسابقة مفتوحة على الكمبيوتر.' : 'أدخل عنوان الكمبيوتر ورمز PIN ثم اضغط «اتصال».') + '</p></div>'; return; }
    const q = st.q, t = st.timer;
    const qHtml = q ? '<div class="r-q">' + esc(q.text) + '</div><div class="r-opts">' + q.options.map((o, k) => {
      let cls = 'opt';
      if (q.revealed && o.i === q.answer) cls += ' correct'; else if (q.eliminated.includes(o.i)) cls += ' wrong';
      if (st.showAnswer && o.i === q.answer) cls += ' is-answer';
      return '<button class="' + cls + '" data-r="choose" data-args="[' + o.i + ']"><span class="L">' + LETTERS[k] + '</span>' + esc(o.t) + '</button>';
    }).join('') + '</div><p class="note">' + esc(q.cat) + ' · السؤال ' + st.used + ' من ' + st.totalQ + (st.showAnswer ? ' · الإطار الأخضر = الإجابة الصحيحة (يظهر لك فقط)' : '') + '</p>'
      : '<p class="note">لا يوجد سؤال معروض حالياً.</p>';
    const cur = st.contestants.find(c => c.current);
    dyn.innerHTML =
      '<div class="sec"><div class="r-timer"><div><div class="t' + (t.remaining <= 10 && t.remaining > 0 ? ' danger' : '') + '">' + fmtTime(t.remaining) + '</div><div class="note">من ' + fmtTime(t.total) + (t.running ? ' · يعمل' : ' · متوقف') + (t.timeUp ? ' · انتهى!' : '') + '</div></div>' +
      '<div class="grid2" style="flex:1;max-width:260px"><button class="btn ' + (t.running ? '' : 'gold') + '" data-r="timerToggle">' + (t.running ? '⏸ إيقاف' : '▶ تشغيل') + '</button><button class="btn" data-r="timerReset">↺ إعادة</button></div></div>' +
      '<div class="grid4" style="margin-top:8px"><button class="btn sm" data-r="addTime" data-args="[30]">+30ث</button><button class="btn sm" data-r="addTime" data-args="[60]">+1د</button><button class="btn sm" data-r="addTime" data-args="[300]">+5د</button><button class="btn sm" data-r="addTime" data-args="[-30]">−30ث</button></div>' +
      '<div class="row" style="margin-top:8px"><input type="number" id="rCustom" value="2" min="1" style="max-width:80px"><span>دقيقة</span><button class="btn sm" data-r="local:custom">➕ إضافة</button></div>' +
      '<label class="chk"><input type="checkbox" id="rKeep"' + (st.keepExtra ? ' checked' : '') + '><b>📌 تثبيت الإضافة للأسئلة القادمة</b></label>' +
      '<p class="note">مدة السؤال القادم: ' + fmtDur(st.nextDuration) + (st.persistentExtra ? ' (منها ' + fmtDur(st.persistentExtra) + ' مثبّتة) <button class="btn xs" data-r="clearExtra">إلغاء</button>' : '') + '</p></div>' +

      '<div class="sec">' + qHtml + '</div>' +

      '<div class="sec"><div class="r-big">' +
      '<button class="btn gold" data-r="newQuestion">⏭ سؤال جديد</button><button class="btn info" data-r="pick"' + (st.picking ? ' disabled' : '') + '>🎲 ' + (st.picking ? 'جارٍ السحب...' : 'سحب متسابق') + '</button>' +
      '<button class="btn ok" data-r="correct">✓ صح</button><button class="btn bad" data-r="wrong">✗ خطأ</button></div>' +
      '<p class="note" style="text-align:center;margin:8px 0 0">' + (cur ? '🎤 يجيب الآن: <b>' + esc(cur.name) + '</b>' : 'لا يوجد مجيب حالياً') + '</p>' +
      '<div class="grid3" style="margin-top:8px"><button class="btn sm" data-r="reveal">👁 الإجابة</button><button class="btn sm" data-r="speak">🔈 قراءة</button><button class="btn sm" data-r="stopSpeak">⏹ إيقاف</button></div></div>' +

      '<div class="sec"><h4>🔊 المؤثرات <button class="btn xs" style="margin-inline-start:auto" data-r="toggleSound">' + (st.sound ? '🔊 مفعّل' : '🔇 مكتوم') + '</button></h4><div class="grid4">' +
      '<button class="btn sm" data-r="sfx" data-args=\'["correct"]\'>✅ صح</button><button class="btn sm" data-r="sfx" data-args=\'["wrong"]\'>❌ خطأ</button><button class="btn sm" data-r="sfx" data-args=\'["win"]\'>🏆 فوز</button><button class="btn sm" data-r="sfx" data-args=\'["lose"]\'>💔 خسارة</button></div>' +
      '<div class="grid2" style="margin-top:8px"><button class="btn sm" data-r="togglePanel">☰ ' + (st.panelOpen ? 'إخفاء' : 'إظهار') + ' لوحة الكمبيوتر</button><button class="btn sm gold" data-r="endGame">🏁 إعلان الفائز</button></div></div>' +

      '<div class="sec"><h4>👥 المتسابقون (' + st.contestants.length + ')</h4>' +
      st.contestants.map(c => '<div class="r-contestant' + (c.answered ? ' answered' : '') + (c.current ? ' current' : '') + '"><span class="dot" style="background:' + c.color + '"></span><span class="n">' + esc(c.name) + (c.answered ? ' ✓' : '') + (c.current ? ' 🎤' : '') + '</span>' +
        '<button class="btn sm" data-r="score" data-args=\'["' + c.id + '",-1]\'>−</button><span class="s">' + riyal(c.score) + '</span><button class="btn sm" data-r="score" data-args=\'["' + c.id + '",1]\'>+</button>' +
        '<button class="btn xs bad" title="إزالة" data-r="removeContestant" data-name="' + esc(c.name) + '" data-args=\'["' + c.id + '"]\'>✕</button></div>').join('') +
      '<div class="row"><input type="text" id="rNewName" class="grow" placeholder="اسم متسابق جديد"><button class="btn gold sm" data-r="local:add">➕ إضافة</button></div>' +
      '<div class="grid2" style="margin-top:8px"><button class="btn sm" data-r="resetSession">🔄 تصفير الجلسة</button><button class="btn sm" data-r="local:conn">🔗 إعدادات الاتصال</button></div></div>';
  }

  // ================================================================ اختيار الوضع والتشغيل
  function setMode(m) {
    localStorage.setItem(MODE_KEY, m);
    const u = new URL(location.href); u.searchParams.delete('mode');
    location.href = u.toString().replace(/\?$/, '');
  }

  function chooser() {
    const app = $('#app');
    app.className = '';
    app.innerHTML = '<div class="center-screen"><div class="mode-card"><img class="logo" src="icon.svg" alt=""><h1>من سيربح <span style="color:var(--gold)">100 ريال</span></h1><p class="note">اختر طريقة استخدام هذا الجهاز (يمكن تغييرها لاحقاً)</p>' +
      '<button class="mode-btn" data-m="host"><b>🖥️ تشغيل المسابقة كاملة هنا</b><span>شاشة العرض + لوحة التحكم + كل الإعدادات على هذا الجهاز.</span></button>' +
      '<button class="mode-btn" data-m="remote"><b>📱 تحكم عن بعد بشاشة الكمبيوتر</b><span>اتصل بنسخة الكمبيوتر عبر الواي فاي: سؤال جديد، سحب، صح/خطأ، المؤقت، المؤثرات.</span></button></div></div>';
    $$('[data-m]', app).forEach(b => b.onclick = () => { localStorage.setItem(MODE_KEY, b.dataset.m); start(); });
  }

  function start() {
    const qm = new URLSearchParams(location.search).get('mode');
    let mode = qm || localStorage.getItem(MODE_KEY);
    if (!mode) {
      // الكمبيوتر: يبدأ مباشرة كشاشة عرض. الأندرويد: يسأل أول مرة.
      if (Bridge) { chooser(); return; }
      mode = 'host';
    }
    UI.mode = mode === 'remote' ? 'remote' : 'host';
    if (UI.mode === 'remote') buildRemote();
    else { Timer.reset(false); buildHost(); Link.init(); }
  }

  $('#fileInput').addEventListener('change', onFilePicked);
  document.addEventListener('pointerdown', () => SFX.ensure(), { once: true });
  window.addEventListener('beforeunload', () => TTS.stop());
  window.Quiz = { A: A, get data() { return D; }, run: run, Timer: Timer, setMode: setMode }; // للاختبار
  start();
})();
