// v0.40.0: building in a guild's city: who may start, pay, call off and improve, and where the gold and materials go.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, a = []) => (await sql(q, a))[0];
const LAND = 'sedgemoor';

/** A guild with a city: leader, officer, member (all standing in the city) and somebody from another guild. */
async function city() {
  const { id: gid } = await one(`insert into public.guilds (name, tag, treasury) values ('Masons Hall', 'MASN', 1000000) returning id`);
  const { id: other } = await one(`insert into public.guilds (name, tag, treasury) values ('Other Hall', 'OTHR', 1000000) returning id`);
  await sql(`update public.regions set owner_kind = 'guild', owner_ref = $2 where id = $1`, [LAND, gid]);
  const { id } = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select $1, $2, 'city', 'Masonry', r.x + 0.3, r.y from public.regions r where r.id = $1 returning id`, [LAND, gid]);
  const { zone } = await one('select zone from public.settlements where id = $1', [id]);
  const make = async (name, g, rank) => {
    const p = await Player.create(name);
    await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, $3)`, [g, p.heroId, rank]);
    await sql(`update public.characters set level = 30, gold = 100000 where id = $1`, [p.heroId]);
    await p.moveTo(zone);
    return p;
  };
  return { gid, id: Number(id), zone, lead: await make('Masonlead', gid, 'leader'), off: await make('Masonoff', gid, 'officer'), mem: await make('Masonmem', gid, 'member'), out: await make('Masonout', other, 'leader') };
}
const treasury = async (g) => Number((await one('select treasury t from public.guilds where id = $1', [g])).t);
const gold = async (p) => Number((await p.hero()).gold);
const stored = async (g, res) => Number((await one('select coalesce(sum(qty), 0) q from public.guild_resources where guild_id = $1 and resource_id = $2', [g, res])).q);
const carried = async (p, res) => Number((await one('select coalesce(sum(qty), 0) q from public.character_resources where character_id = $1 and resource_id = $2', [p.heroId, res])).q);
const spot = (c, fac) => one('select id from public.city_spots where id = $1', [`c${c.id}_${fac}`]);
const site = (c, fac) => one('select b.*, public.city_build_left(b) "left" from public.city_builds b where settlement_id = $1 and facility = $2', [c.id, fac]);

test('a building: marked out by an officer, paid by anybody of the guild, up when the builders are done', async () => {
  const c = await city(), at = { p_id: c.id, p_fac: 'junk' };
  await assert.rejects(c.mem.call('city_build_start', at), /Only officers/);
  await assert.rejects(c.out.call('city_build_start', at), /not your guild/);
  await assert.rejects(c.off.call('city_build_start', { ...at, p_fac: 'moonbase' }), /Unknown building/);
  await c.off.call('city_build_start', at);
  await assert.rejects(c.off.call('city_build_start', at), /already being built/);
  const need = (await site(c, 'junk')).left;
  assert.ok(need.gold > 0 && Object.keys(need).length > 1, JSON.stringify(need));

  // Gold: from the member's own purse, never more than is missing.
  await assert.rejects(c.out.call('city_build_give', { ...at, p_what: 'gold', p_qty: 10 }), /not your guild/);
  await assert.rejects(c.mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: 10, p_from: 'store' }), /Only officers/);
  for (const n of [0, -50]) await assert.rejects(c.mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: n }), /Pick an amount/);
  const g0 = await gold(c.mem);
  assert.equal((await c.mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: 100 })).given, 100);
  assert.equal((await c.mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: 10_000_000 })).given, need.gold - 100);
  assert.equal(await gold(c.mem), g0 - need.gold);
  await assert.rejects(c.mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: 1 }), /no more of that/);

  // Materials: one kind out of a bag, the rest out of the storehouse.
  const mats = Object.entries(need).filter(([k]) => k !== 'gold');
  let last;
  for (const [i, [res, n]] of mats.entries()) {
    if (i === 0) {
      await assert.rejects(c.mem.call('city_build_give', { ...at, p_what: res, p_qty: n }), /You have no/);
      await sql('insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)', [c.mem.heroId, res, n + 5]);
      last = await c.mem.call('city_build_give', { ...at, p_what: res, p_qty: n + 5 });
      assert.equal(await carried(c.mem, res), 5, 'what is not needed stays in the bag');
    } else {
      await sql('select public.guild_res_add($1, $2, $3)', [c.gid, res, n + 3]);
      last = await c.off.call('city_build_give', { ...at, p_what: res, p_qty: n + 3, p_from: 'store' });
      assert.equal(await stored(c.gid, res), 3);
    }
    assert.equal(last.given, n);
  }
  assert.deepEqual(last.left, {});
  assert.ok(new Date(last.ends_at) > new Date(), 'the builders are at work');
  await assert.rejects(c.off.call('city_build_cancel', at), /already at work/);
  assert.equal(await spot(c, 'junk'), undefined);
  await sql(`update public.city_builds set ends_at = now() - interval '1 second' where settlement_id = $1`, [c.id]);
  await sql('select public.city_builds_settle()');
  assert.ok(await spot(c, 'junk'));
  assert.equal(await site(c, 'junk'), undefined);
  await assert.rejects(c.off.call('city_build_start', at), /already has/);
});

