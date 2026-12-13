// v0.20.5: open-world PvP: where attacks are allowed, protection, cooldown, gold drop, bounties, ranked only in capitals.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const zoneOf = async (where) => (await sql(`select z.id from public.zones z join public.regions r on r.id = z.region
   where not z.city and z.settlement is null and ${where} order by z.id limit 1`))[0].id;
async function hero(name, side, zone, level = 20, gold = 1000) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = $2, gold = $3, side = $4, seen_at = now() where id = $1`, [p.heroId, level, gold, side]);
  await p.moveTo(zone);
  return p;
}
const finish = (id, win) => sql(`select public.pvp_save(public.pvp_finish(p, $2)) from public.pvp_fights p where id = $1`, [id, win]);
const fightOf = async (p) => (await sql(`select * from public.pvp_fights where challenger = $1 order by id desc limit 1`, [p.heroId]))[0];

test('safe places, own side, own guild and level gap stop attacks', async () => {
  const kz = await zoneOf(`r.side = 'kaldmark'`);
  const a = await hero('Skald', 'kaldmark', kz);
  const b = await hero('Fellow', 'kaldmark', kz);
  await assert.rejects(a.call('pvp_attack', { p_target: b.heroId }), /serves your own side/);
  const low = await hero('Sprout', 'sunreach', kz, 12);
  await assert.rejects(a.call('pvp_attack', { p_target: low.heroId }), /too far below/);
  const none = await hero('Drifter', null, kz);
  await assert.rejects(a.call('pvp_attack', { p_target: none.heroId }), /not chosen a side/);
  const city = (await sql(`select id from public.zones where id = 'skarnhold'`))[0].id;
  const c1 = await hero('Towner', 'kaldmark', city), c2 = await hero('Visitor', 'sunreach', city);
  await assert.rejects(c1.call('pvp_attack', { p_target: c2.heroId }), /safe place/);
  const near = await c1.call('nearby');
  assert.equal(near.pvp.area, 'none');
  assert.equal(near.pvp.ranked, true, 'duels in a capital are ranked');
});

test('an attack starts a live fight; the loser drops 5% and is protected; no second hit for 30 minutes', async () => {
  const kz = await zoneOf(`r.side = 'kaldmark'`);
  const a = await hero('Raider', 'sunreach', kz, 20, 1000);
  const b = await hero('Warden', 'kaldmark', kz, 20, 2000);
  await sql(`update public.characters set action = 'hunt', auto_monster = 'thornrat' where id = $1`, [b.heroId]);
  const near = await a.call('nearby');
  assert.equal(near.pvp.area, 'kingdom');
  assert.equal(near.here.find((h) => h.id === b.heroId).side, 'kaldmark');
  await a.call('pvp_attack', { p_target: b.heroId });
  const f = await fightOf(a);
  assert.equal(f.status, 'active');
  assert.equal(f.open, true);
  const bh = await b.hero();
  assert.equal(bh.action, 'pvp');
  assert.equal(bh.auto_monster, null, 'Auto-Battle stops');
  // Kaldmark's Shieldwall: more health than the plain ring fighter.
  const plain = (await sql(`select public.pvp_fighter_live($1, 'b') f`, [b.heroId]))[0].f;
  assert.ok(f.state.f[1].max > plain.max);
  await finish(f.id, 'b');
  const [wa, wb] = [await a.hero(), await b.hero()];
  // The Kaldmark winner gets the 5% drop plus the crown's bounty for an enemy of the realm (10 x level).
  assert.equal(wa.gold, 950);
  assert.equal(wb.gold, 2000 + 50 + 200);
  assert.ok(new Date(wa.pvp_safe_until) > new Date());
  assert.equal(wa.action, null);
  const done = (await sql(`select * from public.pvp_fights where id = $1`, [f.id]))[0];
  assert.equal(done.state.rating, undefined, 'open fights are never ranked');
  // b attacks back: a is protected. After protection a's attacker still waits out the cooldown.
  await sql(`update public.characters set seen_at = now() where id in ($1, $2)`, [a.heroId, b.heroId]);
  await assert.rejects(b.call('pvp_attack', { p_target: a.heroId }), /beaten a moment ago/);
  await sql(`update public.characters set pvp_safe_until = null where id = $1`, [a.heroId]);
  await assert.rejects(a.call('pvp_attack', { p_target: b.heroId }), /less than 30 minutes ago/);
});

test('neutral lands: anyone may attack anyone, but ganking wins nothing and sets a bounty', async () => {
  const nz = await zoneOf(`r.side = 'ashcross'`);
  const big = await hero('Bully', 'kaldmark', nz, 40, 500);
  const mate = await hero('Kin', 'kaldmark', nz, 39, 500);
  const small = await hero('Newling', 'kaldmark', nz, 20, 1000);
  assert.equal((await big.call('nearby')).pvp.area, 'open');
  await big.call('pvp_attack', { p_target: small.heroId });
  const f = await fightOf(big);
  assert.equal(f.gank, true);
  assert.equal((await big.hero()).pvp_bounty, 25 * 40);
  await finish(f.id, 'a');
  assert.equal((await small.hero()).gold, 1000, 'no gold from a gank');
  assert.equal((await big.hero()).gold, 500);
  // A kingdom-mate may hit the ganker here and claims the bounty.
  await sql(`update public.characters set seen_at = now() where id = $1`, [big.heroId]);
  await mate.call('pvp_attack', { p_target: big.heroId });
  await finish((await fightOf(mate)).id, 'a');
  assert.equal((await mate.hero()).gold, 500 + 25 + 1000);
  assert.equal((await big.hero()).pvp_bounty, 0);
});

test('ranked rating only counts in capitals', async () => {
  const kz = await zoneOf(`r.side = 'kaldmark'`);
  const a = await hero('Duelist', 'kaldmark', kz), b = await hero('Rival', 'kaldmark', kz);
  await a.call('pvp_challenge', { p_target: b.heroId, p_stake: 0 });
  await b.call('pvp_accept', { p_id: (await fightOf(a)).id });
  await finish((await fightOf(a)).id, 'a');
  assert.equal((await fightOf(a)).state.rating, undefined);
});
