// v0.25.5: siege engines, the last charter perks, and the guild order board.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function guild(name, tag, side = 'kaldmark') {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side) values ($1, $2, $3) returning id`, [name, tag, side]);
  return id;
}
async function member(name, gid, rank = 'member') {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [gid, p.heroId, rank]);
  return p;
}
async function perk(p, node, rank) {
  const [{ prof }] = await sql(`select prof from public.charter_nodes where id = $1`, [node]);
  await sql(`insert into public.character_charters (character_id, prof) values ($1, $2) on conflict do nothing`, [p.heroId, prof]);
  await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) values ($1, $2, $3)
             on conflict (character_id, node_id) do update set rank = excluded.rank`, [p.heroId, node, rank]);
}
async function give(p, res, n) {
  await sql(`select public.res_add($1::uuid, $2::text, $3::int)`, [p.heroId, res, n]);
}
async function atMaster(p, prof) {
  const [s] = await sql(`select id, city from public.city_spots where kind = 'master' and npc = $1 limit 1`, [prof]);
  await sql(`update public.characters set location = $2, action = null where id = $1`, [p.heroId, s.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
}
async function inLand(p, region) {
  const [z] = await sql(`select id from public.zones where region = $1 and not coalesce(city, false) limit 1`, [region]);
  await sql(`update public.characters set location = $2, action = null, auto_monster = null where id = $1`, [p.heroId, z.id]);
}
async function siege(att, def, hp, max = 100000) {
  await sql(`delete from public.sieges where region = 'lisle_fens'`);
  const [{ id }] = await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
             starts_at, ends_at, garrison_max, garrison_hp) values ('lisle_fens', $1, 'Rams', 'RAM', '#c33', 'guild', $2,
             now() - interval '1 hour', now() + interval '1 hour', $4, $3) returning id`, [att, def, hp, max]);
  return id;
}
const armoury = async (g, kind) => (await sql(`select coalesce((select n from public.guild_engines where guild_id = $1 and kind = $2), 0)::int n`, [g, kind]))[0].n;

test('every charter perk is in force', async () => {
  const [{ n, waiting, dead }] = await sql(`select count(*)::int n, count(*) filter (where stage > 2)::int waiting,
      count(*) filter (where effect is null)::int dead from public.charter_nodes`);
  assert.deepEqual([n, waiting, dead], [182, 0, 0]);
  const [{ orders }] = await sql(`select count(*)::int orders from public.charter_nodes where effect = 'orders'`);
  assert.equal(orders, 13);
});

test('woodworkers build rams for the guild armoury at their Master; Quick Assembly makes them cheaper', async () => {
  const lone = await Player.create('Loner');
  await perk(lone, 'woodworking_g0', 1);
  await atMaster(lone, 'woodworking');
  await assert.rejects(lone.call('engine_build', { p_kind: 'ram' }), /Join a guild/);

  const g = await guild('Ramwrights', 'RAMW');
  const p = await member('Carpenter', g, 'leader');
  await atMaster(p, 'woodworking');
  await sql(`update public.characters set gold = 100000 where id = $1`, [p.heroId]);
  await assert.rejects(p.call('engine_build', { p_kind: 'ram' }), /needs its perk/);
  await perk(p, 'woodworking_g0', 1);
  await assert.rejects(p.call('engine_build', { p_kind: 'ram' }), /planks, Starsilver or better/);
  await give(p, 'plank_5', 40);
  await give(p, 'ingot_5', 10);
  const st = await p.call('engine_build', { p_kind: 'ram' });
  assert.equal(st.armoury.ram, 1);
  assert.equal((await p.hero()).gold, 95000);
  // Quick Assembly 10 ranks: fewer planks and less gold.
  await perk(p, 'woodworking_g3', 10);
  const s2 = await p.call('engine_state');
  assert.ok(s2.costs.ram.gold < 5000 && s2.costs.ram.mats[0].n < 40, JSON.stringify(s2.costs.ram));
  assert.equal(s2.costs.ram.can, true);
  assert.equal(s2.costs.trebuchet.can, false);
  // Fire pots are the alchemist's, at the Alchemy Master.
  await assert.rejects(p.call('engine_build', { p_kind: 'fire_pot' }), /Walk to|Master/);
});

