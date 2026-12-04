import cors from 'cors';
import express, { NextFunction, Request, Response } from 'express';
import { z } from 'zod';
import { appConfig } from './config.ts';
import type { Store } from './db/types.ts';
import { TtlCache } from './lib/cache.ts';
import { normalizeHashtag, normalizeUsername, USERNAME_RE } from './lib/query.ts';
import { charge, requireDevice, today } from './middleware/points.ts';
import { DataProvider, ProviderError } from './providers/types.ts';
import { auditFollowers, FollowerAuditResult } from './services/followerAudit.ts';
import { analyzeHashtag, HashtagAnalysis } from './services/hashtag.ts';
import { checkAccount, Notifier } from './services/monitor.ts';
import { inspectTweets } from './services/tweetInspector.ts';

export class HttpError extends Error {
  constructor(readonly status: number, readonly code: string, message?: string) {
    super(message ?? code);
  }
}

const usernameSchema = z
  .string()
  .transform(normalizeUsername)
  .refine((u) => USERNAME_RE.test(u), 'invalid_username');

export function createApp(deps: { provider: DataProvider; store: Store; notifier: Notifier }) {
  const { provider, store, notifier } = deps;
  const app = express();
  app.use(cors({ exposedHeaders: ['X-Points-Remaining', 'X-Points-Allowance'] }));
  app.use(express.json({ limit: '50kb' }));

  const hashtagCache = new TtlCache<HashtagAnalysis>(24 * 3600_000); // the first tweet never changes
  const auditCache = new TtlCache<FollowerAuditResult>(6 * 3600_000);

  app.get('/health', (_req, res) => {
    res.json({ ok: true, provider: provider.name, store: store.kind });
  });

  const v1 = express.Router();
  v1.use(requireDevice);

  // ---------- device & points
  v1.post('/devices', async (req, res) => {
    const body = z.object({ pushToken: z.string().max(200).nullable().optional(), platform: z.string().max(20).optional() }).parse(req.body ?? {});
    await store.upsertDevice(res.locals.deviceId, body.pushToken, body.platform);
    res.json({ ok: true });
  });

  v1.get('/usage', async (_req, res) => {
    const u = await store.getUsage(res.locals.deviceId, today());
    res.json({
      day: today(),
      allowance: appConfig.points.dailyAllowance,
      used: u.used,
      remaining: Math.max(appConfig.points.dailyAllowance - u.used, 0),
      byFeature: u.byFeature,
      costs: appConfig.points.costs,
    });
  });

  // ---------- tab 1: hashtag finder
  v1.get('/hashtag/analyze', charge(store, 'hashtag_analyze'), async (req, res) => {
    const tag = normalizeHashtag(z.string().min(1).max(100).parse(req.query.tag));
    if (!tag) throw new HttpError(400, 'invalid_hashtag');
    res.json(await hashtagCache.getOrSet(tag.toLowerCase(), () => analyzeHashtag(provider, tag)));
  });

  // ---------- tab 2: follower audit
  v1.get('/followers/audit', charge(store, 'follower_audit'), async (req, res) => {
    const username = usernameSchema.parse(req.query.username);
    res.json(await auditCache.getOrSet(username.toLowerCase(), () => auditFollowers(provider, username)));
  });

  // ---------- tab 3: tweet inspector
  const inspectSchema = z.object({
    username: usernameSchema,
    q: z.string().max(100).optional(),
    since: z.string().datetime({ offset: true }).optional(),
    until: z.string().datetime({ offset: true }).optional(),
    hourFrom: z.coerce.number().int().min(0).max(23).optional(),
    hourTo: z.coerce.number().int().min(0).max(23).optional(),
    tz: z.coerce.number().int().min(-720).max(840).optional(),
    sort: z.enum(['newest', 'oldest']).default('newest'),
    cursor: z.string().max(500).optional(),
  });
  // Paging through results ("load more") is free; only a new search costs points.
  const chargeFirstPage = (req: Request, res: Response, next: NextFunction) =>
    req.query.cursor ? next() : charge(store, 'tweet_inspect')(req, res, next);
  v1.get('/tweets/inspect', chargeFirstPage, async (req, res) => {
    const p = inspectSchema.parse(req.query);
    res.json(
      await inspectTweets(provider, {
        username: p.username, keyword: p.q, since: p.since, until: p.until,
        hourFrom: p.hourFrom, hourTo: p.hourTo, tzOffsetMinutes: p.tz, sort: p.sort, cursor: p.cursor,
      }),
    );
  });

  // ---------- tab 4: account monitor
  v1.get('/monitors', async (_req, res) => {
    res.json({ monitors: await store.listMonitors(res.locals.deviceId), max: appConfig.limits.monitorMaxAccountsPerDevice });
  });

  v1.post(
    '/monitors',
    async (req, res, next) => {
      const username = usernameSchema.parse(req.body?.username).toLowerCase();
      if (await store.isMonitoring(res.locals.deviceId, username)) throw new HttpError(409, 'already_monitoring');
      if ((await store.countMonitors(res.locals.deviceId)) >= appConfig.limits.monitorMaxAccountsPerDevice)
        throw new HttpError(403, 'monitor_limit_reached');
      res.locals.username = username;
      next();
    },
    charge(store, 'monitor_add'),
    async (_req, res) => {
      const username: string = res.locals.username;
      await store.upsertDevice(res.locals.deviceId);
      // Validates the account exists and records the baseline snapshot (shared with other watchers).
      if (!(await store.getLatestSnapshot(username))) await checkAccount(provider, store, notifier, username);
      await store.addMonitor(res.locals.deviceId, username);
      const snap = await store.getLatestSnapshot(username);
      res.status(201).json({ username, profile: snap?.profile ?? null });
    },
  );

  v1.delete('/monitors/:username', async (req, res) => {
    await store.removeMonitor(res.locals.deviceId, usernameSchema.parse(req.params.username).toLowerCase());
    res.json({ ok: true });
  });

  v1.get('/monitors/:username', async (req, res) => {
    const username = usernameSchema.parse(req.params.username).toLowerCase();
    if (!(await store.isMonitoring(res.locals.deviceId, username))) throw new HttpError(404, 'not_monitoring');
    const before = typeof req.query.before === 'string' ? req.query.before : undefined;
    const [snap, events] = await Promise.all([
      store.getLatestSnapshot(username),
      store.listEvents(username, { limit: 50, before }),
    ]);
    if (!before) await store.markSeen(res.locals.deviceId, username);
    res.json({
      profile: snap?.profile ?? null,
      lastCheckedAt: snap?.takenAt ?? null,
      followingTracked: snap?.following.length ?? 0,
      followingTruncated: snap?.followingTruncated ?? false,
      events,
      nextBefore: events.length === 50 ? events.at(-1)!.detectedAt : null,
    });
  });

  app.use('/v1', v1);

  // ---------- errors (also refunds points when a charged request failed)
  app.use(async (err: unknown, _req: Request, res: Response, _next: NextFunction) => {
    if (res.locals.refund) await res.locals.refund().catch(() => {});
    if (err instanceof z.ZodError) return res.status(400).json({ error: 'invalid_input', details: err.issues.map((i) => i.message) });
    if (err instanceof HttpError) return res.status(err.status).json({ error: err.code });
    if (err instanceof ProviderError) return res.status(err.status).json({ error: err.code, message: err.message });
    console.error(err);
    res.status(500).json({ error: 'internal_error' });
  });

  return app;
}
