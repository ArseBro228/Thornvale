// v0.33.7: what the release check of the war and kingdom patches found.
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
  await sql(`update public.characters set level = $2, gold = 100000 where id = $1`, [p.heroId, level]);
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
const siegeOf = async (gid) => (await sql('select * from public.sieges where attacker = $1 order by id desc limit 1', [gid]))[0];
const relation = async (a, b) => (await sql('select public.guild_relation($1, $2) r', [a, b]))[0].r;
const openWars = () => sql(`update public.guild_wars set opens_at = now() - interval '1 second' where status = 'mobilising'`).then(() => sql('select public.war_settle()'));
const standIn = (p, region) => sql(`update public.characters set location = (select id from public.zones where region = $2 and not coalesce(city, false) order by id limit 1),
                                           city_spot = null, seen_at = now() where id = $1`, [p.heroId, region]);
async function ally(...gids) {
  const [{ id }] = await sql(`insert into public.alliances (name, ends_at) values ('Test Alliance', now() + interval '7 days') returning id`);
  await sql(`insert into public.alliance_members (guild_id, alliance_id) select x, $2 from unnest($1::uuid[]) x`, [gids, id]);
  return id;
}
async function setup(prefix = 'A', open = true) {
  const ga = await guild(`${prefix} Lances`, `${prefix}LN`, 'sunreach');
  const gd = await guild(`${prefix} Holdfast`, `${prefix}HF`, 'kaldmark');
  const a = await member(`${prefix}lancer`, ga);
  const d = await member(`${prefix}holder`, gd);
  const held = await lands(gd, 3);
  const wid = Number(await a.call('war_declare', { p_guild: gd, p_claims: [held[0], held[1]], p_hours: 3 }));
  if (open) await openWars();
  return { ga, gd, a, d, held, wid };
}

test('no pact and no alliance between guilds at war, also through a third guild or an older offer', async () => {
  const ga = await guild('Offer Lances', 'OLN', 'sunreach');
  const gd = await guild('Offer Holdfast', 'OHF');
  const a = await member('Offlancer', ga);
  const d = await member('Offholder', gd);
  const held = await lands(gd, 1);
  await d.call('diplo_offer', { p_guild: ga, p_kind: 'pact', p_days: 7 });
  await a.call('war_declare', { p_guild: gd, p_claims: held, p_hours: 3 });
  assert.equal((await sql('select count(*)::int n from public.diplo_offers where to_guild = $1', [ga]))[0].n, 0, 'the offer is gone');
  // An offer written before the war by any other way is refused too.
  for (const kind of ['pact', 'alliance']) {
    const [{ id }] = await sql(`insert into public.diplo_offers (kind, from_guild, to_guild, days, expires_at) values ($1, $2, $3, 7, now() + interval '1 day') returning id`, [kind, gd, ga]);
    await assert.rejects(a.call('diplo_answer', { p_offer: id, p_accept: true }), /at war/i);
  }
  // A friend of the attackers cannot take the defenders into their alliance.
  const gc = await guild('Offer Friends', 'OFR', 'sunreach');
  const c = await member('Offriend', gc);
  await ally(ga, gc);
  await assert.rejects(c.call('diplo_offer', { p_guild: gd, p_kind: 'alliance', p_days: 7 }), /Guilds at war with each other cannot be allies/);
  assert.equal(await relation(ga, gd), 'war');
});

test('a renewed pact never ends sooner', async () => {
  const ga = await guild('Pact Lances', 'PLN', 'sunreach');
  const gd = await guild('Pact Holdfast', 'PHF');
  const a = await member('Paclancer', ga);
  const d = await member('Pacholder', gd);
  for (const days of [7, 3]) {
    await a.call('diplo_offer', { p_guild: gd, p_kind: 'pact', p_days: days });
    await d.call('diplo_offer', { p_guild: ga, p_kind: 'pact', p_days: days });
  }
  const [{ left }] = await sql(`select round(extract(epoch from ends_at - now()) / 86400)::int as left from public.guild_pacts where $1 in (a, b)`, [ga]);
  assert.equal(left, 7);
});

