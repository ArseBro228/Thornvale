// v0.43.1: the numbers the item card gives for what a rarity does.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

let N: any;
before(async () => {
  const stubs: Record<string, string> = { words: 'export const __t = (s) => s, trObj = (x) => x, trData = (x) => x, plural = (n, a, b) => b, U = (n, u) => n + u, fmtDur = (x) => x, i18n = {}; __t.w = () => "";' };
  const r = await build({ entryPoints: [fileURLToPath(new URL('../../src/lib/itemnums.ts', import.meta.url))], bundle: true, format: 'esm', write: false, logLevel: 'error', plugins: [{ name: 'stubs', setup(b) {
    b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 's' }));
    b.onLoad({ filter: /.*/, namespace: 's' }, (a) => ({ contents: stubs[a.path], loader: 'js' }));
  } }] });
  N = await import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
});
const piece = (item: object, over: object = {}) => ({ quality: 'normal', quality_mult: 1, bonus: {}, item: { slot: 'weapon', rarity: 'common', ...item }, ...over });
const byKey = (list: any[]) => Object.fromEntries(list.map((c) => [c.key, [c.before, Math.round(c.after * 1000) / 1000]]));

test('base stats: ten percent a step above the pattern, shown with and without it', () => {
  const fx = N.rarityEffect(piece({ atk: 20, str: 3 }, { rarity: 'epic', quality: 'fine', quality_mult: 1.43 }));   // 1.1 make × 1.3 rarity
  assert.deepEqual([fx.steps, Math.round(fx.mult * 100), fx.count], [3, 130, [2, 2]]);
  assert.deepEqual(byKey(fx.base), { atk: [22, 29], str: [3, 4] });
});

test('a gain that rounding hides is still listed', () => {
  const fx = N.rarityEffect(piece({ def: 3, slot: 'chest' }, { rarity: 'uncommon', quality_mult: 1.1 }));
  assert.deepEqual(byKey(fx.base), { def: [3, 3] });
});

test('the +N is not part of what rarity multiplies', () => {
  const fx = N.rarityEffect(piece({ atk: 100 }, { rarity: 'rare', upgrade: 5, quality_mult: 1.2 + 5 * 0.08 }));
  assert.deepEqual(byKey(fx.base), { atk: [140, 160] });
});

test('Junk of a better pattern loses a quarter, and a piece of its own rarity changes nothing', () => {
  assert.deepEqual(byKey(N.rarityEffect(piece({ atk: 20 }, { rarity: 'trash', quality_mult: 0.75 })).base), { atk: [20, 15] });
  const same = N.rarityEffect(piece({ atk: 20, rarity: 'rare' }, { rarity: 'rare' }));
  assert.deepEqual([same.mult, same.base, same.strong], [1, [], 1]);
});

test('legendary lines are a quarter stronger, mythical a half; a tool is stronger from epic', () => {
  const sword = (rarity: string, rolled: object) => N.rarityEffect(piece({ atk: 10 }, { rarity, quality_mult: rarity === 'mythical' ? 1.5 : 1.4, rolled }));
  assert.deepEqual(byKey(sword('legendary', { str: 5, crit: 0.025, dex: 1 }).lines), { str: [4, 5], crit: [0.02, 0.025], dex: [1, 1] });
  assert.equal(sword('mythical', { str: 6, crit: 0.03, vit: 3, dex: 3 }).strong, 1.5);
  assert.equal(sword('epic', { str: 5, dex: 2 }).strong, 1);
  const pick = N.rarityEffect(piece({ slot: 'tool', tool_tier: 2 }, { rarity: 'epic', rolled: { w_speed: 0.05, w_yield: 0.025 } }));
  assert.deepEqual([pick.strong, pick.base, byKey(pick.lines).w_speed], [1.25, [], [0.04, 0.05]]);
});

test('a piece raised in rarity after it was made claims no stronger lines', () => {
  assert.deepEqual(N.rarityEffect(piece({ atk: 10 }, { rarity: 'legendary', quality_mult: 1.4, rolled: { str: 4, dex: 4 } })).lines, []);
});

test('a belt of epic rarity or better has one use more', () => {
  const fx = N.rarityEffect(piece({ slot: 'belt', belt_uses: 3, belt_carry: 40 }, { rarity: 'epic', quality_mult: 1.3 }));
  assert.deepEqual(byKey(fx.base), { belt_uses: [3, 4], belt_carry: [40, 52] });
});

test('the workshop card: a pattern at the rarity aimed for, at a normal make', () => {
  const t = { slot: 'weapon', rarity: 'trash', name: 'Birch Crossbow', atk: 5 };
  const p = N.atRarity(t, 'mythical'), fx = N.rarityEffect(p);
  assert.deepEqual([p.rarity, Math.round(p.quality_mult * 100), Math.round(p.item.atk * p.quality_mult), fx.count, fx.strong], ['mythical', 160, 8, [4, 4], 1.5]);
  assert.equal(N.atRarity(t, t.rarity).quality_mult, 1);
});
