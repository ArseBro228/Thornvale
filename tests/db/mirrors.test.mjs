// v0.40.0: formulas of src/lib/types.ts (and one of the guide) that repeat a server function, so that a screen can show a
// number without asking. Both sides must give the same. Newer files (ships, brews, tides, giants...) compare theirs in
// their own tests. Not compared anywhere yet: bank_owed, work_base, the fee for a listing, heroHp in the gloom, and the
// reasons why a button is off (attackBlock, robBlock, declareBlock).
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { useDb, sql, Player } from './helpers.mjs';

useDb();

const at = (f) => fileURLToPath(new URL(`../../src/${f}`, import.meta.url));
let T;
before(async () => {
  const words = `export const __t = (s, v = []) => String(s).replace(/\\{(\\d+)\\}/g, (_, i) => v[i] ?? ''), trObj = (x) => x, trData = (x) => x, U = (n, u) => n + u, fmtDur = (x) => x; __t.w = (n, a, b) => (n === 1 ? a : b);`;
  const r = await build({ entryPoints: [at('lib/types.ts')], bundle: true, format: 'esm', write: false, logLevel: 'error',
    plugins: [{ name: 'words', setup(b) { b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 'words' })); b.onLoad({ filter: /.*/, namespace: 'words' }, () => ({ contents: words, loader: 'js' })); } }] });
  T = await import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
});

const range = (a, b, step = 1) => Array.from({ length: Math.floor((b - a) / step) + 1 }, (_, i) => a + i * step);
const cross = (...lists) => lists.reduce((all, l) => all.flatMap((x) => l.map((y) => [...x, y])), [[]]);
/** Asks the server for all cases in one go and compares. `eps`: how far a rounded number may be off. */
async function same(call, types, cases, js, eps = 1e-3) {
  const args = types.map((t, i) => `(a ->> ${i})::${t}`).join(', ');
  const rows = await sql(`select to_jsonb(public.${call}(${args})) v from jsonb_array_elements($1::jsonb) with ordinality q(a, n) order by n`, [JSON.stringify(cases)]);
  assert.equal(rows.length, cases.length);
  const near = (x, y) => (typeof x === 'number' && typeof y === 'number' ? Math.abs(x - y) <= eps : String(x) === String(y));
  const off = cases.map((c, i) => ({ c, server: rows[i].v, client: js(...c) })).filter((r) => !near(r.server, r.client));
  assert.deepEqual(off.slice(0, 5), [], `${call}: ${off.length} of ${cases.length} differ`);
}

test('levels: the gap to a monster, the price of training, skill from XP, XP to the next level', async () => {
  const levels = cross(range(1, 70, 3), range(1, 90, 4));
  await same('xp_gap', ['int', 'int'], levels, T.xpGap);
  await same('drop_gap', ['int', 'int'], levels, T.dropGap);
  await same('training_cost', ['int', 'int'], cross([100, 500, 1234], range(1, 20)), T.trainingCost, 0.5);
  await same('prof_level_of', ['int'], cross(range(0, 60000, 97)), T.profLevel);
  const line = /const xpToNext = \(lv: number\) => (.+);/.exec(readFileSync(at('components/Guide.svelte'), 'utf8'));
  assert.ok(line, 'xpToNext in Guide.svelte');
  await same('xp_to_next', ['int'], cross(range(1, 69)), new Function('lv', `return ${line[1]}`), 1);
});

test('tiers: from level to tier and back, their names and their weight in formulas', async () => {
  await same('level_tier', ['int'], cross(range(1, 100)), T.levelTier);
  await same('tier_pow', ['numeric'], cross(range(0, 19)), T.tierPow);
  await same('mat_no', ['int'], cross(range(1, 18)), T.matNo);
  await same('food_tier', ['int'], cross(range(1, 18)), T.foodTier);
  await same('wear_level', ['int'], cross(range(1, 100)), T.wearLevel);
  await same('tier_name', ['int'], cross(range(1, 18)), T.tierName);
});

test('crafting: time, chances and what aiming costs', async () => {
  await same('craft_aim_chance', ['int', 'int'], cross(range(0, 5), range(0, 100, 7)), T.craftAim);
  await same('craft_aim_cost', ['int'], cross(range(0, 6)), T.craftAimCost);
  await same('craft_secs', ['text', 'int', 'int', 'numeric'], cross(['material', 'medicine', 'ammo', 'gear'], range(1, 18), [0, 50, 100], [0, 0.3]), T.craftSecs, 0.11);
  await same('craft_fail_chance', ['int', 'int', 'numeric'], cross(range(0, 100, 9), range(0, 100, 11), [0, 0.2]), T.craftFail);
  await same('craft_exc_chance', ['int', 'int', 'numeric'], cross(range(0, 100, 9), range(0, 100, 11), [0, 0.1]), T.craftExc);
  for (const q of range(0, 16).map((x) => x / 10)) {
    const [{ w }] = await sql('select public.quality_weights($1::numeric)::float[] w', [q]);
    const total = w.reduce((a, b) => a + b, 0);
    T.qualityChances(q).forEach((c, i) => assert.ok(Math.abs(c - w[i] / total) < 1e-3, `quality ${i} at ${q}: ${c}, server ${w[i] / total}`));
  }
});