test('a ram adds to an assault strike and is used up; defenders cannot use engines', async () => {
  const att = await guild('Battering', 'BAT');
  const def = await guild('Gatekeepers', 'GATE');
  const a = await member('Rammer', att, 'leader');
  const d = await member('Keeper', def, 'leader');
  await inLand(a, 'lisle_fens');
  await inLand(d, 'lisle_fens');
  await siege(att, def, 90000);
  await assert.rejects(a.call('siege_strike_with', { p_with: 'ram' }), /armoury has no Battering Ram/);
  await sql(`insert into public.guild_engines (guild_id, kind, n) values ($1, 'ram', 2)`, [att]);
  await perk(a, 'woodworking_g0', 10);   // +60%
  const r = await a.call('siege_strike_with', { p_with: 'ram' });
  assert.equal(r.engine, 'ram');
  assert.ok(r.amount >= Math.round(100000 * 0.03 * 1.6), `${r.amount}`);
  assert.equal(await armoury(att, 'ram'), 1);
  await sql(`insert into public.guild_engines (guild_id, kind, n) values ($1, 'ram', 1)`, [def]);
  await assert.rejects(d.call('siege_strike_with', { p_with: 'ram' }), /for the besiegers/);
});

test('Wildfire: a fire pot burns through the wards and halves the defenders\' repairs for a minute', async () => {
  const att = await guild('Firebrands', 'FIRE');
  const def = await guild('Wardens', 'WARD');
  const a = await member('Potter', att, 'leader');
  const d = await member('Mason', def, 'leader');
  await inLand(a, 'lisle_fens');
  await inLand(d, 'lisle_fens');
  const sid = await siege(att, def, 50000);
  await sql(`insert into public.guild_engines (guild_id, kind, n) values ($1, 'fire_pot', 1)`, [att]);
  await perk(a, 'alchemy_k1', 1);
  const r = await a.call('siege_strike_with', { p_with: 'fire_pot' });
  assert.equal(r.engine, 'fire_pot');
  const [{ sfx }] = await sql(`select sfx from public.sieges where id = $1`, [sid]);
  assert.ok(sfx.burn_until, JSON.stringify(sfx));
  const [{ atk }] = await sql(`select greatest(s.atk, s.matk) atk from public.char_stats($1) s`, [d.heroId]);
  const rep = await d.call('siege_strike');
  assert.ok(rep.amount <= Math.floor(Math.round(atk * 3 * 1.15 * 0.75) / 2) + 1, `${rep.amount} vs ${atk}`);
});

test('Bastion Crystal holds the garrison at 10% for two minutes, once per siege', async () => {
  const att = await guild('Breakers', 'BRK');
  const def = await guild('Crystal Keep', 'CRYS');
  const a = await member('Hammerer', att, 'leader');
  const d = await member('Gemwright', def, 'leader');
  await perk(d, 'gemcutting_k1', 1);
  await inLand(a, 'lisle_fens');
  const sid = await siege(att, def, 10005, 100000);
  const r = await a.call('siege_strike');
  assert.equal(r.bastion, true);
  assert.equal(r.amount, 5);
  const [s] = await sql(`select garrison_hp, sfx from public.sieges where id = $1`, [sid]);
  assert.equal(Number(s.garrison_hp), 10000);
  assert.ok(s.sfx.bastion);
  // Once the two minutes are over, the walls can fall.
  await sql(`update public.sieges set sfx = jsonb_build_object('bastion', now() - interval '1 second') where id = $1`, [sid]);
  const [{ v }] = await sql(`select public.siege_bastion($1, 5000) v`, [sid]);
  assert.equal(Number(v), 5000);
});

test('a trebuchet strikes from a neighbouring land, once per siege', async () => {
  const att = await guild('Siegeworks', 'SIGW');
  const def = await guild('Far Walls', 'FARW');
  const a = await member('Engineer', att, 'leader');
  const sid = await siege(att, def, 100000, 100000);
  await sql(`insert into public.guild_engines (guild_id, kind, n) values ($1, 'trebuchet', 2)`, [att]);
  await inLand(a, 'lisle_fens');
  await assert.rejects(a.call('siege_trebuchet', { p_region: 'lisle_fens' }), /land next to/);
  await inLand(a, 'blackwater');
  const r = await a.call('siege_trebuchet', { p_region: 'lisle_fens' });
  assert.equal(r.amount, 8000);
  const [{ garrison_hp }] = await sql(`select garrison_hp from public.sieges where id = $1`, [sid]);
  assert.equal(Number(garrison_hp), 92000);
  await assert.rejects(a.call('siege_trebuchet', { p_region: 'lisle_fens' }), /already struck/);
  assert.equal(await armoury(att, 'trebuchet'), 1);
});

