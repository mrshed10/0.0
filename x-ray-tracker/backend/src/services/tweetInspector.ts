import { appConfig } from '../config.ts';
import { phrase, withTimeWindow } from '../lib/query.ts';
import { DataProvider, XTweet } from '../providers/types.ts';
import { CallBudget, collectForward, compareIds, findEarliestTime, sortAsc } from './search.ts';

export interface InspectParams {
  username: string;
  keyword?: string;
  /** ISO datetimes (hour precision is enough; minutes are respected too) */
  since?: string;
  until?: string;
  /** Hour-of-day filter in the user's timezone, inclusive, 0–23. hourFrom > hourTo wraps midnight. */
  hourFrom?: number;
  hourTo?: number;
  /** Minutes east of UTC for the hour filter (e.g. Riyadh = 180). */
  tzOffsetMinutes?: number;
  sort: 'newest' | 'oldest';
  cursor?: string | null;
}

export interface InspectResult {
  tweets: XTweet[];
  nextCursor: string | null;
  meta: { providerCalls: number; query: string };
}

const PAGE_SIZE = 20;

export function buildQuery(p: InspectParams): string {
  return [`from:${p.username}`, p.keyword ? phrase(p.keyword) : ''].filter(Boolean).join(' ');
}

export function matchesHour(t: XTweet, p: InspectParams): boolean {
  if (p.hourFrom === undefined && p.hourTo === undefined) return true;
  const from = p.hourFrom ?? 0;
  const to = p.hourTo ?? 23;
  const local = new Date(Date.parse(t.createdAt) + (p.tzOffsetMinutes ?? 0) * 60_000);
  const h = local.getUTCHours();
  return from <= to ? h >= from && h <= to : h >= from || h <= to;
}

const toSec = (iso?: string) => (iso ? Math.floor(Date.parse(iso) / 1000) : undefined);

export async function inspectTweets(provider: DataProvider, p: InspectParams): Promise<InspectResult> {
  const base = buildQuery(p);
  const budget = new CallBudget(appConfig.limits.tweetInspectorMaxPages + 25);
  const sinceSec = toSec(p.since);
  const untilSec = toSec(p.until) ?? Math.ceil(Date.now() / 1000);

  if (p.sort === 'newest') {
    // Provider's own cursor walks backwards in time; we just filter by hour.
    const out: XTweet[] = [];
    let cursor = p.cursor ?? null;
    let pages = 0;
    do {
      budget.take();
      const page = await provider.searchTweets(withTimeWindow(base, sinceSec, untilSec), 'latest', cursor);
      out.push(...page.items.filter((t) => matchesHour(t, p)));
      cursor = page.nextCursor;
      pages++;
    } while (cursor && out.length < PAGE_SIZE && pages < appConfig.limits.tweetInspectorMaxPages);
    return { tweets: out, nextCursor: cursor, meta: { providerCalls: budget.used, query: base } };
  }

  // Oldest first: cursor is "<unixSec>:<lastTweetId>" of the last tweet already shown.
  let fromSec: number;
  let afterId: string | null = null;
  if (p.cursor) {
    const [ts, id] = p.cursor.split(':');
    fromSec = Number(ts);
    afterId = id;
  } else {
    const account = await provider.getUser(p.username);
    const lo = sinceSec ?? (account.createdAt ? Math.floor(Date.parse(account.createdAt) / 1000) : undefined);
    const earliest = await findEarliestTime(provider, base, { lo, hi: untilSec, resolutionSec: 86_400, budget });
    if (earliest === null) return { tweets: [], nextCursor: null, meta: { providerCalls: budget.used, query: base } };
    fromSec = earliest;
  }

  const isNew = (t: XTweet) => {
    const ts = Math.floor(Date.parse(t.createdAt) / 1000);
    return !afterId || ts > fromSec || (ts === fromSec && compareIds(t.id, afterId) > 0);
  };
  const eligible = (ts: XTweet[]) => ts.filter((t) => isNew(t) && matchesHour(t, p));

  const collected = await collectForward(provider, base, {
    fromSec,
    untilSec,
    initialSpanSec: 30 * 86_400,
    maxPagesPerWindow: 3,
    budget,
    enough: (ts) => eligible(ts).length >= PAGE_SIZE,
  });
  const tweets = sortAsc(eligible(collected)).slice(0, PAGE_SIZE);
  const last = tweets.at(-1);
  // fewer than a page with budget left over means we reached the end of the range
  const exhausted = tweets.length < PAGE_SIZE && budget.left > 0;
  return {
    tweets,
    nextCursor: last && !exhausted ? `${Math.floor(Date.parse(last.createdAt) / 1000)}:${last.id}` : null,
    meta: { providerCalls: budget.used, query: base },
  };
}