test('a guild that joins an alliance hears the call to arms of a war still mobilising', async () => {
  const { gd, d, wid } = await setup('N', false);
  const gc = await guild('New Friends', 'NFR');
  const c = await member('Newfriend', gc);
  await d.call('diplo_offer', { p_guild: gc, p_kind: 'alliance', p_days: 7 });
  await c.call('diplo_offer', { p_guild: gd, p_kind: 'alliance', p_days: 7 });
  const [s] = await sql('select side, joined_at from public.war_sides where war_id = $1 and guild_id = $2', [wid, gc]);
  assert.equal(s?.side, 'd');
  assert.equal(s.joined_at, null);
  await c.call('war_join', { p_war: wid, p_accept: true });
  assert.equal((await c.call('war_state')).wars[0].my_joined, true);
});

test('an independent guild cannot swear to the kingdom it is at war with', async () => {
  const ga = await guild('Free Lances', 'FLN', 'sunreach');
  const gd = await guild('Free Holdfast', 'FHF', 'kaldmark');
  const a = await member('Freelancer', ga);
  await member('Freeholder', gd);
  await sql(`update public.guilds set independent = true where id = $1`, [ga]);
  await sql(`update public.characters set side = 'kaldmark' where id = $1`, [a.heroId]);
  await a.call('war_declare', { p_guild: gd, p_claims: await lands(gd, 1), p_hours: 3 });
  await assert.rejects(a.call('guild_join_kingdom'), /at war with a guild of that kingdom/);
});

test('peace terms are checked again when they are accepted', async () => {
  const { ga, gd, a, d, held, wid } = await setup('P');
  await sql('update public.guilds set treasury = 500 where id = $1', [gd]);
  await assert.rejects(d.call('war_peace', { p_war: wid, p_terms: { gold: 100000, payer: 'd' } }), /holds only 500 gold/);
  await sql('update public.guilds set treasury = 100000 where id = $1', [gd]);
  await d.call('war_peace', { p_war: wid, p_terms: { gold: 100000, payer: 'd' } });
  await sql('update public.guilds set treasury = 500 where id = $1', [gd]);
  await assert.rejects(a.call('war_peace_answer', { p_war: wid, p_accept: true }), /holds only 500 gold/);
  assert.equal((await war(wid)).status, 'open', 'the war goes on');
  // A land that is no longer theirs cannot be the price of peace.
  await d.call('war_peace', { p_war: wid, p_terms: { land: held[0], payer: 'd' } });
  await sql(`select public.land_set_owner($1, null)`, [held[0]]);
  await assert.rejects(a.call('war_peace_answer', { p_war: wid, p_accept: true }), /claimed land the paying side holds/);
  await d.call('war_peace', { p_war: wid, p_terms: { gold: 300, payer: 'd' } });
  const before = Number((await g(ga)).treasury);
  await a.call('war_peace_answer', { p_war: wid, p_accept: true });
  assert.equal(Number((await g(ga)).treasury), before + 300);
  assert.equal((await war(wid)).winner, 'a');
});

test('terms before the war opens are no victory, and holding on needs a day of war', async () => {
  let s = await setup('V', false);
  await s.d.call('war_peace', { p_war: s.wid, p_terms: { gold: 100, payer: 'd' } });
  await s.a.call('war_peace_answer', { p_war: s.wid, p_accept: true });
  assert.equal((await war(s.wid)).winner, null);
  assert.equal(Number((await g(s.ga)).glory), 0);
  assert.equal((await g(s.ga)).wars_won, 0);
  s = await setup('W');
  await s.d.call('war_peace', { p_war: s.wid });
  await s.a.call('war_peace_answer', { p_war: s.wid, p_accept: true });
  assert.equal(Number((await g(s.gd)).glory), 0, 'an instant peace is no defence');
});

