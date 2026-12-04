/**
 * Provider-agnostic data model. The rest of the backend (and the mobile app)
 * only ever sees these shapes, so swapping TwitterAPI.io for another vendor
 * (or the official X API) means writing one new class that implements
 * `DataProvider` — nothing else changes.
 */

export interface XUser {
  id: string;
  username: string;
  name: string;
  avatarUrl: string | null;
  /** true when the account still uses X's default profile image */
  hasDefaultAvatar: boolean;
  bio: string;
  url: string | null;
  location: string;
  /** ISO 8601 */
  createdAt: string | null;
  /** ISO date, only when the user made it public; most providers never return it */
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
  /** ISO 8601 */
  createdAt: string;
  url: string;
  author: XUser;
  likeCount: number;
  retweetCount: number;
  replyCount: number;
}

export interface Page<T> {
  items: T[];
  nextCursor: string | null;
}

export type SearchSort = 'latest' | 'top';

export interface DataProvider {
  readonly name: string;
  getUser(username: string): Promise<XUser>;
  /** Followers of a user, newest followers first (as X returns them). */
  getFollowers(username: string, cursor?: string | null): Promise<Page<XUser>>;
  /** Accounts the user follows, most recently followed first. */
  getFollowing(username: string, cursor?: string | null): Promise<Page<XUser>>;
  /**
   * X advanced search. `query` uses X search operators
   * (from:, since_time:, until_time:, "exact phrase", #tag ...).
   * With sort=latest results are newest first.
   */
  searchTweets(query: string, sort: SearchSort, cursor?: string | null): Promise<Page<XTweet>>;
}

export class ProviderError extends Error {
  constructor(message: string, readonly status: number = 502, readonly code = 'provider_error') {
    super(message);
  }
}
