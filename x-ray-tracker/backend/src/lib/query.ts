/** Helpers to build / parse X advanced-search queries. */

export interface ParsedQuery {
  from?: string;
  sinceTime?: number; // unix seconds, inclusive
  untilTime?: number; // unix seconds, exclusive
  hashtags: string[];
  phrases: string[];
  words: string[];
}

export function withTimeWindow(base: string, sinceSec?: number, untilSec?: number): string {
  let q = base.trim();
  if (sinceSec !== undefined) q += ` since_time:${Math.floor(sinceSec)}`;
  if (untilSec !== undefined) q += ` until_time:${Math.floor(untilSec)}`;
  return q;
}

export function parseQuery(q: string): ParsedQuery {
  const out: ParsedQuery = { hashtags: [], phrases: [], words: [] };
  const re = /"([^"]+)"|(\S+)/g;
  let m: RegExpExecArray | null;
  while ((m = re.exec(q))) {
    if (m[1]) {
      out.phrases.push(m[1]);
      continue;
    }
    const tok = m[2];
    const [op, ...rest] = tok.split(':');
    const val = rest.join(':');
    if (val && op === 'from') out.from = val.replace(/^@/, '');
    else if (val && op === 'since_time') out.sinceTime = Number(val);
    else if (val && op === 'until_time') out.untilTime = Number(val);
    else if (tok.startsWith('#')) out.hashtags.push(tok.slice(1));
    else out.words.push(tok);
  }
  return out;
}

/** Escape user keyword input into a safe exact-phrase query fragment. */
export function phrase(s: string): string {
  const clean = s.replace(/"/g, '').trim();
  return clean ? `"${clean}"` : '';
}

/** Normalise "#السعودية", "السعودية", " #tag " -> "السعودية" / "tag". */
export function normalizeHashtag(input: string): string {
  return input.trim().replace(/^#+/, '').replace(/\s+/g, '_');
}

export function normalizeUsername(input: string): string {
  return input.trim().replace(/^@+/, '').replace(/^https?:\/\/(www\.)?(x|twitter)\.com\//i, '').split(/[/?#]/)[0];
}

export const USERNAME_RE = /^[A-Za-z0-9_]{1,15}$/;
