import { appConfig } from '../config.ts';
import type { AccountSnapshot, FollowRef, MonitorEvent, ProfileField, Store } from '../db/types.ts';
import type { DataProvider, XUser } from '../providers/types.ts';

const TRACKED_FIELDS: ProfileField[] = ['name', 'username', 'bio', 'url', 'location', 'avatarUrl'];

/**
 * When the following list is truncated, an account sliding off the end of the list
 * is not an unfollow. Only treat a missing account as unfollowed if it used to sit
 * comfortably inside the tracked window.
 */
const TRUNCATION_MARGIN = 50;

export async function takeSnapshot(provider: DataProvider, username: string, now = new Date()): Promise<AccountSnapshot> {
  const profile = await provider.getUser(username);
  const cap = appConfig.limits.monitorMaxFollowingTracked;
  const following: FollowRef[] = [];
  let cursor: string | null = null;
  if (!profile.isProtected) {
    do {
      const page = await provider.getFollowing(username, cursor);
      for (const u of page.items) following.push({ id: u.id, username: u.username, name: u.name, avatarUrl: u.avatarUrl });
      cursor = page.nextCursor;
    } while (cursor && following.length < cap);
  }
  return {
    username: username.toLowerCase(),
    takenAt: now.toISOString(),
    profile,
    following: following.slice(0, cap),
    followingTruncated: !!cursor || following.length > cap || profile.isProtected,
  };
}

export function diffSnapshots(prev: AccountSnapshot, next: AccountSnapshot): MonitorEvent[] {
  const detectedAt = next.takenAt;
  const events: MonitorEvent[] = [];

  for (const field of TRACKED_FIELDS) {
    const a = norm(prev.profile[field as keyof XUser]);
    const b = norm(next.profile[field as keyof XUser]);
    if (a !== b) events.push({ kind: 'profile_change', field, oldValue: a, newValue: b, detectedAt });
  }

  // Protected accounts hide their following list — don't report everyone as unfollowed.
  if (next.profile.isProtected || prev.profile.isProtected) return events;

  const prevIdx = new Map(prev.following.map((f, i) => [f.id, i]));
  const nextIds = new Set(next.following.map((f) => f.id));

  for (const f of next.following) if (!prevIdx.has(f.id)) events.push({ kind: 'follow', target: f, detectedAt });

  const safeLimit = next.followingTruncated ? next.following.length - TRUNCATION_MARGIN : Infinity;
  for (const f of prev.following) {
    if (nextIds.has(f.id)) continue;
    if (prevIdx.get(f.id)! < safeLimit) events.push({ kind: 'unfollow', target: f, detectedAt });
  }
  return events;
}

const norm = (v: unknown) => (v === undefined || v === null || v === '' ? null : String(v).trim());

export interface Notifier {
  notify(tokens: string[], title: string, body: string, data: Record<string, unknown>): Promise<void>;
}

/** One pass over every monitored account. Called hourly by the scheduler. */
export async function runMonitorCycle(provider: DataProvider, store: Store, notifier: Notifier, log = console) {
  const usernames = await store.listMonitoredUsernames();
  let changed = 0;
  for (const username of usernames) {
    try {
      const result = await checkAccount(provider, store, notifier, username);
      if (result.length) changed++;
    } catch (e) {
      log.error(`[monitor] @${username}:`, (e as Error).message);
    }
  }
  log.info(`[monitor] checked ${usernames.length} accounts, ${changed} with changes`);
  return { checked: usernames.length, changed };
}

export async function checkAccount(provider: DataProvider, store: Store, notifier: Notifier, username: string) {
  const prev = await store.getLatestSnapshot(username);
  const next = await takeSnapshot(provider, username);
  await store.saveSnapshot(next);
  if (!prev) return []; // first snapshot = baseline

  const events = diffSnapshots(prev, next);
  if (!events.length) return events;
  await store.addEvents(username, events);

  const tokens = await store.getPushTokens(await store.devicesWatching(username));
  if (tokens.length) {
    await notifier.notify(tokens, `تحديث على @${next.profile.username}`, summarize(events), { screen: 'monitor', username });
  }
  return events;
}

const FIELD_AR: Record<ProfileField, string> = {
  name: 'الاسم', username: 'المعرّف', bio: 'النبذة', url: 'الرابط', location: 'الموقع', avatarUrl: 'الصورة',
};

export function summarize(events: MonitorEvent[]): string {
  const parts: string[] = [];
  const fields = events.filter((e) => e.kind === 'profile_change').map((e) => FIELD_AR[(e as any).field as ProfileField]);
  if (fields.length) parts.push(`غيّر ${fields.join('، ')}`);
  const follows = events.filter((e) => e.kind === 'follow').length;
  const unfollows = events.filter((e) => e.kind === 'unfollow').length;
  if (follows) parts.push(`تابع ${follows} حساب`);
  if (unfollows) parts.push(`ألغى متابعة ${unfollows} حساب`);
  return parts.join(' • ');
}
