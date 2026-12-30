// The surveyor's story (first_<side>_16 to _30) goes along to another banner, whatever way the banner changes: a choice, an admin, a guild that is
// crowned or swears itself to a kingdom of players, the fall of that kingdom. Every part is there once, and paid once.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a) => (await sql(q, a))[0];
const has = (p, id, status = 'claimed', progress = 1) => sql(`insert into public.character_quests (character_id, quest_id, status, progress, accepted_at, claimed_at, times_done)
  values ($1, $2, $3, $4, now(), case when $3 = 'claimed' then now() end, case when $3 = 'claimed' then 1 else 0 end)`, [p.heroId, id, status, progress]);
/** What the hero has of the surveyor: { ashcross_16: 'claimed 1', ... } */
const mine = async (p) => Object.fromEntries((await sql(`select quest_id, status, progress from public.character_quests cq join public.quests q on q.id = cq.quest_id
  where character_id = $1 and q.npc = 'surveyor' order by quest_id`, [p.heroId])).map((r) => [r.quest_id.slice(6), `${r.status} ${r.progress}`]));
const offers = async (p) => (await p.call('get_city_state')).quests.filter((q) => q.npc === 'surveyor').map((q) => `${q.id.slice(6)} ${q.status ?? 'offered'}`);
const atTable = async (p, city) => { await p.moveTo(city); await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${city}_surveyor`]); };
const take = (p, id) => p.call('accept_quest', { p_id: `first_${id}` });
/** As if the work were done; then it is handed in. What it paid. */
async function handIn(p, id) {
  await sql(`update public.character_quests cq set status = 'ready', progress = q.need from public.quests q where q.id = cq.quest_id and cq.character_id = $1 and cq.quest_id = $2`, [p.heroId, `first_${id}`]);
  const { gold } = await p.hero();
  await p.call('claim_quest', { p_id: `first_${id}` });
  return (await p.hero()).gold - gold;
}
async function hero(name, { side = 'varnholt', level = 50, done = [] } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, side = $3, gold = 10000000 where id = $1`, [p.heroId, level, side]);
  for (const n of done) await has(p, `first_${side}_${n}`);
  return p;
}
const side = async (p) => (await p.hero()).side;
async function changeSide(p, to) {
  await sql(`update public.characters set side_since = null where id = $1`, [p.heroId]);
  await p.call('change_side', { p_side: to });
  assert.equal(await side(p), to);
}
const steps = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => from + i);

async function guild(name, tag, leader) {
  const { id } = await one(`insert into public.guilds (name, tag, side, independent, treasury, glory) values ($1, $2, null, true, 1000000, 300) returning id`, [name, tag]);
  await joins(leader, id, 'leader');
  return id;
}
const joins = (p, gid, rank = 'member') => sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [gid, p.heroId, rank]);
/** A kingdom of players, founded by the real functions: eight lands joined by roads, a city, a proclamation and the crowning. */
async function kingdom(name, tag) {
  const lord = await hero(`${name}lord`, { side: 'ashcross' }), gid = await guild(`${name} Crown`, tag, lord), lands = ['cl_mistvia'];
  await sql(`insert into public.guild_upgrades (guild_id, upgrade) values ($1, 'royal_charter')`, [gid]);
  for (let i = 0; lands.length < 8; i++)
    for (const { id } of await sql(`select x.id from (select case when a = $1 then b else a end id from public.region_roads where kind = 'road' and (a = $1 or b = $1)) x
        join public.regions r on r.id = x.id where r.contestable and r.open order by 1`, [lands[i]])) if (!lands.includes(id) && lands.length < 8) lands.push(id);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = $3, owner_since = now() - interval '5 days' where id = any($1)`, [lands, gid, name]);
  const { id: city } = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'city', $3, r.x + 0.2, r.y from public.regions r where r.id = $1 returning id`, [lands[0], gid, `${name} Seat`]);
  for (const [res, q] of [['ingot_10', 30], ['plank_10', 30], ['ingot_5', 60]]) await sql('select public.guild_res_add($1, $2, $3)', [gid, res, q]);
  return {
    gid, lord,
    async crown() {
      await lord.call('kingdom_proclaim', { p_name: `${name}land`, p_capital: city, p_edict: 'forge' });
      await sql(`update public.kingdom_foundings set ends_at = now() - interval '1 second' where guild_id = $1`, [gid]);
      await sql('select public.kingdom_settle()');
      this.side = (await one('select side from public.guilds where id = $1', [gid])).side;
      assert.match(this.side, /^crown_/);
      return this.side;
    },
    fall: () => lord.call('kingdom_abdicate'),
  };
}

