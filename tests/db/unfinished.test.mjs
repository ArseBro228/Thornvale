// v0338: "The Unfinished", the story from level 31 to 70: fifteen quests for every side, given by Perpetua Thwaite, surveyor of the Accord.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, playFight } from './helpers.mjs';

useDb();

const cq = async (p, id) => (await sql('select * from public.character_quests where character_id = $1 and quest_id = $2', [p.heroId, id]))[0];
/** As if done, or under way. */
const has = (p, id, status = 'claimed', progress = 1) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at, claimed_at, times_done)
  values ($1, $2, $3, $4, now(), case when $3 = 'claimed' then now() end, case when $3 = 'claimed' then 1 else 0 end)
  on conflict (character_id, quest_id) do update set status = excluded.status, progress = excluded.progress, times_done = excluded.times_done`, [p.heroId, id, status, progress]);
async function hero(name, level, side = 'varnholt') {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, side = $3, class = 'warden', str = 900, vit = 900, agi = 400, xp = 0, gold = 0 where id = $1`, [p.heroId, level, side]);
  await sql('select public.set_hp($1, 1000000)', [p.heroId]);
  return p;
}
const atTable = async (p, city) => { await p.moveTo(city); await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${city}_surveyor`]); };
const offers = async (p) => (await p.call('get_city_state')).quests.filter((q) => q.npc === 'surveyor');
const keepsakes = async (p) => (await sql('select relic_id from public.character_relics where character_id = $1 order by relic_id', [p.heroId])).map((r) => r.relic_id);

test('fifteen quests for every side, at places that are open to it and fit for a hero of that level', async () => {
  const all = await sql(`select q.id, split_part(q.id, '_', 2) as side, split_part(q.id, '_', 3)::int as n, q.kind, q.min_level, q.requires, q.reward_gold, q.reward_xp,
      coalesce(m.level, l.min_level) as level, r.open, r.side as crown
    from public.quests q
    left join public.monsters m on q.kind = 'kill' and m.id = q.target
    left join public.regions l on q.kind = 'land' and l.id = q.target
    left join public.regions r on r.id = coalesce(l.id, (select z.region from public.zones z where z.id = m.zone_id))
   where q.npc = 'surveyor' order by side, n`);
  assert.equal(all.length, 7 * 15);
  for (const q of all) {
    assert.equal(q.requires, `first_${q.side}_${q.n - 1}`, `${q.id} follows the one before`);
    assert.ok(q.reward_gold > 3000 && q.reward_xp > 20000, `${q.id} pays`);
    if (q.kind === 'do') { assert.equal(q.n, 30); continue; }
    assert.equal(q.open, true, `${q.id}: its land is open`);
    assert.ok(q.crown === null || q.crown === q.side, `${q.id}: no work in the land of another crown`);
    assert.ok(q.level <= q.min_level + 4, `${q.id}: level ${q.level} for a hero of level ${q.min_level}`);
  }
  for (const side of new Set(all.map((q) => q.side))) assert.deepEqual(all.filter((q) => q.side === side).map((q) => q.min_level), [31, 33, 35, 38, 41, 43, 45, 48, 50, 53, 56, 60, 64, 67, 70]);
});

test('no. 19 says how to come to Varrow Landing, and its pay is enough for the way', async () => {
  const rows = await sql(`select s.id, s.kind, q.intro, q.reward_gold as pay, l.fare, public.border_fee(public.max_level()) as writ from public.sides s
    join public.quests q on q.id = 'first_' || s.id || '_19'
    left join public.region_roads l on l.kind = 'ship' and l.a = (select z.region from public.zones z where z.id = lower(s.capital)) and l.b = 'varrow_landing_land'
   where s.kind <> 'crown' order by s.id`);
  assert.equal(rows.length, 7);
  const ships = rows.filter((r) => r.fare !== null), none = rows.filter((r) => r.fare === null);
  assert.deepEqual(ships.map((r) => r.kind), Array(6).fill('kingdom'));
  for (const r of ships) { assert.match(r.intro, /The fare to Varrow Landing lies under the lamp/, r.id); assert.ok(r.pay >= r.fare, r.id); }
  assert.deepEqual(none.map((r) => r.id), ['ashcross']);
  assert.match(none[0].intro, /No ship goes there from Ashcross, only from the capitals of the six kingdoms: the money for a border writ and for the ship lies under the lamp/);
  assert.ok(none[0].pay >= none[0].writ + Math.max(...ships.map((r) => r.fare)), 'also at the highest level');
});

test('the next part is offered six levels ahead, once the steward\'s story is done', async () => {
  const p = await hero('Listener', 24);
  await p.moveTo('emberdeep');
  assert.deepEqual(await offers(p), [], 'the steward is not done yet');
  await has(p, 'first_varnholt_15');
  assert.deepEqual(await offers(p), [], 'seven levels are too far');
  await sql('update public.characters set level = 25 where id = $1', [p.heroId]);
  const [q, ...more] = await offers(p);
  assert.equal(more.length, 0);
  assert.equal(q.id, 'first_varnholt_16');
  assert.equal(q.min_level, 31);
  assert.equal(q.status, null);
  assert.equal(q.afar, true, 'handed in where the hero stands');
  await atTable(p, 'emberdeep');
  await assert.rejects(p.call('accept_quest', { p_id: q.id }), /level 31/i);
});

test('taken at one of her sixteen tables, won in the land she marked, handed in where the hero stands', async () => {
  const p = await hero('Chainman', 31);
  await has(p, 'first_varnholt_15');
  const id = 'first_varnholt_16';
  const tables = (await sql(`select city from public.city_spots where npc = 'surveyor' order by city`)).map((r) => r.city);
  assert.equal(tables.length, 16);
  for (const [c] of [['emberdeep'], ['skarnhold'], ['varrow_landing'], ['dustwater'], ['last_wharf']]) assert.ok(tables.includes(c), c);
  // beside her table, but not at it
  await p.moveTo('emberdeep');
  await sql(`update public.characters set city_spot = 'emberdeep_steward' where id = $1`, [p.heroId]);
  await assert.rejects(p.call('accept_quest', { p_id: id }), /Walk to the Surveyor's table first/);
  await atTable(p, 'emberdeep');
  await p.call('accept_quest', { p_id: id });
  assert.equal((await cq(p, id)).status, 'active');

  const [m] = await sql(`select m.id, m.zone_id from public.monsters m join public.zones z on z.id = m.zone_id
    where z.region = (select target from public.quests where id = $1) and z.dungeon is null and m.kind = 'normal' order by m.level limit 1`, [id]);
  await sql(`update public.character_quests set progress = 9 where character_id = $1 and quest_id = $2`, [p.heroId, id]);
  await p.moveTo(m.zone_id);
  await p.call('start_fight', { p_monster: m.id });
  await sql(`update public.battles set monster_hp = 1 where character_id = $1 and status = 'active'`, [p.heroId]);
  assert.equal((await playFight(p)).battle.status, 'won');
  assert.equal((await cq(p, id)).status, 'ready');

  await p.call('start_fight', { p_monster: m.id });
  await assert.rejects(p.call('claim_quest', { p_id: id }), 'not in the middle of a fight');
  await sql(`update public.battles set monster_hp = 1 where character_id = $1 and status = 'active'`, [p.heroId]);
  await playFight(p);
  const before = await p.hero();
  await p.call('claim_quest', { p_id: id });
  const [pay] = await sql('select reward_gold from public.quests where id = $1', [id]);
  assert.equal((await p.hero()).gold, before.gold + pay.reward_gold);
  assert.equal((await cq(p, id)).status, 'claimed');
  assert.ok((await offers(p)).every((q) => q.id !== id), 'and it is over');
  assert.deepEqual((await offers(p)).map((q) => q.id), ['first_varnholt_17']);
});

test('a keepsake with the fourth, the eighth, the eleventh and the fourteenth', async () => {
  const p = await hero('Keeper', 70);
  await p.moveTo('mossy_hollow');
  const got = {};
  for (let n = 16; n <= 29; n++) {
    await has(p, `first_varnholt_${n}`, 'ready');
    const old = await keepsakes(p);
    await p.call('claim_quest', { p_id: `first_varnholt_${n}` });
    for (const r of await keepsakes(p)) if (!old.includes(r)) got[n] = r;
  }
  assert.deepEqual(got, { 19: 'relic_lamp', 23: 'relic_candle', 26: 'relic_blankcoin', 29: 'relic_gloves' });
});

test('ten strikes at the Briar King are the end of it, and it is written down who got there', async () => {
  const p = await hero('Interrupter', 70);
  await has(p, 'first_varnholt_29');
  await atTable(p, 'last_wharf');
  const id = 'first_varnholt_30';
  await p.call('accept_quest', { p_id: id });
  for (let i = 1; i <= 10; i++) {
    assert.equal((await cq(p, id)).status, 'active', `before strike ${i}`);
    await sql(`update public.characters set last_boss_hit = null where id = $1`, [p.heroId]);
    await sql('select public.set_hp($1, 1000000)', [p.heroId]);
    await p.call('attack_boss');
    assert.equal((await cq(p, id)).progress, i);
  }
  assert.equal((await cq(p, id)).status, 'ready');
  const ends = () => sql('select at from public.story_ends where character_id = $1', [p.heroId]);
  assert.equal((await ends()).length, 0, 'not before she knows');
  await p.call('claim_quest', { p_id: id });
  assert.equal((await ends()).length, 1);
  await assert.rejects(p.call('claim_quest', { p_id: id }));
  assert.equal((await ends()).length, 1);
});

test('a strike at the king still tells the embers of the day', async () => {
  const [{ def }] = await sql(`select pg_get_functiondef('public.quest_do(uuid,text,integer)'::regprocedure) def`);
  assert.match(def, /ember_do\(cid, act\)/);
  const [{ def: king }] = await sql(`select pg_get_functiondef('public.attack_boss(text)'::regprocedure) def`);
  assert.equal(king.match(/ember_do/g), null, 'and only once');
});

test('another banner: what is done stays done, work at home begins again, work over the sea goes on', async () => {
  const p = await hero('Turncoat', 45, 'varnholt');
  await p.moveTo('emberdeep');
  const change = (side) => sql('select public.side_set(c, $2) from public.characters c where c.id = $1', [p.heroId, side]);
  const mine = async () => Object.fromEntries((await sql(`select quest_id, status, progress from public.character_quests where character_id = $1 and quest_id like 'first\\_%' order by quest_id`, [p.heroId])).map((r) => [r.quest_id, `${r.status} ${r.progress}`]));

  await has(p, 'first_varnholt_15'); await has(p, 'first_varnholt_16'); await has(p, 'first_varnholt_17', 'active', 0); await has(p, 'first_varnholt_18', 'active', 1);
  await change('kaldmark');
  assert.deepEqual(await mine(), { first_kaldmark_16: 'claimed 1', first_kaldmark_17: 'active 0', first_kaldmark_18: 'active 0', first_varnholt_15: 'claimed 1' }, 'the steward\'s work stays with the crown it was done for');
  assert.ok((await offers(p)).some((q) => q.id === 'first_kaldmark_17' && q.status === 'active'));

  await sql(`delete from public.character_quests where character_id = $1`, [p.heroId]);
  await has(p, 'first_kaldmark_19'); await has(p, 'first_kaldmark_20', 'active', 7);
  await change('ashcross');
  assert.deepEqual(await mine(), { first_ashcross_19: 'claimed 1', first_ashcross_20: 'active 7' });
  // back again: nothing is there twice
  await change('kaldmark');
  assert.deepEqual(await mine(), { first_kaldmark_19: 'claimed 1', first_kaldmark_20: 'active 7' });
});
