// v0.20.9: the last side perks: Ashcross in the neutral lands and on the war board, Valdremar's own roads,
// Sunreach's weaker crown walls. The side cards carry no "starts later" notes any more.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

async function hero(name, side, zone, level = 20) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, side = $3, gold = 1000 where id = $1`, [p.heroId, level, side]);
  await p.moveTo(zone);
  return p;
}

test('every side perk is live: no card says it starts later', async () => {
  const rows = await sql(`select id from public.sides where coalesce(later, '') <> ''`);
  assert.deepEqual(rows, []);
});

test('Ashcross heroes get +10% XP and gold in the neutral lands only', async () => {
  const [neutral] = await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
     where r.side = 'ashcross' and not z.city and z.settlement is null order by z.id limit 1`);
  const [kingdom] = await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
     where r.side = 'kaldmark' and not z.city and z.settlement is null order by z.id limit 1`);
  const a = await hero('Freeblade', 'ashcross', neutral.id);
  const k = await hero('Kaldman', 'kaldmark', neutral.id);
  const bonus = async (p, key) => Number((await sql(`select public.neutral_bonus($1, $2) v`, [p.heroId, key]))[0].v);
  assert.equal(await bonus(a, 'neutral_xp_pct'), 0.1);
  assert.equal(await bonus(a, 'neutral_gold_pct'), 0.1);
  assert.equal(await bonus(k, 'neutral_gold_pct'), 0);
  await a.moveTo(kingdom.id);
  assert.equal(await bonus(a, 'neutral_xp_pct'), 0);
  const src = (await sql(`select pg_get_functiondef('public.battle_conclude(public.battles)'::regprocedure) s`))[0].s;
  assert.match(src, /neutral_bonus\(c\.id, 'neutral_xp_pct'\)/);
  assert.match(src, /neutral_bonus\(c\.id, 'neutral_gold_pct'\)/);
});

test('Ashcross takes contracts on any front from its own board; its kills never move a meter', async () => {
  const [land] = await sql(`select z.id from public.war_front_lands l join public.regions r on r.id = l.region
      join public.zones z on z.region = r.id where l.front = 'crown_war' and not z.city order by z.id limit 1`);
  const [cap] = await sql(`select z.id from public.sides s join public.zones z on z.name = s.capital and z.city where s.id = 'ashcross'`);
  const p = await hero('Sellsword', 'ashcross', cap.id);
  const board = await p.call('war_board');
  assert.ok(board.fronts.every((f) => f.can_take && !f.mine));
  await p.call('war_take', { p_front: 'crown_war' });
  const before = Number((await sql(`select pending from public.war_fronts where id = 'crown_war'`))[0].pending);
  await p.moveTo(land.id);
  for (let i = 0; i < 25; i++) await sql(`select public.war_kill($1, $2)`, [p.heroId, land.id]);
  assert.equal(Number((await sql(`select pending from public.war_fronts where id = 'crown_war'`))[0].pending), before);
  assert.equal((await p.hero()).gold, 1000 + 20 * 20);
  // A kingdom hero still can't take a front that isn't theirs.
  const k = await hero('Crownless', 'duskmere', 'saltgrave');
  const kb = await k.call('war_board');
  assert.ok(kb.fronts.some((f) => !f.can_take));
});

test('Valdremar rides its own roads 10% faster', async () => {
  const [road] = await sql(`select rr.a, rr.b, ra.entry from public.region_roads rr
      join public.regions ra on ra.id = rr.a join public.regions rb on rb.id = rr.b
     where rr.kind = 'road' and ra.side = 'valdremar' and rb.side = 'valdremar' and ra.open and rb.open and ra.entry is not null and rb.entry is not null
     order by rr.seconds desc limit 1`);
  const leg = async (side) => {
    const p = await hero(`Rider${side}`, side, road.entry);
    const t0 = new Date('2026-12-13T12:00:00Z');
    const ends = (await sql(`select public.journey_leg_untolled($1, $2, $3) e`, [p.heroId, road.b, t0]))[0].e;
    return (new Date(ends) - t0) / 1000;
  };
  const v = await leg('valdremar'), d = await leg('duskmere');
  assert.ok(Math.abs(v / d - 0.9) < 0.02, `valdremar ${v}s vs ${d}s`);
});

test('Sunreach crown lands have 15% weaker walls; guild-held walls are untouched', async () => {
  const [r] = await sql(`select id from public.regions where side = 'sunreach' and open order by id limit 1`);
  const [x] = await sql(`select public.siege_garrison($1, false) w, public.siege_garrison_v0208($1, false) o,
                                public.siege_garrison($1, true) gw, public.siege_garrison_v0208($1, true) go`, [r.id]);
  assert.ok(Math.abs(Number(x.w) / Number(x.o) - 0.85) < 0.01);
  assert.equal(Number(x.gw), Number(x.go));
});
