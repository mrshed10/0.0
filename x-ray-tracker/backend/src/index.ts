import cron from 'node-cron';
import { createApp } from './app.ts';
import { env } from './config.ts';
import { createStore } from './db/index.ts';
import { ExpoNotifier } from './lib/push.ts';
import { createProvider } from './providers/index.ts';
import { runMonitorCycle } from './services/monitor.ts';

const provider = createProvider();
const store = createStore();
const notifier = new ExpoNotifier();

createApp({ provider, store, notifier }).listen(env.port, () => {
  console.log(`X-Ray Tracker API on :${env.port} (provider: ${provider.name})`);
});

// Hourly snapshot + diff of every monitored account.
// In production you can instead disable this (MONITOR_CRON=off) and call
// `npm run monitor:once` from an external scheduler (Supabase cron, GitHub Actions, Cloud Scheduler...).
if (env.monitorCron !== 'off') {
  let running = false;
  cron.schedule(env.monitorCron, async () => {
    if (running) return; // never overlap cycles
    running = true;
    try {
      await runMonitorCycle(provider, store, notifier);
    } finally {
      running = false;
    }
  });
  console.log(`[monitor] scheduled "${env.monitorCron}"`);
}
