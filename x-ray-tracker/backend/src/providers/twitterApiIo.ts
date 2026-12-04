import { appConfig, env } from '../config.ts';
import { DataProvider, Page, ProviderError, SearchSort, XTweet, XUser } from './types.ts';

/**
 * TwitterAPI.io adapter (https://docs.twitterapi.io).
 * Auth: `X-API-Key` header. Pagination: `cursor` / `next_cursor` + `has_next_page`.
 * All field mapping lives in `toUser` / `toTweet`, so if the vendor renames a field
 * only those two functions need to change.
 */
export class TwitterApiIoProvider implements DataProvider {
  readonly name = 'twitterapi_io';
  private readonly cfg = appConfig.provider.twitterapi_io;

  constructor(private readonly apiKey: string = env.twitterApiIoKey) {
    if (!apiKey) throw new Error('TWITTERAPI_IO_KEY is not set (or use DATA_PROVIDER=mock)');
  }

  async getUser(username: string): Promise<XUser> {
    const res = await this.get('/twitter/user/info', { userName: username });
    if (!res.data) throw new ProviderError(`User @${username} not found`, 404, 'user_not_found');
    return toUser(res.data);
  }

  async getFollowers(username: string, cursor?: string | null): Promise<Page<XUser>> {
    const res = await this.get('/twitter/user/followers', { userName: username, cursor: cursor ?? '', pageSize: '200' });
    return page((res.followers ?? []).map(toUser), res);
  }

  async getFollowing(username: string, cursor?: string | null): Promise<Page<XUser>> {
    const res = await this.get('/twitter/user/followings', { userName: username, cursor: cursor ?? '', pageSize: '200' });
    return page((res.followings ?? []).map(toUser), res);
  }

  async searchTweets(query: string, sort: SearchSort, cursor?: string | null): Promise<Page<XTweet>> {
    const res = await this.get('/twitter/tweet/advanced_search', {
      query,
      queryType: sort === 'latest' ? 'Latest' : 'Top',
      cursor: cursor ?? '',
    });
    return page((res.tweets ?? []).map(toTweet), res);
  }

  private async get(path: string, params: Record<string, string>): Promise<any> {
    const url = new URL(path, this.cfg.baseUrl);
    for (const [k, v] of Object.entries(params)) if (v !== '') url.searchParams.set(k, v);

    let lastErr: unknown;
    for (let attempt = 0; attempt <= this.cfg.maxRetries; attempt++) {
      try {
        const r = await fetch(url, {
          headers: { 'X-API-Key': this.apiKey },
          signal: AbortSignal.timeout(this.cfg.timeoutMs),
        });
        if (r.status === 404) throw new ProviderError('Not found', 404, 'not_found');
        if (r.status === 429 || r.status >= 500) {
          lastErr = new ProviderError(`Provider HTTP ${r.status}`, 502);
          await sleep(500 * 2 ** attempt);
          continue;
        }
        if (!r.ok) throw new ProviderError(`Provider HTTP ${r.status}: ${await r.text()}`, 502);
        const body = await r.json();
        if (body?.status === 'error') {
          throw new ProviderError(body.msg || body.message || 'Provider error', 502);
        }
        return body;
      } catch (e) {
        if (e instanceof ProviderError && e.status !== 502) throw e;
        lastErr = e;
        if (attempt < this.cfg.maxRetries) await sleep(500 * 2 ** attempt);
      }
    }
    throw lastErr instanceof ProviderError ? lastErr : new ProviderError(String(lastErr));
  }
}

function page<T>(items: T[], res: any): Page<T> {
  return { items, nextCursor: res.has_next_page && res.next_cursor ? String(res.next_cursor) : null };
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

/** X dates look like "Thu Dec 13 08:41:26 +0000 2007"; Date can parse that, ISO too. */
function isoDate(v: unknown): string | null {
  if (!v) return null;
  const d = new Date(String(v));
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

export function toUser(u: any): XUser {
  const avatar: string | null = u.profilePicture ?? u.profile_image_url_https ?? u.profile_image_url ?? null;
  const expandedUrl =
    u.profile_bio?.entities?.url?.urls?.[0]?.expanded_url ?? u.entities?.url?.urls?.[0]?.expanded_url ?? u.url ?? null;
  return {
    id: String(u.id ?? u.id_str ?? u.userId ?? ''),
    username: String(u.userName ?? u.screen_name ?? u.username ?? ''),
    name: String(u.name ?? ''),
    avatarUrl: avatar,
    hasDefaultAvatar: !avatar || /default_profile_images/.test(avatar) || u.default_profile_image === true,
    bio: String(u.description ?? u.profile_bio?.description ?? ''),
    url: expandedUrl,
    location: String(u.location ?? ''),
    createdAt: isoDate(u.createdAt ?? u.created_at),
    birthDate: u.birthdate ?? u.birthDate ?? null,
    followersCount: Number(u.followers ?? u.followers_count ?? 0),
    followingCount: Number(u.following ?? u.friends_count ?? u.following_count ?? 0),
    tweetsCount: Number(u.statusesCount ?? u.statuses_count ?? 0),
    verified: Boolean(u.isBlueVerified ?? u.isVerified ?? u.verified ?? false),
    isProtected: Boolean(u.protected ?? u.isProtected ?? false),
  };
}

export function toTweet(t: any): XTweet {
  const author = toUser(t.author ?? {});
  return {
    id: String(t.id),
    text: String(t.text ?? t.full_text ?? ''),
    createdAt: isoDate(t.createdAt ?? t.created_at) ?? new Date(0).toISOString(),
    url: t.url ?? `https://x.com/${author.username}/status/${t.id}`,
    author,
    likeCount: Number(t.likeCount ?? 0),
    retweetCount: Number(t.retweetCount ?? 0),
    replyCount: Number(t.replyCount ?? 0),
  };
}
