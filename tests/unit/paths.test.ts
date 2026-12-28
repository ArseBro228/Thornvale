// The shortest walk (shortestPath in src/lib/areas.ts) looks only at the ways out of the place it stands at.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';

type Way = { a: string; b: string; seconds: number };
/** As it was until v0.41.6: every way of the world is looked at in every step. */
function plain(from: string, to: string, paths: Way[], allowed: (id: string) => boolean): { zones: string[]; total: number } | null {
  if (from === to) return { zones: [], total: 0 };
  const dist = new Map<string, number>([[from, 0]]), prev = new Map<string, string>(), done = new Set<string>();
  while (true) {
    let u: string | null = null, best = Infinity;
    for (const [k, d] of dist) if (!done.has(k) && d < best) [u, best] = [k, d];
    if (u === null) return null;
    if (u === to) {
      const zones: string[] = [];
      for (let v: string | undefined = to; v && v !== from; v = prev.get(v)) zones.unshift(v);
      return { zones, total: best };
    }
    done.add(u);
    for (const p of paths) {
      const v = p.a === u ? p.b : p.b === u ? p.a : null;
      if (!v || done.has(v) || !allowed(v)) continue;
      if (best + p.seconds < (dist.get(v) ?? Infinity)) { dist.set(v, best + p.seconds); prev.set(v, u); }
    }
  }
}

test('the same walk as before, also where two are equally long', async () => {
  const { shortestPath } = await moduleOf("export { shortestPath } from './areas.ts';", /\/areas\.ts$/, { DISTRICTS: [] });
  let seed = 3;
  const rnd = (n: number) => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor((seed / 2147483648) * n); };
  let found = 0, none = 0;
  for (let world = 0; world < 60; world++) {
    const n = 4 + rnd(16), id = () => `p${rnd(n)}`;
    const paths: Way[] = Array.from({ length: rnd(3 * n) }, () => ({ a: id(), b: id(), seconds: 10 * (1 + rnd(4)) }));
    const shut = new Set(Array.from({ length: rnd(3) }, id)), allowed = (x: string) => !shut.has(x);
    for (let i = 0; i < 20; i++) {
      const [from, to] = [id(), id()], want = plain(from, to, paths, allowed);
      assert.deepEqual(shortestPath(from, to, paths, allowed), want);
      if (want) found++; else none++;
    }
  }
  assert.ok(found > 200 && none > 100, `${found} walks, ${none} without a way`);
});

test('another list of ways is another world', async () => {
  const { shortestPath } = await moduleOf("export { shortestPath } from './areas.ts';", /\/areas\.ts$/, { DISTRICTS: [] });
  const one: Way[] = [{ a: 'mill', b: 'cave', seconds: 30 }], two: Way[] = [...one, { a: 'cave', b: 'keep', seconds: 20 }];
  assert.equal(shortestPath('mill', 'keep', one, () => true), null);
  assert.deepEqual(shortestPath('mill', 'keep', two, () => true), { zones: ['cave', 'keep'], total: 50 });
  assert.equal(shortestPath('mill', 'keep', one, () => true), null);
});
