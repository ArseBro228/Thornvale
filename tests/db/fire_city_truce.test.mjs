// Getting up from somebody's fire, the works of a city as its page asks for them, and the truce of a land after a siege.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, clime, sql } from './helpers.mjs';

useDb();

const LAND = 'sedgemoor';
const one = async (q, a = []) => (await sql(q, a))[0];
const val = async (q, a = []) => Object.values((await one(q, a)) ?? {})[0];
const num = async (q, a = []) => Number(await val(q, a));
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.ok(e instanceof GameError, String(e)); assert.equal(JSON.parse(e.details ?? '{}').k, k, e.message); return true; });
async function hero(name, { zone = null, level = 30 } = {}) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, side = 'sunreach', gold = 100000 where id = $1`, [p.heroId, level]);
  if (zone) await p.moveTo(zone);
  return p;
}
async function guild(name, tag, folk) {
  const id = await val(`insert into public.guilds (name, tag, side, treasury) values ($1, $2, 'sunreach', 5000) returning id`, [name, tag]);
  for (const [i, p] of folk.entries()) await sql('insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)', [id, p.heroId, i ? 'member' : 'leader']);
  return id;
}

test('getting up from a fire: the owner is paid for the hours, once, and nobody can make another get up', async () => {
  await clime({ on: true, night: true });
  const zone = await val(`select z.id from public.zones z join public.regions r on r.id = z.region where z.dungeon is null and z.gather is null and not exists (select 1 from public.city_spots s where s.city = z.id) order by z.id limit 1`);
  const [host, guest, other] = [await hero('Firehost', { zone }), await hero('Fireguest', { zone }), await hero('Fireother', { zone })];
  const fire = await num(`insert into public.camps (owner_id, zone_id, made_at, lit_until, open_to) values ($1, $2, now() - interval '5 hours', now() + interval '1 hour', 'all') returning id`, [host.heroId, zone]);
  const cooking = () => num(`select coalesce((select xp from public.character_proficiencies where character_id = $1 and prof_id = 'cooking'), 0)`, [host.heroId]);
  await guest.call('camp_sit', { p_camp: fire });
  assert.equal(Number((await guest.hero()).camp_sit), fire);
  await sql(`update public.characters set camp_sit_at = now() - interval '3 hours', hp = 10, hp_updated_at = now() - interval '10 minutes' where id = $1`, [guest.heroId]);
  const [xp, hp] = [await cooking(), await num('select public.hp_at($1, now())', [guest.heroId])];
  assert.ok(hp > 10, 'the fire heals');
  await other.call('camp_leave');
  assert.equal(Number((await guest.hero()).camp_sit), fire, 'another hero gets up, not this one');
  assert.equal(await cooking(), xp);
  await guest.call('camp_leave');
  const h = await guest.hero();
  assert.deepEqual([h.camp_sit, h.camp_sit_at], [null, null]);
  assert.equal(h.hp, hp, 'what the fire healed until now is kept');
  const paid = await cooking();
  assert.ok(paid > xp, 'three hours of a guest teach the owner to cook');
  await guest.call('camp_leave');
  assert.equal(await cooking(), paid, 'once');
  assert.equal(await num('select count(*) from public.camps where id = $1', [fire]), 1, 'the fire burns on');
});

test('the works of a city: what can be built, what is under way and what is missing; the purse of the guild is for its own people', async () => {
  const [lead, member, stranger] = [await hero('Workslead'), await hero('Worksmember'), await hero('Worksother')];
  const g = await guild('Works Hall', 'WORK', [lead, member]);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [LAND, g]);
  const id = await num(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'city', 'Worksted', r.x + 0.3, r.y from public.regions r where r.id = $1 returning id`, [LAND, g]);
  await sql(`select public.guild_res_add($1, 'plank_1', 12)`, [g]); await sql(`select public.res_add($1::uuid, 'plank_1', 5)`, [stranger.heroId]);
  const { cost, res } = await one(`select cost::int, res from public.city_facilities where id = 'junk'`);
  const at = async (p) => { const w = await p.call('city_works', { p_id: id }); return { ...w, junk: w.facilities.find((f) => f.id === 'junk') }; };
  const ours = await at(member), theirs = await at(stranger);
  assert.deepEqual([Number(ours.treasury), Number(ours.junk.have.plank_1)], [5000, 12]);
  assert.deepEqual([Number(theirs.treasury), Number(theirs.junk.have.plank_1), Number(theirs.junk.mine.plank_1)], [0, 0, 5]);
  assert.deepEqual([Number(ours.junk.cost), ours.junk.res, ours.junk.built, ours.junk.build], [cost, res, false, null]);
  assert.equal(ours.facilities.length, await num('select count(*) from public.city_facilities'));
  assert.deepEqual(ours.facilities.filter((f) => !f.needs_ok).every((f) => f.needs), true, 'only what needs another building waits for it');
  await sql(`insert into public.city_builds (settlement_id, facility, started_by, gold_paid) values ($1, 'junk', $2, 100)`, [id, lead.heroId]);
  const b = (await at(member)).junk.build;
  assert.deepEqual([b.by, Number(b.gold_paid), Number(b.left.gold), Number(b.left.plank_1)], ['Workslead', 100, cost - 100, Number(res.plank_1)]);
  // a building whose time is over stands when the page is opened
  await sql(`update public.city_builds set gold_paid = $2, paid = $3, ends_at = now() - interval '1 second' where settlement_id = $1`, [id, cost, res]);
  const after = (await at(stranger)).junk;
  assert.deepEqual([after.built, after.build], [true, null]);
  const village = await num(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'village', 'Workham', r.x - 0.3, r.y from public.regions r where r.id = $1 returning id`, [LAND, g]);
  await fails(lead.call('city_works', { p_id: village }), 'e_no_such_city');
  await fails(lead.call('city_works', { p_id: -1 }), 'e_no_such_city');
});

test('a land that has been taken has its truce: no siege for a day, then again; one that was held has a shorter one', async () => {
  const level = await num('select min_level from public.regions where id = $1', [LAND]);
  const folk = []; for (let i = 0, n = Math.max(2, await num('select public.siege_min_members()')); i < n; i++) folk.push(await hero('Truce' + 'abcdefghij'[i], { zone: await val('select entry from public.regions where id = $1', [LAND]), level: Math.max(30, level) }));
  const g = await guild('Truce Rams', 'TRUC', folk), lead = folk[0];
  await sql(`update public.regions set owner_kind = 'none', owner_ref = null where id = $1`, [LAND]);
  const last = async (status, ago) => { await sql('delete from public.sieges where region = $1', [LAND]);
    await sql(`insert into public.sieges (region, attacker_name, attacker_tag, attacker_color, defender_kind, starts_at, ends_at, garrison_max, garrison_hp, status, resolved_at)
      values ($1, 'Others', 'OTH', '#cc3333', 'none', now() - interval '3 days', now() - interval '3 days', 100, 0, $2, now() - $3::interval)`, [LAND, status, ago]); };
  const gold = async () => Number((await lead.hero()).gold), had = await gold();
  const truce = await num('select extract(epoch from public.siege_truce())'), held = await num(`select public.ct('siege_held_hours') * 3600`);
  assert.equal(truce, 86400); assert.ok(held < truce);
  assert.equal(Number((await lead.call('siege_state')).truce_secs), truce, 'the page says the same');
  await last('won', `${truce - 60} seconds`);
  await fails(lead.call('siege_declare', { p_region: LAND }), 'e_under_truce_after_its');
  await last('failed', `${held - 60} seconds`);
  await fails(lead.call('siege_declare', { p_region: LAND }), 'e_under_truce_after_its');
  assert.equal(await gold(), had, 'what was refused cost nothing');
  await last('failed', `${held + 60} seconds`);
  await sql('savepoint held'); const early = await lead.call('siege_declare', { p_region: LAND }); assert.ok(early); await sql('rollback to savepoint held');
  await last('won', `${truce + 60} seconds`);
  await assert.rejects(folk[1].call('siege_declare', { p_region: LAND }), GameError, 'a member declares no siege');
  assert.equal(await num(`select count(*) from public.sieges where region = $1 and status = 'pending'`, [LAND]), 0);
  await lead.call('siege_declare', { p_region: LAND });
  assert.equal(await num(`select count(*) from public.sieges where region = $1 and attacker = $2 and status = 'pending'`, [LAND, g]), 1);
  assert.equal(await gold(), had - await num('select public.siege_cost()'));
});
