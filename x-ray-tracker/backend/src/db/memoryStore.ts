import { randomUUID } from 'node:crypto';
import type { AccountSnapshot, MonitorEntry, MonitorEvent, PointsResult, Store, StoredEvent } from './types.ts';

/** Development store. Everything is lost on restart — configure Supabase for anything real. */
export class MemoryStore implements Store {
  readonly kind = 'memory';
  private devices = new Map<string, { pushToken: string | null; platform: string | null }>();
  private monitors = new Map<string, Map<string, { addedAt: string; lastSeenAt: string }>>(); // device -> username -> info
  private snapshots = new Map<string, AccountSnapshot>();
  private events = new Map<string, StoredEvent[]>();
  private usage = new Map<string, Record<string, number>>(); // `${device}|${day}` -> feature -> points

  async upsertDevice(deviceId: string, pushToken?: string | null, platform?: string | null) {
    const prev = this.devices.get(deviceId);
    this.devices.set(deviceId, {
      pushToken: pushToken === undefined ? prev?.pushToken ?? null : pushToken,
      platform: platform ?? prev?.platform ?? null,
    });
  }
  async getPushTokens(ids: string[]) {
    return ids.map((id) => this.devices.get(id)?.pushToken).filter((t): t is string => !!t);
  }

  async listMonitors(deviceId: string): Promise<MonitorEntry[]> {
    const m = this.monitors.get(deviceId) ?? new Map();
    return [...m.entries()].map(([username, info]) => {
      const snap = this.snapshots.get(username) ?? null;
      const unseen = (this.events.get(username) ?? []).filter((e) => e.detectedAt > info.lastSeenAt).length;
      return { username, addedAt: info.addedAt, lastCheckedAt: snap?.takenAt ?? null, profile: snap?.profile ?? null, unseenEvents: unseen };
    });
  }
  async countMonitors(deviceId: string) {
    return this.monitors.get(deviceId)?.size ?? 0;
  }
  async addMonitor(deviceId: string, username: string) {
    if (!this.monitors.has(deviceId)) this.monitors.set(deviceId, new Map());
    const now = new Date().toISOString();
    this.monitors.get(deviceId)!.set(username, { addedAt: now, lastSeenAt: now });
  }
  async removeMonitor(deviceId: string, username: string) {
    this.monitors.get(deviceId)?.delete(username);
  }
  async isMonitoring(deviceId: string, username: string) {
    return this.monitors.get(deviceId)?.has(username) ?? false;
  }
  async markSeen(deviceId: string, username: string) {
    const e = this.monitors.get(deviceId)?.get(username);
    if (e) e.lastSeenAt = new Date().toISOString();
  }
  async listMonitoredUsernames() {
    const all = new Set<string>();
    for (const m of this.monitors.values()) for (const u of m.keys()) all.add(u);
    return [...all];
  }
  async devicesWatching(username: string) {
    return [...this.monitors.entries()].filter(([, m]) => m.has(username)).map(([d]) => d);
  }

  async getLatestSnapshot(username: string) {
    return this.snapshots.get(username) ?? null;
  }
  async saveSnapshot(s: AccountSnapshot) {
    this.snapshots.set(s.username, s);
  }
  async addEvents(username: string, events: MonitorEvent[]) {
    const list = this.events.get(username) ?? [];
    list.push(...events.map((e) => ({ ...e, id: randomUUID(), username })));
    this.events.set(username, list);
  }
  async listEvents(username: string, opts: { limit: number; before?: string }) {
    return (this.events.get(username) ?? [])
      .filter((e) => !opts.before || e.detectedAt < opts.before)
      .sort((a, b) => b.detectedAt.localeCompare(a.detectedAt))
      .slice(0, opts.limit);
  }

  async consumePoints(deviceId: string, day: string, feature: string, cost: number, allowance: number): Promise<PointsResult> {
    const key = `${deviceId}|${day}`;
    const rec = this.usage.get(key) ?? {};
    const used = Object.values(rec).reduce((a, b) => a + b, 0);
    if (cost > 0 && used + cost > allowance) return { ok: false, used, remaining: allowance - used, allowance };
    rec[feature] = (rec[feature] ?? 0) + cost;
    this.usage.set(key, rec);
    return { ok: true, used: used + cost, remaining: allowance - used - cost, allowance };
  }
  async getUsage(deviceId: string, day: string) {
    const rec = this.usage.get(`${deviceId}|${day}`) ?? {};
    return { used: Object.values(rec).reduce((a, b) => a + b, 0), byFeature: { ...rec } };
  }
}
