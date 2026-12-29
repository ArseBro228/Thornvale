// v0.40.7: which worn piece a new one is measured with, what the comparison lists, and when it gets the green arrow.
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const at = (f: string) => fileURLToPath(new URL(`../../src/lib/${f}`, import.meta.url));
let G: any, N: any;
const game = {
  me: { character: { level: 30 }, stats: { str: 99, agi: 99, dex: 99, intellect: 99 }, profs: {}, gear: {} as { titan?: boolean }, quiver: [] as { id: string; qty: number }[], arrow_pick: null as string | null },
  weaponTypes: { sword: { hands: 1 }, wand: { hands: 1 }, grimoire: { hands: 1 }, maul: { hands: 2 }, staff: { hands: 2 }, bow: { hands: 2 } }, arrowTypes: { bodkin: { atk: 14, min_level: 24 }, rough: { atk: 1, min_level: 1 }, later: { atk: 40, min_level: 60 }, bolts_rough: { atk: 1, min_level: 1 }, shot_rough: { atk: 1, min_level: 1 } },
};
before(async () => {
  (globalThis as any).__game = game;
  const stubs: Record<string, string> = {
    words: `export const __t = (s, v = []) => String(s).replace(/\\{(\\d+)\\}/g, (_, i) => v[i] ?? ''), trObj = (x) => x, trData = (x) => x, plural = (n, a, b) => n + b, U = (n, u) => n + u, fmtDur = (x) => x, i18n = {}; __t.w = (n, a, b) => (n === 1 ? a : b);`,
    game: 'export const game = globalThis.__game;', look: 'export const dressed = (e) => e, isDrawn = () => true, lookKey = (t) => t.look, OVER_FACE = ["greathelm", "cowl"];',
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

const maul = (atk: number, over: object = {}) => piece({ slot: 'weapon', wtype: 'maul', atk }, over);
const shield = (def: number) => piece({ slot: 'shield', def });
/** The comparison of the item card: what comes off, and the difference in every row. */
const card = (w: object, e: any) => {
  const s = G.swapOf(w, e), diff = G.swapDiff(w, e, s);
  return { free: s.free, on: s.on?.id ?? null, also: s.also?.id ?? null, diff: Object.fromEntries(N.numRows(diff, {}).map((r: any) => [r.key, Math.round(diff[r.key] * 1000) / 1000])) };
};

test('a ring with a free finger is a gain, not a trade with the worn ring', () => {
  const ring = (over: object) => piece({ slot: 'ring' }, over);
  const epic = ring({ bonus: { crit: 0.05, str: 9 } }), plain = ring({ bonus: { crit: 0.01, vit: 2 } });
  assert.deepEqual(card({ ring1: epic }, plain), { free: true, on: null, also: null, diff: { crit: 0.01, vit: 2 } }, 'every number of it is a gain');
  assert.equal(card({ ring2: epic }, plain).free, true, 'the first finger free');
  const both = card({ ring1: epic, ring2: ring({ bonus: { crit: 0.02 } }) }, plain);
  assert.equal(both.free, false, 'no finger left');
  assert.deepEqual(both.diff, { crit: -0.01, vit: 2 }, 'against the weaker ring');
});

test('a two-handed weapon counts against both hands', () => {
  const s = sword(60, { bonus: { crit: 0.02 } }), sh = shield(40), m = maul(90);
  assert.deepEqual(card({ hand1: s, hand2: sh }, m), { free: false, on: s.id, also: sh.id, diff: { atk: 30, def: -40, crit: -0.02 } });
  assert.equal(G.isBetter({ hand1: s, hand2: sh }, maul(900)), false, 'another grip is no green arrow');
  assert.deepEqual(card({ hand1: sword(9), hand2: sword(5) }, m).diff, { atk: 82.65 }, 'both weapons come off: they were one attack of 7.35');
  const two = maul(80);
  assert.deepEqual(card({ hand1: two }, shield(20)), { free: false, on: two.id, also: null, diff: { atk: -80, def: 20 } }, 'a shield takes the two-hander off');
  assert.equal(G.isBetter({ hand1: two }, m), true, 'one two-hander against another');
  assert.equal(card({ hand2: sh }, sword(1)).free, true, 'an empty main hand');
});

// ---- v0.42.5: the hands, with the numbers that gear_info() gave for a hero who wore just these (atk and spell_bonus) ----
const wand = (atk: number, spell_power: number, quality_mult = 1) => piece({ slot: 'weapon', wtype: 'wand', atk, spell_power }, { quality_mult });
const grimoire = (spell_power: number, quality_mult = 1) => piece({ slot: 'weapon', wtype: 'grimoire', atk: 0, spell_power }, { quality_mult });
const bow = (atk: number, quality_mult = 1) => piece({ slot: 'weapon', wtype: 'bow', atk }, { quality_mult });
const with_ = (me: object, f: () => void) => { const was = { ...game.me }; Object.assign(game.me, me); try { f(); } finally { Object.assign(game.me, was); } };
const gives = (...held: any[]) => { const o = G.together(...held); return [Math.round(o.atk ?? 0), Math.round((o.spell_power ?? 0) * 1000) / 1000]; };

test('what two hands give together is what the server says', () => {
  assert.deepEqual(gives(sword(94), sword(94)), [99, 0], 'two Duskiron Swords');
  assert.deepEqual(gives(maul(146)), [146, 0], 'a Duskiron Greatsword');
  assert.deepEqual(gives(sword(4), sword(105, { quality_mult: 0.85 })), [49, 0]);
  assert.deepEqual(gives(sword(94), sword(105, { quality_mult: 0.85 })), [96, 0]);
  assert.deepEqual(gives(sword(94, { bonus: { atk: 10 } }), sword(94)), [104, 0]);
  assert.deepEqual(gives(sword(94, { quality_mult: 1.24 }), shield(34)), [117, 0], 'a shield does not strike');
  assert.deepEqual(gives(wand(51, 0.166, 1.2), grimoire(0.177, 0.9)), [61, 0.359]);
  assert.deepEqual(gives(grimoire(0.177), grimoire(0.165, 1.3)), [0, 0.254]);
  assert.deepEqual(gives(wand(51, 0.166), wand(51, 0.166, 1.1)), [56, 0.349]);
  assert.deepEqual(gives(piece({ slot: 'weapon', wtype: 'staff', atk: 70, spell_power: 0.288 }, { quality_mult: 1.1 })), [77, 0.317]);
  assert.deepEqual(gives(bow(85)), [51, 0], 'without arrows');
  with_({ quiver: [{ id: 'rough', qty: 9 }, { id: 'bodkin', qty: 50 }, { id: 'later', qty: 5 }] }, () => assert.deepEqual(gives(bow(85, 1.1)), [109, 0], 'with the strongest arrows of its level, which a better made bow gets more out of'));
  with_({ quiver: [{ id: 'rough', qty: 9 }, { id: 'bodkin', qty: 50 }], arrow_pick: 'rough' }, () => assert.deepEqual(gives(bow(85, 1.1)), [95, 0], 'with the picked ones'));
  // v0.43.6: bolts and shot, by the kind each weapon shoots.
  const gun = (wtype: string, atk: number) => piece({ slot: 'weapon', wtype, atk });
  with_({ quiver: [{ id: 'bodkin', qty: 50 }] }, () => assert.deepEqual(gives(gun('crossbow', 60)), [36, 0], 'arrows are no bolts'));
  with_({ quiver: [{ id: 'bolts_rough', qty: 9 }] }, () => assert.deepEqual(gives(gun('crossbow', 60)), [61, 0], 'a crossbow and its bolts'));
  with_({ quiver: [{ id: 'shot_rough', qty: 9 }] }, () => assert.deepEqual(gives(gun('pistol', 30), gun('pistol', 30)), [33, 0], 'two pistols: the shot counts once for each'));
  with_({ gear: { titan: true } }, () => { assert.deepEqual(gives(maul(146), maul(152, { quality_mult: 1.1 })), [211, 0], "Titan's Grip"); assert.deepEqual(gives(maul(146), sword(94)), [126, 0]); });
});

test('two one-handed weapons against a two-handed one, and the other way round', () => {
  const [a, b, big] = [sword(94), sword(94), maul(146)];
  assert.deepEqual(card({ hand1: a, hand2: b }, big).diff, { atk: 47.3 }, 'better, not 42 worse');
  // one sword instead of the big one, then the second beside it
  assert.deepEqual(card({ hand1: big }, a).diff, { atk: -52 });
  const beside = G.swapDiff({ hand1: a }, b, G.swapOf({ hand1: a }, b, 'hand2'));
  assert.ok(Math.abs(beside.atk - 4.7) < 1e-9, `${beside.atk}`);
  // the weaker of two is swapped: half of the difference counts
  assert.deepEqual(card({ hand1: sword(4), hand2: sword(89) }, a).diff, { atk: 47.25 });
  // a shield in place of one of two weapons: the other one strikes alone again
  assert.deepEqual(card({ hand1: a, hand2: b }, shield(34)).diff, { atk: -4.7, def: 34 });
});

test('a second weapon in the free hand can make a hero weaker, and is then no gain', () => {
  const w = { hand1: sword(94) }, weak = sword(4), like = sword(89), strong = sword(200);
  assert.equal(G.isBetter(w, weak, 'hand2'), false);
  assert.equal(G.isBetter(w, like, 'hand2'), true);
  assert.deepEqual(G.swapWords(w, weak, G.swapOf(w, weak, 'hand2')).length, 1, 'and the card says why');
  assert.equal(G.bestPlace(w, like), 'hand2', 'beside the first one');
  assert.equal(G.bestPlace(w, strong), 'hand1', 'the strong one alone hits harder than both');
  assert.equal(G.bestPlace(w, shield(5)), 'hand2');
  assert.equal(G.bestPlace(w, maul(90)), 'hand1');
});

test('a grimoire is measured with a grimoire, a weapon with a weapon', () => {
  const s = sword(94), g = grimoire(0.177);
  assert.equal(G.swapOf({ hand1: s, hand2: g }, sword(50)).on.id, s.id);
  assert.equal(G.swapOf({ hand1: s, hand2: g }, grimoire(0.2)).on.id, g.id);
  assert.equal(G.swapOf({ hand1: s, hand2: shield(5) }, g).at, 'hand2', 'not in place of the only weapon');
});

test('a ring goes to a free finger, else in place of the weaker one, or just where the card was opened', () => {
  const ring = (over: object) => piece({ slot: 'ring' }, over);
  const strong = ring({ bonus: { str: 8, vit: 4 } }), weak = ring({ bonus: { str: 6, vit: 3 } }), next = ring({ bonus: { str: 7, vit: 3 } });
  assert.equal(G.bestPlace({ ring1: strong, ring2: weak }, next), 'ring2');
  assert.equal(G.bestPlace({ ring1: weak, ring2: strong }, next), 'ring1');
  assert.equal(G.bestPlace({ ring1: strong }, next), 'ring2');
  assert.equal(G.swapOf({ ring1: strong }, next, 'ring1').on.id, strong.id, 'the card of the first finger, though the second is free');
  assert.equal(G.isBetter({ ring1: strong }, next, 'ring1'), false);
  assert.equal(G.isBetter({ ring1: strong }, next), true);
});

test('why a piece cannot be worn is said in words', () => {
  assert.equal(G.whyNot(sword(5, {}, { min_level: 1 })), null);
  const w = G.whyNot(sword(5, {}, { min_level: 40, req_str: 120 }));
  assert.match(w, /level 40/); assert.match(w, /120 Strength/);
});

test('the face is hidden by a closed helmet on the head, not by one in the bag and not by an open one', () => {
  const helmet = (look: string, equipped = true) => piece({ slot: 'head', look }, { equipped });
  assert.equal(G.faceHidden([helmet('greathelm')]), true);
  assert.equal(G.faceHidden([helmet('greathelm', false), helmet('crown')]), false);
  assert.equal(G.faceHidden([piece({ slot: 'shoulders', look: 'cowl' }, { equipped: true })]), false);
  assert.equal(G.faceHidden([]), false);
});

// v0.43.1: a tool gives more than its lines. tool_work(): the tier it is made for, its power (make and +N), its lines and those of its shape.
const tool = (tier: number, over: object = {}, t: object = {}) => piece({ slot: 'tool', tool_kind: 'hammer', tool_tier: tier, ...t }, { quality: 'normal', upgrade: 0, ...over });

test('a crude tool with one work line is no upgrade over a better tool without lines', () => {
  const worn = { tool_hammer: tool(1) };
  assert.equal(G.isBetter(worn, tool(1, { quality: 'crude', bonus: { w_speed: 0.05 } })), false, 'weaker make');
  assert.equal(G.isBetter({ tool_hammer: tool(3) }, tool(1, { bonus: { w_speed: 0.05 } })), false, 'lower tier');
  assert.equal(G.isBetter({ tool_hammer: tool(1, { upgrade: 3 }) }, tool(1, { bonus: { w_speed: 0.05 } })), false, 'the worn one is upgraded');
});

test('a tool is better by its tier, its make, its +N or its lines, when nothing of it is worse', () => {
  const worn = { tool_hammer: tool(2, { quality: 'fine', bonus: { w_thrift: 0.03 } }) };
  const same = { quality: 'fine', bonus: { w_thrift: 0.03 } };
  assert.equal(G.isBetter(worn, tool(2, same)), false, 'the same');
  assert.equal(G.isBetter(worn, tool(3, same)), true, 'tier');
  assert.equal(G.isBetter(worn, tool(2, { ...same, quality: 'superior' })), true, 'make');
  assert.equal(G.isBetter(worn, tool(2, { ...same, upgrade: 1 })), true, '+1');
  assert.equal(G.isBetter(worn, tool(2, { ...same, bonus: { w_thrift: 0.03, w_learn: 0.02 } })), true, 'a line more');
  assert.equal(G.isBetter(worn, tool(3, { quality: 'normal', bonus: { w_thrift: 0.03 } })), false, 'a higher tier of a weaker make is a trade');
  assert.equal(G.isBetter(worn, tool(3, { ...same, durability: 0 })), false, 'broken');
  assert.equal(G.isBetter({}, tool(1, { quality: 'crude' })), true, 'bare hands');
});

test('the shape of a tool counts as the server counts it: a gain grows with the make, a loss does not', () => {
  const shaped = (quality: string) => tool(2, { quality, upgrade: 5 }, { mods: { w_yield: 0.1, w_speed: -0.05 } });
  assert.equal(Math.round(N.itemNums(shaped('masterwork')).w_yield * 1000), 130);
  assert.equal(Math.round(N.itemNums(shaped('masterwork')).w_speed * 1000), -50);
  assert.equal(G.isBetter({ tool_hammer: tool(2, { quality: 'normal' }) }, shaped('normal')), false, 'slower is a loss');
});

test('the comparison of a tool says why: tier, power and lines', () => {
  const c = card({ tool_hammer: tool(3) }, tool(1, { quality: 'crude', bonus: { w_speed: 0.05 } }));
  assert.deepEqual(c.diff, { tool_tier: -2, tool_power: -0.15, w_speed: 0.05 });
});
