// v0.42.1: what the smith promises for one more upgrade (src/lib/upgradegain.ts).
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

let G: any;
before(async () => {
  const r = await build({ entryPoints: [fileURLToPath(new URL('../../src/lib/upgradegain.ts', import.meta.url))], bundle: true, format: 'esm', write: false, logLevel: 'error', plugins: [{ name: 'stubs', setup(b) {
    b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 's' }));
    b.onLoad({ filter: /.*/, namespace: 's' }, () => ({ loader: 'js', contents: `export const __t = (s) => s, trObj = (x) => x, trData = (x) => x, plural = (n, a, b) => n + b, U = (n, u) => n + u, fmtDur = (x) => x, i18n = {};` }));
  } }] });
  G = await import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
});
const piece = (item: object, over: object = {}) => ({ id: 1, name: 'Thing', quality_mult: 1, bonus: {}, item: { min_level: 1, rarity: 'common', ...item }, ...over });
const of = (g: any) => g.rows.map((r: any) => [r.key, r.now, r.then]);

test('every number of its own that grows is named, with what it becomes', () => {
  const g = G.upgradeGain(piece({ slot: 'weapon', wtype: 'sword', atk: 116, vit: 30 }), 0, 0.08);
  assert.deepEqual(of(g), [['atk', '116', '125'], ['vit', '30', '32']]);
  assert.equal(g.later, null);
  // the next one starts from what the piece is now
  assert.deepEqual(of(G.upgradeGain(piece({ slot: 'weapon', wtype: 'sword', atk: 116 }, { quality_mult: 1.24 }), 3, 0.08)), [['atk', '144', '153']]);
});

test('what is enchanted, set in or fixed does not grow, and is not promised', () => {
  const g = G.upgradeGain(piece({ slot: 'weapon', wtype: 'wand', atk: 50, speed: 1.2, spell_power: 0.1 }, { bonus: { crit: 0.05, vit: 40, atk: 20 } }), 0, 0.08);
  assert.deepEqual(of(g), [['atk', '50', '54'], ['spell_power', '10%', '10.8%']]);
});

test('a tool has no numbers of its own: its power grows, as tool_work() counts it', () => {
  const tool = (quality: string, up: number) => of(G.upgradeGain(piece({ slot: 'tool', tool_kind: 'pick' }, { quality, upgrade: up, quality_mult: 1 + 0.08 * up }), up, 0.08));
  assert.deepEqual(tool('normal', 0), [['power', '×1.00', '×1.02']]);
  assert.deepEqual(tool('normal', 10), [['power', '×1.20', '×1.21']], 'from +10 on by half as much');
  assert.deepEqual(tool('crude', 13), [['power', '×1.045', '×1.054']], 'never the same number twice');
});

test('a small number that rounding keeps is said, with the level at which it grows', () => {
  const g = G.upgradeGain(piece({ slot: 'weapon', wtype: 'sword', atk: 3 }), 0, 0.08);
  assert.deepEqual(g.rows, []);
  assert.equal(g.later.up, 3);
  assert.deepEqual([g.later.row.now, g.later.row.then], ['3', '4']);
});

test('a belt carries more with every level and gets a use with every second', () => {
  const belt = (upgrade: number) => piece({ slot: 'belt', belt_uses: 4, belt_carry: 60 }, { upgrade, quality_mult: 1 + 0.08 * upgrade });
  assert.deepEqual(of(G.upgradeGain(belt(0), 0, 0.08)), [['belt_carry', '60', '69']]);
  assert.deepEqual(of(G.upgradeGain(belt(1), 1, 0.08)), [['belt_uses', '4', '5'], ['belt_carry', '69', '78']]);
});

test('a piece without numbers of its own gets no promise', () => {
  assert.deepEqual(G.upgradeGain(piece({ slot: 'ring' }, { bonus: { crit: 0.05 } }), 0, 0.08), { rows: [], later: null });
});
