import { createClient, SupabaseClient } from '@supabase/supabase-js';
import type { AccountSnapshot, MonitorEntry, MonitorEvent, PointsResult, Store, StoredEvent } from './types.ts';

/** Postgres-backed store. Schema: supabase/migrations/001_init.sql */
export class SupabaseStore implements Store {
  readonly kind = 'supabase';
  private db: SupabaseClient;

  constructor(url: string, serviceRoleKey: string) {
    this.db = createClient(url, serviceRoleKey, { auth: { persistSession: false } });
  }

  async upsertDevice(deviceId: string, pushToken?: string | null, platform?: string | null) {
    const row: Record<string, unknown> = { id: deviceId, updated_at: new Date().toISOString() };
    if (pushToken !== undefined) row.push_token = pushToken;
    if (platform) row.platform = platform;
    check(await this.db.from('devices').upsert(row));
  }

  async getPushTokens(ids: string[]) {
    if (!ids.length) return [];
    const { data } = check(await this.db.from('devices').select('push_token').in('id', ids).not('push_token', 'is', null));
    return (data ?? []).map((r: any) => r.push_token as string);
  }

  async listMonitors(deviceId: string): Promise<MonitorEntry[]> {
    const { data: mons } = check(
      await this.db.from('monitors').select('username, added_at, last_seen_at').eq('device_id', deviceId).order('added_at'),
    );
    if (!mons?.length) return [];
    const usernames = mons.map((m: any) => m.username);
    const { data: snaps } = check(
      await this.db.from('account_snapshots').select('username, taken_at, profile').in('username', usernames),
    );
    const snapBy = new Map((snaps ?? []).map((s: any) => [s.username, s]));
    return Promise.all(
      mons.map(async (m: any) => {
        const { count } = check(
          await this.db.from('monitor_events').select('id', { count: 'exact', head: true })
            .eq('username', m.username).gt('detected_at', m.last_seen_at),
        );
        const s: any = snapBy.get(m.username);
        return { username: m.username, addedAt: m.added_at, lastCheckedAt: s?.taken_at ?? null, profile: s?.profile ?? null, unseenEvents: count ?? 0 };
      }),
    );
  }

  async countMonitors(deviceId: string) {
    const { count } = check(await this.db.from('monitors').select('username', { count: 'exact', head: true }).eq('device_id', deviceId));
    return count ?? 0;
  }
  async addMonitor(deviceId: string, username: string) {
    check(await this.db.from('monitors').upsert({ device_id: deviceId, username }, { ignoreDuplicates: true }));
  }
  async removeMonitor(deviceId: string, username: string) {
    check(await this.db.from('monitors').delete().eq('device_id', deviceId).eq('username', username));
  }
  async isMonitoring(deviceId: string, username: string) {
    const { count } = check(
      await this.db.from('monitors').select('username', { count: 'exact', head: true }).eq('device_id', deviceId).eq('username', username),
    );
    return (count ?? 0) > 0;
  }
  async markSeen(deviceId: string, username: string) {
    check(await this.db.from('monitors').update({ last_seen_at: new Date().toISOString() }).eq('device_id', deviceId).eq('username', username));
  }
  async listMonitoredUsernames() {
    const { data } = check(await this.db.from('monitors').select('username'));
    return [...new Set((data ?? []).map((r: any) => r.username as string))];
  }
  async devicesWatching(username: string) {
    const { data } = check(await this.db.from('monitors').select('device_id').eq('username', username));
    return (data ?? []).map((r: any) => r.device_id as string);
  }

  async getLatestSnapshot(username: string): Promise<AccountSnapshot | null> {
    const { data } = check(await this.db.from('account_snapshots').select('*').eq('username', username).maybeSingle());
    if (!data) return null;
    const d: any = data;
    return { username: d.username, takenAt: d.taken_at, profile: d.profile, following: d.following, followingTruncated: d.following_truncated };
  }
  async saveSnapshot(s: AccountSnapshot) {
    check(
      await this.db.from('account_snapshots').upsert({
        username: s.username, taken_at: s.takenAt, profile: s.profile, following: s.following, following_truncated: s.followingTruncated,
      }),
    );
  }
  async addEvents(username: string, events: MonitorEvent[]) {
    if (!events.length) return;
    check(
      await this.db.from('monitor_events').insert(
        events.map(({ kind, detectedAt, ...payload }) => ({ username, kind, payload, detected_at: detectedAt })),
      ),
    );
  }
  async listEvents(username: string, opts: { limit: number; before?: string }): Promise<StoredEvent[]> {
    let q = this.db.from('monitor_events').select('*').eq('username', username).order('detected_at', { ascending: false }).limit(opts.limit);
    if (opts.before) q = q.lt('detected_at', opts.before);
    const { data } = check(await q);
    return (data ?? []).map((r: any) => ({ id: r.id, username: r.username, kind: r.kind, detectedAt: r.detected_at, ...r.payload }));
  }

  async consumePoints(deviceId: string, day: string, feature: string, cost: number, allowance: number): Promise<PointsResult> {
    const { data } = check(
      await this.db.rpc('consume_points', { p_device: deviceId, p_day: day, p_feature: feature, p_cost: cost, p_allowance: allowance }),
    );
    const row = Array.isArray(data) ? data[0] : data;
    return { ok: !!row?.ok, used: row?.used ?? 0, remaining: allowance - (row?.used ?? 0), allowance };
  }
  async getUsage(deviceId: string, day: string) {
    const { data } = check(await this.db.from('usage_daily').select('feature, points').eq('device_id', deviceId).eq('day', day));
    const byFeature: Record<string, number> = {};
    for (const r of (data ?? []) as any[]) byFeature[r.feature] = r.points;
    return { used: Object.values(byFeature).reduce((a, b) => a + b, 0), byFeature };
  }
}

function check<T extends { error: any }>(res: T): T {
  if (res.error) throw new Error(`Supabase: ${res.error.message}`);
  return res;
}
