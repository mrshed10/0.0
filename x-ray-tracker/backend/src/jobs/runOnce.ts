/** One monitor cycle, then exit. For external schedulers. Requires Supabase (memory store would be empty). */
import { createStore } from '../db/index.ts';
import { ExpoNotifier } from '../lib/push.ts';
import { createProvider } from '../providers/index.ts';
import { runMonitorCycle } from '../services/monitor.ts';

const store = createStore();
if (store.kind !== 'supabase') {
  console.error('monitor:once needs SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY (the in-memory store has no monitors).');
  process.exit(1);
}
const r = await runMonitorCycle(createProvider(), store, new ExpoNotifier());
console.log(JSON.stringify(r));
process.exit(0);