test('ballistae (up to 3) and a caught beast join the battle for the land as companies', async () => {
  const att = await guild('Artillery', 'ART');
  const def = await guild('Pit Keepers', 'PIT');
  const d = await member('Beastmaster', def, 'leader');
  const w = await member('Bowyer', att, 'leader');
  await perk(d, 'skinning_k1', 1);
  await perk(w, 'woodworking_g2', 10);
  const sid = await siege(att, def, 0);
  await sql(`insert into public.guild_engines (guild_id, kind, n) values ($1, 'ballista', 5)`, [att]);
  const [{ f }] = await sql(`select public.siege_engines_field(s, 1000, 50, 30) f from public.sieges s where id = $1`, [sid]);
  const ball = f.filter((x) => x.engine === 'ballista');
  const beast = f.filter((x) => x.engine === 'beast');
  assert.equal(ball.length, 3);
  assert.ok(ball.every((x) => x.side === 'a' && x.max === 6000 && x.company < 0), JSON.stringify(ball[0]));
  assert.equal(beast.length, 1);
  assert.equal(beast[0].side, 'b');
  assert.equal(await armoury(att, 'ballista'), 2);
});

test('Lifeline gets the fallen up once; Rally raises the broken companies once', async () => {
  const att = await guild('Healers', 'HEAL');
  const def = await guild('Banners', 'BANR');
  const h = await member('Herbwife', att, 'leader');
  const t = await member('Tailor', def, 'leader');
  await perk(h, 'herbalism_k1', 1);
  await perk(t, 'tailoring_k1', 1);
  const sid = await siege(att, def, 0);
  const state = {
    f: [
      { id: h.heroId, name: 'Herbwife', side: 'a', hp: 0, max: 1000, out: 'ko' },
      { id: 'x', name: 'Other', side: 'a', hp: 500, max: 1000, out: null },
      { id: 'stl:1', name: 'Garrison', side: 'b', company: 1, hp: 0, max: 2000, out: 'ko' },
      { id: 'eng:1', name: 'Ballista', side: 'b', company: -1, hp: 0, max: 1000, out: 'ko' },
    ], order: [0, 1, 2, 3], pos: 0, round: 2,
  };
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, siege_id, state, log)
      values ('lisle_fens', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'siege', 0, 'active', true, now(), $3, $4, '[]') returning id`,
    [h.heroId, t.heroId, sid, JSON.stringify(state)]);
  const [{ st }] = await sql(`select (public.siege_round(p)).state st from public.pvp_fights p where id = $1`, [id]);
  assert.equal(st.f[0].out, null);
  assert.equal(st.f[0].hp, 250);
  assert.equal(st.f[2].out, null);
  assert.equal(st.f[2].hp, 600);
  assert.equal(st.f[3].hp, 300);
  assert.equal(st.ll_a, true);
  assert.equal(st.ra_b, true);
  // Not twice.
  const again = { ...st, f: st.f.map((x) => ({ ...x, out: 'ko', hp: 0 })) };
  await sql(`update public.pvp_fights set state = $2 where id = $1`, [id, JSON.stringify(again)]);
  const [{ st: st2 }] = await sql(`select (public.siege_round(p)).state st from public.pvp_fights p where id = $1`, [id]);
  assert.ok(st2.f.every((x) => x.out === 'ko'));
});

test('Potent Brews, Field Packs, Sea Lanes, Muster Kits and Bound Essence', async () => {
  const g = await guild('Wayfarers', 'WAY');
  const p = await member('Brewer', g, 'leader');
  await perk(p, 'alchemy_g3', 5);
  await perk(p, 'leatherworking_g2', 5);
  const [{ a, b }] = await sql(`select public.brew_mult($1, false) a, public.brew_mult($1, true) b`, [p.heroId]);
  assert.deepEqual([Number(a), Number(b)], [1.15, 1.25]);
  const [ship] = await sql(`select a, b from public.region_roads where kind = 'ship' limit 1`);
  const [{ m0 }] = await sql(`select public.charter_road_mult($1, $2, $3) m0`, [p.heroId, ship.a, ship.b]);
  assert.equal(Number(m0), 1);
  await perk(p, 'fishing_g2', 10);
  const [{ m1 }] = await sql(`select public.charter_road_mult($1, $2, $3) m1`, [p.heroId, ship.a, ship.b]);
  assert.ok(Number(m1) < 0.8 && Number(m1) > 0.6, `${m1}`);
  // Muster Kits: roads to a land the guild besieges.
  const other = await guild('Targets', 'TGT');
  await siege(g, other, 1000);
  await perk(p, 'leatherworking_g0', 10);
  const [{ m2 }] = await sql(`select public.charter_road_mult($1, 'blackwater', 'lisle_fens') m2`, [p.heroId]);
  assert.ok(Number(m2) < 0.8, `${m2}`);
  // Bound Essence.
  await sql(`update public.characters set gold = 10000 where id = $1`, [p.heroId]);
  await give(p, 'essence_3', 5);
  await perk(p, 'enchanting_g3', 10);
  await sql(`select public.ench_pay($1, 3, '{"gold": 1000, "essence": 1, "cutgem": 0}'::jsonb)`, [p.heroId]);
  const left = (await p.hero()).gold;
  assert.ok(left > 9000 && left < 9800, `${left}`);
});

test('Victory Feast: +10% XP and gold for an hour for the guild\'s heroes who fought', async () => {
  const att = await guild('Feasters', 'FEST');
  const def = await guild('Losers', 'LOSE');
  const cook = await member('Feastcook', att, 'leader');
  const away = await member('Stayhome', att);
  await perk(cook, 'cooking_k1', 1);
  await inLand(cook, 'lisle_fens');
  const sid = await siege(att, def, 0);
  await sql(`select public.siege_feast($1, $2)`, [sid, att]);
  const [{ x, y }] = await sql(`select public.perk_bonus_calc($1, 'xp_pct') - public.perk_bonus_calc($2, 'xp_pct') x,
      (select feast_until is null from public.characters where id = $2) y`, [cook.heroId, away.heroId]);
  assert.ok(Number(x) >= 0.1 - 1e-9, `${x}`);
  assert.equal(y, true);
});

test('Net Haul: more fish in lands the guild holds', async () => {
  const g = await guild('Netters', 'NET');
  const f = await member('Fisher', g, 'leader');
  const n = await member('Netmaker', g);
  await perk(n, 'fishing_g3', 10);
  await inLand(f, 'lisle_fens');
  const [{ v0 }] = await sql(`select public.charter_bonus($1, 'gather_extra', 'fishing') v0`, [f.heroId]);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $1 where id = 'lisle_fens'`, [g]);
  const [{ v1 }] = await sql(`select public.charter_bonus($1, 'gather_extra', 'fishing') v1`, [f.heroId]);
  assert.equal(Number(v1) - Number(v0), 0.3);
});

