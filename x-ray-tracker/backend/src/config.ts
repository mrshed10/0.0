import 'dotenv/config';
import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

const here = dirname(fileURLToPath(import.meta.url));

const AppConfigSchema = z.object({
  provider: z.object({
    twitterapi_io: z.object({
      baseUrl: z.string().url(),
      timeoutMs: z.number().int().positive(),
      maxRetries: z.number().int().min(0),
    }),
  }),
  points: z.object({
    dailyAllowance: z.number().int().positive(),
    timezone: z.string(),
    costs: z.record(z.string(), z.number().int().min(0)),
  }),
  limits: z.object({
    followerAuditSampleSize: z.number().int().positive(),
    tweetInspectorMaxPages: z.number().int().positive(),
    hashtagMaxSearchCalls: z.number().int().positive(),
    monitorMaxAccountsPerDevice: z.number().int().positive(),
    monitorMaxFollowingTracked: z.number().int().positive(),
  }),
  followerAudit: z.object({
    newAccountDays: z.number().positive(),
    followRatioThreshold: z.number().positive(),
    minFollowingForRatio: z.number().int().min(0),
    inactiveDays: z.number().positive(),
    fakeScoreThreshold: z.number().positive(),
    weights: z.object({
      defaultAvatar: z.number(),
      newAccount: z.number(),
      noTweets: z.number(),
      badFollowRatio: z.number(),
      emptyBio: z.number(),
      digitHeavyHandle: z.number(),
    }),
  }),
});

export type AppConfig = z.infer<typeof AppConfigSchema>;
export type FollowerAuditConfig = AppConfig['followerAudit'];

const configPath = process.env.APP_CONFIG_PATH || resolve(here, '../config/app.config.json');

export const appConfig: AppConfig = AppConfigSchema.parse(JSON.parse(readFileSync(configPath, 'utf8')));

export const env = {
  port: Number(process.env.PORT || 8080),
  dataProvider: (process.env.DATA_PROVIDER || 'mock') as 'mock' | 'twitterapi_io',
  twitterApiIoKey: process.env.TWITTERAPI_IO_KEY || '',
  supabaseUrl: process.env.SUPABASE_URL || '',
  supabaseServiceRoleKey: process.env.SUPABASE_SERVICE_ROLE_KEY || '',
  expoAccessToken: process.env.EXPO_ACCESS_TOKEN || '',
  monitorCron: process.env.MONITOR_CRON || '7 * * * *',
};
