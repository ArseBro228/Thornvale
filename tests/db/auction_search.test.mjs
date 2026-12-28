// Migration 0350: gear at the auction house is found by the name the player reads, and two numbers that pages show are the ones that are charged.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? {})[0];
const gold = async (p) => Number((await p.hero()).gold);
async function hero(name, zone = 'crownwatch') {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = 1000000, level = 30, side = 'valdremar' where id = $1`, [p.heroId]);
  await p.moveTo(zone);
  await sql(`update public.characters set city_spot = (select id from public.city_spots where city = $2 and kind = 'auction' order by id limit 1) where id = $1`, [p.heroId, zone]);
  return p;
}

test('a piece on sale is found by its name in the language of the player, and by the English one', async () => {
  const s = await hero('Wordseller'), b = await hero('Wordseeker');
  await sql(`insert into public.languages (code, name, native) values ('ua', 'Ukrainian', 'Українська'), ('ru', 'Russian', 'Русский') on conflict (code) do nothing`);
  const names = {};
  for (const [item, uk] of [['head_t1', 'Дивовижний шолом'], ['chapel_mace', 'Каплична булава']]) {
    const id = await one(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [s.heroId, item]);
    await s.call('auction_list', { p_inventory_id: id, p_price: 100 });
    names[item] = await one(`select name from public.item_templates where id = $1`, [item]);
    await sql(`insert into public.translations (lang, section, key, text) values ('ua', 'content', $1, $2) on conflict (lang, section, key) do update set text = excluded.text`, [names[item], uk]);
  }
  await sql(`insert into public.translations (lang, section, key, text) values ('ru', 'content', $1, 'Чудной шлем') on conflict (lang, section, key) do update set text = excluded.text`, [names.head_t1]);
  const find = async (search, lang, more = {}) => (await b.call('auction_browse', { p_search: search, p_filters: { ...(lang ? { lang } : {}), ...more } })).filter((x) => x.seller === 'Wordseller').map((x) => x.entry.item.id).sort();
  assert.deepEqual(await find('дивовижний', 'ua'), ['head_t1']);
  assert.deepEqual(await find('  ШОЛОМ ', 'ua'), ['head_t1'], 'large or small letters');
  assert.deepEqual(await find('булава|шолом', 'ua'), ['chapel_mace', 'head_t1'], 'several names, as for materials');
  assert.deepEqual(await find(names.head_t1.slice(1).toUpperCase(), 'ua'), ['head_t1'], 'the English name in every language');
  assert.deepEqual([await find('дивовижний', 'ru'), await find('чудной', 'ru'), await find('дивовижний'), await find('дивовижний', 'en')], [[], ['head_t1'], [], []]);
  assert.deepEqual([await find('', 'ua'), await find('%', 'ua')], [['chapel_mace', 'head_t1'], ['chapel_mace', 'head_t1']], 'no name: everything');
  assert.deepEqual([await find('шолом', 'ua', { price_max: 99 }), await find('шолом', 'ua', { price_max: 100 })], [[], ['head_t1']], 'the other filters count too');
});

test('what a Haggler saves on the fee is what the page is told, for every kind of material', async () => {
  const p = await hero('Haggler');
  assert.deepEqual((await p.call('auction_my_resources')).haggle, {});
  for (const [node, rank] of [['mining_w2', 10], ['skinning_w2', 3]]) await sql(`insert into public.character_charter_nodes (character_id, node_id, rank) values ($1, $2, $3)`, [p.heroId, node, rank]);
  const { haggle } = await p.call('auction_my_resources'), full = await one(`select public.side_auction_fee($1, 12340)`, [p.heroId]);
  assert.deepEqual(Object.keys(haggle).sort(), ['gem', 'hide', 'ore']);
  assert.ok(haggle.hide < haggle.ore && haggle.ore < 0.6);
  const kinds = await sql(`select distinct on (kind) id, kind from public.resources where kind in ('ore', 'gem', 'hide', 'wood', 'ingot') order by kind, tier desc, id`);
  assert.equal(kinds.length, 5);
  for (const { id, kind } of kinds) {
    await sql(`select public.res_add($1::uuid, $2, 10)`, [p.heroId, id]);
    const g = await gold(p);
    await p.call('auction_list_resource', { p_res: id, p_qty: 10, p_unit_price: 1234, p_scope: 'kingdom' });
    assert.equal(g - (await gold(p)), Math.ceil(Number((full * (1 - (haggle[kind] ?? 0))).toFixed(6))), kind);
  }
});

test('what a soldier costs is what the page is told', async () => {
  const p = await hero('Hirer'), other = await hero('Notinit');
  const gid = await one(`insert into public.guilds (name, tag, side, treasury, glory) values ('Hire Hall', 'HIRE', 'valdremar', 100000, 200) returning id`);
  await sql(`insert into public.guild_members (guild_id, character_id, rank) values ($1, $2, 'leader')`, [gid, p.heroId]);
  const id = await one(`insert into public.settlements (region, guild_id, type, name, x, y) select r.id, $1, 'village', 'Hireham', r.x + 0.3, r.y from public.regions r where r.id = 'sedgemoor' returning id`, [gid]);
  const treasury = async () => Number(await one(`select treasury from public.guilds where id = $1`, [gid]));
  const upkeep = Number(await one(`select public.soldier_upkeep()`));
  for (const [soldiers, price] of [[2, upkeep], [6, upkeep * 0.9]]) {
    const { hire, upkeep: day } = await p.call('settlement_state'), t = await treasury(), had = await one(`select soldiers from public.settlements where id = $1`, [id]);
    assert.deepEqual([hire, day], [price, upkeep], 'only the first day is cheaper');
    await p.call('settlement_garrison', { p_id: id, p_soldiers: soldiers });
    assert.equal(t - (await treasury()), Math.ceil(Number(((soldiers - had) * hire).toFixed(6))));
    await sql(`insert into public.guild_upgrades (guild_id, upgrade) values ($1, 'quartermaster') on conflict do nothing`, [gid]);
  }
  assert.equal((await other.call('settlement_state')).hire, upkeep, 'without a guild it is the plain price');
});
