// v0.42.1: the screens of a town say what counts, what waits and what is missing: the rule of a court task, the deeds of a settlement, what the shipyard shows first.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readdirSync, readFileSync } from 'node:fs';
import { moduleOf } from './module.ts';
import { collectOff, fillTo, goldUp, hireOff, waiting, workOff } from '../../src/lib/settleview.ts';
import { bestOwned, shownFirst } from '../../src/lib/yard.ts';

const src = (f: string) => readFileSync(new URL(`../../src/${f}`, import.meta.url), 'utf8');
const current = (f: string) => readFileSync(new URL(`../../supabase/migrations/${f}`, import.meta.url), 'utf8');

test('a task of the court says from which level on a fight counts, and in whose lands', async () => {
  const { countsFor, splitIntro, COURT_FREE_FROM } = await moduleOf(`export { countsFor, splitIntro, COURT_FREE_FROM } from './court.svelte';`, /\/court\.svelte\.ts$/, { __t: (x: unknown) => x });
  assert.deepEqual(countsFor('hunt_home', 45), { from: 40, lands: true, free: true });
  assert.deepEqual(countsFor('hunt_home', COURT_FREE_FROM - 1), { from: COURT_FREE_FROM - 6, lands: true, free: false });
  assert.deepEqual(countsFor('hunt_home', 3), { from: 1, lands: true, free: false }, 'never below level 1');
  assert.deepEqual(countsFor('boss', 45), { from: 37, lands: false, free: true });
  for (const act of ['cook', 'gather', 'craft', 'dismantle', 'bounty', 'guardian', 'dungeon_bottom']) assert.equal(countsFor(act, 45), null, `${act}: its text says everything`);
  assert.deepEqual(splitIntro('Soldiers march on their stomachs. Cook 2 dishes in any kitchen. Or over a fire.'), ['Soldiers march on their stomachs.', 'Cook 2 dishes in any kitchen. Or over a fire.']);
  assert.deepEqual(splitIntro('Win 3 fights'), ['', 'Win 3 fights']);
  assert.match(src('components/RoyalCourt.svelte'), /<p class="goal">\{goal\}<\/p>/, 'the goal is shown whole');
});

