import { env } from '../config.ts';
import { MemoryStore } from './memoryStore.ts';
import { SupabaseStore } from './supabaseStore.ts';
import type { Store } from './types.ts';

export function createStore(): Store {
  if (env.supabaseUrl && env.supabaseServiceRoleKey) return new SupabaseStore(env.supabaseUrl, env.supabaseServiceRoleKey);
  console.warn('[store] SUPABASE_URL not set — using in-memory store (data is lost on restart)');
  return new MemoryStore();
}
export * from './types.ts';
