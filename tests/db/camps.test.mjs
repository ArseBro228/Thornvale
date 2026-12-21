// v0.32.2: pitched camps (step 4 of the cooking and camps plan).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, clime } from './helpers.mjs';

useDb();

const wildZone = async (gloom = 3) => (await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
   where not z.city and z.dungeon is null and z.trade is null and z.settlement is null and coalesce(z.site, '') <> 'safe'
     and public.zone_wild(z.id) and r.gloom >= $1 order by r.gloom, z.id limit 1`, [gloom]))[0].id;
const logs = (p, n, id = 'wood_1') => sql(`select public.res_add($1::uuid, $2, $3)`, [p.heroId, id, n]);
const qty = async (p, id) => Number((await sql(`select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = $2), 0) q`, [p.heroId, id]))[0].q);

test('making camp takes 10 logs, cheapest first, and only in the wild', async () => {
  const p = await Player.create('Camper');
  await assert.rejects(p.call('camp_make'), (e) => e instanceof GameError && /wild/.test(e.message));
  await p.moveTo(await wildZone(1));
  await assert.rejects(p.call('camp_make'), (e) => e instanceof GameError && /firewood/.test(e.message));
  await logs(p, 6, 'wood_1');
  await logs(p, 8, 'wood_3');
  const k = await p.call('camp_make');
  assert.equal(k.lit, true);
  assert.equal(k.here, true);
  assert.equal(await qty(p, 'wood_1'), 0);
  assert.equal(await qty(p, 'wood_3'), 4);
  const secs = (new Date(k.lit_until).getTime() - Date.now()) / 1000;
  assert.ok(Math.abs(secs - 7200) < 60, String(secs));
  await assert.rejects(p.call('camp_make'), (e) => e instanceof GameError && /already here/.test(e.message));
});

test('feeding a camp adds 12 minutes a log, up to 12 hours; striking it takes it down', async () => {
  const p = await Player.create('Feeder');
  await p.moveTo(await wildZone(1));
  await logs(p, 100);
  await p.call('camp_make');
  const k = await p.call('camp_feed', { p_logs: 5 });
  const secs = (new Date(k.lit_until).getTime() - Date.now()) / 1000;
  assert.ok(Math.abs(secs - 7200 - 3600) < 60, String(secs));
  await p.call('camp_feed', { p_logs: 100 });
  assert.equal(await qty(p, 'wood_1'), 100 - 60);  // 10 + 5 + 45 = 12 hours
  await assert.rejects(p.call('camp_feed', { p_logs: 1 }), (e) => e instanceof GameError && /stacked/.test(e.message));
  await p.call('camp_strike');
  await assert.rejects(p.call('camp_feed', { p_logs: 1 }), (e) => e instanceof GameError && /no camp/.test(e.message));
});

test('a new camp elsewhere replaces the old one; feeding needs you at the camp', async () => {
  const p = await Player.create('Wanderer');
  const [{ a, b }] = await sql(`select min(z.id) a, max(z.id) b from public.zones z where public.zone_wild(z.id) and z.region = (select region from public.zones where id = $1)`, [await wildZone(1)]);
  assert.notEqual(a, b);
  await logs(p, 30);
  await p.moveTo(a);
  await p.call('camp_make');
  await p.moveTo(b);
  await assert.rejects(p.call('camp_feed', { p_logs: 1 }), (e) => e instanceof GameError && /back to your camp/.test(e.message));
  const k = await p.call('camp_make');
  assert.equal(k.zone, b);
  assert.equal(Number((await sql('select count(*) n from public.camps where owner_id = $1', [p.heroId]))[0].n), 1);
});

test('at a burning camp the night takes less and you heal; the dead fire stops helping', async () => {
  await clime({ on: true, night: true });
  const zone = await wildZone(3);
  const mk = async (name) => {
    const p = await Player.create(name);
    await p.moveTo(zone);
    await sql(`update public.characters set level = 30 where id = $1`, [p.heroId]);
    await logs(p, 10);
    return p;
  };
  const a = await mk('Coldone'), b = await mk('Campone');
  await b.call('camp_make');
  const [{ m }] = await sql('select max_hp m from public.char_stats($1)', [a.heroId]);
  const half = Math.floor(m / 2);
  await sql(`update public.characters set hp = $2, hp_updated_at = now() - interval '10 minutes' where id = any($1)`, [[a.heroId, b.heroId], half]);
  const [{ ha }] = await sql('select public.hp_at($1, now()) ha', [a.heroId]);
  const [{ hb }] = await sql('select public.hp_at($1, now()) hb', [b.heroId]);
  assert.ok(ha < half, `no camp: ${half} -> ${ha}`);
  assert.ok(hb > half, `camp: ${half} -> ${hb}`);
  // the fire went out five minutes into those ten minutes: less than a whole ten minutes by the fire
  await sql(`update public.camps set lit_until = now() - interval '5 minutes' where owner_id = $1`, [b.heroId]);
  const [{ hc }] = await sql('select public.hp_at($1, now()) hc', [b.heroId]);
  assert.ok(hc < hb, `${hb} vs ${hc}`);
});

test('the client sees the camp and the pitched fire in the sky state', async () => {
  await clime({ on: true, night: true });
  const p = await Player.create('Skywatch');
  await p.moveTo(await wildZone(3));
  await sql(`update public.characters set level = 30 where id = $1`, [p.heroId]);
  await logs(p, 10);
  await p.call('camp_make');
  const [{ s }] = await sql('select public.clime_state($1) s', [p.heroId]);
  assert.equal(s.pitched, true);
  assert.equal(s.my_camp.here, true);
  assert.ok(Number(s.regen) >= 0.75, String(s.regen));
});

test('the Grocer sells Birch Logs as firewood', async () => {
  const p = await Player.create('Buyer');
  await sql(`update public.characters set gold = 1000, location = 'hearthmoor', city_spot = 'hearthmoor_grocer' where id = $1`, [p.heroId]);
  const g = await p.call('grocer_goods');
  assert.ok(g.goods.some((x) => x.id === 'wood_1' && x.family === 'firewood'));
  assert.equal(await p.call('buy_food', { p_res: 'wood_1', p_qty: 10 }), 10);
  assert.equal(await qty(p, 'wood_1'), 10);
});

// v0.32.3: shared fires and feasts.
const STEW = { ing_barley: 2, ing_turnips: 1, ing_well_water: 1, ing_rock_salt: 1 };
const give = (p, items, n = 1) => Promise.all(Object.entries(items).map(([k, q]) => sql('select public.res_add($1::uuid, $2::text, $3::int)', [p.heroId, k, q * n])));
const friends = (a, b) => sql('insert into public.friends (owner, friend) values ($1, $2), ($2, $1) on conflict do nothing', [a.heroId, b.heroId]);

test('friends sit at a camp and get its night rules; strangers only when it is open to all', async () => {
  await clime({ on: true, night: true });
  const zone = await wildZone(3);
  const mk = async (name) => {
    const p = await Player.create(name);
    await p.moveTo(zone);
    await sql(`update public.characters set level = 30 where id = $1`, [p.heroId]);
    return p;
  };
  const host = await mk('Hostone'), pal = await mk('Palone'), odd = await mk('Oddone');
  await logs(host, 10);
  const k = await host.call('camp_make');
  await friends(host, pal);
  const here = await pal.call('camps_here');
  assert.equal(here.length, 1);
  assert.equal(here[0].may_sit, true);
  await pal.call('camp_sit', { p_camp: k.id });
  await assert.rejects(odd.call('camp_sit', { p_camp: k.id }), (e) => e instanceof GameError && /to themselves/.test(e.message));
  const [{ s }] = await sql('select public.clime_state($1) s', [pal.heroId]);
  assert.equal(s.pitched, true);
  assert.equal(s.sit_camp.owner, 'Hostone');
  assert.equal((await host.call('camp_open', { p_open: 'all' })).guests, 1);
  await odd.call('camp_sit', { p_camp: k.id });
  // closing the fire sends the guests away
  await host.call('camp_open', { p_open: 'me' });
  assert.equal(Number((await sql('select count(*) n from public.characters where camp_sit = $1', [k.id]))[0].n), 0);
});

test('a guest who walks off gets up; the host learns Cooking from guest hours', async () => {
  const zone = await wildZone(1);
  const host = await Player.create('Hosttwo'), pal = await Player.create('Paltwo');
  for (const p of [host, pal]) await p.moveTo(zone);
  await logs(host, 10);
  const k = await host.call('camp_make');
  await friends(host, pal);
  await pal.call('camp_sit', { p_camp: k.id });
  const xp0 = Number((await sql(`select coalesce((select xp from public.character_proficiencies where character_id = $1 and prof_id = 'cooking'), 0) x`, [host.heroId]))[0].x);
  await sql(`update public.characters set camp_sit_at = now() - interval '1 hour' where id = $1`, [pal.heroId]);
  await sql(`update public.camps set made_at = now() - interval '2 hours' where id = $1`, [k.id]);
  await pal.moveTo(await wildZone(2));
  const [h] = await sql('select camp_sit from public.characters where id = $1', [pal.heroId]);
  assert.equal(h.camp_sit, null);
  const xp1 = Number((await sql(`select coalesce((select xp from public.character_proficiencies where character_id = $1 and prof_id = 'cooking'), 0) x`, [host.heroId]))[0].x);
  assert.ok(xp1 > xp0, `${xp0} -> ${xp1}`);
});

test('a feast at the fire feeds every guest without their Larder; it needs company', async () => {
  const zone = await wildZone(1);
  const host = await Player.create('Feaster'), pal = await Player.create('Diner');
  for (const p of [host, pal]) await p.moveTo(zone);
  await logs(host, 10);
  const k = await host.call('camp_make');
  await give(host, STEW, 3);
  await assert.rejects(host.call('cook_feast', { p_items: STEW, p_method: 'stew' }), (e) => e instanceof GameError && /share it/.test(e.message));
  await friends(host, pal);
  await pal.call('camp_sit', { p_camp: k.id });
  const r = await host.call('cook_feast', { p_items: STEW, p_method: 'stew' });
  assert.equal(r.served, 2);
  const [{ n }] = await sql(`select count(*)::int n from public.character_meals where character_id = any($1) and until > now()`, [[host.heroId, pal.heroId]]);
  assert.equal(n, 2);
  const [{ q }] = await sql(`select coalesce(sum(qty), 0)::int q from public.character_dishes where character_id = $1`, [pal.heroId]);
  assert.equal(q, 0);
  const [{ left: rest }] = await sql(`select coalesce((select qty from public.character_resources where character_id = $1 and resource_id = 'ing_barley'), 0)::int "left"`, [host.heroId]);
  assert.equal(rest, 0);
});