test('the numbers of the court rule are those of the server', () => {
  const all = readdirSync(new URL('../../supabase/migrations/', import.meta.url)).sort();
  const last = all.filter((f) => /create or replace function public\.court_kills\(/i.test(current(f))).at(-1)!;
  const body = current(last).slice(current(last).search(/create or replace function public\.court_kills\(/i));
  assert.match(body.slice(0, 2500), /m\.level >= c\.level - 5/);
  assert.match(body.slice(0, 2500), /m\.level >= c\.level - 8/);
});

test('a guild building says what waits in it and why a button is off', () => {
  assert.deepEqual(waiting({ stash: 120.7, stash_cap: 4000, res_stash: { ore_2: 3.9, wood_1: 0.4 } }), { gold: 120, goods: [['ore_2', 3]], ready: true, full: false });
  assert.deepEqual(waiting({ stash: 0.6, res_stash: null }, 500), { gold: 0, goods: [], ready: false, full: false });
  assert.equal(waiting({ stash: 0, res_stash: { ore_1: 5 } }).ready, true, 'goods alone can be collected, too');
  assert.equal(waiting({ stash: 4000, stash_cap: 4000 }).full, true);
  assert.equal(collectOff({ here: false, busy: true, ready: false }), 'nothing');
  assert.equal(collectOff({ here: false, busy: true, ready: true }), 'away');
  assert.equal(collectOff({ here: true, busy: true, ready: true }), 'busy');
  assert.equal(collectOff({ here: true, busy: false, ready: true }), null);
  assert.equal(workOff({ here: false, attack: true, treasury: 0, cost: 10 }), 'away');
  assert.equal(workOff({ here: true, attack: true, treasury: 0, cost: 10 }), 'attack');
  assert.equal(workOff({ here: true, attack: false, treasury: 9, cost: 10 }), 'treasury');
  assert.equal(workOff({ here: true, attack: false, treasury: 10, cost: 10 }), null);
  assert.equal(hireOff({ soldiers: 12, max: 12, treasury: 0, upkeep: 60, attack: false }), 'full');
  assert.equal(hireOff({ soldiers: 3, max: 12, treasury: 59, upkeep: 60, attack: false }), 'treasury');
  assert.equal(hireOff({ soldiers: 3, max: 12, treasury: 60, upkeep: 60, attack: false }), null);
  assert.equal(fillTo({ soldiers: 3, max: 12, treasury: 200, upkeep: 60 }), 6, 'as many as the treasury pays');
  assert.equal(fillTo({ soldiers: 3, max: 12, treasury: 1e6, upkeep: 60 }), 12, 'and never more than fit');
  assert.equal(fillTo({ soldiers: 60, max: 12, treasury: 1e6, upkeep: 60 }), 60, 'a garrison above its size keeps its soldiers');
});

test('gold is rounded up as the server does it, without the dust of the sums', () => {
  assert.equal(goldUp(100 * 0.07), 7, '7.000000000000001 is 7');
  assert.equal(goldUp(30600 * 0.07), 2142);
  assert.equal(goldUp(7.001), 8);
  assert.equal(goldUp(0), 0);
  assert.equal(goldUp(-3), 0, 'never below nothing');
});

test('every button of a settlement that can be off has its reason, and tearing down stands last', () => {
  const s = src('components/SettlementActs.svelte'), body = s.slice(s.indexOf('</script>'));
  for (const w of ['words(noCollect)', 'words(noLevel, s.upgrade_cost)', '{#if noHire}', 'raidOff']) assert.ok(body.includes(w), w);
  assert.ok(body.lastIndexOf('onclick={tearDown}') > body.lastIndexOf('</Fold>'), 'after every other deed of the owner');
  assert.ok(body.indexOf('onclick={() => collect(s.id)}') < body.indexOf('onclick={doUpgrade}'));
  const inside = src('components/SettlementInside.svelte');
  assert.ok(inside.indexOf('<SettlementActs') < inside.indexOf('<svg'), 'what can be done stands before the drawing');
});

test('the shipyard shows the materials you have, and begins with the best there is enough of', () => {
  const all = [{ id: 'a', tier: 1 }, { id: 'b', tier: 2 }, { id: 'c', tier: 3 }], bag: Record<string, number> = { a: 50, b: 40, c: 5 }, have = (id: string) => bag[id] ?? 0;
  assert.deepEqual(shownFirst(all, have, 'a').map((x) => x.id), ['a', 'b', 'c']);
  assert.deepEqual(shownFirst(all, () => 0, 'b').map((x) => x.id), ['b'], 'what is picked is never hidden');
  assert.equal(bestOwned(all, have, 30), 'b');
  assert.equal(bestOwned(all, have, 60), 'a', 'not enough of anything: the first');
  assert.equal(bestOwned(all, have, 30, 'c'), 'c', 'what the ship has now');
  const yard = src('components/Shipyard.svelte');
  assert.doesNotMatch(yard, /id="ship-(guns|refit|more)"[^>]*start/, 'nothing opens by itself');
  assert.match(yard, /<BenchDesk steps=\{newSteps\}/);
});

test('enchanting says what a piece gets and loses, beside the price and before the button', () => {
  const s = src('components/Enchanting.svelte'), pay = s.slice(s.indexOf('{#snippet pay('), s.indexOf('{/snippet}\n\n{#snippet broken('));
  const at = (x: string) => { const i = pay.indexOf(x); assert.ok(i >= 0, x); return i; };
  assert.ok(at('{gives(i)}') < at('<BenchCost') && at('{goes(i)}') < at('<BenchCost') && at('<BenchCost') < at('<button'));
  assert.doesNotMatch(s, /onclick=\{\(\) => enchant(Random|Target|Grand)/, 'one button pays, and it stands there');
});

test('no words are faded in the screens of a town', () => {
  const town = ['RoyalCourt', 'Enchanting', 'SettlementActs', 'SettlementInside', 'SettlementsPanel', 'CityWorks', 'Shipyard', 'ShipGuns', 'ShipPart', 'Tavern', 'Trainings', 'Embassy', 'OrderCard', 'AnswerPick', 'CompanionTree', 'Charters', 'Stable', 'Bank', 'Harbour', 'TradePost'];
  for (const f of town) for (const m of src(`components/${f}.svelte`).matchAll(/([^{}\n]*)\{[^{}]*\bopacity:\s*0?\.\d+[^{}]*\}/g)) assert.fail(`${f}: ${m[1].trim()} is faded; use --muted, a dashed border and the reason in full colour`);
});

test('one button is gold: in the yard the one of the job at hand, at a building of a guild Collect', () => {
  const gold = (f: string) => [...src(`components/${f}.svelte`).matchAll(/class:primary=\{([^}]*)|class="[^"]*\bprimary\b[^"]*"/g)].map((m) => m[1] ?? 'always');
  assert.ok(gold('Shipyard').length >= 4);
  for (const g of gold('Shipyard')) assert.match(g, /^job === /, 'licence, bring, repair, build: only the job at hand is gold');
  assert.deepEqual([...gold('ShipGuns'), ...gold('ShipPart')], [], 'guns and parts are opened on purpose and stay plain');
  assert.deepEqual(gold('SettlementActs'), ['main && !noCollect'], 'only on the card of the building, and only when something waits');
  assert.equal(gold('CityWorks').length, 0, 'no gold in the rows of the works');
});

test('the embassy asks before it takes gold', () => {
  const s = src('components/Embassy.svelte');
  for (const [name, call] of [['register', "act('embassy_register')"], ['buyMount', "act('embassy_buy_mount'"]]) {
    const body = s.slice(s.indexOf(`async function ${name}(`));
    assert.ok(body.indexOf('await confirm(') > 0 && body.indexOf('await confirm(') < body.indexOf(call), `${name} asks first`);
  }
});
