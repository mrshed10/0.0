import assert from 'node:assert/strict';
import type { AddressInfo } from 'node:net';
import { after, before, test } from 'node:test';
import { createApp } from '../src/app.ts';
import { appConfig } from '../src/config.ts';
import { MemoryStore } from '../src/db/memoryStore.ts';
import { MockProvider } from '../src/providers/mock.ts';
import { checkAccount } from '../src/services/monitor.ts';

const store = new MemoryStore();
const provider = new MockProvider();
const pushes: Array<{ tokens: string[]; body: string }> = [];
const notifier = { notify: async (tokens: string[], _t: string, body: string) => void pushes.push({ tokens, body }) };
let base = '';
let server: ReturnType<ReturnType<typeof createApp>['listen']>;

before(() => {
  server = createApp({ provider, store, notifier }).listen(0);
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`;
});
after(() => server.close());

const call = (path: string, init: RequestInit = {}, device = 'device_test_1') =>
  fetch(base + path, { ...init, headers: { 'content-type': 'application/json', 'x-device-id': device, ...(init.headers ?? {}) } });

test('rejects requests without device id', async () => {
  const r = await fetch(base + '/v1/usage');
  assert.equal(r.status, 400);
});

test('points are charged per feature and exhausted with 429', async () => {
  const dev = 'device_points_1';
  const cost = appConfig.points.costs.follower_audit;
  const max = Math.floor(appConfig.points.dailyAllowance / cost);
  for (let i = 0; i < max; i++) assert.equal((await call(`/v1/followers/audit?username=acc${i}`, {}, dev)).status, 200);
  const r = await call('/v1/followers/audit?username=another', {}, dev);
  assert.equal(r.status, 429);
  const usage = await (await call('/v1/usage', {}, dev)).json();
  assert.equal(usage.byFeature.follower_audit, max * cost);
});

test('failed requests are refunded', async () => {
  const dev = 'device_refund_1';
  const r = await call('/v1/followers/audit?username=notfound', {}, dev);
  assert.equal(r.status, 404);
  const usage = await (await call('/v1/usage', {}, dev)).json();
  assert.equal(usage.used, 0);
});

test('follower audit returns a breakdown summing to the sample', async () => {
  const body = await (await call('/v1/followers/audit?username=@some_account')).json();
  const { real, fake, inactive } = body.counts;
  assert.equal(real + fake + inactive, body.sampleSize);
  assert.ok(fake > 0 && real > 0);
});

test('hashtag endpoint', async () => {
  const body = await (await call('/v1/hashtag/analyze?tag=' + encodeURIComponent('#السعودية'))).json();
  assert.equal(body.hashtag, 'السعودية');
  assert.ok(body.launcher.user.username);
  assert.equal(body.firstParticipants.length, 10);
});

test('monitor flow: add, detect changes hourly, push, list log', async () => {
  const dev = 'device_monitor_1';
  await call('/v1/devices', { method: 'POST', body: JSON.stringify({ pushToken: 'ExponentPushToken[test]' }) }, dev);
  assert.equal((await call('/v1/monitors', { method: 'POST', body: JSON.stringify({ username: '@Watched_One' }) }, dev)).status, 201);
  assert.equal((await call('/v1/monitors', { method: 'POST', body: JSON.stringify({ username: 'watched_one' }) }, dev)).status, 409);

  // advance the mock clock hour by hour until the account changes something
  const start = Date.now();
  let events: unknown[] = [];
  for (let h = 1; h <= 24 && !events.length; h++) {
    provider.now = () => start + h * 3_600_000;
    events = await checkAccount(provider, store, notifier, 'watched_one');
  }
  assert.ok(events.length > 0, 'expected changes within 24 simulated hours');
  assert.ok(pushes.some((p) => p.tokens.includes('ExponentPushToken[test]')));

  const list = await (await call('/v1/monitors', {}, dev)).json();
  assert.equal(list.monitors[0].username, 'watched_one');
  assert.ok(list.monitors[0].unseenEvents > 0);

  const detail = await (await call('/v1/monitors/watched_one', {}, dev)).json();
  assert.ok(detail.profile.createdAt);
  assert.equal(detail.events.length, list.monitors[0].unseenEvents);

  const after = await (await call('/v1/monitors', {}, dev)).json();
  assert.equal(after.monitors[0].unseenEvents, 0);
});
