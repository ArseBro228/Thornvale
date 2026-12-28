// v0.40.0: formulas of src/lib/types.ts (and one of the guide) that repeat a server function, so that a screen can show a
// number without asking. Both sides must give the same. Newer files (ships, brews, tides, giants...) compare theirs in
// their own tests. Not compared anywhere yet: bank_owed, work_base, the fee for a listing, heroHp in the gloom, and the
// reasons why a button is off (attackBlock, robBlock, declareBlock).
import { test, before } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';
import { useDb, sql, Player, clime } from './helpers.mjs';

useDb();

const at = (f) => fileURLToPath(new URL(`../../src/${f}`, import.meta.url));
let T;
/** A file of the client, bundled for node; the texts stay English. */
async function client(file) {
  const words = `export const __t = (s, v = []) => String(s).replace(/\\{(\\d+)\\}/g, (_, i) => v[i] ?? ''), trObj = (x) => x, trData = (x) => x, U = (n, u) => n + u, fmtDur = (x) => x; __t.w = (n, a, b) => (n === 1 ? a : b);`;
  const r = await build({ entryPoints: [at(file)], bundle: true, format: 'esm', write: false, logLevel: 'error',
    plugins: [{ name: 'words', setup(b) { b.onResolve({ filter: /i18n\/index\.svelte$/ }, () => ({ path: 'words', namespace: 'words' })); b.onLoad({ filter: /.*/, namespace: 'words' }, () => ({ contents: words, loader: 'js' })); } }] });
  return import('data:text/javascript;base64,' + Buffer.from(r.outputFiles[0].text).toString('base64'));
}
before(async () => { T = await client('lib/types.ts'); });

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

test('the time the map names for a road is the time it takes: on foot, with the post, on a horse, with a cart, for every side, under any sky', async () => {
  const { roadSeconds } = await client('lib/roads.ts');
  assert.deepEqual(Object.fromEntries((await sql('select id, drag::float8 d from public.pack_mounts')).map((r) => [r.id, r.d])), T.PACK_DRAG);
  await clime({ on: true });
  // What the weather map says about a road is what the road will ask for, in every land.
  const [{ n, off }] = await sql(`with m as materialized (select public.clime_map() j) select count(*)::int n, count(*) filter (where (m.j -> 'roads' ->> coalesce(m.j -> 'weather' ->> r.id, 'clear'))::numeric is distinct from public.clime_fx(r.id, 'travel', now()))::int off
     from public.regions r, m where r.open and not r.water`);
  assert.ok(n > 300 && off === 0, `${off} of ${n} lands`);
  const p = await Player.create('Roadclock');
  const own = (s) => sql(`select r.a, r.b, r.seconds from public.region_roads r join public.regions x on x.id = r.a join public.regions y on y.id = r.b
    where r.kind = 'road' and r.beat is null and r.chain is null and x.open and y.open and x.side = $1 and y.side = $1 order by r.a, r.b limit 3`, [s]);
  const out = (s) => sql(`select r.a, r.b, r.seconds from public.region_roads r join public.regions x on x.id = r.a join public.regions y on y.id = r.b
    where r.kind = 'road' and r.beat is null and r.chain is null and x.open and y.open and x.side = $1 and y.side is distinct from $1 order by r.a, r.b limit 2`, [s]);
  const seen = new Set();
  for (const [side, level, ride] of [['valdremar', 12, null], ['valdremar', 40, 'thornbred'], ['varnholt', 7, null], ['varnholt', 30, 'ox_cart'], ['sunreach', 30, null], ['kaldmark', 60, 'vale_cob']]) {
    await sql('update public.characters set level = $2, side = $3 where id = $1', [p.heroId, level, side]);
    await sql(`delete from public.inventory where character_id = $1 and equip_slot = 'mount'`, [p.heroId]);
    if (ride) await sql(`insert into public.inventory (character_id, item_id, equipped, equip_slot) values ($1, $2, true, 'mount')`, [p.heroId, ride]);
    const me = await p.call('get_my_state'), [{ fx }] = await sql('select fx from public.sides where id = $1', [side]);
    const pace = { hunt: me.perk_effects.hunt_speed ?? 0, ride: T.roadMul(me), side: Number(fx.road_pct ?? 0), own: Number(fx.own_road_pct ?? 0), isle: 1 };
    for (const [inside, roads] of [[true, await own(side)], [false, await out(side)]]) for (const [i, r] of roads.entries()) {
      await sql(`update public.characters set location = (select entry from public.regions where id = $2), action = null where id = $1`, [p.heroId, r.a]);
      const [{ t, sky }] = await sql(`select t::text, public.clime_fx($1, 'travel', t)::float8 sky from (select now() + make_interval(days => 5 * $2::int, hours => 7 * $2::int) t) x`, [r.b, i + seen.size]);
      await sql('select public.journey_leg_untolled($1, $2, $3::timestamptz)', [p.heroId, r.b, t]);
      const [{ s }] = await sql('select extract(epoch from action_ends_at - action_started_at)::float8 s from public.characters where id = $1', [p.heroId]);
      const c = roadSeconds(r.seconds, pace, inside, sky);
      assert.ok(Math.abs(c - s) < 0.01, `${side}, level ${level}, ${ride ?? 'no horse'}, ${r.a} to ${r.b}, sky ${sky}: ${c}, server ${s}`);
      seen.add(`${sky}`);
    }
  }
  assert.ok(seen.size > 2, `only the skies ${[...seen]}`);
});
