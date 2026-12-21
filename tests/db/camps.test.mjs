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
