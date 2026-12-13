// v0.20.2: auction scopes. Sellers choose guild, kingdom or everyone; the listing fee scales with the reach.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

// v0.20.7: choosing a side on the isle sails the hero to its capital; these tests stay in Hearthmoor.
async function stayAfterSide(p, fn) {
  const [h] = await sql('select location, city_spot from public.characters where id = $1', [p.heroId]);
  // v0.21.2: on the isle a banner is chosen at the harbour.
  if (h.location === 'hearthmoor') await sql(`update public.characters set city_spot = 'hm_harbour' where id = $1`, [p.heroId]);
  const r = await fn();
  await sql('update public.characters set location = $2, city_spot = $3 where id = $1', [p.heroId, h.location, h.city_spot]);
  return r;
}

async function hero(name, side) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = 1000000, level = 20 where id = $1`, [p.heroId]);
  await p.moveTo('hearthmoor');
  if (side) await stayAfterSide(p, () => p.call('choose_side', { p_side: side }));
  const [s] = await sql(`select id from public.city_spots where city = 'hearthmoor' and kind = 'auction' limit 1`);
  await sql(`update public.characters set city_spot = $2, action = null where id = $1`, [p.heroId, s.id]);
  return p;
}
async function item(p) {
  const [{ id }] = await sql(`insert into public.inventory (character_id, item_id) values ($1, 'pale_cleaver') returning id`, [p.heroId]);
  return id;
}
const gold = async (p) => Number((await p.hero()).gold);
const browse = async (p, filters = {}) => (await p.call('auction_browse', { p_filters: filters })) ?? [];

test('the fee is half for a guild, normal for a kingdom, one and a half for everyone', async () => {
  const a = await hero('Feeling', 'valdremar');
  const [{ base }] = await sql('select public.side_auction_fee($1, 10000) base', [a.heroId]);
  const paid = {};
  for (const scope of ['kingdom', 'global']) {
    const g0 = await gold(a);
    await a.call('auction_list', { p_inventory_id: await item(a), p_price: 10000, p_scope: scope });
    paid[scope] = g0 - (await gold(a));
  }
  assert.equal(paid.kingdom, base);
  assert.equal(paid.global, Math.ceil(base * 1.5));
  await assert.rejects(a.call('auction_list', { p_inventory_id: await item(a), p_price: 10000, p_scope: 'guild' }), /Join a guild/);
  await assert.rejects(a.call('auction_list', { p_inventory_id: await item(a), p_price: 10000, p_scope: 'moon' }), /guild, kingdom or everyone/);
  const lone = await hero('Sideless');
  await assert.rejects(lone.call('auction_list', { p_inventory_id: await item(lone), p_price: 10000, p_scope: 'kingdom' }), /Choose your side/);
});

test('guild and kingdom listings are seen and bought only by their own', async () => {
  const s = await hero('Merchanta', 'sunreach');
  const kin = await hero('Kinsman', 'sunreach');
  const far = await hero('Farlander', 'kaldmark');
  const [{ id: gid }] = await sql(`insert into public.guilds (name, tag, side) values ('Gilded Hand', 'GILD', 'sunreach') returning id`);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader')`, [s.heroId, gid]);

  const g0 = await gold(s);
  const gl = await s.call('auction_list', { p_inventory_id: await item(s), p_price: 10000, p_scope: 'guild' });
  const [{ base }] = await sql('select public.side_auction_fee($1, 10000) base', [s.heroId]);
  assert.equal(g0 - (await gold(s)), Math.max(1, Math.ceil(base * 0.5)));
  const kl = await s.call('auction_list', { p_inventory_id: await item(s), p_price: 10000, p_scope: 'kingdom' });
  const wl = await s.call('auction_list', { p_inventory_id: await item(s), p_price: 10000 });

  const ids = async (p, f) => (await browse(p, f)).map((e) => Number(e.id)).sort();
  assert.deepEqual(await ids(s), [gl, kl, wl].map(Number).sort(), 'the seller sees all three');
  assert.deepEqual(await ids(kin), [kl, wl].map(Number).sort());
  assert.deepEqual(await ids(far), [Number(wl)]);
  assert.deepEqual(await ids(kin, { scope: 'kingdom' }), [Number(kl)]);
  assert.equal((await browse(s)).find((e) => Number(e.id) === Number(gl)).scope, 'guild');

  await assert.rejects(far.call('auction_buy', { p_listing: kl }), /no longer for sale/);
  await assert.rejects(kin.call('auction_buy', { p_listing: gl }), /no longer for sale/);
  await kin.call('auction_buy', { p_listing: kl });
  await far.call('auction_buy', { p_listing: wl });
});

test('materials can be listed for a kingdom too', async () => {
  const s = await hero('Orewright', 'varnholt');
  const kin = await hero('Deepkin', 'varnholt');
  const far = await hero('Sylvane', 'sylvarran');
  await sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, 'ore_1', 20)`, [s.heroId]);
  const lid = await s.call('auction_list_resource', { p_res: 'ore_1', p_qty: 10, p_unit_price: 50, p_scope: 'kingdom' });
  const seen = async (p) => ((await p.call('auction_browse_resources', {})) ?? []).some((e) => Number(e.id) === Number(lid));
  assert.equal(await seen(kin), true);
  assert.equal(await seen(far), false);
  await assert.rejects(far.call('auction_buy_resource', { p_listing: lid, p_qty: 1 }), /no longer for sale/);
  await kin.call('auction_buy_resource', { p_listing: lid, p_qty: 2 });
});
