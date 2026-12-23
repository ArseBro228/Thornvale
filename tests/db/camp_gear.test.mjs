// v0.32.6: camp gear (step 5 of the cooking and camps plan).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, clime } from './helpers.mjs';

useDb();

const wildZone = async (gloom = 3) => (await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
   where not z.city and z.dungeon is null and z.trade is null and z.settlement is null and coalesce(z.site, '') <> 'safe'
     and public.zone_wild(z.id) and r.gloom >= $1 order by r.gloom, z.id limit 1`, [gloom]))[0].id;
const give = async (p, item) => (await sql('select public.roll_item($1, $2) id', [p.heroId, item]))[0].id;
const camper = async (name, zone) => {
  const p = await Player.create(name);
  await sql(`update public.characters set level = 30 where id = $1`, [p.heroId]);
  await sql(`select public.res_add($1::uuid, 'wood_1', 40)`, [p.heroId]);
  if (zone) await p.moveTo(zone);
  return p;
};

test('every kind of camp gear can be crafted, tiers 1-18, and the Toolmaker sells tier 1', async () => {
  const [r] = await sql(`select count(*)::int n, count(distinct prof)::int profs, count(*) filter (where station = 'general')::int gen
                           from public.recipes where id like 'r\\_camp\\_%'`);
  assert.deepEqual(r, { n: 108, profs: 4, gen: 108 });
  const shop = await sql(`select item_id from public.shop_stock where npc = 'toolmaker' and item_id like 'camp\\_%' order by item_id`);
  assert.equal(shop.length, 6);
  assert.match((await sql(`select pg_get_functiondef('public.dungeon_floor_cleared(uuid, text)'::regprocedure) s`))[0].s, /hearth_find/);

  // buy one, craft one
  const p = await camper('Outfitter');
  const [s] = await sql(`select id, city from public.city_spots where npc = 'toolmaker' and city = 'hearthmoor' limit 1`);
  await sql(`update public.characters set location = $2, gold = 1000000 where id = $1`, [p.heroId, s.city]);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, s.id]);
  await p.call('buy_item', { p_item: 'camp_bedroll_1', p_count: 1 });
  const [ws] = await sql(`select id from public.city_spots where station = 'general' and city = 'hearthmoor' limit 1`);
  await sql(`update public.characters set city_spot = $2 where id = $1`, [p.heroId, ws.id]);
  await sql(`select public.res_add($1::uuid, 'ingot_1', 10)`, [p.heroId]);
  await p.call('craft', { p_recipe: 'r_camp_cauldron_1', p_times: 1 });
  await sql(`update public.characters set action_started_at = now() - interval '1 hour', action_ends_at = now() - interval '1 second' where id = $1`, [p.heroId]);
  await sql(`select public.craft_finish($1)`, [p.heroId]);
  const kit = await sql(`select t.camp_kind, i.bonus from public.inventory i join public.item_templates t on t.id = i.item_id
                          where i.character_id = $1 and t.slot = 'camp' order by 1`, [p.heroId]);
  assert.deepEqual(kit.map((k) => k.camp_kind), ['bedroll', 'cauldron']);
  for (const k of kit) assert.deepEqual(k.bonus ?? {}, {}, 'camp gear rolls plain');
});

test('packing gear: one of each kind, out of the bag, onto the camp', async () => {
  const p = await camper('Packer', await wildZone(1));
  const a = await give(p, 'camp_bedroll_1'), b = await give(p, 'camp_bedroll_5'), t = await give(p, 'camp_tent_2');
  const [{ used: u0 }] = await sql('select public.bag_used($1) used', [p.heroId]);
  await p.call('camp_pack', { p_inventory_id: a });
  await p.call('equip_item', { p_inventory_id: b });   // the bag's Equip packs it too, swapping the bedroll
  const kit = await p.call('camp_pack', { p_inventory_id: t });
  assert.deepEqual(kit.filter((k) => k.packed).map((k) => [k.kind, k.tier]), [['bedroll', 5], ['tent', 2]]);
  const [{ used: u1 }] = await sql('select public.bag_used($1) used', [p.heroId]);
  assert.equal(u1, u0 - 2, 'packed gear takes no bag space');
  const camp = await p.call('camp_make');
  assert.deepEqual(camp.gear, { bedroll: 5, tent: 2 });
  await p.call('camp_unpack', { p_inventory_id: t });
  const [{ gear }] = await sql('select gear from public.camps where owner_id = $1', [p.heroId]);
  assert.deepEqual(gear, { bedroll: 5 }, 'the camp follows the kit');
  await assert.rejects(p.call('camp_pack', { p_inventory_id: (await sql(`select id from public.inventory where character_id = $1 and equip_slot is null and item_id not like 'camp%' limit 1`, [p.heroId]))[0]?.id ?? 0 }),
    (e) => e instanceof GameError);
});

test('bedroll heals faster, tent and Hearth-Stone hold the night back, for guests too', async () => {
  await clime({ on: true, night: true });
  const zone = await wildZone(3);
  const parts = async (gear) => (await sql(`select regen, tick from public.camp_parts(3, true, 1.5, $1::jsonb)`, [JSON.stringify(gear)]))[0];
  const none = await parts({});
  const bed = await parts({ bedroll: 10 });
  const [{ x }] = await sql(`select public.ct('camp_bed_base') + public.ct('camp_bed_tier') * (public.tier_pow(10) - 1) x`);
  const tent = await parts({ tent: 10 });
  const hearth = await parts({ hearth: 1 });
  assert.ok(Math.abs(Number(bed.regen) - Number(none.regen) * Number(x)) < 0.001, `${none.regen} -> ${bed.regen}`);
  assert.ok(Number(tent.tick) < Number(none.tick) * 0.7, `${none.tick} -> ${tent.tick}`);
  assert.equal(Number(hearth.tick), 0);

  const host = await camper('Hearthhost', zone), guest = await camper('Hearthguest', zone);
  await sql(`insert into public.friends (owner, friend) values ($1, $2)`, [host.heroId, guest.heroId]);
  await host.call('camp_pack', { p_inventory_id: await give(host, 'camp_hearth_1') });
  await host.call('camp_make');
  await guest.call('camp_sit', { p_camp: (await sql('select id from public.camps where owner_id = $1', [host.heroId]))[0].id });
  const [{ m }] = await sql('select max_hp m from public.char_stats($1)', [guest.heroId]);
  await sql(`update public.characters set hp = $2, hp_updated_at = now() - interval '10 minutes' where id = $1`, [guest.heroId, Math.floor(m / 2)]);
  const [{ h }] = await sql('select public.hp_at($1, now()) h', [guest.heroId]);
  assert.ok(h > Math.floor(m / 2), 'the guest heals at the host\'s fire');
  const [{ st }] = await sql('select public.clime_state($1) st', [guest.heroId]);
  assert.deepEqual(st.camp_gear, { hearth: 1 });
  await clime({ on: false });
});

test('ward stakes: the dark comes less often', async () => {
  const [{ a, b }] = await sql(`select 1 / greatest(0.25, 1 - public.ct('camp_ward_tier') * 4) a, 1 / greatest(0.25, 1 - public.ct('camp_ward_tier') * 10) b`);
  assert.ok(Number(a) > 1.4 && Number(b) === 4, `${a} ${b}`);
  const src = (await sql(`select pg_get_functiondef('public.night_watch(uuid)'::regprocedure) s`))[0].s;
  assert.match(src, /'wards'/);
});

test('a cauldron at camp cooks stews like a Kitchen; a spit leaves them at the plain fire bonus', async () => {
  const p = await camper('Stewer', await wildZone(1));
  await p.call('camp_make');
  const q = async (m) => Number((await sql(`select public.camp_station_q($1, $2, false) q`, [p.heroId, m]))[0].q);
  assert.ok(Math.abs(await q('stew') - 0.15 * 0.25) < 1e-9, 'v0.33.9: any burning camp is a cooking fire');
  await p.call('camp_pack', { p_inventory_id: await give(p, 'camp_spit_10') });
  assert.ok(Math.abs(await q('stew') - 0.15 * 0.25) < 1e-9);
  assert.ok(Math.abs(await q('roast') - 0.15) < 1e-9);
  await p.call('camp_pack', { p_inventory_id: await give(p, 'camp_cauldron_1') });
  assert.ok(Math.abs(await q('stew') - 0.15 * 0.55) < 1e-9);
  assert.equal(Number((await sql(`select public.camp_station_q($1, 'stew', true) q`, [p.heroId]))[0].q), 0, 'not on top of a Kitchen');
  await sql(`update public.camps set lit_until = now() - interval '1 minute' where owner_id = $1`, [p.heroId]);
  assert.equal(await q('stew'), 0, 'only at a burning fire');
});
