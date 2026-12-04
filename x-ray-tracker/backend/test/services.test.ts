import assert from 'node:assert/strict';
import { test } from 'node:test';
import { appConfig } from '../src/config.ts';
import type { AccountSnapshot } from '../src/db/types.ts';
import { parseQuery, normalizeUsername, normalizeHashtag } from '../src/lib/query.ts';
import { MockProvider } from '../src/providers/mock.ts';
import type { XUser } from '../src/providers/types.ts';
import { classifyFollower } from '../src/services/followerAudit.ts';
import { analyzeHashtag } from '../src/services/hashtag.ts';
import { diffSnapshots } from '../src/services/monitor.ts';
import { CallBudget, findEarliestTime } from '../src/services/search.ts';
import { inspectTweets, matchesHour } from '../src/services/tweetInspector.ts';

const NOW = Date.parse('2026-12-01T12:00:00Z');

const user = (o: Partial<XUser> = {}): XUser => ({
  id: '1', username: 'someone', name: 'Someone', avatarUrl: 'https://x/a.jpg', hasDefaultAvatar: false,
  bio: 'hello', url: null, location: '', createdAt: '2015-01-01T00:00:00Z', birthDate: null,
  followersCount: 300, followingCount: 200, tweetsCount: 1500, verified: false, isProtected: false, ...o,
});

test('input normalisation', () => {
  assert.equal(normalizeUsername('@Elon_Musk'), 'Elon_Musk');
  assert.equal(normalizeUsername('https://x.com/jack/status/20'), 'jack');
  assert.equal(normalizeHashtag(' ##السعودية '), 'السعودية');
  const q = parseQuery('from:jack "hello world" since_time:10 until_time:20 #tag');
  assert.deepEqual([q.from, q.sinceTime, q.untilTime, q.phrases[0], q.hashtags[0]], ['jack', 10, 20, 'hello world', 'tag']);
});

test('classifyFollower: healthy account is real', () => {
  assert.equal(classifyFollower(user(), appConfig.followerAudit, NOW).category, 'real');
});

test('classifyFollower: egg avatar + no tweets + new => fake', () => {
  const c = classifyFollower(
    user({ hasDefaultAvatar: true, tweetsCount: 0, createdAt: '2026-11-25T00:00:00Z', bio: '' }),
    appConfig.followerAudit, NOW,
  );
  assert.equal(c.category, 'fake');
  assert.ok(c.reasons.includes('defaultAvatar') && c.reasons.includes('newAccount') && c.reasons.includes('noTweets'));
});

test('classifyFollower: follows thousands, followed by nobody => flagged ratio', () => {
  const c = classifyFollower(user({ followingCount: 4000, followersCount: 3, username: 'user8812345' }), appConfig.followerAudit, NOW);
  assert.ok(c.reasons.includes('badFollowRatio') && c.reasons.includes('digitHeavyHandle'));
  assert.equal(c.category, 'fake');
});

test('classifyFollower: old normal account with no tweets => inactive', () => {
  assert.equal(classifyFollower(user({ tweetsCount: 0 }), appConfig.followerAudit, NOW).category, 'inactive');
});

const snap = (o: Partial<AccountSnapshot> & { ids?: number[] }): AccountSnapshot => ({
  username: 'a', takenAt: '2026-12-01T10:00:00Z', profile: user(), followingTruncated: false,
  following: (o.ids ?? []).map((i) => ({ id: String(i), username: `u${i}`, name: `U${i}`, avatarUrl: null })), ...o,
});

test('diffSnapshots: profile and follow changes', () => {
  const prev = snap({ ids: [1, 2, 3] });
  const next = snap({ ids: [4, 1, 3], takenAt: '2026-12-01T11:00:00Z', profile: user({ bio: 'new bio', location: 'Riyadh' }) });
  const ev = diffSnapshots(prev, next);
  const kinds = ev.map((e) => (e.kind === 'profile_change' ? `${e.field}:${e.oldValue}->${e.newValue}` : `${e.kind}:${e.target.id}`));
  assert.deepEqual(kinds.sort(), ['bio:hello->new bio', 'follow:4', 'location:null->Riyadh', 'unfollow:2'].sort());
});

test('diffSnapshots: accounts falling off a truncated list are not unfollows', () => {
  const ids = Array.from({ length: 100 }, (_, i) => i);
  const prev = snap({ ids, followingTruncated: true });
  // one new follow pushes #99 off the end of the capped list
  const next = snap({ ids: [500, ...ids.slice(0, 99)], followingTruncated: true });
  const ev = diffSnapshots(prev, next);
  assert.deepEqual(ev.map((e) => e.kind), ['follow']);
});

test('diffSnapshots: protected account does not emit mass unfollows', () => {
  const ev = diffSnapshots(snap({ ids: [1, 2] }), snap({ ids: [], profile: user({ isProtected: true }) }));
  assert.equal(ev.filter((e) => e.kind === 'unfollow').length, 0);
});

test('findEarliestTime + analyzeHashtag find the launching tweet (mock data)', async () => {
  const p = new MockProvider();
  const earliest = await findEarliestTime(p, '#test_tag', { budget: new CallBudget(40) });
  assert.ok(earliest !== null);
  const a = await analyzeHashtag(p, '#test_tag');
  assert.ok(a.launcher);
  assert.match(a.launcher!.firstTweet.text, /أطلق/); // tweet #0 of the mock corpus
  assert.equal(a.firstParticipants.length, 10);
  const times = a.firstParticipants.map((x) => x.firstTweet.createdAt);
  assert.deepEqual(times, [...times].sort());
  assert.ok(times[0] >= a.launcher!.firstTweet.createdAt);
  assert.ok(a.meta.providerCalls <= appConfig.limits.hashtagMaxSearchCalls);
});

test('inspectTweets oldest: pages continue without gaps or duplicates', async () => {
  const p = new MockProvider();
  const first = await inspectTweets(p, { username: 'demo_user', sort: 'oldest' });
  assert.equal(first.tweets.length, 20);
  assert.ok(first.nextCursor);
  const second = await inspectTweets(p, { username: 'demo_user', sort: 'oldest', cursor: first.nextCursor });
  const ids = new Set(first.tweets.map((t) => t.id));
  assert.ok(second.tweets.every((t) => !ids.has(t.id)));
  assert.ok(second.tweets[0].createdAt >= first.tweets.at(-1)!.createdAt);
  // and the very first tweet is the account's first one
  assert.match(first.tweets[0].text, /^تغريدة 1:/);
});

test('inspectTweets newest with keyword', async () => {
  const p = new MockProvider();
  const r = await inspectTweets(p, { username: 'demo_user', keyword: 'قهوة', sort: 'newest' });
  assert.ok(r.tweets.length > 0);
  assert.ok(r.tweets.every((t) => t.text.includes('قهوة')));
  const ts = r.tweets.map((t) => t.createdAt);
  assert.deepEqual(ts, [...ts].sort().reverse());
});

test('matchesHour handles timezone and wrap-around', () => {
  const t = { createdAt: '2026-01-01T21:30:00Z' } as any; // 00:30 Riyadh
  assert.ok(matchesHour(t, { username: 'x', sort: 'newest', hourFrom: 0, hourTo: 0, tzOffsetMinutes: 180 }));
  assert.ok(matchesHour(t, { username: 'x', sort: 'newest', hourFrom: 22, hourTo: 2, tzOffsetMinutes: 180 }));
  assert.ok(!matchesHour(t, { username: 'x', sort: 'newest', hourFrom: 9, hourTo: 17, tzOffsetMinutes: 180 }));
});
