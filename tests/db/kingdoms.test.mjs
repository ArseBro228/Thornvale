// v0.20.0: kingdoms and the neutral state: sides, side perks, kingdom guilds and independence.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db } from './helpers.mjs';

useDb();

// v0.20.7: choosing a side on the isle sails the hero to its capital; these tests stay in Hearthmoor.
async function stayAfterSide(p, fn) {
  const [h] = await sql('select location, city_spot from public.characters where id = $1', [p.heroId]);
  // v0.21.5: on the isle a banner is chosen at the harbour.
  if (h.location === 'hearthmoor') await sql(`update public.characters set city_spot = 'hm_harbour' where id = $1`, [p.heroId]);
  const r = await fn();
  await sql('update public.characters set location = $2, city_spot = $3 where id = $1', [p.heroId, h.location, h.city_spot]);
  return r;
}

const stats = async (p) => (await sql('select * from public.char_stats($1)', [p.heroId]))[0];
async function hero(name, gold = 100000, level = 20) {
  const p = await Player.create(name);
  await sql(`update public.characters set gold = $2, level = $3 where id = $1`, [p.heroId, gold, level]);
  await p.moveTo('hearthmoor');
  return p;
}
async function atSpot(p, kind, npc) {
  const [s] = await sql(`select id from public.city_spots where city = 'hearthmoor' and kind = $1 and ($2::text is null or npc = $2) limit 1`, [kind, npc]);
  await sql(`update public.characters set city_spot = $2, action = null where id = $1`, [p.heroId, s.id]);
}

test('seven sides, chosen once', async () => {
  const sides = await sql('select id, kind from public.sides order by sort');
  assert.equal(sides.length, 7);
  assert.equal(sides.filter((s) => s.kind === 'neutral').length, 1);
  const a = await hero('Oathkeep');
  const hp0 = (await stats(a)).max_hp;
  await stayAfterSide(a, () => a.call('choose_side', { p_side: 'valdremar' }));
  assert.equal((await a.hero()).side, 'valdremar');
  assert.ok((await stats(a)).max_hp > hp0, 'Valdremar adds max HP');
  await assert.rejects(a.call('choose_side', { p_side: 'kaldmark' }), /already chose/);
  await assert.rejects((await hero('Nowhere')).call('choose_side', { p_side: 'atlantis' }), /no such side/);
});

test('changing sides costs 500 gold a level, needs a city and waits 7 days', async () => {
  const a = await hero('Turncoat', 100000, 20);
  await stayAfterSide(a, () => a.call('choose_side', { p_side: 'kaldmark' }));
  await assert.rejects(a.call('change_side', { p_side: 'sunreach' }), /again in 7 days/);
  await sql(`update public.characters set side_since = now() - interval '8 days' where id = $1`, [a.heroId]);
  const zone = (await sql(`select id from public.zones where not city order by sort limit 1`))[0].id;
  await a.moveTo(zone);
  await assert.rejects(a.call('change_side', { p_side: 'sunreach' }), /only in a city/);
  await a.moveTo('hearthmoor');
  await a.call('change_side', { p_side: 'sunreach' });
  const h = await a.hero();
  assert.equal(h.side, 'sunreach');
  assert.equal(h.gold, 100000 - 500 * 20);
});

test('side perks reach shops, the auction fee, postage and the Smith', async () => {
  const k = await hero('Jarlsson');
  const s = await hero('Goldhand');
  await stayAfterSide(k, () => k.call('choose_side', { p_side: 'kaldmark' }));
  await stayAfterSide(s, () => s.call('choose_side', { p_side: 'sunreach' }));
  const [st] = await sql(`select item_id, npc, price from public.shop_stock where price >= 100 order by price limit 1`);
  for (const p of [k, s]) {
    await atSpot(p, 'shop', st.npc);
    const g0 = (await p.hero()).gold;
    await p.call('buy_item', { p_item: st.item_id, p_count: 1 });
    const paid = g0 - (await p.hero()).gold;
    assert.equal(paid, st.price + Math.round(st.price * (p === k ? 0.1 : -0.1)), `${p === k ? 'Kaldmark' : 'Sunreach'} price`);
  }
  const fee = async (p) => (await sql('select public.side_auction_fee($1, 10000) f', [p.heroId]))[0].f;
  assert.equal(await fee(k), 400);
  assert.equal(await fee(s), 100);
  await s.call('mail_send', { p_to: 'Jarlsson', p_subject: 'hi', p_body: '' });
  assert.equal((await s.call('mail_state')).free_postage, true);
});

