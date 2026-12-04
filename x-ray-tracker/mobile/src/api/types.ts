// Mirrors backend/src/providers/types.ts and service result types.

export interface XUser {
  id: string;
  username: string;
  name: string;
  avatarUrl: string | null;
  hasDefaultAvatar: boolean;
  bio: string;
  url: string | null;
  location: string;
  createdAt: string | null;
  birthDate: string | null;
  followersCount: number;
  followingCount: number;
  tweetsCount: number;
  verified: boolean;
  isProtected: boolean;
}

export interface XTweet {
  id: string;
  text: string;
  createdAt: string;
  url: string;
  author: XUser;
  likeCount: number;
  retweetCount: number;
  replyCount: number;
}

export interface HashtagParticipant {
  rank: number;
  user: XUser;
  firstTweet: { id: string; text: string; createdAt: string; url: string };
}

export interface HashtagAnalysis {
  hashtag: string;
  launcher: HashtagParticipant | null;
  firstParticipants: HashtagParticipant[];
  meta: { providerCalls: number; analyzedTweets: number; note: string };
}

export type FollowerCategory = 'real' | 'fake' | 'inactive';
export type FakeReason = 'defaultAvatar' | 'newAccount' | 'noTweets' | 'badFollowRatio' | 'emptyBio' | 'digitHeavyHandle';

export interface FollowerAuditResult {
  account: XUser;
  sampleSize: number;
  counts: Record<FollowerCategory, number>;
  percentages: Record<FollowerCategory, number>;
  reasonCounts: Record<FakeReason, number>;
  flaggedSamples: Array<{ user: Pick<XUser, 'username' | 'name' | 'avatarUrl'>; score: number; reasons: FakeReason[] }>;
  meta: { method: 'sample'; note: string };
}

export interface InspectResult {
  tweets: XTweet[];
  nextCursor: string | null;
  meta: { providerCalls: number; query: string };
}

export interface FollowRef {
  id: string;
  username: string;
  name: string;
  avatarUrl: string | null;
}

export type ProfileField = 'name' | 'bio' | 'url' | 'location' | 'username' | 'avatarUrl';

export type MonitorEvent = { id: string; username: string; detectedAt: string } & (
  | { kind: 'profile_change'; field: ProfileField; oldValue: string | null; newValue: string | null }
  | { kind: 'follow' | 'unfollow'; target: FollowRef }
);

export interface MonitorEntry {
  username: string;
  addedAt: string;
  lastCheckedAt: string | null;
  profile: XUser | null;
  unseenEvents: number;
}

export interface MonitorDetail {
  profile: XUser | null;
  lastCheckedAt: string | null;
  followingTracked: number;
  followingTruncated: boolean;
  events: MonitorEvent[];
  nextBefore: string | null;
}

export interface Usage {
  day: string;
  allowance: number;
  used: number;
  remaining: number;
  byFeature: Record<string, number>;
  costs: Record<string, number>;
}
