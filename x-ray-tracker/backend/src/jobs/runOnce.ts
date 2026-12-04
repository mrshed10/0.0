/** One monitor cycle, then exit. For external schedulers. Requires Supabase (memory store would be empty). */
import { createStore } from '../db/index.ts';
import { ExpoNotifier } from '../lib/push.ts';
import { createProvider } from '../providers/index.ts';
import { runMonitorCycle } from '../services/monitor.ts';

const r = await runMonitorCycle(createProvider(), createStore(), new ExpoNotifier());
console.log(JSON.stringify(r));