test('peace lifts the sieges of the war, but not while its battle is being fought', async () => {
  const { ga, gd, a, d, held, wid } = await setup('L');
  await standIn(a, held[0]);
  await a.call('siege_declare', { p_region: held[0] });
  await d.call('war_peace', { p_war: wid });
  await sql(`update public.sieges set battle = '{"live": true, "pvp_id": 1}' where attacker = $1`, [ga]);
  await assert.rejects(a.call('war_peace_answer', { p_war: wid, p_accept: true }), /battle of this war is being fought/);
  await sql(`update public.guild_wars set score_a = 200 where id = $1`, [wid]);
  await assert.rejects(a.call('war_enforce', { p_war: wid }), /battle of this war is being fought/);
  await sql(`update public.sieges set battle = null where attacker = $1`, [ga]);
  await a.call('war_peace_answer', { p_war: wid, p_accept: true });
  assert.equal((await siegeOf(ga)).status, 'cancelled');
  await sql(`update public.sieges set ends_at = now() - interval '1 second' where attacker = $1`, [ga]);
  await sql('select public.siege_tick()');
  assert.equal((await sql('select owner_ref from public.regions where id = $1', [held[0]]))[0].owner_ref, gd);
});

test('the 7 day limit waits for a siege already declared, and allows no new one', async () => {
  const { ga, a, held, wid } = await setup('T');
  await standIn(a, held[0]);
  await a.call('siege_declare', { p_region: held[0] });
  await sql(`update public.guild_wars set opens_at = now() - interval '7 days', ends_at = now() - interval '1 second' where id = $1`, [wid]);
  await sql('select public.war_settle()');
  assert.equal((await war(wid)).status, 'open');
  assert.equal((await sql('select public.war_can_siege($1, $2) c', [ga, held[1]]))[0].c, false);
  await sql(`update public.sieges set ends_at = now() - interval '1 second' where attacker = $1`, [ga]);
  await sql('select public.siege_tick()');
  assert.equal((await siegeOf(ga)).status, 'won', 'nobody stood in the way');
  await sql('select public.war_settle()');
  const w = await war(wid);
  assert.equal(w.status, 'ended');
  assert.equal(w.score_a, 40, 'the last siege counted');
});

test('empty sieges by a friend do not shield a guild from its enemy', async () => {
  const { ga, gd, a, held } = await setup('S');
  const gf = await guild('Sham Friends', 'SFR', 'sunreach');
  const f = await member('Shamfriend', gf);
  await f.call('war_declare', { p_guild: gd, p_claims: [held[0], held[1]], p_hours: 3 });
  await openWars();
  for (const land of [held[0], held[1]]) {
    await standIn(f, land);
    await f.call('siege_declare', { p_region: land });
    await sql(`update public.characters set location = 'hearthmoor' where id = $1`, [f.heroId]);
    await sql(`update public.sieges set ends_at = now() - interval '1 second' where attacker = $1 and status = 'pending'`, [gf]);
    await sql('select public.siege_tick()');
    const s = await siegeOf(gf);
    assert.equal(s.status, 'failed');
    assert.match(s.battle.how, /^No besieger stood on the field/);
  }
  await standIn(f, held[0]);
  await assert.rejects(f.call('siege_declare', { p_region: held[0] }), /already faced 2 sieges|under truce/);
  await standIn(a, held[0]);
  assert.ok(!(held[0] in (await a.call('siege_state')).truces));
  await a.call('siege_declare', { p_region: held[0] });
  assert.equal((await siegeOf(ga)).status, 'pending');
});

test('an ally that did not answer the call does not fight in the battles of the war', async () => {
  const { gd, d, held, wid } = await setup('J');
  const gc = await guild('Idle Friends', 'IFR');
  const c = await member('Idlefriend', gc);
  await ally(gd, gc);
  await standIn(d, held[0]);
  await standIn(c, held[0]);
  const heroes = async () => (await sql('select public.siege_side_heroes($1, $2) h', [held[0], gd]))[0].h;
  assert.deepEqual(await heroes(), [d.heroId]);
  await sql(`insert into public.war_sides (war_id, guild_id, side, joined_at) values ($1, $2, 'd', now())`, [wid, gc]);
  assert.deepEqual((await heroes()).sort(), [c.heroId, d.heroId].sort());
});

