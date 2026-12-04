/** Tiny TTL cache: repeated lookups of the same hashtag/account don't hit the paid API again. */
export class TtlCache<T> {
  private map = new Map<string, { value: T; expires: number }>();
  constructor(private ttlMs: number, private maxEntries = 500) {}

  async getOrSet(key: string, load: () => Promise<T>): Promise<T> {
    const hit = this.map.get(key);
    if (hit && hit.expires > Date.now()) return hit.value;
    const value = await load();
    if (this.map.size >= this.maxEntries) this.map.delete(this.map.keys().next().value!);
    this.map.set(key, { value, expires: Date.now() + this.ttlMs });
    return value;
  }
}