test('the guild order board: post with gold put aside, specialists fill by parcel, the rest is refunded', async () => {
  const g = await guild('Order Hall', 'ORD');
  const poster = await member('Orderer', g, 'leader');
  const miner = await member('Supplier', g);
  const smith = await member('OrderSmith', g);
  await sql(`update public.characters set gold = 5000 where id = any($1)`, [[poster.heroId, miner.heroId, smith.heroId]]);
  await poster.call('order_post', { p_prof: 'mining', p_what: 'ore_5', p_qty: 10, p_gold: 1000 });
  assert.equal((await poster.hero()).gold, 4000);
  let st = await miner.call('orders_state');
  const ore = st.orders.find((o) => o.what === 'ore_5');
  assert.ok(ore);
  await give(miner, 'ore_5', 6);
  await assert.rejects(miner.call('order_fill', { p_id: ore.id, p_qty: 4 }), /Work Orders or Supply Contracts/);
  await perk(miner, 'mining_w0', 2);
  st = await miner.call('order_fill', { p_id: ore.id, p_qty: 4 });
  assert.equal((await miner.hero()).gold, 5400);
  const [mail] = await sql(`select res, post from public.mail where to_id = $1`, [poster.heroId]);
  assert.deepEqual(mail.res, { ore_5: 4 });
  assert.equal(mail.post, 'hearthmoor');
  await assert.rejects(miner.call('order_fill', { p_id: ore.id, p_qty: 4 }), /You have 2 of/);
  await poster.call('order_cancel', { p_id: ore.id });
  assert.equal((await poster.hero()).gold, 4600);

  // A piece of gear goes by parcel too.
  const [{ out_id }] = await sql(`select out_id from public.recipes where prof = 'smithing' and out_kind = 'item' order by tier limit 1`);
  await poster.call('order_post', { p_prof: 'smithing', p_what: out_id, p_qty: 1, p_gold: 500 });
  await perk(smith, 'smithing_w1', 1);
  const [{ id: inv }] = await sql(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [smith.heroId, out_id]);
  st = await smith.call('orders_state');
  const o2 = st.orders.find((o) => o.what === out_id);
  assert.equal(o2.have, 1);
  await smith.call('order_fill', { p_id: o2.id, p_qty: 1 });
  const [{ items }] = await sql(`select items from public.mail where to_id = $1 and jsonb_array_length(items) > 0`, [poster.heroId]);
  assert.equal(items[0].id, Number(inv));
  assert.equal((await smith.hero()).gold, 5500);
  await assert.rejects(poster.call('order_post', { p_prof: 'smithing', p_what: 'ore_5', p_qty: 1, p_gold: 0 }), /cannot be ordered/);
});
