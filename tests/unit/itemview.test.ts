// The search of every gear list (src/lib/itemview.svelte.ts): in another language a piece has two names, and both find it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { moduleOf } from './module.ts';

const same = (x: unknown) => x;
const { ItemView } = await moduleOf("export * from './itemview.svelte.ts';", /\/(itemview\.svelte|types|itemsort)\.ts$/, { __t: same, trObj: same, store: { get: () => null, json: (_: string, d: unknown) => d } });
const helm = { id: 1, name: 'Сталевий шолом +2', rarity: 'rare', t: { id: 'h', name: 'Сталевий шолом', name_en: 'Steel Helm', slot: 'head', rarity: 'common', min_level: 20 } };
const sword = { id: 2, t: { id: 's', name: 'Rusty Sword', slot: 'weapon', rarity: 'common', min_level: 1 } };

test('a piece is found by the name the player reads, by the English one, by its rarity and by the words of the list', () => {
  const view = new ItemView('test', (x: unknown) => x, (x: { t: { slot: string } }) => (x.t.slot === 'head' ? 'Голова' : 'Зброя'));
  const found = (q: string) => { view.query = q; return [helm, sword].filter((x) => view.pass(x, {})).map((x) => x.id); };
  assert.deepEqual(found(''), [1, 2]);
  assert.deepEqual(found('ШОЛОМ'), [1]);
  assert.deepEqual(found(' helm '), [1]);
  assert.deepEqual(found('rare'), [1]);
  assert.deepEqual(found('голова'), [1]);
  assert.deepEqual(found('sword'), [2]);
  assert.deepEqual(found('axe'), []);
});
