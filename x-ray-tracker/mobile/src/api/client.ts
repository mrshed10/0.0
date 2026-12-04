import { getApiUrl, getMode } from '../config';
import { getDeviceId } from '../lib/device';
import type {
  FollowerAuditResult, HashtagAnalysis, InspectResult, MonitorDetail, MonitorEntry, Usage, XUser,
} from './types';

export class ApiError extends Error {
  constructor(readonly status: number, readonly code: string, readonly body?: any) {
    super(code);
  }
}

type Listener = (remaining: number, allowance: number) => void;
const pointsListeners = new Set<Listener>();
/** Every charged response carries X-Points-Remaining; screens subscribe to keep the badge fresh. */
export function onPointsChange(l: Listener) {
  pointsListeners.add(l);
  return () => void pointsListeners.delete(l);
}
export function emitPoints(remaining: number, allowance: number) {
  pointsListeners.forEach((l) => l(remaining, allowance));
}

async function request<T>(path: string, init: RequestInit = {}): Promise<T> {
  const deviceId = await getDeviceId();
  let res: Response;
  try {
    res = await fetch((await getApiUrl()) + path, {
      ...init,
      headers: { 'Content-Type': 'application/json', 'X-Device-Id': deviceId, ...(init.headers ?? {}) },
    });
  } catch {
    throw new ApiError(0, 'network_error');
  }
  const remaining = res.headers.get('x-points-remaining');
  const allowance = res.headers.get('x-points-allowance');
  if (remaining !== null && allowance !== null) emitPoints(Number(remaining), Number(allowance));

  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new ApiError(res.status, body?.error ?? 'unknown_error', body);
  return body as T;
}

const qs = (params: Record<string, string | number | undefined | null>) => {
  const parts = Object.entries(params)
    .filter(([, v]) => v !== undefined && v !== null && v !== '')
    .map(([k, v]) => `${encodeURIComponent(k)}=${encodeURIComponent(String(v))}`);
  return parts.length ? `?${parts.join('&')}` : '';
};

/** Used by the settings screen to test a server address before saving it. */
export async function checkServer(url: string): Promise<{ ok: boolean; provider?: string }> {
  try {
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), 8000);
    const r = await fetch(url.replace(/\/+$/, '') + '/health', { signal: ctrl.signal }).finally(() => clearTimeout(timer));
    const b = await r.json();
    return { ok: !!b?.ok, provider: b?.provider };
  } catch {
    return { ok: false };
  }
}

const serverApi = {
  registerDevice: (pushToken: string | null, platform: string) =>
    request<{ ok: true }>('/v1/devices', { method: 'POST', body: JSON.stringify({ pushToken, platform }) }),
  usage: () => request<Usage>('/v1/usage'),

  analyzeHashtag: (tag: string) => request<HashtagAnalysis>(`/v1/hashtag/analyze${qs({ tag })}`),

  auditFollowers: (username: string) => request<FollowerAuditResult>(`/v1/followers/audit${qs({ username })}`),

  inspectTweets: (p: {
    username: string; q?: string; since?: string; until?: string;
    hourFrom?: number; hourTo?: number; tz?: number; sort: 'newest' | 'oldest'; cursor?: string | null;
  }) => request<InspectResult>(`/v1/tweets/inspect${qs(p)}`),

  listMonitors: () => request<{ monitors: MonitorEntry[]; max: number }>('/v1/monitors'),
  addMonitor: (username: string) =>
    request<{ username: string; profile: XUser | null }>('/v1/monitors', { method: 'POST', body: JSON.stringify({ username }) }),
  removeMonitor: (username: string) => request<{ ok: true }>(`/v1/monitors/${encodeURIComponent(username)}`, { method: 'DELETE' }),
  monitorDetail: (username: string, before?: string | null) =>
    request<MonitorDetail>(`/v1/monitors/${encodeURIComponent(username)}${qs({ before })}`),
};

export type Api = typeof serverApi;

/**
 * Every screen calls `api.*`. Each call is routed at call time to the real backend or,
 * in demo mode, to the on-device demo engine (no server, fake data) — see ./demo.ts.
 */
export const api: Api = new Proxy({} as Api, {
  get: (_t, key: keyof Api) =>
    async (...args: any[]) => {
      if ((await getMode()) === 'demo') {
        const { demoApi } = await import('./demo');
        return (demoApi as any)[key](...args);
      }
      return (serverApi as any)[key](...args);
    },
});

const MESSAGES: Record<string, string> = {
  network_error: 'تعذّر الاتصال بالخادم. تحقق من الإنترنت أو من عنوان الخادم في الإعدادات ⚙️.',
  daily_points_exhausted: 'انتهى رصيد نقاطك اليومي. يتجدد الرصيد غداً.',
  user_not_found: 'الحساب غير موجود أو موقوف.',
  not_found: 'لم يتم العثور على نتائج.',
  invalid_input: 'المدخلات غير صحيحة.',
  invalid_hashtag: 'اكتب اسم الهاشتاق بشكل صحيح.',
  already_monitoring: 'أنت تراقب هذا الحساب بالفعل.',
  monitor_limit_reached: 'وصلت للحد الأقصى من الحسابات المراقبة في النسخة التجريبية.',
  budget_exhausted: 'العملية تطلبت بحثاً أطول من المسموح. جرّب نطاقاً زمنياً أضيق.',
  provider_error: 'مزود البيانات لا يستجيب حالياً. حاول بعد قليل.',
};

export function errorMessage(e: unknown): string {
  if (e instanceof ApiError) return MESSAGES[e.code] ?? `حدث خطأ (${e.code})`;
  return 'حدث خطأ غير متوقع.';
}
