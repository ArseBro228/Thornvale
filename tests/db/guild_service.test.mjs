// v0.25.4: the charters' Guild service perks in sieges, the battle for the land, guild cities and enterprises.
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
const fx = async (gid, eff) => Number((await sql(`select public.guild_fx($1, $2) v`, [gid, eff]))[0].v);

test('every guild perk is in force now or marked for the siege engines update', async () => {
  const [{ s3, dead }] = await sql(`select count(*) filter (where stage = 3)::int s3,
      count(*) filter (where stage = 2 and effect is null)::int dead from public.charter_nodes`);
  assert.equal(s3, 0);
  assert.equal(dead, 0);
  const [{ eng }] = await sql(`select count(*)::int eng from public.charter_nodes where prof = 'woodworking' and branch = 'guild' and stage = 4`);
  assert.equal(eng, 4);
});

test('the guild\'s best specialist counts, and perks of different professions add up', async () => {
  const g = await guild('Stone Hearth', 'STON');
  const a = await member('Hearthsmith', g, 'leader');
  const b = await member('Hearthcook', g);
  await perk(a, 'tailoring_g1', 3);
  await perk(b, 'tailoring_g1', 5);
  assert.equal(await fx(g, 'g_hp'), 0.1);
  await perk(a, 'cooking_g0', 2);
  assert.equal(await fx(g, 'g_hp'), 0.14);
  const other = await guild('Far Away', 'AWAY');
  assert.equal(await fx(other, 'g_hp'), 0);
  // The battle for the land.
  const [{ f }] = await sql(`select public.lb_fx('{"hp": 1000, "max": 1000, "def": 50, "dodge": 0.1, "acc": 0, "magic": 1, "regen": 0, "mregen": 0.05, "tenacity": 0}'::jsonb, $1) f`, [a.heroId]);
  assert.equal(f.max, 1140);
  assert.equal(f.hp, 1140);
});

test('away heroes of an Outriders guild fight with more HP; Snare Lines and Smoke Screens weaken enemy companies', async () => {
  const g = await guild('Riders', 'RIDE');
  const a = await member('Saddler', g, 'leader');
  await perk(a, 'leatherworking_k1', 1);
  const [{ f }] = await sql(`select public.lb_fx('{"hp": 1000, "max": 1000, "away": true}'::jsonb, $1) f`, [a.heroId]);
  assert.equal(f.max, 1150);
  await perk(a, 'skinning_g0', 10);
  await perk(a, 'alchemy_g2', 5);
  const [{ c }] = await sql(`select public.lb_company_fx('{"men": 100, "hp": 5000, "max": 5000, "acc": 0}'::jsonb, $1) c`, [g]);
  assert.equal(c.men, 80);
  assert.equal(c.hp, 4000);
  assert.equal(Number(c.acc), -0.1);
});

test('Wall Mender makes the defenders\' repairs stronger; Rune of Haste shortens the breather', async () => {
  const att = await guild('Besiegers', 'BSG');
  const def = await guild('Holders', 'HLD');
  const p = await member('Mender', def, 'leader');
  const [z] = await sql(`select id, region from public.zones where region = 'lisle_fens' and not coalesce(city, false) limit 1`);
  await sql(`update public.characters set location = $2, action = null where id = $1`, [p.heroId, z.id]);
  const mk = async () => {
    await sql(`delete from public.sieges where region = 'lisle_fens'`);
    await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, defender_ref,
               starts_at, ends_at, garrison_max, garrison_hp) values ('lisle_fens', $1, 'Besiegers', 'BSG', '#c33', 'guild', $2,
               now() - interval '1 hour', now() + interval '1 hour', 100000000, 10)`, [att, def]);
    await sql(`delete from public.siege_actions where character_id = $1`, [p.heroId]);
  };
  await mk();
  const [{ atk }] = await sql(`select greatest(s.atk, s.matk) atk from public.char_stats($1) s`, [p.heroId]);
  const plain = await p.call('siege_strike');
  assert.equal(plain.side, 'defend');
  assert.ok(plain.amount <= Math.round(atk * 3 * 1.15 * 0.75) + 1, `${plain.amount}`);
  await perk(p, 'smithing_g0', 10);
  await mk();
  const strong = await p.call('siege_strike');
  assert.ok(strong.amount >= Math.round(atk * 3 * 0.85 * 0.75 * 1.8) - 1, `${strong.amount} vs ${atk}`);
  // A second strike right away: the breather is shorter with Rune of Haste, but still there.
  await assert.rejects(p.call('siege_strike'), /Catch your breath/);
});

test('Palisades and Ward Stones raise the garrison of lands the guild holds', async () => {
  const g = await guild('Wallwrights', 'WALL');
  const p = await member('Palisader', g, 'leader');
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $1 where id = 'lisle_fens'`, [g]);
  const [{ v: before }] = await sql(`select public.siege_garrison('lisle_fens', true) v`);
  await perk(p, 'woodcutting_g1', 10);
  await perk(p, 'gemcutting_g0', 5);
  const [{ v: after }] = await sql(`select public.siege_garrison('lisle_fens', true) v`);
  assert.ok(Math.abs(Number(after) / Number(before) - 1.45) < 0.01, `${before} -> ${after}`);
});