test('walls broken early with no defender there still wait for the battle; allies see the siege and are counted', async () => {
  const { ga, gd, a, held, wid } = await setup('B');
  const gc = await guild('Late Friends', 'LFR');
  const c = await member('Latefriend', gc);
  await ally(gd, gc);
  await sql(`insert into public.war_sides (war_id, guild_id, side, joined_at) values ($1, $2, 'd', now())`, [wid, gc]);
  await standIn(a, held[0]);
  await a.call('siege_declare', { p_region: held[0] });
  const { id } = await siegeOf(ga);
  const [{ stamp }] = await sql('select public.war_stamp($1) stamp', [c.heroId]);
  assert.ok(stamp.includes(`${id}:pending`));
  const ws = await c.call('war_state');
  assert.equal(ws.sieges.length, 1);
  assert.equal(ws.sieges[0].attacking, false);
  await sql(`select public.siege_breach($1, 'Blancer')`, [id]);
  let s = await siegeOf(ga);
  assert.equal(s.status, 'pending', 'the land is not lost before the 30 minutes are over');
  await standIn(c, held[0]);
  const st = (await a.call('siege_state')).sieges.find((x) => Number(x.id) === Number(id));
  assert.deepEqual(st.field.defenders.map((x) => x.name), ['Latefriend']);
  await sql(`update public.sieges set ends_at = now() - interval '1 second', battle_at = now() - interval '1 second' where id = $1`, [id]);
  await sql('select public.siege_tick()');
  s = await siegeOf(ga);
  assert.ok(s.battle?.pvp_id, 'the ally alone meets them in battle');
});

test('one enemy guild gives at most 30 Glory in 30 days; another still counts', async () => {
  const ga = await guild('Farm Lances', 'FAL', 'sunreach');
  const gd = await guild('Farm Holdfast', 'FAH');
  const ge = await guild('Farm Others', 'FAO');
  await member('Farmlancer', ga); await member('Farmholder', gd); await member('Farmother', ge);
  for (let i = 0; i < 4; i++) await sql('select public.glory_add($1, 10, $2)', [ga, gd]);
  assert.equal(Number((await g(ga)).glory), 30);
  await sql('select public.glory_add($1, 10, $2)', [ga, ge]);
  assert.equal(Number((await g(ga)).glory), 40);
  await sql(`update public.guild_glory_log set at = now() - interval '31 days'`);
  await sql('select public.glory_add($1, 10, $2)', [ga, gd]);
  assert.equal(Number((await g(ga)).glory), 50);
});

test('the same hero scores as a field kill three times a day', async () => {
  const { gd, a, d, wid } = await setup('Q');
  const e = await member('Qsecond', gd, 'member');
  for (let i = 0; i < 6; i++) await sql('select public.war_field_kill($1, $2)', [a.heroId, d.heroId]);
  assert.equal((await war(wid)).score_a, 3);
  await sql('select public.war_field_kill($1, $2)', [a.heroId, e.heroId]);
  assert.equal((await war(wid)).score_a, 4);
});

test('the new helpers and the Glory log are closed to players', async () => {
  for (const f of ['war_call_new(bigint)', 'war_sieges(bigint)', 'war_battle_live(bigint)', 'war_comrades(uuid,text)',
    'siege_land_free_at(text,uuid)', 'war_terms_can(public.guild_wars,jsonb)', 'glory_add(uuid,numeric,uuid)', 'siege_side_heroes(text,uuid)']) {
    const [{ ok }] = await sql(`select has_function_privilege('authenticated', $1, 'execute') ok`, [`public.${f}`]);
    assert.equal(ok, false, f);
  }
  const [{ ok }] = await sql(`select has_table_privilege('authenticated', 'public.guild_glory_log', 'select') ok`);
  assert.equal(ok, false);
});

// Players reach the database through the API, which loads "safeupdate": a DELETE or UPDATE without WHERE is refused
// there, also inside a function. The test database does not have it, so the functions' source is read instead.
test('no function deletes or updates a whole table without WHERE', async () => {
  const rows = await sql(String.raw`with s as (
      select p.proname, regexp_split_to_table(regexp_replace(prosrc, '--[^\n]*', '', 'g'), ';') as st
        from pg_proc p where pronamespace = 'public'::regnamespace)
    select proname, left(btrim(st), 120) as st from s
     where st ~* '(\mdelete\s+from\M|\mupdate\s+(public\.)?\w+(\s+\w+)?\s+set\M)' and st !~* '\mwhere\M'
       and st !~* 'do\s+update\s+set'`);
  // These two run only from the cron job, where the rule does not hold.
  assert.deepEqual(rows.filter((r) => !['trade_drift', 'lab_live_run'].includes(r.proname)), []);
});