test('sigils: which skills they fit, what they make of them, and how many sockets there are', async () => {
  const skills = (await sql('select to_jsonb(s) s from public.skills s order by md5(id)')).map((r) => r.s);
  const sigils = (await sql('select id from public.sigils order by id')).map((r) => r.id);
  assert.ok(skills.length > 100 && sigils.length > 20);
  const fits = await sql('select g.id g, s.id s, public.sigil_fits(g.id, s) v from public.sigils g cross join public.skills s');
  const by = new Map(skills.map((s) => [s.id, s]));
  assert.deepEqual(fits.filter((r) => !!r.v !== !!T.sigilFits(r.g, by.get(r.s))).slice(0, 5), []);

  // Each alone and a third of all pairs, on a sample of the skills.
  const some = skills.slice(0, 60);
  const sets = [...sigils.map((g) => [g]), ...sigils.flatMap((a, i) => sigils.slice(i + 1).filter((_, j) => j % 3 === 0).map((b) => [a, b]))];
  const numbers = ['mult', 'heal_pct', 'shield_pct', 'mana', 'cooldown', 'hits', 'dot_pct', 'dot_turns', 'weak_pct', 'weak_turns', 'drain_pct', 'exec_mult', 'exec_below', 'buff_turns'];
  const off = [];
  for (const set of sets) {
    for (const { id, v } of await sql('select s.id, to_jsonb(public.skill_sigiled(s, $1, $1, 70)) v from public.skills s where id = any($2)', [set, some.map((s) => s.id)])) {
      const c = T.applySigils(by.get(id), set, set, 70);
      for (const k of numbers) if (Math.abs((c[k] ?? 0) - (v[k] ?? 0)) > 2e-4) off.push(`${set.join('+')} on ${id}: ${k} ${c[k]}, server ${v[k]}`);
      for (const k of ['stun', 'party', 'dmg_type']) if ((c[k] || null) !== (v[k] || null)) off.push(`${set.join('+')} on ${id}: ${k} ${c[k]}, server ${v[k]}`);
    }
  }
  assert.deepEqual(off.slice(0, 5), [], `${off.length} differ`);
  await same('skill_sockets', ['int'], cross(range(1, 70)), T.socketsAt);
});

test('the ranks of the town orders', async () => {
  const src = readFileSync(at('lib/townorders.svelte.ts'), 'utf8');
  const at0 = [...src.slice(src.indexOf('export const RANKS')).split(']);')[0].matchAll(/at: (\d+)/g)].map((m) => Number(m[1]));
  assert.ok(at0.length > 3);
  await same('town_rank', ['int'], cross(range(0, 200)), (n) => at0.filter((x) => x <= n).length - 1);
});

test('the crown\'s post: who rides it and how fast; from which level lands without a crown count for the court', async () => {
  const tune = Object.fromEntries((await sql(`select key, val::float8 v from public.combat_tune where key in ('post_level', 'post_speed', 'court_free_from')`)).map((r) => [r.key, r.v]));
  assert.deepEqual({ post_level: T.POST_LEVEL, post_speed: T.POST_SPEED, court_free_from: Number(/COURT_FREE_FROM = (\d+)/.exec(readFileSync(at('lib/court.svelte.ts'), 'utf8'))[1]) }, tune);
  assert.equal(T.TRADE_LOAD, (await sql('select public.trade_load_limit() v'))[0].v);
  assert.deepEqual(await sql(`select id from public.resources where (kind = 'cargo') <> starts_with(id, 'cargo_')`), [], 'trade goods are told by their id');
  const p = await Player.create('Mirrorrider');
  for (const [level, side, horse, goods] of cross([7, 15, 16], [null, 'kaldmark'], [null, 'hill_pony', 'vale_cob'], [0, 200, 201])) {
    await sql('update public.characters set level = $2, side = $3 where id = $1', [p.heroId, level, side]);
    await sql(`delete from public.inventory where character_id = $1 and equip_slot = 'mount'`, [p.heroId]);
    if (horse) await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, $2, true, 'mount')`, [p.heroId, horse]);
    await sql(`delete from public.character_resources where character_id = $1 and resource_id = 'cargo_salt'`, [p.heroId]);
    if (goods) await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'cargo_salt', $2)`, [p.heroId, goods]);
    const [{ v }] = await sql('select 1 - public.mount_road_speed($1)::float8 v', [p.heroId]);
    const st = await p.call('get_my_state');
    const c = T.roadMul(st);
    assert.ok(Math.abs(c - v) < 1e-6, `level ${level}, ${side}, ${horse}, ${goods} goods: ${c}, server ${v}`);
  }
});
