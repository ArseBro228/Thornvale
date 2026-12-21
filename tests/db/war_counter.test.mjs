// v0.33.8: winning a lost land back in the same war, and allies at the walls.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function guild(name, tag, side) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, $3, 100000) returning id`, [name, tag, side]);
  return id;
}
async function member(name, gid, rank = 'leader') {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [gid, p.heroId, rank]);
  await sql(`update public.characters set level = 40, gold = 100000 where id = $1`, [p.heroId]);
  return p;
}
async function ally(...gids) {
  const [{ id }] = await sql(`insert into public.alliances (name, ends_at) values ('Test Alliance', now() + interval '7 days') returning id`);
  await sql(`insert into public.alliance_members (guild_id, alliance_id) select x, $2 from unnest($1::uuid[]) x`, [gids, id]);
}
const standIn = (p, region) => sql(`update public.characters set location = (select id from public.zones where region = $2 and not coalesce(city, false) order by id limit 1),
                                           city_spot = null, seen_at = now(), action = null where id = $1`, [p.heroId, region]);
const owner = async (region) => (await sql('select owner_ref from public.regions where id = $1', [region]))[0].owner_ref;
const score = async (id) => (await sql('select score_a a, score_d d from public.guild_wars where id = $1', [id]))[0];
const ageSieges = (h) => sql(`update public.sieges set resolved_at = resolved_at - make_interval(hours => $1::int), ends_at = ends_at - make_interval(hours => $1::int),
                                     declared_at = declared_at - make_interval(hours => $1::int) where status <> 'pending'`, [h]);
// The siege runs out with nobody defending: the besiegers on the field take the land.
async function takeUndefended(id) {
  await sql(`update public.sieges set ends_at = now() - interval '1 second' where id = $1`, [id]);
  await sql('select public.siege_tick()');
}

