// v0.32.8: diplomacy between guilds (alliances, pacts, Standing).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function guild(name, tag, side = 'kaldmark', independent = false) {
  const [{ id }] = await sql(`insert into public.guilds (name, tag, side, independent) values ($1, $2, $3, $4) returning id`,
    [name, tag, side, independent]);
  return id;
}
async function leader(name, gid) {
  const p = await Player.create(name);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, p.heroId]);
  return p;
}
const relation = async (a, b) => (await sql('select public.guild_relation($1, $2) r', [a, b]))[0].r;

test('an alliance is offered, accepted, joined by more guilds and capped at four', async () => {
  const ga = await guild('Oak Shield', 'OAKS');
  const gb = await guild('Iron Pact', 'IRON');
  const gc = await guild('Grey Wolves', 'GREY');
  const gd = await guild('Fourth Wheel', 'FOUR');
  const ge = await guild('Fifth Wheel', 'FIVE');
  const a = await leader('Oakleader', ga);
  const b = await leader('Ironleader', gb);
  const c = await leader('Greyleader', gc);
  const d = await leader('Fourleader', gd);
  const e = await leader('Fiveleader', ge);
  await assert.rejects(a.call('diplo_offer', { p_guild: gb, p_kind: 'alliance' }), /7 or 14 days/);

  const r = await a.call('diplo_offer', { p_guild: gb, p_kind: 'alliance', p_days: 7 });
  assert.ok(r.offer);
  await assert.rejects(a.call('diplo_offer', { p_guild: gb, p_kind: 'alliance', p_days: 7 }), /already sent/);
  let sb = await b.call('diplo_state');
  assert.equal(sb.offers_in.length, 1);
  assert.equal(sb.offers_in[0].tag, 'OAKS');
  await b.call('diplo_answer', { p_offer: sb.offers_in[0].id, p_accept: true });
  assert.equal(await relation(ga, gb), 'allied');
  const sa = await a.call('diplo_state');
  assert.equal(sa.alliance.name, 'OAKS-IRON Alliance');
  assert.deepEqual(sa.alliance.members.map((m) => m.tag), ['OAKS', 'IRON']);
  assert.equal(sa.guilds.find((x) => x.id === gb).relation, 'allied');

  // A third guild joins the alliance through either member.
  await c.call('diplo_offer', { p_guild: gb, p_kind: 'alliance', p_days: 7 });
  sb = await b.call('diplo_state');
  await b.call('diplo_answer', { p_offer: sb.offers_in[0].id, p_accept: true });
  assert.equal(await relation(ga, gc), 'allied');
  await d.call('diplo_offer', { p_guild: ga, p_kind: 'alliance', p_days: 14 });
  await a.call('diplo_answer', { p_offer: (await a.call('diplo_state')).offers_in[0].id, p_accept: true });
  // Full at four.
  await assert.rejects(e.call('diplo_offer', { p_guild: ga, p_kind: 'alliance', p_days: 7 }), /at most 4 guilds/);
  // The term (7 days, from the first offer) runs out for everyone; each guild gains Standing.
  const s4 = await d.call('diplo_state');
  assert.equal(s4.alliance.members.length, 4);
  assert.ok(Math.abs(new Date(s4.alliance.ends_at) - Date.now() - 7 * 864e5) < 3600e3);
  await sql(`update public.alliances set ends_at = now() - interval '1 second'`);
  const done = await d.call('diplo_state');
  assert.equal(done.alliance, null);
  assert.equal(done.standing, 52);
  assert.equal(await relation(ga, gd), 'neutral');
});

test('sending the same offer back accepts it; a pact ends and gives Standing', async () => {
  const ga = await guild('North Gate', 'NGAT');
  const gb = await guild('South Gate', 'SGAT');
  const a = await leader('Northlead', ga);
  const b = await leader('Southlead', gb);
  await assert.rejects(a.call('diplo_offer', { p_guild: gb, p_kind: 'pact', p_days: 5 }), /3 or 7 days/);
  await a.call('diplo_offer', { p_guild: gb, p_kind: 'pact', p_days: 3 });
  const r = await b.call('diplo_offer', { p_guild: ga, p_kind: 'pact', p_days: 3 });
  assert.equal(r.accepted, true);
  assert.equal(await relation(ga, gb), 'pact');
  const sa = await a.call('diplo_state');
  assert.equal(sa.pacts.length, 1);
  assert.equal(sa.offers_out.length, 0);
  await sql(`update public.guild_pacts set ends_at = now() - interval '1 second'`);
  const after = await a.call('diplo_state');
  assert.equal(after.pacts.length, 0);
  assert.equal(after.standing, 52);
  assert.equal(await relation(ga, gb), 'neutral');
});

