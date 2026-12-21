// v0.33.1: war score, peace terms, enforced terms, Glory and guild stars.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function guild(name, tag, side = 'kaldmark', treasury = 100000) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, $3, $4) returning id`,
    [name, tag, side, treasury]);
  return id;
}
async function member(name, gid, rank = 'leader', level = 40) {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [gid, p.heroId, rank]);
  await sql(`update public.characters set level = $2 where id = $1`, [p.heroId, level]);
  return p;
}
async function lands(gid, n, skip = 0) {
  const rows = await sql(`select id from public.regions where contestable and open and owner_kind is distinct from 'guild'
                           order by min_level, id offset $2 limit $1`, [n, skip]);
  for (const r of rows) {
    await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'x', owner_since = now() - interval '3 days'
                where id = $1`, [r.id, gid]);
  }
  return rows.map((r) => r.id);
}
const g = async (id) => (await sql('select * from public.guilds where id = $1', [id]))[0];
const war = async (id) => (await sql('select * from public.guild_wars where id = $1', [id]))[0];
const owner = async (r) => (await sql('select owner_ref from public.regions where id = $1', [r]))[0].owner_ref;
const openWars = () => sql(`update public.guild_wars set opens_at = now() - interval '1 second' where status = 'mobilising'`).then(() => sql('select public.war_settle()'));

// Two guilds of other kingdoms at open war over two claimed lands.
async function setup(prefix = 'A') {
  const ga = await guild(`${prefix} Lances`, `${prefix}LN`, 'sunreach');
  const gd = await guild(`${prefix} Holdfast`, `${prefix}HF`, 'kaldmark');
  const a = await member(`${prefix}lancer`, ga);
  const d = await member(`${prefix}holder`, gd);
  const held = await lands(gd, 3);
  const wid = Number(await a.call('war_declare', { p_guild: gd, p_claims: [held[0], held[1]], p_hours: 3 }));
  await openWars();
  return { ga, gd, a, d, held, wid };
}

test('field kills score a point each, at most 15 a day, nothing against much lower heroes', async () => {
  const { gd, a, d, wid } = await setup('K');
  await sql(`update public.combat_tune set val = 99 where key = 'war_kill_same'`);   // v0.33.7: its own test is in war_fixes
  for (let i = 0; i < 20; i++) await sql('select public.war_field_kill($1, $2)', [a.heroId, d.heroId]);
  assert.equal((await war(wid)).score_a, 15);
  const low = await member('Klowbie', gd, 'member', 20);
  await sql('select public.war_field_kill($1, $2)', [d.heroId, a.heroId]);
  await sql('select public.war_field_kill($1, $2)', [d.heroId, low.heroId]);   // same side: nothing
  assert.equal((await war(wid)).score_d, 1);
  await sql(`delete from public.war_events where kind = 'kill' and side = 'a'`);
  await sql(`update public.guild_wars set score_a = 0 where id = $1`, [wid]);
  await sql('select public.war_field_kill($1, $2)', [a.heroId, low.heroId]);   // 20 levels below
  assert.equal((await war(wid)).score_a, 0);
  const s = await a.call('war_state');
  assert.equal(s.enforce_lead, 100);
  assert.equal(s.wars[0].score_d, 1);
  assert.equal(s.wars[0].events[0].kind, 'kill');
  assert.equal(s.wars[0].events[0].data.winner, 'Kholder');
});

test('defenders score for held claims each day; at the 7 day limit the side ahead wins Glory', async () => {
  const { ga, gd, wid } = await setup('T');
  await sql(`update public.guild_wars set opens_at = now() - interval '2 days 1 hour', ends_at = now() + interval '5 days' where id = $1`, [wid]);
  await sql('select public.war_settle()');
  let w = await war(wid);
  assert.equal(w.held_days, 2);
  assert.equal(w.score_d, 2 * 2 * 5);
  await sql('select public.war_settle()');   // not twice
  assert.equal((await war(wid)).score_d, 20);
  await sql(`update public.guild_wars set opens_at = now() - interval '7 days 1 hour', ends_at = now() - interval '1 hour' where id = $1`, [wid]);
  await sql('select public.war_settle()');
  w = await war(wid);
  assert.equal(w.status, 'ended');
  assert.equal(w.result, 'time');
  assert.equal(w.winner, 'd');
  assert.equal(w.score_d, 70);
  const d = await g(gd);
  assert.equal(Number(d.glory), 10 + 6);   // war won + kept every claim
  assert.equal(d.wars_won, 1);
  assert.equal((await g(ga)).wars_lost, 1);
  const stars = (await sql('select public.guild_stars($1) s', [d.glory]))[0].s;
  assert.equal(stars, 1);
});

test('peace with terms: gold and a land change hands, a pact follows; a counter-offer replaces the terms', async () => {
  const { ga, gd, a, d, held, wid } = await setup('P');
  // The attackers took the first claim already.
  await sql(`update public.regions set owner_ref = $2 where id = $1`, [held[0], ga]);
  await assert.rejects(d.call('war_peace', { p_war: wid, p_terms: { gold: 500 } }), /which side pays/);
  await assert.rejects(d.call('war_peace', { p_war: wid, p_terms: { payer: 'd', land: held[2] } }), /claimed land the paying side holds/);
  await assert.rejects(d.call('war_peace', { p_war: wid, p_terms: { pact_days: 5 } }), /3 or 7 days/);
  // Defenders ask for their land back and gold.
  await d.call('war_peace', { p_war: wid, p_terms: { gold: 3000, payer: 'a', land: held[0] } });
  // Attackers answer: they pay less and keep the land.
  await a.call('war_peace', { p_war: wid, p_terms: { gold: 1000, payer: 'a', pact_days: 3 } });
  let w = await war(wid);
  assert.equal(w.peace_from, ga);
  assert.deepEqual(w.peace_terms, { gold: 1000, payer: 'a', land: null, pact_days: 3 });
  const ta = Number((await g(ga)).treasury), td = Number((await g(gd)).treasury);
  const r = await d.call('war_peace', { p_war: wid });   // no terms: accepts theirs
  assert.equal(r.ended, true);
  w = await war(wid);
  assert.equal(w.result, 'peace');
  assert.equal(w.winner, 'd');
  assert.equal(Number((await g(ga)).treasury), ta - 1000);
  assert.equal(Number((await g(gd)).treasury), td + 1000);
  assert.equal(await owner(held[0]), ga);
  assert.equal((await sql('select public.guild_relation($1, $2) r', [ga, gd]))[0].r, 'pact');
  assert.equal(Number((await g(gd)).glory), 10);
});

test('a land handed over by peace terms; peace without terms is a draw', async () => {
  const { ga, gd, a, d, held, wid } = await setup('L');
  await a.call('war_peace', { p_war: wid, p_terms: { payer: 'd', land: held[1] } });
  await d.call('war_peace_answer', { p_war: wid, p_accept: true });
  assert.equal(await owner(held[1]), ga);
  assert.equal((await war(wid)).winner, 'a');
  assert.equal(Number((await g(ga)).glory), 10);
  const x = await setup('M');
  await sql('update public.guild_wars set held_days = 1 where id = $1', [x.wid]);   // v0.33.7: a day of war at least
  await x.a.call('war_peace', { p_war: x.wid });
  await x.d.call('war_peace', { p_war: x.wid });
  const w = await war(x.wid);
  assert.equal(w.result, 'peace');
  assert.equal(w.winner, null);
  assert.equal((await g(x.ga)).wars_won, 0);
  // Defenders kept every claim through the open war.
  assert.equal(Number((await g(x.gd)).glory), 6);
  void gd;
});

test('enforced terms need a lead of 100; a land needs 150', async () => {
  const { ga, gd, a, d, held, wid } = await setup('E');
  await assert.rejects(a.call('war_enforce', { p_war: wid }), /lead of 100/);
  await sql(`update public.guild_wars set score_a = 120 where id = $1`, [wid]);
  await assert.rejects(d.call('war_enforce', { p_war: wid }), /lead of 100/);
  await assert.rejects(a.call('war_enforce', { p_war: wid, p_land: held[0] }), /lead of 150/);
  await sql(`update public.guild_wars set score_a = 160 where id = $1`, [wid]);
  await assert.rejects(a.call('war_enforce', { p_war: wid, p_land: held[2] }), /claimed land/);
  const td = Number((await g(gd)).treasury);
  const paid = await a.call('war_enforce', { p_war: wid, p_land: held[0] });
  assert.equal(paid.gold, Math.floor(td * 0.2));
  assert.equal(await owner(held[0]), ga);
  const w = await war(wid);
  assert.equal(w.result, 'enforced');
  assert.equal(w.winner, 'a');
  assert.equal((await sql('select public.guild_relation($1, $2) r', [ga, gd]))[0].r, 'truce');
});

test('sieges score and give Glory; Glory is halved against a much smaller side and fades monthly', async () => {
  const { ga, gd, a, held, wid } = await setup('S');
  const sieges = async (region, status = 'pending') => (await sql(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color,
      defender_kind, defender_ref, defender_name, starts_at, ends_at, garrison_max, garrison_hp, status)
    values ($1, $2, 'S Lances', 'SLN', '#c9a14a', 'guild', $3, 'S Holdfast', now(), now() + interval '30 minutes', 100, 100, $4) returning id`,
    [region, ga, gd, status]))[0].id;
  await sql('select public.siege_lost($1, $2)', [await sieges(held[1]), 'Held.']);
  let w = await war(wid);
  assert.equal(w.score_d, 25);
  assert.equal((await g(gd)).sieges_held, 1);
  assert.equal(Number((await g(gd)).glory), 2);
  // The attackers outnumber the defenders more than 2 to 1: half Glory.
  for (let i = 0; i < 2; i++) await member(`Sextra${'ab'[i]}`, ga, 'member');
  await sql('select public.siege_won($1, $2)', [await sieges(held[0]), 'Taken.']);
  w = await war(wid);
  assert.equal(w.score_a, 40);
  assert.equal(await owner(held[0]), ga);
  assert.equal(Number((await g(ga)).glory), 1.5);
  // Over 4 to 1: nothing.
  assert.equal(Number((await sql('select public.glory_add($1, 10, $2) n', [ga, gd]))[0].n), 5);
  for (let i = 0; i < 2; i++) await member(`Smore${'ab'[i]}`, ga, 'member');
  assert.equal(Number((await sql('select public.glory_add($1, 10, $2) n', [ga, gd]))[0].n), 0);
  // Two months later: 0.9 x 0.9.
  await sql(`update public.guilds set glory = 100, glory_month = (date_trunc('month', now()) - interval '2 months')::date where id = $1`, [ga]);
  await sql('select public.war_settle()');
  assert.equal(Number((await g(ga)).glory), 81);
  const lad = await a.call('guild_ladder');
  assert.equal(lad.guilds[0].id, ga);
  assert.equal(lad.guilds[0].stars, 3);
  assert.equal(lad.guilds[0].sieges_won, 1);
  assert.equal(lad.stars.length, 5);
});

