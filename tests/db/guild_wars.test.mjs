// v0.32.9: guild wars (declaring with claims, mobilisation, calls to arms, peace, truces, sieges and PvP by war).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function guild(name, tag, side = 'kaldmark', independent = false, treasury = 100000) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side, independent, treasury) values ($1, $2, $3, $4, $5) returning id`,
    [name, tag, side, independent, treasury]);
  return id;
}
async function member(name, gid, rank = 'leader') {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [gid, p.heroId, rank]);
  return p;
}
// Gives the guild n open lands (held for 3 days) and returns their ids, lowest level first.
async function lands(gid, n, skip = 0, where = 'true') {
  const rows = await sql(`select id from public.regions where contestable and open and owner_kind is distinct from 'guild' and ${where}
                           order by min_level, id offset $2 limit $1`, [n, skip]);
  for (const r of rows) {
    await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2, owner_name = 'x', owner_since = now() - interval '3 days'
                where id = $1`, [r.id, gid]);
  }
  return rows.map((r) => r.id);
}
const relation = async (a, b) => (await sql('select public.guild_relation($1, $2) r', [a, b]))[0].r;
const treasury = async (g) => Number((await sql('select treasury from public.guilds where id = $1', [g]))[0].treasury);
const standing = async (g) => (await sql('select standing from public.guilds where id = $1', [g]))[0].standing;
const openWars = () => sql(`update public.guild_wars set opens_at = now() - interval '1 second' where status = 'mobilising'`).then(() => sql('select public.war_settle()'));

test('a war is declared with claims, costs gold, opens after mobilisation and ends at peace with a truce', async () => {
  const ga = await guild('Sun Lances', 'SUNL', 'sunreach');
  const gd = await guild('Frost Hold', 'FROS', 'kaldmark');
  const a = await member('Lancelead', ga);
  const d = await member('Frostlead', gd);
  const held = await lands(gd, 4);

  const q = await a.call('war_quote', { p_guild: gd });
  assert.equal(q.blocked, null);
  assert.equal(q.lands.length, 4);
  assert.equal(q.base, 2000);
  await assert.rejects(a.call('war_declare', { p_guild: gd, p_claims: [], p_hours: 3 }), /claims 1 to 3/);
  await assert.rejects(a.call('war_declare', { p_guild: gd, p_claims: held, p_hours: 3 }), /claims 1 to 3/);
  await assert.rejects(a.call('war_declare', { p_guild: gd, p_claims: [held[0]], p_hours: 2 }), /3 to 48 hours/);
  await assert.rejects(a.call('war_declare', { p_guild: gd, p_claims: ['hearthmoor_vale'], p_hours: 3 }), /not one of their lands/);
  await assert.rejects(d.call('war_declare', { p_guild: ga, p_claims: [held[0]], p_hours: 3 }), /holds no land/);

  const before = await treasury(ga);
  const wid = await a.call('war_declare', { p_guild: gd, p_claims: [held[0], held[1]], p_hours: 5 });
  const tierCost = q.lands.filter((l) => [held[0], held[1]].includes(l.id)).reduce((s, l) => s + l.cost, 0);
  assert.equal(before - (await treasury(ga)), 2000 + tierCost);
  assert.equal(await relation(ga, gd), 'war');
  await assert.rejects(a.call('war_declare', { p_guild: gd, p_claims: [held[2]], p_hours: 3 }), /already at war/);

  let s = await d.call('war_state');
  assert.equal(s.wars.length, 1);
  assert.equal(s.wars[0].status, 'mobilising');
  assert.equal(s.wars[0].my_side, 'd');
  assert.equal(s.wars[0].claims.length, 2);
  assert.ok(Math.abs(new Date(s.wars[0].opens_at) - Date.now() - 5 * 3600e3) < 60e3);

  await openWars();
  s = await a.call('war_state');
  assert.equal(s.wars[0].status, 'open');

  // Ending is an offer the other side must accept.
  await a.call('war_peace', { p_war: wid });
  assert.equal(await relation(ga, gd), 'war');
  await assert.rejects(a.call('war_peace_answer', { p_war: wid, p_accept: true }), /no peace offer/);
  await d.call('war_peace_answer', { p_war: wid, p_accept: false });
  await d.call('war_peace', { p_war: wid });
  const r = await a.call('war_peace', { p_war: wid });   // they offered too: accepted
  assert.equal(r.ended, true);
  assert.equal(await relation(ga, gd), 'truce');
  await assert.rejects(a.call('war_declare', { p_guild: gd, p_claims: [held[0]], p_hours: 3 }), /truce/);
  await sql(`update public.guild_truces set until = now() - interval '1 second'`);
  await sql('select public.war_settle()');
  assert.equal(await relation(ga, gd), 'neutral');
});

test('no civil wars, no wars on allies or new land holders, at most two declared wars', async () => {
  const ga = await guild('Crown Blades', 'CRBL', 'kaldmark');
  const same = await guild('Crown Shields', 'CRSH', 'kaldmark');
  const free = await guild('Free Riders', 'FREE', 'kaldmark', true);
  const fresh = await guild('New Banner', 'NEWB', 'sunreach');
  const t1 = await guild('Target One', 'TONE', 'sunreach');
  const t2 = await guild('Target Two', 'TTWO', 'sunreach');
  const t3 = await guild('Target Three', 'TTRE', 'sunreach');
  const a = await member('Bladelead', ga);
  const f = await member('Freelead', free);
  await lands(same, 1);
  const own = await lands(ga, 1, 1);
  const nl = await lands(fresh, 1, 2);
  await sql(`update public.regions set owner_since = now() - interval '1 hour' where id = $1`, [nl[0]]);
  const l1 = await lands(t1, 1, 3), l2 = await lands(t2, 1, 4), l3 = await lands(t3, 1, 5);

  await assert.rejects(a.call('war_declare', { p_guild: same, p_claims: ['x'], p_hours: 3 }), /one kingdom/);
  // An independent guild may fight a guild of its old kingdom.
  assert.ok(await f.call('war_declare', { p_guild: ga, p_claims: own, p_hours: 3 }));
  await assert.rejects(a.call('war_declare', { p_guild: fresh, p_claims: nl, p_hours: 3 }), /first land less than 48 hours/);
  assert.equal((await a.call('war_quote', { p_guild: fresh })).blocked.k, 'e_war_new_land');

  await a.call('war_declare', { p_guild: t1, p_claims: l1, p_hours: 3 });
  await a.call('war_declare', { p_guild: t2, p_claims: l2, p_hours: 3 });
  await assert.rejects(a.call('war_declare', { p_guild: t3, p_claims: l3, p_hours: 3 }), /already leads 2 wars/);

  await sql(`insert into public.alliances (name, ends_at) values ('Test Alliance', now() + interval '7 days')`);
  await sql(`insert into public.alliance_members (guild_id, alliance_id) select x, (select max(id) from public.alliances) from unnest($1::uuid[]) x`, [[t3, free]]);
  await assert.rejects(f.call('war_declare', { p_guild: t3, p_claims: l3, p_hours: 3 }), /on an ally/);
  // Money matters.
  await sql(`update public.guilds set treasury = 100 where id = $1`, [ga]);
  await sql(`update public.guild_wars set status = 'ended' where attacker = $1`, [ga]);
  await assert.rejects(a.call('war_declare', { p_guild: t3, p_claims: l3, p_hours: 3 }), /costs \d+ gold/);
});

test('breaking a pact marks the Oathbreaker; calling a war off gives half back', async () => {
  const ga = await guild('Oath Takers', 'OATH', 'sunreach');
  const gd = await guild('Trusting Folk', 'TRUS', 'kaldmark');
  const a = await member('Oathlead', ga);
  const d = await member('Trustlead', gd);
  const l = await lands(gd, 1);
  await a.call('diplo_offer', { p_guild: gd, p_kind: 'pact', p_days: 7 });
  await d.call('diplo_offer', { p_guild: ga, p_kind: 'pact', p_days: 7 });
  assert.equal(await relation(ga, gd), 'pact');
  assert.equal((await a.call('war_quote', { p_guild: gd })).pact, true);
  await assert.rejects(a.call('war_declare', { p_guild: gd, p_claims: l, p_hours: 3 }), /pact with them/);
  const before = await treasury(ga);
  const wid = await a.call('war_declare', { p_guild: gd, p_claims: l, p_hours: 3, p_break_pact: true });
  assert.equal(await standing(ga), 25);
  const cost = before - (await treasury(ga));
  assert.ok((await a.call('war_state')).oathbreaker_until);
  // No pact or alliance while at war.
  await assert.rejects(d.call('diplo_offer', { p_guild: ga, p_kind: 'pact', p_days: 3 }), /at war with them/);
  await assert.rejects(d.call('war_call_off', { p_war: wid }), /not opened yet/);
  await a.call('war_call_off', { p_war: wid });
  assert.equal(before - (await treasury(ga)), cost - Math.floor(cost / 2));
  assert.equal(await standing(ga), 20);
  assert.equal(await relation(ga, gd), 'truce');
});

test('allies answer the call to arms before the war opens; leaving mid-war is betrayal', async () => {
  const ga = await guild('Red Hand', 'REDH', 'sunreach');
  const gb = await guild('Red Foot', 'REDF', 'sunreach');
  const gc = await guild('Red Eye', 'REDE', 'sunreach');
  const gd = await guild('Blue Shore', 'BLUS', 'kaldmark');
  const a = await member('Handlead', ga);
  const b = await member('Footlead', gb);
  const c = await member('Eyelead', gc);
  await member('Shorelead', gd);
  const l = await lands(gd, 1);
  await sql(`insert into public.alliances (name, ends_at) values ('Red Alliance', now() + interval '7 days')`);
  await sql(`insert into public.alliance_members (guild_id, alliance_id) select x, (select max(id) from public.alliances) from unnest($1::uuid[]) x`, [[ga, gb, gc]]);
  const wid = await a.call('war_declare', { p_guild: gd, p_claims: l, p_hours: 3 });
  let s = await b.call('war_state');
  assert.equal(s.wars[0].my_joined, false);
  assert.equal(await relation(gb, gd), 'neutral');
  await b.call('war_join', { p_war: wid, p_accept: true });
  await c.call('war_join', { p_war: wid, p_accept: false });
  assert.equal(await relation(gb, gd), 'war');
  assert.equal((await c.call('war_state')).wars.length, 0);
  await openWars();
  await assert.rejects(c.call('war_join', { p_war: wid, p_accept: true }), /call to arms is over/);
  s = await a.call('war_state');
  assert.deepEqual(s.wars[0].sides.filter((x) => x.joined).map((x) => x.tag).sort(), ['BLUS', 'REDF', 'REDH']);

  // Red Foot walks out on its ally in the middle of the war.
  await b.call('alliance_leave', {});
  assert.equal(await standing(gb), 30);
  // Red Eye did not fight: leaving costs it nothing.
  await c.call('alliance_leave', {});
  assert.equal(await standing(gc), 50);
  await assert.rejects(b.call('diplo_offer', { p_guild: gd, p_kind: 'alliance', p_days: 7 }), /at war with them/);
  const other = await guild('Bystanders', 'BYST', 'sunreach');
  await member('Bystlead', other);
  await assert.rejects(b.call('diplo_offer', { p_guild: other, p_kind: 'alliance', p_days: 7 }), /betrayed its allies/);
});

test('upkeep is paid daily; an empty treasury or the 7 day limit ends the war', async () => {
  const ga = await guild('Long Road', 'LONG', 'sunreach');
  const gd = await guild('Far Wall', 'FARW', 'kaldmark');
  const a = await member('Roadlead', ga);
  await member('Walllead', gd);
  const l = await lands(gd, 2);
  const w1 = await a.call('war_declare', { p_guild: gd, p_claims: [l[0]], p_hours: 3 });
  await sql(`update public.guild_wars set opens_at = now() - interval '2 days 1 hour', ends_at = now() + interval '5 days' where id = $1`, [w1]);
  const before = await treasury(ga);
  await sql('select public.war_settle()');
  assert.equal(before - (await treasury(ga)), 600);
  await sql(`update public.guild_wars set opens_at = now() - interval '3 days 1 hour' where id = $1`, [w1]);
  await sql(`update public.guilds set treasury = 100 where id = $1`, [ga]);
  await sql('select public.war_settle()');
  assert.equal((await sql('select result from public.guild_wars where id = $1', [w1]))[0].result, 'unpaid');
  await sql(`update public.guild_truces set until = now() - interval '1 second'`);
  await sql(`update public.guilds set treasury = 100000 where id = $1`, [ga]);
  const w2 = await a.call('war_declare', { p_guild: gd, p_claims: [l[1]], p_hours: 3 });
  await sql(`update public.guild_wars set status = 'open', opens_at = now() - interval '7 days', ends_at = now() - interval '1 second', upkeep_days = 6 where id = $1`, [w2]);
  await sql('select public.war_settle()');
  assert.equal((await sql('select result from public.guild_wars where id = $1', [w2]))[0].result, 'time');
});

test('guild lands need an open war that claims them before a siege; warring heroes fight across kingdom rules', async () => {
  const ga = await guild('Free Spears', 'FRSP', 'kaldmark', true);
  const gd = await guild('Old Crown', 'OLDC', 'kaldmark');
  const a = await member('Spearlead', ga);
  const d = await member('Crownlead', gd);
  const [claimed, other] = await lands(gd, 2, 0, `side = 'kaldmark' and exists (select 1 from public.zones z where z.region = regions.id
    and not z.city and z.settlement is null and public.pvp_area(z.id) = 'kingdom')`);
  const zoneIn = async (region) => (await sql(`select id from public.zones where region = $1 and not city and settlement is null order by id limit 1`, [region]))[0]?.id;
  const zc = await zoneIn(claimed);
  const zo = await zoneIn(other);
  assert.ok(zc && zo);
  await sql(`update public.characters set level = 70, gold = 100000, side = 'kaldmark', seen_at = now() where id = any($1)`, [[a.heroId, d.heroId]]);
  await a.moveTo(zc);
  await assert.rejects(a.call('siege_declare', { p_region: claimed }), /need an open war/);
  await d.moveTo(zc);
  await assert.rejects(a.call('pvp_attack', { p_target: d.heroId }), /own side|safe place|neutral lands/);

  await a.call('war_declare', { p_guild: gd, p_claims: [claimed], p_hours: 3 });
  await assert.rejects(a.call('siege_declare', { p_region: claimed }), /need an open war/);   // still mobilising
  await openWars();
  // The war check passes (other rules, like the member count, may still stop it).
  await a.call('siege_declare', { p_region: claimed }).catch((e) => assert.doesNotMatch(String(e.message), /need an open war/));
  await a.moveTo(zo);
  await assert.rejects(a.call('siege_declare', { p_region: other }), /need an open war/);   // not claimed

  await a.moveTo(zc);
  await sql(`update public.characters set seen_at = now() where id = any($1)`, [[a.heroId, d.heroId]]);
  const area = (await sql(`select public.pvp_area($1) a`, [zc]))[0].a;
  const near = await a.call('nearby');
  const foe = near.here.find((h) => h.id === d.heroId);
  assert.equal(foe.war, true);
  assert.equal(area, 'kingdom');
  await a.call('pvp_attack', { p_target: d.heroId });
});

test('war helpers are not callable by players', async () => {
  const p = await Player.create('Nosy');
  for (const f of ['war_settle', 'war_end', 'war_foes', 'war_can_siege', 'war_check', 'war_mult', 'war_side_heroes']) {
    const [{ ok }] = await sql(`select bool_or(has_function_privilege('authenticated', p.oid, 'execute')) ok
                                  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = $1`, [f]);
    assert.equal(ok, false, f);
  }
  assert.ok(p);
});