test('only leaders act; refusals and cancels remove offers; offers expire', async () => {
  const ga = await guild('Rookery', 'ROOK');
  const gb = await guild('Belfry', 'BELF');
  const a = await leader('Rooklead', ga);
  const b = await leader('Belflead', gb);
  const officer = await Player.create('Rookofficer');
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'officer')`, [ga, officer.heroId]);
  await assert.rejects(officer.call('diplo_offer', { p_guild: gb, p_kind: 'alliance', p_days: 7 }), /leader/);
  await assert.rejects(a.call('diplo_offer', { p_guild: ga, p_kind: 'alliance', p_days: 7 }), /own guild/);

  const { offer } = await a.call('diplo_offer', { p_guild: gb, p_kind: 'alliance', p_days: 7 });
  await b.call('diplo_answer', { p_offer: offer, p_accept: false });
  assert.equal((await a.call('diplo_state')).offers_out.length, 0);

  const second = await a.call('diplo_offer', { p_guild: gb, p_kind: 'pact', p_days: 7 });
  await assert.rejects(b.call('diplo_cancel', { p_offer: second.offer }), /gone/);
  await a.call('diplo_cancel', { p_offer: second.offer });

  await a.call('diplo_offer', { p_guild: gb, p_kind: 'pact', p_days: 7 });
  await sql(`update public.diplo_offers set expires_at = now() - interval '1 second'`);
  assert.equal((await b.call('diplo_state')).offers_in.length, 0);
});

test('kingdoms at war on a front cannot ally; independent guilds can', async () => {
  const kald = await guild('Frost Axe', 'FAXE', 'kaldmark');
  const dusk = await guild('Drowned Oar', 'DOAR', 'duskmere');
  const free = await guild('Free Blades', 'FREE', 'duskmere', true);
  const a = await leader('Frostlead', kald);
  await leader('Drownlead', dusk);
  const f = await leader('Freelead', free);
  await assert.rejects(a.call('diplo_offer', { p_guild: dusk, p_kind: 'alliance', p_days: 7 }), /front/);
  // A pact across a front is fine.
  await a.call('diplo_offer', { p_guild: dusk, p_kind: 'pact', p_days: 3 });
  const { offer } = await f.call('diplo_offer', { p_guild: kald, p_kind: 'alliance', p_days: 7 });
  await a.call('diplo_answer', { p_offer: offer, p_accept: true });
  assert.equal(await relation(kald, free), 'allied');
});

test('leaving takes notice, can be taken back, and an alliance of one ends', async () => {
  const ga = await guild('Lantern', 'LANT');
  const gb = await guild('Wick', 'WICK');
  const a = await leader('Lantlead', ga);
  const b = await leader('Wicklead', gb);
  const { offer } = await a.call('diplo_offer', { p_guild: gb, p_kind: 'alliance', p_days: 7 });
  await b.call('diplo_answer', { p_offer: offer, p_accept: true });

  await assert.rejects(b.call('alliance_rename', { p_name: 'Light Bearers' }), /founding guild/);
  await a.call('alliance_rename', { p_name: 'Light Bearers', p_color: '#33aa55' });
  await assert.rejects(a.call('alliance_rename', { p_name: 'x' }), /3 to 40/);
  let s = await b.call('diplo_state');
  assert.equal(s.alliance.name, 'Light Bearers');
  assert.equal(s.alliance.color, '#33aa55');

  const left = await b.call('alliance_leave');
  assert.ok(left.leaving_at);
  await b.call('alliance_leave', { p_stay: true });
  assert.equal((await b.call('diplo_state')).alliance.members[1].leaving_at, null);
  await b.call('alliance_leave');
  await sql(`update public.alliance_members set leaving_at = now() - interval '1 second' where leaving_at is not null`);
  s = await a.call('diplo_state');
  assert.equal(s.alliance, null);
  assert.equal(await relation(ga, gb), 'neutral');
  assert.equal(Number((await sql('select count(*) n from public.alliances'))[0].n), 0);
});

test('players cannot reach the diplomacy tables or helpers directly', async () => {
  const p = await Player.create('Snooper');
  await assert.rejects(p.call('guild_relation', { p_a: p.userId, p_b: p.userId }), /permission denied/);
  await assert.rejects(p.call('diplo_settle'), /permission denied/);
});
