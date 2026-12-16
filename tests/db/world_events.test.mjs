// v0.26.7: prices that move: world events on posts, lands and crowns; kingdom drift; the hourly tick; the news.
import { before, test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();
before(async () => {
  await sql(`delete from public.trade_events`);
  await sql(`update public.trade_nation set mult = base`);
});

const village = async () => (await sql(`select tp.zone, z.region, coalesce(g.side, 'free') side from public.trade_posts tp
    join public.zones z on z.id = tp.zone join public.regions g on g.id = z.region
    where tp.size = 'village' and z.min_level between 10 and 30 order by tp.zone limit 1`))[0];
const farmGood = async (zone) => (await sql(`select g.res from public.trade_goods($1) g where g.grp = 'farm' limit 1`, [zone]))[0]?.res;
const mult = async (zone, grp) => Number((await sql(`select public.trade_event_mult($1, $2) m`, [zone, grp]))[0].m);

test('every kind of event has somewhere it can strike', async () => {
  const kinds = await sql(`select id, scope, terrains from public.trade_event_kinds`);
  assert.ok(kinds.length >= 40, `kinds: ${kinds.length}`);
  const [{ homeless }] = await sql(`select count(*)::int homeless from public.trade_event_kinds k where k.scope <> 'nation'
      and not exists (select 1 from public.trade_posts tp join public.zones z on z.id = tp.zone join public.regions g on g.id = z.region
                       where k.terrains is null or g.terrain = any (k.terrains))`);
  assert.equal(homeless, 0);
  const [{ bad }] = await sql(`select count(*)::int bad from public.trade_event_kinds k, jsonb_each_text(k.effects) f
      where f.key not in ('farm','beast','sea','mine','timber','herbal','craft','drink','fuel','luxury') or f.value::numeric <= 0`);
  assert.equal(bad, 0);
});

test('an event on a land changes its posts\' prices for its goods only, and only while it lasts', async () => {
  const v = await village();
  const res = await farmGood(v.zone);
  const before = (await sql(`select ask from public.trade_quote($1, $2, 1)`, [v.zone, res]))[0].ask;
  const [{ id }] = await sql(`insert into public.trade_events (kind, region, power, ends_at) values ('drought', $1, 1, now() + interval '1 day') returning id`, [v.region]);
  assert.equal(await mult(v.zone, 'farm'), 1.8);
  assert.equal(await mult(v.zone, 'drink'), 1.3);
  assert.equal(await mult(v.zone, 'mine'), 1);
  const during = (await sql(`select ask from public.trade_quote($1, $2, 1)`, [v.zone, res]))[0].ask;
  assert.ok(during > before * 1.6, `${during} vs ${before}`);
  // Events stack, but never past 3x.
  await sql(`insert into public.trade_events (kind, zone, power, ends_at) values ('rats', $1, 1.2, now() + interval '1 day'), ('rats', $1, 1.2, now() + interval '1 day')`, [v.zone]);
  assert.equal(await mult(v.zone, 'farm'), 3);
  // A crown-wide event reaches it too.
  await sql(`insert into public.trade_events (kind, side, power, ends_at) values ('luxury_tax', $1, 1, now() + interval '1 day')`, [v.side]);
  assert.equal(await mult(v.zone, 'luxury'), 1.35);
  await sql(`update public.trade_events set ends_at = now() - interval '1 minute'`);
  assert.equal(await mult(v.zone, 'farm'), 1);
  const after = (await sql(`select ask from public.trade_quote($1, $2, 1)`, [v.zone, res]))[0].ask;
  assert.equal(after, before);
  await sql(`delete from public.trade_events where id >= $1`, [id]);
});

test('the hourly tick keeps the world busy but not crowded, and clears old news', async () => {
  await sql(`delete from public.trade_events`);
  await sql(`insert into public.trade_events (kind, region, ends_at, starts_at) select 'flood', id, now() - interval '5 days', now() - interval '6 days' from public.regions limit 1`);
  for (let i = 0; i < 12; i++) await sql(`select public.trade_tick()`);
  const [{ live, old, crowded }] = await sql(`select
      (select count(*)::int from public.trade_events where ends_at > now()) live,
      (select count(*)::int from public.trade_events where ends_at < now() - interval '3 days') old,
      (select count(*)::int from (select coalesce(e.region, z.region) r from public.trade_events e left join public.zones z on z.id = e.zone
          where e.ends_at > now() and e.side is null group by 1 having count(*) > 2) x) crowded`);
  assert.ok(live >= 10 && live <= 22, `live: ${live}`);
  assert.equal(old, 0);
  assert.equal(crowded, 0);
  const [{ sides }] = await sql(`select count(*)::int sides from (select side from public.trade_events where ends_at > now() and side is not null group by side having count(*) > 1) x`);
  assert.equal(sides, 0, 'one crown event per kingdom at a time');
});

test('kingdom prices drift but stay in range and drift back', async () => {
  await sql(`update public.trade_nation set mult = 1.35`);
  for (let i = 0; i < 40; i++) await sql(`select public.trade_drift()`);
  const [{ lo, hi, gap }] = await sql(`select min(mult)::float lo, max(mult)::float hi, avg(abs(mult - base))::float gap from public.trade_nation`);
  assert.ok(lo >= 0.75 && hi <= 1.35, `${lo}..${hi}`);
  assert.ok(gap < 0.12, `gap from usual level: ${gap}`);
  await sql(`update public.trade_nation set mult = base`);
});

test('the news board is public; a post shows its own events', async () => {
  const v = await village();
  await sql(`delete from public.trade_events`);
  await sql(`insert into public.trade_events (kind, region, power, ends_at) values ('plague', $1, 1.2, now() + interval '1 day')`, [v.region]);
  await sql(`insert into public.trade_events (kind, zone, power, starts_at, ends_at) values ('wedding', $1, 1, now() - interval '2 days', now() - interval '1 day')`, [v.zone]);
  const [{ news }] = await sql(`select public.trade_news() news`);
  assert.equal(news.events.length, 1);
  assert.equal(news.events[0].kind, 'plague');
  assert.equal(news.events[0].region, v.region);
  assert.equal(news.events[0].effects.herbal, 2.8);
  assert.equal(news.past[0].kind, 'wedding');
  assert.ok(news.nation.length >= 70);
  const p = await Player.create('Newsreader');
  await sql(`update public.characters set level = 30, location = $2, action = null where id = $1`, [p.heroId, v.zone]);
  const board = await p.call('trade_post');
  assert.equal(board.events.length, 1);
  const herb = board.goods.find((g) => g.grp === 'herbal');
  if (herb) assert.equal(herb.ev, 2.8);
  assert.ok(board.goods.every((g) => typeof g.nat === 'number'));
  const [{ anon }] = await sql(`select has_function_privilege('anon', 'public.trade_news()', 'execute') anon,
      has_function_privilege('anon', 'public.trade_tick()', 'execute') tick`);
  assert.equal(anon, true);
  const [{ tick }] = await sql(`select has_function_privilege('authenticated', 'public.trade_tick()', 'execute') tick`);
  assert.equal(tick, false);
  await sql(`delete from public.trade_events`);
});

test('a loud event is announced in the System channel', async () => {
  await sql(`delete from public.trade_events`);
  const saved = await sql(`select id, weight from public.trade_event_kinds`);
  await sql(`update public.trade_event_kinds set weight = case when scope = 'nation' then 1 else 0.000001 end`);
  try {
    await sql(`select public.trade_spawn(1, false)`);
    const [{ body }] = await sql(`select body from public.chat_messages where kind = 'system' order by id desc limit 1`);
    assert.match(body, /^Trade news from .+: .+\.$/);
  } finally {
    for (const k of saved) await sql(`update public.trade_event_kinds set weight = $2 where id = $1`, [k.id, k.weight]);
    await sql(`delete from public.trade_events`);
  }
});