test('the guild is crowned in the middle of the story: it goes on, also when the kingdom falls, and nothing is paid twice', async () => {
  const k = await kingdom('Halfway', 'HALF'), p = await hero('Halfwayman', { done: steps(15, 20) });
  await joins(p, k.gid);
  await has(p, 'first_varnholt_21', 'active', 0);
  const before = await mine(p), crown = await k.crown();
  assert.equal(await side(p), crown);
  assert.deepEqual(await mine(p), before, 'a kingdom of players has no quests of its own: hers keep their names');
  assert.deepEqual(await offers(p), ['varnholt_21 active']);
  assert.ok(await handIn(p, 'varnholt_21') > 8000);
  assert.deepEqual(await offers(p), ['varnholt_22 offered']);
  await atTable(p, 'varrow_landing');
  await assert.rejects(take(p, 'ashcross_22'), /for another side/);
  await take(p, 'varnholt_22');
  await assert.rejects(take(p, 'varnholt_16'), /Already done/);

  await k.fall();
  assert.equal(await side(p), 'ashcross');
  const now = Object.fromEntries([...steps(16, 21).map((n) => [`ashcross_${n}`, 'claimed 1']), ['ashcross_22', 'active 0']]);
  assert.deepEqual(await mine(p), now);
  assert.deepEqual(await offers(p), ['ashcross_22 active']);
  await has(p, 'first_ashcross_15');   // whoever does the steward's work of Ashcross as well is not paid for hers again
  for (const n of [16, 21]) await assert.rejects(take(p, `ashcross_${n}`), /Already done/);

  await p.moveTo('skarnhold');
  await changeSide(p, 'kaldmark');
  assert.deepEqual(await mine(p), Object.fromEntries(Object.entries(now).map(([id, v]) => [id.replace('ashcross', 'kaldmark'), v])));
  assert.deepEqual(await offers(p), ['kaldmark_22 active']);
});

test('swearing to a kingdom of players and leaving it again takes nothing away', async () => {
  const k = await kingdom('Welcoming', 'WELC'), crown = await k.crown();
  const p = await hero('Newcitizen', { done: steps(15, 17) });
  await has(p, 'first_varnholt_18', 'active', 0); await has(p, 'first_varnholt_20', 'active', 7);
  const before = await mine(p);
  await p.moveTo('emberdeep');
  await changeSide(p, crown);
  assert.deepEqual(await mine(p), before);
  assert.deepEqual(await offers(p), ['varnholt_18 active', 'varnholt_20 active']);
  await p.moveTo('ashcross');
  await changeSide(p, 'sunreach');
  assert.deepEqual(await mine(p), { sunreach_16: 'claimed 1', sunreach_17: 'claimed 1', sunreach_18: 'active 0', sunreach_20: 'active 7' });
});

