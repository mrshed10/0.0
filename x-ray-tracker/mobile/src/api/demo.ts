/**
 * On-device demo engine: same interface as the server API, no network needed.
 * Data is fake but deterministic (same input → same result) so the app can be
 * tried right after installing the APK. Points and monitored accounts are kept
 * on the phone, and monitored accounts "change" over time so the log fills up.
 */
import AsyncStorage from '@react-native-async-storage/async-storage';
import { ApiError, emitPoints } from './client';
import type {
  FakeReason, FollowerAuditResult, HashtagAnalysis, InspectResult, MonitorDetail, MonitorEntry, MonitorEvent,
  ProfileField, Usage, XTweet, XUser,
} from './types';

// ------------------------------------------------------------------ helpers

function hash(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

function rng(seed: string) {
  let a = hash(seed);
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const pick = <T,>(r: () => number, arr: T[]) => arr[Math.floor(r() * arr.length)];
const delay = (min = 350, max = 900) => new Promise((res) => setTimeout(res, min + Math.random() * (max - min)));
const clean = (u: string) => u.trim().replace(/^@+/, '');
const HOUR = 3_600_000;
const DAY = 24 * HOUR;

const NAMES = ['عبدالله', 'سارة', 'محمد', 'نورة', 'فهد', 'ريم', 'خالد', 'لمى', 'سلطان', 'هيفاء', 'تركي', 'العنود', 'ناصر', 'دانة', 'فيصل', 'جود'];
const FAMILY = ['العتيبي', 'القحطاني', 'الشهري', 'الغامدي', 'الدوسري', 'الحربي', 'المطيري', 'الزهراني', 'السبيعي', 'العنزي'];
const CITIES = ['الرياض', 'جدة', 'الدمام', 'مكة المكرمة', 'المدينة المنورة', 'أبها', 'الخبر', 'تبوك', ''];
const BIOS = ['مهتم بالتقنية والبيانات', 'كاتب ومحلل', 'حساب شخصي', 'رياضة | سفر | قهوة ☕', 'رائد أعمال', 'مصوّر 📷', 'طالب جامعي', ''];
const WORDS = ['السعودية', 'الرياض', 'تقنية', 'كرة', 'قهوة', 'عمل', 'سفر', 'كتاب', 'الذكاء_الاصطناعي', 'رؤية2030'];

function avatar(seed: string) {
  return `https://i.pravatar.cc/150?u=${encodeURIComponent(seed)}`;
}

function makeUser(username: string, variant = 0): XUser {
  const r = rng(`user:${username.toLowerCase()}`);
  const first = pick(r, NAMES);
  const last = pick(r, FAMILY);
  const created = new Date(Date.UTC(2009 + Math.floor(r() * 14), Math.floor(r() * 12), 1 + Math.floor(r() * 27), Math.floor(r() * 24), Math.floor(r() * 60), Math.floor(r() * 60)));
  const baseBio = pick(r, BIOS);
  const baseCity = pick(r, CITIES);
  const v = rng(`variant:${username.toLowerCase()}:${variant}`);
  return {
    id: String(hash(username.toLowerCase())),
    username,
    name: variant && v() < 0.3 ? `${first} ${last} ✨` : `${first} ${last}`,
    avatarUrl: avatar(username.toLowerCase()),
    hasDefaultAvatar: false,
    bio: variant && v() < 0.5 ? pick(v, BIOS) : baseBio,
    url: variant && v() < 0.3 ? `https://linktr.ee/${username}` : null,
    location: variant && v() < 0.4 ? pick(v, CITIES) : baseCity,
    createdAt: created.toISOString(),
    birthDate: r() < 0.35 ? `${1975 + Math.floor(r() * 30)}-${String(1 + Math.floor(r() * 12)).padStart(2, '0')}-${String(1 + Math.floor(r() * 28)).padStart(2, '0')}` : null,
    followersCount: Math.floor(200 + r() * 80000),
    followingCount: Math.floor(50 + r() * 1500),
    tweetsCount: Math.floor(100 + r() * 30000),
    verified: r() < 0.25,
    isProtected: false,
  };
}

function randomHandle(r: () => number) {
  const base = ['abu', 'um', 'sa', 'ksa', 'najd', 'hijaz', 'riyadh', 'x', 'the', 'real'];
  return `${pick(r, base)}_${Math.floor(r() * 1e5).toString(36)}`;
}

// ------------------------------------------------------------------ points (local)

const COSTS: Record<string, number> = { hashtag_analyze: 10, follower_audit: 15, tweet_inspect: 5, monitor_add: 20, monitor_view: 0 };
const ALLOWANCE = 100;
const today = () => new Date().toISOString().slice(0, 10);

async function readUsage(): Promise<Record<string, number>> {
  const raw = await AsyncStorage.getItem(`xray.demo.usage.${today()}`);
  return raw ? JSON.parse(raw) : {};
}

async function charge(feature: string) {
  const cost = COSTS[feature] ?? 0;
  const u = await readUsage();
  const used = Object.values(u).reduce((a, b) => a + b, 0);
  if (used + cost > ALLOWANCE) {
    emitPoints(ALLOWANCE - used, ALLOWANCE);
    throw new ApiError(429, 'daily_points_exhausted');
  }
  u[feature] = (u[feature] ?? 0) + cost;
  await AsyncStorage.setItem(`xray.demo.usage.${today()}`, JSON.stringify(u));
  emitPoints(ALLOWANCE - used - cost, ALLOWANCE);
  return async () => {
    u[feature] -= cost;
    await AsyncStorage.setItem(`xray.demo.usage.${today()}`, JSON.stringify(u));
    emitPoints(ALLOWANCE - used, ALLOWANCE);
  };
}

async function charged<T>(feature: string, fn: () => Promise<T>): Promise<T> {
  const refund = await charge(feature);
  try {
    return await fn();
  } catch (e) {
    await refund();
    throw e;
  }
}

function assertUser(username: string) {
  if (!/^[A-Za-z0-9_]{1,15}$/.test(username)) throw new ApiError(400, 'invalid_input');
  if (username.toLowerCase() === 'notfound') throw new ApiError(404, 'user_not_found');
}

// ------------------------------------------------------------------ tab 1: hashtag

function hashtagCorpus(tag: string): XTweet[] {
  const r = rng(`tag:${tag}`);
  let t = Date.UTC(2013 + Math.floor(r() * 10), Math.floor(r() * 12), 1 + Math.floor(r() * 27), Math.floor(r() * 24), Math.floor(r() * 60), Math.floor(r() * 60));
  const out: XTweet[] = [];
  const authors = Array.from({ length: 14 }, () => randomHandle(r));
  const openers = [`أطلق اليوم وسم #${tag} 🎉 شاركونا آراءكم`, `ما رأيكم في #${tag}؟ 🤔`, `بداية جميلة لـ #${tag} 👏`];
  for (let i = 0; i < 14; i++) {
    const author = makeUser(authors[i]);
    const id = String(1.6e18 + hash(tag + i));
    out.push({
      id,
      text: i === 0 ? pick(r, openers) : pick(r, [`أتفق تماماً #${tag}`, `#${tag} موضوع مهم 👍`, `متابع للنقاش في #${tag}`, `رأيي الشخصي حول #${tag} ...`]),
      createdAt: new Date(t).toISOString(),
      url: `https://x.com/${author.username}/status/${id}`,
      author,
      likeCount: Math.floor(r() * 500),
      retweetCount: Math.floor(r() * 100),
      replyCount: Math.floor(r() * 40),
    });
    t += Math.floor(20_000 + r() * 900_000);
  }
  return out;
}

async function analyzeHashtag(raw: string): Promise<HashtagAnalysis> {
  const tag = raw.trim().replace(/^#+/, '').replace(/\s+/g, '_');
  if (!tag) throw new ApiError(400, 'invalid_hashtag');
  return charged('hashtag_analyze', async () => {
    await delay(900, 1800);
    const [first, ...rest] = hashtagCorpus(tag).map((t, i) => ({
      rank: i,
      user: t.author,
      firstTweet: { id: t.id, text: t.text, createdAt: t.createdAt, url: t.url },
    }));
    return {
      hashtag: tag,
      launcher: first,
      firstParticipants: rest.slice(0, 10).map((p, i) => ({ ...p, rank: i + 1 })),
      meta: { providerCalls: 0, analyzedTweets: 14, note: 'demo' },
    };
  });
}

// ------------------------------------------------------------------ tab 2: follower audit

async function auditFollowers(raw: string): Promise<FollowerAuditResult> {
  const username = clean(raw);
  assertUser(username);
  return charged('follower_audit', async () => {
    await delay(900, 1800);
    const account = makeUser(username);
    const r = rng(`audit:${username.toLowerCase()}`);
    const sampleSize = Math.min(400, account.followersCount);
    const fakeShare = 0.08 + r() * 0.45;
    const inactiveShare = 0.05 + r() * 0.2;
    const fake = Math.round(sampleSize * fakeShare);
    const inactive = Math.round(sampleSize * inactiveShare);
    const real = Math.max(sampleSize - fake - inactive, 0);
    const pct = (x: number) => Math.round((x / (sampleSize || 1)) * 1000) / 10;
    const reasonCounts: Record<FakeReason, number> = {
      defaultAvatar: Math.round(fake * (0.5 + r() * 0.4)),
      newAccount: Math.round(fake * (0.3 + r() * 0.5)),
      noTweets: Math.round(fake * (0.4 + r() * 0.4) + inactive),
      badFollowRatio: Math.round(fake * (0.3 + r() * 0.5)),
      emptyBio: Math.round(fake * 0.8 + real * 0.2),
      digitHeavyHandle: Math.round(fake * (0.2 + r() * 0.5)),
    };
    const allReasons = Object.keys(reasonCounts) as FakeReason[];
    const flaggedSamples = Array.from({ length: Math.min(10, fake) }, (_, i) => {
      const fr = rng(`flag:${username}:${i}`);
      const handle = `user${Math.floor(fr() * 1e9)}`;
      const reasons = allReasons.filter(() => fr() < 0.55).slice(0, 4);
      if (reasons.length < 2) reasons.push('defaultAvatar', 'noTweets');
      return { user: { username: handle, name: handle, avatarUrl: null }, score: 3 + reasons.length, reasons: [...new Set(reasons)] };
    });
    return {
      account,
      sampleSize,
      counts: { real, fake, inactive },
      percentages: { real: pct(real), fake: pct(fake), inactive: pct(inactive) },
      reasonCounts,
      flaggedSamples,
      meta: { method: 'sample', note: 'demo' },
    };
  });
}

// ------------------------------------------------------------------ tab 3: tweet inspector

function timeline(username: string): XTweet[] {
  const author = makeUser(username);
  const r = rng(`tl:${username.toLowerCase()}`);
  const out: XTweet[] = [];
  let t = Date.parse(author.createdAt!) + Math.floor(r() * 5 * DAY);
  const end = Date.now();
  for (let i = 0; t < end && i < 400; i++) {
    const w1 = pick(r, WORDS);
    const w2 = pick(r, WORDS);
    const id = String(1.2e18 + hash(username + i));
    const templates = [
      `صباح الخير، اليوم حديثنا عن ${w1} و${w2} #${w1}`,
      `رأيي في ${w1}: الموضوع يحتاج نقاش أعمق.`,
      `أفضل شيء في ${w1} هو ${w2} 👌`,
      `قرأت مقالاً مفيداً عن ${w1} #${w2}`,
      `${w1} + ${w2} = يوم جميل ☀️`,
    ];
    out.push({
      id,
      text: i === 0 ? `أول تغريدة لي هنا 👋 مهتم بـ ${w1}` : pick(r, templates),
      createdAt: new Date(t).toISOString(),
      url: `https://x.com/${username}/status/${id}`,
      author,
      likeCount: Math.floor(r() * 400),
      retweetCount: Math.floor(r() * 80),
      replyCount: Math.floor(r() * 30),
    });
    t += Math.floor(HOUR + r() * 12 * DAY);
  }
  return out;
}

async function inspectTweets(p: {
  username: string; q?: string; since?: string; until?: string;
  hourFrom?: number; hourTo?: number; tz?: number; sort: 'newest' | 'oldest'; cursor?: string | null;
}): Promise<InspectResult> {
  const username = clean(p.username);
  assertUser(username);
  const run = async () => {
    await delay();
    let list = timeline(username).filter((t) => {
      if (p.q && !t.text.toLowerCase().includes(p.q.toLowerCase())) return false;
      if (p.since && t.createdAt < p.since) return false;
      if (p.until && t.createdAt > p.until) return false;
      if (p.hourFrom !== undefined || p.hourTo !== undefined) {
        const h = new Date(Date.parse(t.createdAt) + (p.tz ?? 0) * 60_000).getUTCHours();
        const from = p.hourFrom ?? 0;
        const to = p.hourTo ?? 23;
        if (from <= to ? h < from || h > to : h < from && h > to) return false;
      }
      return true;
    });
    if (p.sort === 'newest') list = list.reverse();
    const start = p.cursor ? Number(p.cursor) : 0;
    const page = list.slice(start, start + 20);
    return {
      tweets: page,
      nextCursor: start + 20 < list.length ? String(start + 20) : null,
      meta: { providerCalls: 0, query: `from:${username}` },
    };
  };
  return p.cursor ? run() : charged('tweet_inspect', run);
}

// ------------------------------------------------------------------ tab 4: monitor

interface StoredMonitor {
  username: string;
  addedAt: string;
  lastSeenAt: string;
}
const MON_KEY = 'xray.demo.monitors';

async function readMonitors(): Promise<StoredMonitor[]> {
  const raw = await AsyncStorage.getItem(MON_KEY);
  return raw ? JSON.parse(raw) : [];
}
const writeMonitors = (m: StoredMonitor[]) => AsyncStorage.setItem(MON_KEY, JSON.stringify(m));

/**
 * Simulated hourly checks: starting 2 days before the account was added (so the
 * log isn't empty) up to now, each hour may produce a profile change or follow activity.
 */
function simulate(m: StoredMonitor): { profile: XUser; events: MonitorEvent[]; lastCheckedAt: string } {
  const start = Math.floor((Date.parse(m.addedAt) - 2 * DAY) / HOUR);
  const nowH = Math.floor(Date.now() / HOUR);
  const events: MonitorEvent[] = [];
  let variant = 0;
  let prev = makeUser(m.username, 0);
  const following = new Map<string, { id: string; username: string; name: string; avatarUrl: string | null }>();
  const fr = rng(`following:${m.username}`);
  for (let i = 0; i < 30; i++) {
    const h = randomHandle(fr);
    following.set(h, { id: String(hash(h)), username: h, name: makeUser(h).name, avatarUrl: avatar(h) });
  }

  for (let h = start + 1; h <= nowH && events.length < 300; h++) {
    const r = rng(`tick:${m.username.toLowerCase()}:${h}`);
    const detectedAt = new Date(h * HOUR + 7 * 60_000).toISOString();
    if (r() < 0.06) {
      variant = h;
      const next = makeUser(m.username, variant);
      const fields: ProfileField[] = ['name', 'bio', 'url', 'location'];
      for (const f of fields) {
        const a = (prev[f] as string | null) || null;
        const b = (next[f] as string | null) || null;
        if (a !== b) events.push({ id: `${h}-${f}`, username: m.username, kind: 'profile_change', field: f, oldValue: a, newValue: b, detectedAt });
      }
      prev = next;
    }
    if (r() < 0.12) {
      const handle = randomHandle(r);
      const target = { id: String(hash(handle)), username: handle, name: makeUser(handle).name, avatarUrl: avatar(handle) };
      following.set(handle, target);
      events.push({ id: `${h}-f-${handle}`, username: m.username, kind: 'follow', target, detectedAt });
    }
    if (r() < 0.05 && following.size) {
      const keys = [...following.keys()];
      const k = keys[Math.floor(r() * keys.length)];
      const target = following.get(k)!;
      following.delete(k);
      events.push({ id: `${h}-u-${k}`, username: m.username, kind: 'unfollow', target, detectedAt });
    }
  }
  return { profile: prev, events: events.reverse(), lastCheckedAt: new Date(nowH * HOUR + 7 * 60_000).toISOString() };
}

async function listMonitors(): Promise<{ monitors: MonitorEntry[]; max: number }> {
  await delay(150, 400);
  const mons = await readMonitors();
  return {
    max: 5,
    monitors: mons.map((m) => {
      const s = simulate(m);
      return {
        username: m.username,
        addedAt: m.addedAt,
        lastCheckedAt: s.lastCheckedAt,
        profile: s.profile,
        unseenEvents: s.events.filter((e) => e.detectedAt > m.lastSeenAt).length,
      };
    }),
  };
}

async function addMonitor(raw: string) {
  const username = clean(raw).toLowerCase();
  assertUser(username);
  const mons = await readMonitors();
  if (mons.some((m) => m.username === username)) throw new ApiError(409, 'already_monitoring');
  if (mons.length >= 5) throw new ApiError(403, 'monitor_limit_reached');
  return charged('monitor_add', async () => {
    await delay();
    const now = new Date();
    // mark the simulated back-history as unseen so the badge shows something
    mons.push({ username, addedAt: now.toISOString(), lastSeenAt: new Date(now.getTime() - 2 * DAY).toISOString() });
    await writeMonitors(mons);
    return { username, profile: makeUser(username) };
  });
}

async function removeMonitor(username: string) {
  await writeMonitors((await readMonitors()).filter((m) => m.username !== username.toLowerCase()));
  return { ok: true as const };
}

async function monitorDetail(username: string, before?: string | null): Promise<MonitorDetail> {
  await delay(200, 500);
  const mons = await readMonitors();
  const m = mons.find((x) => x.username === username.toLowerCase());
  if (!m) throw new ApiError(404, 'not_found');
  const s = simulate(m);
  const all = before ? s.events.filter((e) => e.detectedAt < before) : s.events;
  const events = all.slice(0, 50);
  if (!before) {
    m.lastSeenAt = new Date().toISOString();
    await writeMonitors(mons);
  }
  return {
    profile: s.profile,
    lastCheckedAt: s.lastCheckedAt,
    followingTracked: s.profile.followingCount,
    followingTruncated: false,
    events,
    nextBefore: all.length > 50 ? events[events.length - 1].detectedAt : null,
  };
}

// ------------------------------------------------------------------ export

async function usage(): Promise<Usage> {
  const u = await readUsage();
  const used = Object.values(u).reduce((a, b) => a + b, 0);
  return { day: today(), allowance: ALLOWANCE, used, remaining: Math.max(ALLOWANCE - used, 0), byFeature: u, costs: COSTS };
}

export const demoApi = {
  registerDevice: async (_pushToken: string | null, _platform: string) => ({ ok: true as const }),
  usage,
  analyzeHashtag,
  auditFollowers,
  inspectTweets,
  listMonitors,
  addMonitor,
  removeMonitor,
  monitorDetail,
};
