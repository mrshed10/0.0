import { appConfig } from '../config.ts';
import { normalizeHashtag } from '../lib/query.ts';
import { DataProvider, XTweet, XUser } from '../providers/types.ts';
import { CallBudget, collectForward, findEarliestTime } from './search.ts';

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

const PARTICIPANTS = 10;

export async function analyzeHashtag(provider: DataProvider, rawTag: string): Promise<HashtagAnalysis> {
  const tag = normalizeHashtag(rawTag);
  const query = `#${tag}`;
  const budget = new CallBudget(appConfig.limits.hashtagMaxSearchCalls);

  const earliest = await findEarliestTime(provider, query, { budget, resolutionSec: 3600 });
  if (earliest === null) {
    return { hashtag: tag, launcher: null, firstParticipants: [], meta: { providerCalls: budget.used, analyzedTweets: 0, note: 'no_results' } };
  }

  const tweets = await collectForward(provider, query, {
    fromSec: earliest,
    initialSpanSec: 3 * 3600,
    budget,
    enough: (ts) => uniqueAuthors(ts).length >= PARTICIPANTS + 1,
  });

  const firsts = uniqueAuthors(tweets);
  const [launcher, ...rest] = firsts.map(
    (t, i): HashtagParticipant => ({
      rank: i,
      user: t.author,
      firstTweet: { id: t.id, text: t.text, createdAt: t.createdAt, url: t.url },
    }),
  );

  return {
    hashtag: tag,
    launcher: launcher ?? null,
    firstParticipants: rest.slice(0, PARTICIPANTS).map((p, i) => ({ ...p, rank: i + 1 })),
    meta: {
      providerCalls: budget.used,
      analyzedTweets: tweets.length,
      note: 'Based on X search index; deleted tweets and suspended or protected accounts are not visible.',
    },
  };
}

/** First tweet of every distinct author, in chronological order (input must be sorted ascending). */
export function uniqueAuthors(sortedTweets: XTweet[]): XTweet[] {
  const seen = new Set<string>();
  const out: XTweet[] = [];
  for (const t of sortedTweets) {
    const key = t.author.id || t.author.username.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(t);
  }
  return out;
}
