import { parseQuery } from '../lib/query.ts';
import { hashString, rng } from '../lib/rng.ts';
import { DataProvider, Page, ProviderError, SearchSort, XTweet, XUser } from './types.ts';

/**
 * Offline provider with deterministic fake data. Lets the whole app (all 4 tabs,
 * the hourly monitor and push notifications) be exercised without an API key.
 *
 * - Every username maps to a stable fake profile.
 * - Profiles and following-lists drift every hour so the monitor has something to detect.
 * - Search understands the operators the services use: #tag, from:, "phrase", since_time:, until_time:.
 */
export class MockProvider implements DataProvider {
  readonly name = 'mock';
  private readonly pageSize = 50;
  /** Overridable for tests. */
  now: () => number = () => Date.now();

  async getUser(username: string): Promise<XUser> {
    if (username.toLowerCase() === 'notfound') throw new ProviderError('User not found', 404, 'user_not_found');
    return this.user(username, this.hourBucket());
  }

  async getFollowers(username: string, cursor?: string | null): Promise<Page<XUser>> {
    const r = rng(`followers:${username}`);
    const total = 120 + Math.floor(r() * 400);
    const all = Array.from({ length: total }, (_, i) => this.fakeFollower(`${username}:${i}`));
    return this.paginate(all, cursor);
  }

  async getFollowing(username: string, cursor?: string | null): Promise<Page<XUser>> {
    const bucket = this.hourBucket();
    const r = rng(`following:${username}`);
    const base = 40 + Math.floor(r() * 60);
    const ids: number[] = [];
    for (let i = 0; i < base; i++) {
      // each hour, ~1 in 25 accounts flips between followed / unfollowed
      const flips = rng(`flip:${username}:${i}:${bucket}`)() < 0.04;
      if (!flips) ids.push(i);
    }
    ids.push(1000 + (bucket % 7)); // a "new follow" that rotates every hour
    const all = ids.map((i) => this.user(`acct_${hashString(username + i).toString(36).slice(0, 7)}`, 0));
    return this.paginate(all, cursor);
  }

  async searchTweets(query: string, sort: SearchSort, cursor?: string | null): Promise<Page<XTweet>> {
    const q = parseQuery(query);
    let corpus = q.from ? this.timeline(q.from) : this.hashtagCorpus(q.hashtags[0] ?? q.words[0] ?? 'x');
    corpus = corpus.filter((t) => {
      const ts = Date.parse(t.createdAt) / 1000;
      if (q.sinceTime !== undefined && ts < q.sinceTime) return false;
      if (q.untilTime !== undefined && ts >= q.untilTime) return false;
      if (q.from && q.hashtags.length && !q.hashtags.every((h) => t.text.includes('#' + h))) return false;
      if (q.phrases.length && !q.phrases.every((p) => t.text.toLowerCase().includes(p.toLowerCase()))) return false;
      return true;
    });
    corpus.sort((a, b) =>
      sort === 'latest' ? b.createdAt.localeCompare(a.createdAt) : b.likeCount - a.likeCount,
    );
    return this.paginate(corpus, cursor);
  }

  // ---------------------------------------------------------------- helpers

  private hourBucket() {
    return Math.floor(this.now() / 3_600_000);
  }

  private paginate<T>(all: T[], cursor?: string | null): Page<T> {
    const start = cursor ? Number(cursor) : 0;
    const items = all.slice(start, start + this.pageSize);
    const next = start + this.pageSize < all.length ? String(start + this.pageSize) : null;
    return { items, nextCursor: next };
  }

  private user(username: string, bucket: number): XUser {
    const r = rng(`user:${username.toLowerCase()}`);
    const created = new Date(Date.UTC(2008 + Math.floor(r() * 15), Math.floor(r() * 12), 1 + Math.floor(r() * 27), Math.floor(r() * 24), Math.floor(r() * 60)));
    const cities = ['الرياض', 'جدة', 'الدمام', 'مكة المكرمة', 'المدينة المنورة', 'أبها', ''];
    const bios = ['مهتم بالتقنية والبيانات', 'كاتب ومحلل', 'حساب شخصي', 'رياضة | سفر | قهوة', ''];
    // Every 3 hours the bio/location of a monitored account may change (demo of change log)
    const drift = rng(`drift:${username.toLowerCase()}:${Math.floor(bucket / 3)}`);
    const changed = bucket > 0 && drift() < 0.5;
    return {
      id: String(hashString(username.toLowerCase())),
      username,
      name: changed ? `${username} ✨` : username.replace(/_/g, ' '),
      avatarUrl: `https://i.pravatar.cc/150?u=${encodeURIComponent(username)}`,
      hasDefaultAvatar: false,
      bio: changed ? bios[Math.floor(drift() * bios.length)] : bios[Math.floor(r() * bios.length)],
      url: changed && drift() < 0.5 ? `https://example.com/${username}` : null,
      location: changed ? cities[Math.floor(drift() * cities.length)] : cities[Math.floor(r() * cities.length)],
      createdAt: created.toISOString(),
      birthDate: r() < 0.3 ? `19${70 + Math.floor(r() * 30)}-0${1 + Math.floor(r() * 9)}-1${Math.floor(r() * 9)}` : null,
      followersCount: Math.floor(r() * 50000),
      followingCount: Math.floor(r() * 2000),
      tweetsCount: Math.floor(r() * 20000),
      verified: r() < 0.2,
      isProtected: false,
    };
  }