test('a building called off: everything that was brought goes to the treasury and the storehouse, once', async () => {
  const c = await city(), at = { p_id: c.id, p_fac: 'junk' };
  await c.off.call('city_build_start', at);
  const [res, n] = Object.entries((await site(c, 'junk')).left).find(([k]) => k !== 'gold');
  await sql('insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3)', [c.mem.heroId, res, n]);
  await c.mem.call('city_build_give', { ...at, p_what: res, p_qty: 1 });
  await c.mem.call('city_build_give', { ...at, p_what: 'gold', p_qty: 250 });
  const [t0, s0] = [await treasury(c.gid), await stored(c.gid, res)];
  await assert.rejects(c.mem.call('city_build_cancel', at), /Only officers/);
  await assert.rejects(c.out.call('city_build_cancel', at), /not your guild/);
  await c.off.call('city_build_cancel', at);
  assert.deepEqual([await treasury(c.gid), await stored(c.gid, res)], [t0 + 250, s0 + 1]);
  await assert.rejects(c.off.call('city_build_cancel', at), /Nothing is being built/);
  assert.deepEqual([await treasury(c.gid), await stored(c.gid, res)], [t0 + 250, s0 + 1]);
});

test('nothing is started or paid from far away, before what it needs, or beyond the crews there are', async () => {
  const c = await city();
  await assert.rejects(c.off.call('city_build_start', { p_id: c.id, p_fac: 'smithy' }), /Build the .* first/);
  const { n: crews } = await one('select public.city_build_max() n');
  const plain = (await sql(`select id from public.city_facilities where not leader and needs is null and id <> 'junk' order by sort, id limit $1`, [crews])).map((r) => r.id);
  for (const f of plain) await c.off.call('city_build_start', { p_id: c.id, p_fac: f });
  await assert.rejects(c.off.call('city_build_start', { p_id: c.id, p_fac: 'junk' }), /at once/);
  await c.off.moveTo('hearthmoor');
  await c.mem.moveTo('hearthmoor');
  await assert.rejects(c.off.call('city_build_start', { p_id: c.id, p_fac: 'junk' }), /Go to/);
  await assert.rejects(c.mem.call('city_build_give', { p_id: c.id, p_fac: plain[0], p_what: 'gold', p_qty: 5 }), /Go to/);
  assert.equal(await gold(c.mem), 100000);
});

test('raising a building overnight needs the capstone', async () => {
  const c = await city();
  await c.off.call('city_build_start', { p_id: c.id, p_fac: 'junk' });
  for (const p of [c.mem, c.lead, c.out]) await assert.rejects(p.call('city_build_rush', { p_id: c.id, p_fac: 'junk' }), /capstone/);
  assert.ok(await site(c, 'junk'));
});

test('a trainer is hired from the treasury by an officer in the city', async () => {
  const c = await city(), at = { p_id: c.id, p_fac: 'warden' };
  await assert.rejects(c.mem.call('city_add_facility', at), /Only officers/);
  await assert.rejects(c.out.call('city_add_facility', at), /not your guild/);
  const { cost } = await one(`select cost::int cost from public.city_facilities where id = 'warden'`);
  await sql('update public.guilds set treasury = $2 where id = $1', [c.gid, cost - 1]);
  await assert.rejects(c.off.call('city_add_facility', at), /treasury needs/);
  await sql('update public.guilds set treasury = $2 where id = $1', [c.gid, cost + 1]);
  await c.off.call('city_add_facility', at);
  assert.equal(await treasury(c.gid), 1);
  assert.ok(await spot(c, 'warden'));
  await assert.rejects(c.off.call('city_add_facility', at), /already has/);
  assert.equal(await treasury(c.gid), 1);
});

test('the laws of a city: set by officers and the governor, inside their limits', async () => {
  const c = await city();
  const set = (p, policy, gov) => p.call('city_set_policy', { p_id: c.id, p_policy: policy, ...(gov ? { p_governor: gov.heroId } : {}) });
  await assert.rejects(set(c.mem, { toll: 5 }), /officers and its governor/);
  await assert.rejects(set(c.out, { toll: 5 }), /officers and its governor/);
  const p = await set(c.off, { toll: 99999, shop_tax: 0.9, auction_tax: -1, craft_tax: 0.1, governor_share: 7, open: false, treasury: 5 });
  assert.deepEqual([p.toll, p.shop_tax, p.auction_tax, p.craft_tax, p.governor_share, p.open, p.treasury], [1000, 0.25, 0, 0.1, 1, false, undefined]);
  await assert.rejects(set(c.off, {}, c.out), /must be in your guild/);
  await set(c.lead, {}, c.mem);
  assert.equal((await set(c.mem, { toll: 7 })).toll, 7, 'the governor');
  await assert.rejects(set(c.mem, {}, c.mem), /Only officers/);
});

test('improving a settlement takes its price from the treasury and raises one track by one', async () => {
  const c = await city();
  const { track } = await one(`select min(k) track from public.settlement_types t, jsonb_object_keys(t.tracks) k where t.id = 'city'`);
  const at = { p_id: c.id, p_track: track };
  await assert.rejects(c.mem.call('settlement_improve', at), /Only officers/);
  await assert.rejects(c.out.call('settlement_improve', at), /not your guild/);
  await assert.rejects(c.off.call('settlement_improve', { ...at, p_track: 'rocketry' }), /cannot be improved/);
  const look = () => one('select public.settlement_improve_cost(s, $2)::int cost, public.stl_track(s, $2) lvl from public.settlements s where id = $1', [c.id, track]);
  const was = await look();
  await sql('update public.guilds set treasury = $2 where id = $1', [c.gid, was.cost - 1]);
  await assert.rejects(c.off.call('settlement_improve', at), /treasury needs/);
  await sql('update public.guilds set treasury = $2 where id = $1', [c.gid, was.cost]);
  assert.equal(await c.off.call('settlement_improve', at), was.lvl + 1);
  assert.equal(await treasury(c.gid), 0);
  assert.equal((await look()).lvl, was.lvl + 1);
});