test('pacts kept and broken are counted; helpers stay private', async () => {
  const ga = await guild('Oath Counters', 'OACO', 'sunreach');
  const gb = await guild('Oath Friends', 'OAFR', 'kaldmark');
  const a = await member('Oathcount', ga);
  const held = await lands(gb, 1);
  await sql(`insert into public.guild_pacts (a, b, ends_at) values (least($1::uuid, $2::uuid), greatest($1::uuid, $2::uuid), now() - interval '1 second')`, [ga, gb]);
  await sql('select public.diplo_settle()');
  assert.equal((await g(ga)).pacts_kept, 1);
  await sql(`insert into public.guild_pacts (a, b, ends_at) values (least($1::uuid, $2::uuid), greatest($1::uuid, $2::uuid), now() + interval '3 days')`, [ga, gb]);
  await a.call('war_declare', { p_guild: gb, p_claims: held, p_hours: 3, p_break_pact: true });
  assert.equal((await g(ga)).pacts_broken, 1);
  for (const f of ['glory_add', 'war_score_add', 'war_field_kill', 'war_siege_done', 'war_terms', 'war_pay', 'guild_stars']) {
    const [{ ok }] = await sql(`select bool_or(has_function_privilege('authenticated', p.oid, 'execute')) ok from pg_proc p
                                 where p.proname = $1 and p.pronamespace = 'public'::regnamespace`, [f]);
    assert.equal(ok, false, f);
  }
});