  private fakeFollower(key: string): XUser {
    const r = rng(key);
    const kind = r(); // ~30% look fake, ~10% inactive-ish
    const now = this.now();
    const username = kind < 0.3 ? `user${Math.floor(r() * 1e9)}` : `f_${hashString(key).toString(36)}`;
    const ageDays = kind < 0.3 ? Math.floor(r() * 25) : 100 + Math.floor(r() * 4000);
    return {
      id: String(hashString(key)),
      username,
      name: username,
      avatarUrl: kind < 0.25 ? null : `https://i.pravatar.cc/150?u=${username}`,
      hasDefaultAvatar: kind < 0.25,
      bio: kind < 0.3 ? '' : 'bio',
      url: null,
      location: '',
      createdAt: new Date(now - ageDays * 86_400_000).toISOString(),
      birthDate: null,
      followersCount: kind < 0.3 ? Math.floor(r() * 3) : 50 + Math.floor(r() * 3000),
      followingCount: kind < 0.3 ? 500 + Math.floor(r() * 4000) : 50 + Math.floor(r() * 800),
      tweetsCount: kind < 0.4 ? 0 : 10 + Math.floor(r() * 5000),
      verified: false,
      isProtected: false,
    };
  }

  private hashtagCorpus(tag: string): XTweet[] {
    const r = rng(`tag:${tag}`);
    const start = Date.UTC(2012 + Math.floor(r() * 10), Math.floor(r() * 12), 1 + Math.floor(r() * 27), Math.floor(r() * 24), Math.floor(r() * 60), Math.floor(r() * 60));
    const tweets: XTweet[] = [];
    let t = start;
    for (let i = 0; i < 300; i++) {
      const author = this.user(`tw_${hashString(tag + (i % 120)).toString(36).slice(0, 6)}`, 0);
      tweets.push({
        id: String(1e15 + hashString(tag + i)),
        text: i === 0 ? `أطلق اليوم وسم #${tag} 🎉 شاركونا آراءكم` : `مشاركة رقم ${i} في #${tag}`,
        createdAt: new Date(t).toISOString(),
        url: `https://x.com/${author.username}/status/${1e15 + hashString(tag + i)}`,
        author,
        likeCount: Math.floor(r() * 500),
        retweetCount: Math.floor(r() * 100),
        replyCount: Math.floor(r() * 50),
      });
      t += Math.floor(r() * (i < 20 ? 600_000 : 6 * 3_600_000)); // dense at the start, then sparse
    }
    return tweets;
  }

  private timeline(username: string): XTweet[] {
    const author = this.user(username, 0);
    const r = rng(`tl:${username}`);
    const words = ['السعودية', 'الرياض', 'تقنية', 'كرة', 'قهوة', 'عمل', 'سفر', 'كتاب', 'AI', 'رؤية'];
    const out: XTweet[] = [];
    let t = Date.parse(author.createdAt ?? '2015-01-01');
    const end = this.now();
    for (let i = 0; t < end && i < 600; i++) {
      const w1 = words[Math.floor(r() * words.length)];
      const w2 = words[Math.floor(r() * words.length)];
      const id = String(1e15 + hashString(username + i));
      out.push({
        id,
        text: `تغريدة ${i + 1}: حديث عن ${w1} و${w2} #${w1}`,
        createdAt: new Date(t).toISOString(),
        url: `https://x.com/${username}/status/${id}`,
        author,
        likeCount: Math.floor(r() * 300),
        retweetCount: Math.floor(r() * 60),
        replyCount: Math.floor(r() * 20),
      });
      t += Math.floor(r() * 7 * 86_400_000);
    }
    return out;
  }
}
