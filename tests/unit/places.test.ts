// Guild buildings are places of the world: when they come and go, what is fetched (settlement.svelte.ts, reloadPlaces in game.svelte.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf, quiet } from './module.ts';

const settle = async () => { for (let i = 0; i < 20; i++) await Promise.resolve(); };
const zone = (id: string, sort: number, settlement: number | null = null) => ({ id, name: id, sort, settlement });

test('the places are fetched when a building appears or is gone, and not at the start of the game', async () => {
  let set: (s: unknown) => void = () => {}, asked = 0, comes = true;
  const game = { zones: [] as unknown[] };
  const m = await moduleOf("export * from './settlement.svelte.ts';", /\/settlement\.svelte\.ts$/, {
    game, trData: (s: string) => s, loadInto: async (_: string, f: typeof set) => { set = f; }, reloadPlaces: async () => { asked++; return comes; },
  });
  await m.loadSettlements();
  const list = async (...zones: (string | null)[]) => { const n = asked; set({ settlements: zones.map((z, i) => ({ id: i, zone: z, x: '1', y: '2' })), types: [] }); await settle(); return asked - n; };
  assert.equal(await list('stl_1'), 0, 'the world is not here yet: it comes with the places of today');
  game.zones = [zone('mill', 1), zone('old_mine', 2), zone('stl_1', 1001, 1)];
  assert.equal(await list('stl_1', 'old_mine', null), 0, 'nothing new: works on a resource site share its place');
  comes = false;
  assert.equal(await list('stl_1', 'stl_2'), 1, 'a new building');
  comes = true;
  assert.equal(await list('stl_1', 'stl_2'), 1, 'its place did not come: asked again');
  assert.equal(await list('stl_1', 'stl_2'), 0, 'the server has no place for it: not asked for ever');
  assert.equal(await list(), 1, 'a building that is gone');
  game.zones = [zone('mill', 1)];
  assert.equal(await list('stl_9'), 1, 'one that goes up');
  game.zones = [zone('mill', 1), zone('stl_9', 1009, 9)];
  assert.equal(await list(), 1, 'and comes down again before anybody looked');
});

test('only the guilds\' places and the paths to them are fetched, and put to the others', async () => {
  const asked: string[] = [];
  const rows: Record<string, unknown[]> = { zones: [zone('stl_2', 1002, 2), zone('stl_7', 1007, 7)], zone_paths: [{ a: 'mill', b: 'stl_2', seconds: 60 }, { a: 'stl_7', b: 'mill', seconds: 90 }] };
  const from = (table: string) => {
    const q: any = { then: (r: any) => Promise.resolve({ data: rows[table], error: null }).then(r) };
    for (const f of ['select', 'not', 'or', 'order', 'range']) q[f] = (...a: unknown[]) => { if (f === 'not' || f === 'or') asked.push(`${table}.${f}(${a.join()})`); return q; };
    return q;
  };
  const m = await moduleOf("export * from './game.svelte.ts';", /\/(game\.svelte|worldtables|share|logjoin)\.ts$/, { net: quiet, HIDDEN_CLASSES: [], supabase: { from } });
  m.game.zones = [zone('mill', 1), zone('cave', 5), zone('stl_1', 1001, 1), zone('stl_2', 1002, 2), zone('last', 2000)];
  m.game.paths = [{ a: 'cave', b: 'mill', seconds: 30 }, { a: 'mill', b: 'stl_1', seconds: 50 }, { a: 'mill', b: 'stl_2', seconds: 60 }];
  assert.equal(await m.reloadPlaces(), true);
  assert.deepEqual(asked, ['zones.not(settlement,is,)', 'zone_paths.or(a.like.stl_*,b.like.stl_*)']);
  assert.deepEqual(m.game.zones.map((z: { id: string }) => z.id), ['mill', 'cave', 'stl_2', 'stl_7', 'last']);
  assert.deepEqual(m.game.paths.map((p: { a: string; b: string }) => `${p.a}-${p.b}`), ['cave-mill', 'mill-stl_2', 'stl_7-mill']);
});
