// v0.40.7: which worn piece a new one is measured with, what the comparison lists, and when it gets the green arrow.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const at = (f: string) => fileURLToPath(new URL(`../../src/lib/${f}`, import.meta.url));
let G: any, N: any;
const game = { me: { character: { level: 30 }, stats: { str: 99, agi: 99, dex: 99, intellect: 99 }, profs: {}, gear: {} }, weaponTypes: { sword: { hands: 1 }, maul: { hands: 2 } } };
before(async () => {
  (globalThis as any).__game = game;
  const stubs: Record<string, string> = {
    words: `export const __t = (s, v = []) => String(s).replace(/\\{(\\d+)\\}/g, (_, i) => v[i] ?? ''), trObj = (x) => x, trData = (x) => x, plural = (n, a, b) => n + b, U = (n, u) => n + u, fmtDur = (x) => x, i18n = {}; __t.w = (n, a, b) => (n === 1 ? a : b);`,
    game: 'export const game = globalThis.__game;', look: 'export const dressed = (e) => e, isDrawn = () => true;',
  };
  const load = async (f: string) => {
    const r = await build({ entryPoints: [at(f)], bundle: true, format: 'esm', write: false, logLevel: 'error', plugins: [{ name: 'stubs', setup(b) {
      b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 's' })); b.onResolve({ filter: /\/game\.svelte$/ }, () => ({ path: 'game', namespace: 's' })); b.onResolve({ filter: /\/gearlook$/ }, () => ({ path: 'look', namespace: 's' }));
      b.onLoad({ filter: /.*/, namespace: 's' }, (a) => ({ contents: stubs[a.path], loader: 'js' }));
    } }] });
    return import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
  };
  G = await load('gearslots.ts'); N = await load('itemnums.ts');
});
let id = 0;
const piece = (item: object, over: object = {}) => ({ id: ++id, equipped: false, equip_slot: null, name: 'Thing', quality_mult: 1, bonus: {}, durability: 10, item: { min_level: 1, rarity: 'common', ...item }, ...over });
const belt = (uses: number, carry: number, over: object = {}, t: object = {}) => piece({ slot: 'belt', belt_uses: uses, belt_carry: carry, ...t }, over);
const sword = (atk: number, over: object = {}, t: object = {}) => piece({ slot: 'weapon', wtype: 'sword', atk, ...t }, over);

test('a belt is measured by what it is for', () => {
  const worn = { belt: belt(3, 30) };
  const rows = (e: any) => N.numRows(N.itemNums(e), N.itemNums(worn.belt)).map((r: any) => r.key);
  assert.deepEqual(rows(belt(8, 220, {}, { vit: 3 })), ['belt_uses', 'belt_carry', 'vit']);
  assert.equal(G.isBetter(worn, belt(8, 220)), true);
  assert.equal(G.isBetter(worn, belt(2, 30, {}, { vit: 1 })), false, 'fewer uses');
  assert.equal(G.isBetter(worn, belt(3, 30)), false, 'the same');
  // epic: one use more; every two upgrades one more, each upgrade four carried
  assert.deepEqual(N.beltNums(belt(4, 60, { rarity: 'epic', upgrade: 5, quality_mult: 1.1 })), { uses: 7, carry: 86 });
  assert.deepEqual(N.beltNums(belt(4, 60, { name: 'Sash +2' })), { uses: 5, carry: 68 });
});

test('with two weapons the weaker hand is the measure, in the bag and in the auction house', () => {
  const worn = { hand1: sword(3), hand2: sword(94) };
  assert.equal(G.against(worn, sword(50)).at, 'hand1');
  assert.equal(G.isBetter(worn, sword(50)), true);
  assert.equal(G.isBetter({ hand1: sword(94), hand2: sword(3) }, sword(50)), true);
  assert.equal(G.isBetter({ hand1: sword(94), hand2: sword(60) }, sword(50)), false);
  assert.equal(G.against({ hand1: sword(9), hand2: piece({ slot: 'shield', def: 5 }) }, sword(50)).at, 'hand1', 'a shield is no measure for a sword');
  assert.equal(G.isBetter({ hand1: sword(9) }, piece({ slot: 'shield', def: 5 })), true, 'a free hand');
  assert.equal(G.isBetter({}, sword(1)), true);
  assert.equal(G.against({}, sword(1)), null);
});

test('rings: a free finger first, then the weaker ring', () => {
  const ring = (over: object) => piece({ slot: 'ring' }, over);
  assert.equal(G.isBetter({ ring1: ring({ bonus: { crit: 0.05 } }) }, ring({ bonus: { crit: 0.01 } })), true);
  const worn = { ring1: ring({ bonus: { crit: 0.05 } }), ring2: ring({ bonus: { crit: 0.02 } }) };
  assert.equal(G.against(worn, ring({})).at, 'ring2');
  assert.equal(G.isBetter(worn, ring({ bonus: { crit: 0.03 } })), true);
  assert.equal(G.isBetter(worn, ring({ bonus: { crit: 0.01, vit: 5 } })), false);
});

test('less damage taken is better, and a doubt speaks for the new piece', () => {
  assert.equal(N.allBetter({ 'day:taken': -0.02 }, {}), true);
  assert.equal(N.allBetter({}, { 'day:taken': -0.02 }), false);
  assert.ok(N.lineWorth('day:taken', 30) < 0);
  assert.equal(N.linesBeat({ def: 100 }, { def: 100 }, 30), true, 'an equal piece is no upgrade');
  assert.equal(N.linesBeat({ def: 100 }, { def: 95, crit: 0.03 }, 30), false, 'maybe');
  assert.equal(N.linesBeat({ def: 100 }, { def: 5, crit: 0.03 }, 30), true, 'clearly worse');
});
