// How often the game asks who else is here (watchNearby in src/lib/social.svelte.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';

test('every 15 seconds while somebody else is here and the map in view, else with the calm heartbeat', async () => {
  let n = 0, beat = () => {}, pace = 0, asked = 0;
  const screen = { map: true };
  const m = await moduleOf("export * from './social.svelte.ts';", /\/social\.svelte\.ts$/, {
    game: { me: {} }, screen, setHot: (_: string, s: number) => { pace = s; }, onBeat: (f: () => void) => { beat = f; return () => { beat = () => {}; }; },
    supabase: { rpc: async () => { asked++; return { data: { here: [], here_n: n, recent: [], challenges: [] }, error: null }; } },
  });
  const next = async (others: number, map = true) => { n = others; screen.map = map; beat(); await new Promise((r) => setImmediate(r)); return pace; };
  const stop = m.watchNearby();
  assert.equal(asked, 1, 'at once when the list opens');
  assert.equal(await next(0), 0, 'alone');
  assert.equal(await next(3), 15);
  assert.equal(await next(3, false), 0, 'behind another tab');
  assert.equal(await next(3), 15);
  assert.equal(asked, 5, 'every heartbeat brings the list');
  stop();
  assert.equal(pace, 0);
  await next(3);
  assert.equal(asked, 5, 'closed: nobody asks any more');
});