// Attackers with an ally, defenders with an ally, an open war on two lands.
async function setup(p) {
  const ga = await guild(`${p} Lances`, `${p.toUpperCase()}LN`, 'sunreach');
  const gd = await guild(`${p} Holdfast`, `${p.toUpperCase()}HF`, 'kaldmark');
  const xa = await guild(`${p} Spears`, `${p.toUpperCase()}SP`, 'sunreach');
  const xd = await guild(`${p} Shields`, `${p.toUpperCase()}SH`, 'kaldmark');
  const a = await member(`${p}lancer`, ga), d = await member(`${p}holder`, gd), aa = await member(`${p}spear`, xa), dd = await member(`${p}shield`, xd);
  await ally(ga, xa);
  await ally(gd, xd);
  const held = (await sql(`select id from public.regions where contestable and open and min_level <= 40 and owner_kind is distinct from 'guild' order by min_level, id limit 2`)).map((r) => r.id);
  for (const r of held) await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = $3, owner_since = now() - interval '3 days' where id = $1`, [r, gd, `${p} Holdfast`]);
  const wid = Number(await a.call('war_declare', { p_guild: gd, p_claims: held, p_hours: 3 }));
  await aa.call('war_join', { p_war: wid, p_accept: true });
  await dd.call('war_join', { p_war: wid, p_accept: true });
  await sql(`update public.guild_wars set opens_at = now() - interval '2 days' where id = $1`, [wid]);
  await sql('select public.war_settle()');
  return { ga, gd, xa, xd, a, d, aa, dd, held, wid };
}

test('a lost land can be besieged back after 12 hours and returns to its guild', async () => {
  const s = await setup('Ra');
  const land = s.held[0];
  for (const p of [s.a, s.d, s.dd]) await standIn(p, land);
  await sql(`update public.characters set location = 'hearthmoor' where id = any($1)`, [[s.d.heroId, s.dd.heroId]]);
  await assert.rejects(s.d.call('siege_declare', { p_region: s.held[1] }));
  await takeUndefended(await s.a.call('siege_declare', { p_region: land }));
  assert.equal(await owner(land), s.ga);

  await sql(`update public.characters set location = 'hearthmoor' where id = $1`, [s.a.heroId]);
  await standIn(s.d, land);
  await standIn(s.dd, land);
  await assert.rejects(s.dd.call('siege_declare', { p_region: land }), /under truce/);
  await ageSieges(12);
  const before = await score(s.wid);
  const id = await s.dd.call('siege_declare', { p_region: land });
  const st = await s.d.call('siege_state');
  assert.equal(st.sieges.find((x) => x.id === Number(id)).my_side, 'attack', 'the owner fights beside the ally that leads');
  assert.equal((await sql('select count(*)::int n from public.war_sieges($1)', [s.wid]))[0].n, 1);
  await takeUndefended(id);
  assert.equal(await owner(land), s.gd, 'the land goes back to its guild, not to the ally');
  const after = await score(s.wid);
  assert.equal(after.d - before.d, 40);
  assert.equal(after.a, before.a);

  // And the attackers may come again, 12 hours later.
  await sql(`update public.characters set location = 'hearthmoor' where id = any($1)`, [[s.d.heroId, s.dd.heroId]]);
  await standIn(s.a, land);
  await assert.rejects(s.a.call('siege_declare', { p_region: land }), /under truce/);
  await ageSieges(12);
  await s.a.call('siege_declare', { p_region: land });
});

test('a siege back that fails gives its points to the holders', async () => {
  const s = await setup('Rb');
  const land = s.held[0];
  await standIn(s.a, land);
  await takeUndefended(await s.a.call('siege_declare', { p_region: land }));
  await ageSieges(12);
  await standIn(s.d, land);
  const id = await s.d.call('siege_declare', { p_region: land });
  await sql(`update public.characters set location = 'hearthmoor' where id = $1`, [s.d.heroId]);
  const before = await score(s.wid);
  await takeUndefended(id);
  assert.equal((await sql('select status from public.sieges where id = $1', [id]))[0].status, 'failed');
  const after = await score(s.wid);
  assert.equal(after.a - before.a, 25);
  assert.equal(after.d, before.d);
  assert.equal(await owner(land), s.ga);
});

test('peace lifts a siege back, and outsiders still cannot besiege the land', async () => {
  const s = await setup('Rc');
  const land = s.held[0];
  await standIn(s.a, land);
  await takeUndefended(await s.a.call('siege_declare', { p_region: land }));
  await ageSieges(12);
  const go = await guild('Rc Others', 'RCO', 'kaldmark');
  const o = await member('Rcother', go);
  await standIn(o, land);
  await assert.rejects(o.call('siege_declare', { p_region: land }), /open war that claims it/);
  await standIn(s.d, land);
  const id = await s.d.call('siege_declare', { p_region: land });
  await s.d.call('war_peace', { p_war: s.wid, p_terms: null });
  await s.a.call('war_peace_answer', { p_war: s.wid, p_accept: true });
  assert.equal((await sql('select status from public.sieges where id = $1', [id]))[0].status, 'cancelled');
  assert.equal(await owner(land), s.ga);
});

test('allies who joined strike and repair the walls; others cannot', async () => {
  const s = await setup('Rd');
  const land = s.held[0];
  for (const p of [s.a, s.aa, s.dd]) await standIn(p, land);
  const id = await s.a.call('siege_declare', { p_region: land });
  assert.equal((await s.aa.call('siege_strike')).side, 'attack');
  assert.equal((await s.dd.call('siege_strike')).side, 'defend');
  assert.ok((await sql('select garrison_hp < garrison_max h from public.sieges where id = $1', [id]))[0].h !== null);
  const go = await guild('Rd Others', 'RDO', 'sunreach');
  const o = await member('Rdother', go);
  await standIn(o, land);
  await assert.rejects(o.call('siege_strike'), /Only the besieging guild/);
  // An ally who stayed out of the war has no part in it.
  await sql('delete from public.war_sides where war_id = $1 and guild_id = $2', [s.wid, s.xa]);
  await sql('delete from public.siege_actions');
  await assert.rejects(s.aa.call('siege_strike'), /Only the besieging guild/);
  const st = await s.dd.call('siege_state');
  assert.equal(st.sieges.find((x) => x.id === Number(id)).my_side, 'defend');
});

test('allies hear of the siege in their guild chat', async () => {
  const s = await setup('Re');
  const land = s.held[0];
  await standIn(s.a, land);
  await s.a.call('siege_declare', { p_region: land });
  const said = async (gid) => (await sql(`select string_agg(to_jsonb(c)::text, ' ') t from public.guild_chat c where guild_id = $1`, [gid]))[0].t ?? '';
  assert.match(await said(s.xa), /Our ally Re Lances/);
  assert.match(await said(s.xd), /a land of our ally Re Holdfast/);
});

test('soldiers who leave during the battle do not stop it from ending', async () => {
  const s = await setup('Rf');
  const land = s.held[0];
  const [{ id: town }] = await sql(`insert into public.settlements (region, guild_id, type, name, x, y, soldiers)
      select id, $2, 'village', 'Rf Village', x, y, 8 from public.regions where id = $1 returning id`, [land, s.gd]);
  await standIn(s.a, land);
  const id = await s.a.call('siege_declare', { p_region: land });
  await sql(`update public.sieges set ends_at = now() - interval '1 second' where id = $1`, [id]);
  await sql('select public.siege_tick()');
  const [f] = await sql(`select * from public.pvp_fights where siege_id = $1 and status = 'active'`, [id]);
  assert.ok(f, 'a live battle against the garrison');
  await sql(`update public.settlements set soldiers = 3 where id = $1`, [town]);
  // The besieger falls; the company of eight still stands.
  await sql(`update public.pvp_fights set state = jsonb_set(state, '{f}', (select jsonb_agg(case when x ->> 'side' = 'a' then x || '{"out": "fell", "hp": 0}' else x end)
               from jsonb_array_elements(state -> 'f') x)), turn_ends_at = now() - interval '1 second' where id = $1`, [f.id]);
  for (let i = 0; i < 6; i++) await sql('select public.pvp_settle_all()');
  assert.equal((await sql('select status from public.sieges where id = $1', [id]))[0].status, 'failed');
  assert.ok((await sql('select soldiers from public.settlements where id = $1', [town]))[0].soldiers <= 3);
  assert.equal((await sql('select action from public.characters where id = $1', [s.a.heroId]))[0].action, null);
});
