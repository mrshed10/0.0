import type { XUser } from '../providers/types.ts';

export interface FollowRef {
  id: string;
  username: string;
  name: string;
  avatarUrl: string | null;
}

/** What we store every hour for each monitored account. */
export interface AccountSnapshot {
  username: string; // lower-case key
  takenAt: string; // ISO
  profile: XUser;
  /** Following list, most recent first; may be truncated to `monitorMaxFollowingTracked`. */
  following: FollowRef[];
  followingTruncated: boolean;
}

export type ProfileField = 'name' | 'bio' | 'url' | 'location' | 'username' | 'avatarUrl';

export type MonitorEvent =
  | { kind: 'profile_change'; field: ProfileField; oldValue: string | null; newValue: string | null; detectedAt: string }
  | { kind: 'follow' | 'unfollow'; target: FollowRef; detectedAt: string };

export type StoredEvent = MonitorEvent & { id: string; username: string };

export interface MonitorEntry {
  username: string;
  addedAt: string;
  lastCheckedAt: string | null;
  profile: XUser | null;
  unseenEvents: number;
}

export interface PointsResult {
  ok: boolean;
  used: number;
  remaining: number;
  allowance: number;
}

export interface Store {
  /** 'supabase' or 'memory' — reported by /health so a deployment can be checked from a browser. */
  readonly kind: string;
  upsertDevice(deviceId: string, pushToken?: string | null, platform?: string | null): Promise<void>;
  getPushTokens(deviceIds: string[]): Promise<string[]>;

  listMonitors(deviceId: string): Promise<MonitorEntry[]>;
  countMonitors(deviceId: string): Promise<number>;
  addMonitor(deviceId: string, username: string): Promise<void>;
  removeMonitor(deviceId: string, username: string): Promise<void>;
  isMonitoring(deviceId: string, username: string): Promise<boolean>;
  markSeen(deviceId: string, username: string): Promise<void>;
  /** All distinct accounts monitored by anyone (one snapshot per account, shared across devices). */
  listMonitoredUsernames(): Promise<string[]>;
  devicesWatching(username: string): Promise<string[]>;

  getLatestSnapshot(username: string): Promise<AccountSnapshot | null>;
  saveSnapshot(snapshot: AccountSnapshot): Promise<void>;
  addEvents(username: string, events: MonitorEvent[]): Promise<void>;
  listEvents(username: string, opts: { limit: number; before?: string }): Promise<StoredEvent[]>;

  /** Atomically add `cost` to today's usage if it stays within `allowance`. Negative cost refunds. */
  consumePoints(deviceId: string, day: string, feature: string, cost: number, allowance: number): Promise<PointsResult>;
  getUsage(deviceId: string, day: string): Promise<{ used: number; byFeature: Record<string, number> }>;
}
