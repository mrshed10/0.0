import type { NextFunction, Request, Response } from 'express';
import { appConfig } from '../config.ts';
import type { Store } from '../db/types.ts';

export type Feature = keyof typeof appConfig.points.costs & string;

export function today(now = new Date()): string {
  // en-CA formats as YYYY-MM-DD
  return new Intl.DateTimeFormat('en-CA', { timeZone: appConfig.points.timezone }).format(now);
}

/** Every request must carry the app's anonymous install id. */
export function requireDevice(req: Request, res: Response, next: NextFunction) {
  const id = req.header('x-device-id');
  if (!id || !/^[A-Za-z0-9_-]{8,64}$/.test(id)) return res.status(400).json({ error: 'missing_device_id' });
  res.locals.deviceId = id;
  next();
}

/**
 * Daily points system. Charges `costs[feature]` before running the handler and refunds
 * if the handler fails, so users only pay for results. Responds 429 when the daily
 * allowance is spent. Usage rows feed the `feature_usage_stats` view for pricing decisions.
 */
export function charge(store: Store, feature: string) {
  return async (req: Request, res: Response, next: NextFunction) => {
    const cost = appConfig.points.costs[feature] ?? 0;
    const deviceId: string = res.locals.deviceId;
    const day = today();
    if (cost === 0) return next();

    const r = await store.consumePoints(deviceId, day, feature, cost, appConfig.points.dailyAllowance);
    res.setHeader('X-Points-Remaining', String(Math.max(r.remaining, 0)));
    res.setHeader('X-Points-Allowance', String(r.allowance));
    if (!r.ok) {
      return res.status(429).json({ error: 'daily_points_exhausted', cost, remaining: r.remaining, allowance: r.allowance });
    }
    res.locals.refund = async () => {
      await store.consumePoints(deviceId, day, feature, -cost, appConfig.points.dailyAllowance);
    };
    next();
  };
}
