import { withTimeWindow } from '../lib/query.ts';
import { DataProvider, ProviderError, XTweet } from '../providers/types.ts';

/** X launched on 2006-03-21. Nothing can be older than this. */
export const X_EPOCH_SEC = Date.UTC(2006, 2, 21) / 1000;

/** Counts provider calls so an expensive operation can't run away with the API budget. */
export class CallBudget {
  used = 0;
  constructor(readonly max: number) {}
  take() {
    if (this.used >= this.max) throw new ProviderError('Search budget exhausted for this request', 503, 'budget_exhausted');
    this.used++;
  }
  get left() {
    return this.max - this.used;
  }
}

/**
 * Search APIs only return newest-first, so "the first tweet ever" can't be fetched directly.
 * We binary-search on time instead: "is there any match before T?" costs one call,
 * and ~20 calls narrow 20 years down to about one hour.
 *
 * Returns a window start `lo` such that the earliest match is in [lo, lo + resolutionSec),
 * or null when nothing matches at all.
 */
export async function findEarliestTime(
  provider: DataProvider,
  baseQuery: string,
  opts: { lo?: number; hi?: number; resolutionSec?: number; budget: CallBudget },
): Promise<number | null> {
  let lo = Math.floor(opts.lo ?? X_EPOCH_SEC);
  let hi = Math.ceil(opts.hi ?? Date.now() / 1000);
  const resolution = opts.resolutionSec ?? 3600;

  const existsBefore = async (until: number) => {
    opts.budget.take();
    const page = await provider.searchTweets(withTimeWindow(baseQuery, lo, until), 'latest');
    return page.items.length > 0;
  };

  if (!(await existsBefore(hi))) return null;
  // keep one call in reserve for the collection step
  while (hi - lo > resolution && opts.budget.left > 2) {
    const mid = Math.floor((lo + hi) / 2);
    if (await existsBefore(mid)) hi = mid;
    else lo = mid;
  }
  return lo;
}

/**
 * Collect tweets in chronological order starting at `fromSec`, walking forward in
 * growing time windows until `enough(collected)` is true or the budget/`untilSec` runs out.
 */
export async function collectForward(
  provider: DataProvider,
  baseQuery: string,
  opts: {
    fromSec: number;
    untilSec?: number;
    initialSpanSec?: number;
    maxPagesPerWindow?: number;
    budget: CallBudget;
    enough: (tweets: XTweet[]) => boolean;
  },
): Promise<XTweet[]> {
  const until = opts.untilSec ?? Math.ceil(Date.now() / 1000);
  let start = opts.fromSec;
  let span = opts.initialSpanSec ?? 3 * 3600;
  const maxPages = opts.maxPagesPerWindow ?? 5;
  const collected = new Map<string, XTweet>();

  while (start < until && opts.budget.left > 0) {
    const end = Math.min(start + span, until);
    const windowTweets: XTweet[] = [];
    let cursor: string | null = null;
    let pages = 0;
    do {
      opts.budget.take();
      const page = await provider.searchTweets(withTimeWindow(baseQuery, start, end), 'latest', cursor);
      windowTweets.push(...page.items);
      cursor = page.nextCursor;
      pages++;
    } while (cursor && pages < maxPages && opts.budget.left > 0);

    for (const t of windowTweets) collected.set(t.id, t);
    const sorted = sortAsc([...collected.values()]);
    if (opts.enough(sorted)) return sorted;
    start = end;
    span *= 4;
  }
  return sortAsc([...collected.values()]);
}

export function sortAsc(tweets: XTweet[]): XTweet[] {
  return tweets.sort((a, b) => a.createdAt.localeCompare(b.createdAt) || compareIds(a.id, b.id));
}

export function compareIds(a: string, b: string): number {
  try {
    const d = BigInt(a) - BigInt(b);
    return d === 0n ? 0 : d > 0n ? 1 : -1;
  } catch {
    return a.localeCompare(b);
  }
}