test('guild cities need fewer ingots and enterprises bring home more', async () => {
  const g = await guild('Builders', 'BLD');
  const p = await member('Foreman', g, 'leader');
  await perk(p, 'smithing_g2', 10);
  await perk(p, 'mining_g2', 5);
  await perk(p, 'gemcutting_g3', 10);
  const [{ m }] = await sql(`select public.city_res_mult($1, 'ingot_1') m`, [g]);
  assert.equal(Number(m), 0.6);
  const [{ m: plank }] = await sql(`select public.city_res_mult($1, 'plank_1') m`, [g]);
  assert.equal(Number(plank), 1);
  const [{ a, b, c }] = await sql(`select public.enterprise_mult($1, 'mine', 'ore_3') a, public.enterprise_mult($1, 'mine', 'gem_3') b,
      public.enterprise_mult($1, 'sawmill', 'wood_3') c`, [g]);
  assert.deepEqual([Number(a), Number(b), Number(c)], [1.2, 1.5, 1]);
});

test('a perk skips over perks still waiting for stage 4; those say so', async () => {
  const p = await Player.create('Leathersmith');
  await sql(`update public.characters set gold = 1000000 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) values ($1, 'leatherworking', public.prof_xp_for(70))`, [p.heroId]);
  await sql(`insert into public.character_charters (character_id, prof) values ($1, 'leatherworking')`, [p.heroId]);
  const [s] = await sql(`select id, city from public.city_spots where kind = 'master' and npc = 'leatherworking' limit 1`);
  await sql(`update public.characters set location = $2 where id = $1`, [p.heroId, s.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
  await sql(`select public.res_add($1::uuid, 'charter_1'::text, 1), public.res_add($1::uuid, 'leather_6'::text, 5)`, [p.heroId]);
  await assert.rejects(p.call('charter_rank_up', { p_node: 'leatherworking_g0' }), /siege engines update/);
  await p.call('charter_rank_up', { p_node: 'leatherworking_g1' });
  const [{ rank }] = await sql(`select rank from public.character_charter_nodes where character_id = $1 and node_id = 'leatherworking_g1'`, [p.heroId]);
  assert.equal(rank, 1);
});

test('Tanner\'s Trade gives the whole guild more hides; Hearty Fare is the cook\'s own', async () => {
  const g = await guild('Hunters', 'HUNT');
  const a = await member('Tanner', g, 'leader');
  const b = await member('Archer', g);
  await perk(a, 'skinning_g2', 5);
  const [{ v }] = await sql(`select public.train_bonus($1, 'gather_extra', 'skinning') v`, [b.heroId]);
  assert.equal(Number(v), 0.2);
  await perk(a, 'cooking_g2', 4);
  const [{ x, y }] = await sql(`select public.charter_any($1, 'food_time') x, public.charter_any($2, 'food_time') y`, [a.heroId, b.heroId]);
  assert.deepEqual([Number(x), Number(y)], [0.2, 0]);
});