test('a vassal keeps the story too, whether the guild swears before the crowning or after it', async () => {
  const k = await kingdom('Sovereign', 'SOVE');
  const [early, late] = [await hero('Earlyvassal', { side: 'kaldmark', done: steps(15, 16) }), await hero('Latevassal', { side: 'duskmere', done: steps(15, 24) })];
  const [a, b] = [await guild('Early Vassals', 'EVAS', early), await guild('Late Vassals', 'LVAS', late)];
  const { id: aid } = await one(`insert into public.alliances (name, ends_at) values ('Sworn League', now() + interval '7 days') returning id`);
  for (const g of [k.gid, a, b]) await sql(`insert into public.alliance_members (alliance_id, guild_id) values ($1, $2)`, [aid, g]);
  for (const [land, g] of [['kl_rimespire', a], ['kl_tidesump', b]])   // a vassal brings a land
    await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'Vassals', owner_since = now() - interval '5 days' where id = $1`, [land, g]);
  await early.call('kingdom_pledge', { p_guild: k.gid });
  const crown = await k.crown();
  await late.call('kingdom_pledge', { p_guild: k.gid });
  await k.lord.call('kingdom_vassal', { p_guild: b, p_accept: true });
  assert.deepEqual([await side(early), await side(late)], [crown, crown]);
  assert.deepEqual([await offers(early), await offers(late)], [['kaldmark_17 offered'], ['duskmere_25 offered']]);
  await k.fall();
  assert.deepEqual([await offers(early), await offers(late)], [['ashcross_17 offered'], ['ashcross_25 offered']]);
});

test('a citizen who has not begun gets the quests of Ashcross, whose lands ask nobody for a border writ', async () => {
  const k = await kingdom('Beginner', 'BEGI'), crown = await k.crown();
  const p = await hero('Freshcitizen', { done: [15] }), q = await hero('Nosteward');
  for (const x of [p, q]) { await x.moveTo('emberdeep'); await changeSide(x, crown); }
  assert.deepEqual(await offers(q), [], 'the steward\'s fifteen come first');
  assert.deepEqual(await offers(p), ['ashcross_16 offered']);
  await atTable(p, 'emberdeep');
  await assert.rejects(take(p, 'varnholt_16'), /for another side/);
  await take(p, 'ashcross_16');
  await handIn(p, 'ashcross_16');
  assert.deepEqual(await offers(p), ['ashcross_17 offered']);
});

test('through all seven sides and back: one row for every part, only the next one is offered', async () => {
  const p = await hero('Sevenbanners', { done: steps(15, 20) });
  const all = (await sql(`select distinct split_part(id, '_', 2) s from public.quests where npc = 'surveyor' order by 1`)).map((r) => r.s);
  assert.equal(all.length, 7);
  await p.moveTo('ashcross');
  for (const s of [...all.filter((x) => x !== 'varnholt'), 'varnholt']) {
    await changeSide(p, s);
    assert.deepEqual(await mine(p), Object.fromEntries(steps(16, 20).map((n) => [`${s}_${n}`, 'claimed 1'])));
    assert.deepEqual(await offers(p), [`${s}_21 offered`]);
  }
});

test('the first of hers follows the fifteenth of any steward, also after it was given up', async () => {
  const p = await hero('Turnedcoat', { done: steps(1, 15) });
  await p.moveTo('ashcross');
  await changeSide(p, 'kaldmark');
  assert.deepEqual(await offers(p), ['kaldmark_16 offered']);
  await atTable(p, 'skarnhold');
  await take(p, 'kaldmark_16');
  await p.call('abandon_quest', { p_id: 'first_kaldmark_16' });
  await take(p, 'kaldmark_16');
  await assert.rejects(take(p, 'kaldmark_17'), /Finish the earlier quest first/);
  await sql(`update public.characters set city_spot = 'skarnhold_steward' where id = $1`, [p.heroId]);
  await assert.rejects(take(p, 'kaldmark_2'), /Finish the earlier quest first/, 'the steward\'s own work begins anew with every crown');
  await take(p, 'kaldmark_1');
});

test('two rows of the same part become one: a finished one wins, then the one that is further on', async () => {
  const p = await hero('Doubleentry', { side: 'ashcross' });
  await has(p, 'first_varnholt_16'); await has(p, 'first_ashcross_16', 'active', 7);
  await has(p, 'first_varnholt_17', 'active', 0); await has(p, 'first_ashcross_17', 'ready', 1);
  await has(p, 'first_varnholt_20', 'active', 8); await has(p, 'first_ashcross_20', 'active', 3);
  await has(p, 'first_varnholt_21', 'ready', 1); await has(p, 'first_ashcross_21');
  await sql(`update public.characters set side = 'kaldmark' where id = $1`, [p.heroId]);
  assert.deepEqual(await mine(p), { kaldmark_16: 'claimed 1', kaldmark_17: 'ready 1', kaldmark_20: 'active 8', kaldmark_21: 'claimed 1' });
  // work at home that stays where it is loses nothing to work that has to begin again
  await sql(`delete from public.character_quests where character_id = $1`, [p.heroId]);
  await has(p, 'first_varnholt_16', 'active', 9); await has(p, 'first_ashcross_16', 'active', 4);
  await sql(`update public.characters set side = 'ashcross' where id = $1`, [p.heroId]);
  assert.deepEqual(await mine(p), { ashcross_16: 'active 4' });
});

test('an admin sets the side: the story goes along, and waits while a hero has none', async () => {
  const boss = await Player.create('Setsides'), k = await kingdom('Granted', 'GRNT'), crown = await k.crown(), p = await hero('Movedabout', { done: steps(15, 16) });
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  const set = (s) => boss.call('admin_set_side', { p_char: p.heroId, p_side: s });
  await set(crown); assert.deepEqual(await offers(p), ['varnholt_17 offered']);
  await set(null); assert.deepEqual(await offers(p), []);
  assert.deepEqual(await mine(p), { varnholt_16: 'claimed 1' });
  await atTable(p, 'emberdeep');
  await assert.rejects(take(p, 'varnholt_17'), /for another side/);
  await set('valdremar'); assert.deepEqual(await offers(p), ['valdremar_17 offered']);
  await set('valdremar'); assert.deepEqual(await mine(p), { valdremar_16: 'claimed 1' });
});

test('nobody else calls the work behind it', async () => {
  const p = await hero('Onlylooking');
  await assert.rejects(p.call('story_side', { p_hero: p.heroId, p_side: 'varnholt' }), /permission denied/);
  assert.equal((await one(`select has_function_privilege('authenticated', 'public.story_follow()'::regprocedure, 'execute') x`)).x, false);
});

/** What the steward offers or has under way: ['first_crown_1 offered', ...] */
const stewards = async (p) => (await p.call('get_city_state')).quests.filter((q) => q.npc === 'steward' && !q.id.startsWith('rivers_')).map((q) => `${q.id} ${q.status ?? 'offered'}`);
const atHall = async (p, city = 'ashcross') => { await p.moveTo(city); await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, `${city}_steward`]); };

test('a kingdom of players has the story\'s first part too, with the pay of the others, and it leads to the surveyor', async () => {
  const pay = (side) => sql(`select split_part(id, '_', 3)::int n, min_level, kind, target, need, target_level, reward_gold, reward_xp, reward_item, reward_relic, reward_qty, sort,
      split_part(requires, '_', 3) after from public.quests where npc = 'steward' and id like $1 order by 1`, [`first\\_${side}\\_%`]);
  assert.equal((await pay('crown')).length, 15);
  assert.deepEqual(await pay('crown'), await pay('ashcross'));

  const k = await kingdom('Youngling', 'YOUN'), crown = await k.crown(), p = await hero('Earlyswearer', { level: 30 });
  await sql(`update public.characters set side = $2 where id = $1`, [p.heroId, crown]);
  await atHall(p);
  assert.deepEqual(await stewards(p), ['first_crown_1 offered']);
  await assert.rejects(p.call('accept_quest', { p_id: 'first_ashcross_1' }), /for another side/);
  await take(p, 'crown_1');
  await handIn(p, 'crown_1');
  assert.deepEqual(await stewards(p), ['first_crown_3 offered']);
  for (const n of [3, 4, ...steps(5, 14)]) await has(p, `first_crown_${n}`);
  await take(p, 'crown_15');
  await handIn(p, 'crown_15');
  await atTable(p, 'ashcross');
  assert.deepEqual(await offers(p), ['ashcross_16 offered']);

  const old = await hero('Veteran', { done: [15] });
  await sql(`update public.characters set side = $2 where id = $1`, [old.heroId, crown]);
  await atHall(old);
  assert.deepEqual(await stewards(old), [], 'whoever has done a fifteen elsewhere is not sent back to the start');
  await assert.rejects(take(old, 'crown_1'), /Already done/);
});