test('Duskmere, Covenant and Varnholt numbers', async () => {
  const d = await hero('Drownling');
  const before = await stats(d);
  await stayAfterSide(d, () => d.call('choose_side', { p_side: 'duskmere' }));
  const after = await stats(d);
  assert.ok(Number(after.heal_pow) < Number(before.heal_pow));
  const fx = async (p, k) => Number((await sql('select public.side_fx($1, $2) v', [p.heroId, k]))[0].v);
  assert.equal(await fx(d, 'no_death_gold'), 1);
  const v = await hero('Anvilborn');
  await stayAfterSide(v, () => v.call('choose_side', { p_side: 'varnholt' }));
  assert.equal(await fx(v, 'road_pct'), 0.1);
  const [{ base }] = await sql(`select public.craft_secs('weapon', 3, 0, 0) base`);
  const [{ fast }] = await sql(`select public.craft_secs('weapon', 3, 0, 0.15) fast`);
  assert.ok(Number(fast) < Number(base));
});

test('kingdom guilds take their own side; independence and swearing back', async () => {
  const lead = await hero('Banneret');
  const mate = await hero('Squireling');
  const stranger = await hero('Outlander');
  await stayAfterSide(lead, () => lead.call('choose_side', { p_side: 'valdremar' }));
  await stayAfterSide(mate, () => mate.call('choose_side', { p_side: 'valdremar' }));
  await stayAfterSide(stranger, () => stranger.call('choose_side', { p_side: 'kaldmark' }));
  await atSpot(lead, 'guild', 'guildmaster');
  const gid = await lead.call('guild_found', { p_name: 'Iron Oath', p_tag: 'IRON', p_motto: '' });
  const [g] = await sql('select side, independent from public.guilds where id = $1', [gid]);
  assert.equal(g.side, 'valdremar');
  assert.equal(g.independent, false);
  await assert.rejects(lead.call('guild_invite', { p_char: stranger.heroId }), /another side/);
  await lead.call('guild_invite', { p_char: mate.heroId });
  await sql('savepoint j');
  await assert.rejects(sql('select public.guild_join_now($1, $2)', [stranger.heroId, gid]), /only takes heroes of Valdremar/);
  await db.query('rollback to savepoint j');

  const g0 = (await lead.hero()).gold;
  await lead.call('guild_declare_independence');
  assert.equal((await lead.hero()).gold, g0 - 5000);
  assert.equal((await sql('select independent from public.guilds where id = $1', [gid]))[0].independent, true);
  await sql('select public.guild_join_now($1, $2)', [stranger.heroId, gid]);
  await assert.rejects(lead.call('guild_join_kingdom'), /7 days/);
  await sql(`update public.guilds set side_changed_at = now() - interval '8 days' where id = $1`, [gid]);
  await assert.rejects(lead.call('guild_join_kingdom'), /1 members don't belong to Valdremar/);
  await sql('delete from public.guild_members where character_id = $1', [stranger.heroId]);
  await lead.call('guild_join_kingdom');
  assert.equal((await sql('select independent from public.guilds where id = $1', [gid]))[0].independent, false);
});

test('an Ashcross guild is independent from the start; old guilds take their leader\'s side', async () => {
  const a = await hero('Ashwalker');
  await stayAfterSide(a, () => a.call('choose_side', { p_side: 'ashcross' }));
  await atSpot(a, 'guild', 'guildmaster');
  const gid = await a.call('guild_found', { p_name: 'Free Blades', p_tag: 'FREE', p_motto: '' });
  assert.equal((await sql('select independent from public.guilds where id = $1', [gid]))[0].independent, true);

  const old = await hero('Oldguard');
  const [{ id: og }] = await sql(`insert into public.guilds (name, tag, free_independence_until) values ('Old Guard', 'OLD', now() + interval '7 days') returning id`);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader')`, [old.heroId, og]);
  await stayAfterSide(old, () => old.call('choose_side', { p_side: 'duskmere' }));
  assert.equal((await sql('select side from public.guilds where id = $1', [og]))[0].side, 'duskmere');
  const g0 = (await old.hero()).gold;
  await old.call('guild_declare_independence');
  assert.equal((await old.hero()).gold, g0, 'free for old guilds');
});
