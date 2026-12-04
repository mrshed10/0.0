import { appConfig, FollowerAuditConfig } from '../config.ts';
import { DataProvider, XUser } from '../providers/types.ts';

export type FollowerCategory = 'real' | 'fake' | 'inactive';
export type FakeReason = 'defaultAvatar' | 'newAccount' | 'noTweets' | 'badFollowRatio' | 'emptyBio' | 'digitHeavyHandle';

export interface Classification {
  category: FollowerCategory;
  score: number;
  reasons: FakeReason[];
}

/**
 * Rule-based scoring. Each matching signal adds its weight; total >= threshold => "fake".
 * Accounts below the threshold with no tweets at all are "inactive".
 * All thresholds/weights live in config/app.config.json so they can be tuned without a deploy.
 */
export function classifyFollower(u: XUser, cfg: FollowerAuditConfig, now = Date.now()): Classification {
  const reasons: FakeReason[] = [];
  const ageDays = u.createdAt ? (now - Date.parse(u.createdAt)) / 86_400_000 : Infinity;

  if (u.hasDefaultAvatar) reasons.push('defaultAvatar');
  if (ageDays < cfg.newAccountDays) reasons.push('newAccount');
  if (u.tweetsCount === 0) reasons.push('noTweets');
  if (u.followingCount >= cfg.minFollowingForRatio && u.followingCount / Math.max(u.followersCount, 1) >= cfg.followRatioThreshold)
    reasons.push('badFollowRatio');
  if (!u.bio.trim()) reasons.push('emptyBio');
  if (/\d{5,}$/.test(u.username)) reasons.push('digitHeavyHandle');

  const score = reasons.reduce((s, r) => s + cfg.weights[r], 0);
  let category: FollowerCategory = 'real';
  if (score >= cfg.fakeScoreThreshold) category = 'fake';
  else if (u.tweetsCount === 0) category = 'inactive';
  return { category, score, reasons };
}

export interface FollowerAuditResult {
  account: XUser;
  sampleSize: number;
  counts: Record<FollowerCategory, number>;
  percentages: Record<FollowerCategory, number>;
  reasonCounts: Record<FakeReason, number>;
  flaggedSamples: Array<{ user: Pick<XUser, 'username' | 'name' | 'avatarUrl'>; score: number; reasons: FakeReason[] }>;
  meta: { method: 'sample'; note: string };
}

export async function auditFollowers(provider: DataProvider, username: string, now = Date.now()): Promise<FollowerAuditResult> {
  const cfg = appConfig.followerAudit;
  const account = await provider.getUser(username);
  const target = appConfig.limits.followerAuditSampleSize;

  const followers: XUser[] = [];
  let cursor: string | null = null;
  if (!account.isProtected) {
    do {
      const page = await provider.getFollowers(username, cursor);
      followers.push(...page.items);
      cursor = page.nextCursor;
    } while (cursor && followers.length < target);
  }
  const sample = followers.slice(0, target);

  const counts: Record<FollowerCategory, number> = { real: 0, fake: 0, inactive: 0 };
  const reasonCounts: Record<FakeReason, number> = {
    defaultAvatar: 0, newAccount: 0, noTweets: 0, badFollowRatio: 0, emptyBio: 0, digitHeavyHandle: 0,
  };
  const flagged: FollowerAuditResult['flaggedSamples'] = [];

  for (const f of sample) {
    const c = classifyFollower(f, cfg, now);
    counts[c.category]++;
    for (const r of c.reasons) reasonCounts[r]++;
    if (c.category === 'fake' && flagged.length < 20)
      flagged.push({ user: { username: f.username, name: f.name, avatarUrl: f.avatarUrl }, score: c.score, reasons: c.reasons });
  }

  const n = sample.length || 1;
  const pct = (x: number) => Math.round((x / n) * 1000) / 10;
  return {
    account,
    sampleSize: sample.length,
    counts,
    percentages: { real: pct(counts.real), fake: pct(counts.fake), inactive: pct(counts.inactive) },
    reasonCounts,
    flaggedSamples: flagged,
    meta: {
      method: 'sample',
      note: `Estimated from the ${sample.length} most recent followers of ${account.followersCount.toLocaleString('en')}.`,
    },
  };
}
