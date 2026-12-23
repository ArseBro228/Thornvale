// "Robbery at Sea": who may attack whom, Wanted in home waters and nothing in the outer ones, a turn of two crews, the fight on the deck, and what is taken.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const parts = (n) => ({ plank: `plank_${n}`, ingot: `ingot_${n}`, leather: `leather_${n}`, cutgem: 'cutgem_2', herb: 'herb_1' });
const one = async (q, p) => (await sql(q, p))[0];
const log = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id`, [p.heroId])).map((r) => r.body).join('\n');
const goods = async (p, id) => (await one(`select qty from public.ship_goods where ship_id = $1 and resource_id = $2`, [p.ship, id]))?.qty ?? 0;
const ship = (p) => one(`select * from public.ships where id = $1`, [p.ship]);
const duel = (p) => one(`select * from public.sea_duels where $1 in (a_ship, b_ship) order by id desc limit 1`, [p.ship]);
const asleep = (...ps) => sql(`update public.characters set seen_at = now() - interval '1 hour' where id = any($1)`, [ps.map((p) => p.heroId)]);
const awake = (...ps) => sql(`update public.characters set seen_at = now() where id = any($1)`, [ps.map((p) => p.heroId)]);
/** Changes how the battle stands: a = one side, b = the other, and more = the rest. */
const stand = (p, { a = {}, b = {}, ...more }) => sql(`update public.sea_duels set st = st || jsonb_build_object('a', (st -> 'a') || $2::jsonb, 'b', (st -> 'b') || $3::jsonb) || $4::jsonb where $1 in (a_ship, b_ship) and status <> 'over'`,
  [p.ship, JSON.stringify(a), JSON.stringify(b), JSON.stringify(more)]);
const calmSea = () => sql(`create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language sql stable as $$ select null::text $$`);
const water = async (kind, not = 0) => (await one(`select id from public.sea_waters where kind = $1 and level between 30 and 70 and cardinality(shore) = 0 and id <> $2 order by id limit 1`, [kind, not])).id;

async function hero(name, { level = 40, gold = 5000 } = {}) {
  const p = await Player.create(name);
  await p.moveTo('mosshithe');
  await sql(`update public.characters set gold = $2, level = $3, seen_at = now() where id = $1`, [p.heroId, gold, level]);
  return p;
}
async function captain(name, { hull = 'cutter', build = 'even', n = 6, guns = 'cannon', kind = 2, level = 40, crew = [], cargo = {}, mood = 'fight' } = {}) {
  const p = await hero(name, { level });
  p.water = await water(kind);
  const r = await one(`insert into public.ships (owner_id, name, hull, build, parts, state, water, hp, sailors, rations, guns, gun_metal, mood)
    select $1, $2, $3, $4, $5::jsonb, 'anchored', $6, (sp ->> 'hp')::numeric, (sp ->> 'sailors')::int, 0, $7, case when $7::text is not null then $8 end, $9 from public.ship_spec($3, $4, $5::jsonb) sp returning id`,
    [p.heroId, `The ${name}`, hull, build, JSON.stringify(parts(n)), p.water, guns, `ingot_${n}`, mood]);
  p.ship = Number(r.id);
  for (const [k, v] of Object.entries(cargo)) await sql(`insert into public.ship_goods values ($1, $2, $3)`, [p.ship, k, v]);
  for (const o of [p, ...crew]) {
    await sql(`insert into public.ship_aboard (character_id, ship_id, since) values ($1, $2, now() + $3 * interval '1 second')`, [o.heroId, p.ship, crew.indexOf(o) + 1]);
    await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null where id = $1`, [o.heroId, p.water]);
  }
  return p;
}
const rob = (p, o) => p.call('sea_rob', { p_ship: o.ship });
const give = (p, turn, orders = {}) => p.call('sea_order', { p_turn: turn, p_orders: { helm: 'side', guns: 'round', deck: 'mend', board: 'repel', ...orders } });
const seen = async (p, o) => (await p.call('sea_ships')).find((s) => s.id === o.ship);

test('who may be attacked: not friends, not the beaten, nobody who is not there, and in home waters no beginners and no sleepers', async () => {
  await calmSea();
  const a = await captain('Aldric', { kind: 1 }), b = await captain('Berta', { kind: 1 });
  assert.deepEqual([(await seen(a, b)).no, (await seen(a, b)).crime, (await seen(a, b)).awake], [null, true, 1]);
  await fails(b.call('sea_rob', { p_ship: b.ship }), 'e_rob_gone');
  await fails(a.call('sea_rob', { p_ship: 987654 }), 'e_rob_gone');
  // Home waters: beginners and sleepers are safe, the Wanted are not.
  await asleep(b); assert.equal((await seen(a, b)).no, 'asleep'); await fails(rob(a, b), 'e_rob_asleep');
  await awake(b);
  await sql(`update public.characters set level = 32 where id = $1`, [b.heroId]);
  assert.equal((await seen(a, b)).no, 'low'); await fails(rob(a, b), 'e_rob_low');
  await sql(`update public.characters set wanted_until = now() + interval '1 hour' where id = $1`, [b.heroId]);
  assert.deepEqual([(await seen(a, b)).no, (await seen(a, b)).crime, (await seen(a, b)).wanted], [null, false, true]);
  await sql(`update public.characters set wanted_until = null, level = 40 where id = $1`, [b.heroId]);
  // Beaten a short while ago, attacked a short while ago, nobody aboard, in another water.
  await sql(`update public.ships set calm_until = now() + interval '1 hour' where id = $1`, [b.ship]);
  assert.equal((await seen(a, b)).no, 'calm'); await fails(rob(a, b), 'e_rob_calm');
  await sql(`update public.ships set calm_until = null where id = $1`, [b.ship]);
  await sql(`insert into public.sea_duels (a_ship, b_ship, water, level, status, st, a_sailors, b_sailors, started_at, ended_at) values ($1, $2, $3, 40, 'over', '{}', 1, 1, now() - interval '30 minutes', now() - interval '20 minutes')`, [a.ship, b.ship, a.water]);
  assert.equal((await seen(a, b)).no, 'again'); await fails(rob(a, b), 'e_rob_again');
  assert.equal((await seen(b, a)).no, null, 'the other one may answer it at once');
  await sql(`delete from public.sea_duels`);
  await sql(`update public.ships set hp = 1 where id = $1`, [a.ship]); await fails(rob(a, b), 'e_rob_hull');
  await sql(`update public.ships set hp = 400 where id = $1`, [a.ship]);
  await sql(`update public.ships set water = $2 where id = $1`, [b.ship, await water(1, a.water)]); await fails(rob(a, b), 'e_rob_gone');
  await sql(`update public.ships set water = $2 where id = $1`, [b.ship, a.water]);
  await sql(`delete from public.ship_aboard where ship_id = $1`, [b.ship]);
  assert.equal((await seen(a, b)).no, 'empty'); await fails(rob(a, b), 'e_rob_empty');
});

test('never against the own guild, and only the captain gives the word', async () => {
  await calmSea();
  const mate = await hero('Mateo'), a = await captain('Gilda', { crew: [mate] }), b = await captain('Gildo');
  await fails(rob(mate, b), 'e_ship_not_yours');
  const g = (await one(`insert into public.guilds (name, tag) values ('Salt and Rope', 'SALT') returning id`)).id;
  await sql(`insert into public.guild_members (guild_id, character_id) values ($1, $2), ($1, $3)`, [g, a.heroId, b.heroId]);
  assert.equal((await seen(a, b)).no, 'guild');
  await fails(rob(a, b), 'e_rob_guild');
});

test('home waters: robbery is a crime with a bounty, further out the sea belongs to nobody', async () => {
  await calmSea();
  for (const kind of [1, 2]) {
    const a = await captain(kind === 1 ? 'Homely' : 'Faraway', { kind }), b = await captain(kind === 1 ? 'Homesick' : 'Farmost', { kind });
    const x = await rob(a, b);
    const h = await a.hero();
    assert.equal(x.crime, kind === 1);
    assert.equal(h.wanted_until !== null, kind === 1);
    assert.equal(h.pvp_bounty, kind === 1 ? 2000 : 0);
    if (kind === 1) assert.match(await log(a), /Robbery in home waters is a crime/);
    assert.match(await log(b), /^Robbers! /m);
    assert.deepEqual([x.mine, x.duel, x.foe.name, x.foe.captain, x.st.d, x.st.turn, x.st.plan, x.st.sort], [true, true, b.ship ? `The ${kind === 1 ? 'Homesick' : 'Farmost'}` : '', kind === 1 ? 'Homesick' : 'Farmost', 2, 1, 'round', 'ship']);
    const y = await b.call('sea_battle');
    assert.deepEqual([y.id, y.mine, y.foe.captain], [x.id, false, kind === 1 ? 'Homely' : 'Faraway']);
    assert.ok((await seen(a, b)) === undefined || (await seen(a, b)).no === 'busy');
  }
});

test('a far weaker captain: nothing to win for the strong one, and a bounty on the head', async () => {
  await calmSea();
  const a = await captain('Bully', { level: 60 }), b = await captain('Smallfry', { level: 41, cargo: { ore_6: 200 } });
  assert.equal((await seen(a, b)).gank, true);
  await rob(a, b);
  assert.equal((await a.hero()).pvp_bounty, 25 * 60);
  await stand(a, { a: { load: 'round' }, b: { h: 1, save: false } });
  await give(a, 1); const e = await give(b, 1);
  assert.deepEqual([e.status, e.st.end], ['over', 'lost']);
  assert.deepEqual([await goods(a, 'ore_6'), await goods(b, 'ore_6')], [0, 200]);
  const w = await a.call('sea_battle');
  assert.deepEqual([w.st.end, w.loot.res, w.loot.sailing, w.gank], ['sunk', {}, 0, true]);
  assert.match(await log(b), /nothing of the cargo is missing/);
  assert.equal((await ship(b)).state, 'docked');
});

test('a turn is played when both have spoken, from what is in the guns, and each side reads its own story', async () => {
  await calmSea();
  const a = await captain('Oneside'), b = await captain('Otherside');
  await rob(a, b);
  const w = await give(a, 1, { guns: 'chain' });
  assert.deepEqual([w.st.turn, w.ready, w.foe.ready], [1, true, false]);
  assert.equal((await b.call('sea_battle')).foe.ready, true, 'the others know that they are waited for, but not what was ordered');
  assert.equal(JSON.stringify(await b.call('sea_battle')).includes('"chain":'), true);
  const x = await give(b, 1, { guns: 'grape', deck: 'brace' });
  assert.equal(x.st.turn, 2);
  // The one who attacks came with chain shot, the other one had round shot in the guns; now each has what was ordered, and the other one can see it.
  assert.deepEqual([x.st.plan, x.st.load], ['chain', 'grape']);
  const y = await a.call('sea_battle');
  assert.deepEqual([y.st.plan, y.st.load, y.st.mh, y.st.fh], ['grape', 'chain', x.st.fh, x.st.mh]);
  assert.ok(y.st.mh < 100 && x.st.mh === 100 && y.st.ms === 100 && x.st.ms < 100);
  assert.ok(x.st.log.some((l) => l.k === 'l_sea_lost_sails') && y.st.log.some((l) => l.k === 'l_sea_lost_hull'));
  assert.deepEqual(y.st.shots, [['me', 'chain'], ['foe', 'round']]);
  // A turn that has been played is not played again; an order that makes no sense is refused.
  assert.equal((await give(a, 1)).st.turn, 2);
  await fails(give(a, 2, { board: 'hook' }), 'e_sea_order');
  // Nobody says anything until the clock runs out: the mates see to it.
  await sql(`update public.sea_duels set turn_ends_at = now() - interval '1 second' where a_ship = $1`, [a.ship]);
  assert.equal((await b.call('sea_battle')).st.turn, 3);
});

test('the winner takes what the other loses, the bounty with it, and the beaten ship is left alone', async () => {
  await calmSea();
  for (const [end, st, got] of [['struck', { c: 1 }, 250], ['sunk', { h: 1 }, 125]]) {
    const a = await captain(`Win${end}`, { hull: 'brig' }), b = await captain(`Lose${end}`, { cargo: { ore_6: 1000 } });
    await sql(`update public.characters set pvp_bounty = 700, wanted_until = now() + interval '1 hour' where id = $1`, [b.heroId]);
    await rob(a, b);
    await stand(a, { d: 1, a: { load: end === 'struck' ? 'grape' : 'round' }, b: { ...st, save: false } });
    const g0 = (await a.hero()).gold;
    await give(b, 1, { board: 'repel' }); const e = await give(a, 1);
    assert.deepEqual([e.status, e.st.end], ['over', end]);
    assert.deepEqual([await goods(a, 'ore_6'), await goods(b, 'ore_6')], [got, 750]);
    assert.deepEqual([e.loot.res, e.loot.gold, e.loot.sailing], [{ ore_6: got }, 700, 70]);
    assert.deepEqual([(await a.hero()).gold - g0, (await b.hero()).pvp_bounty], [700, 0]);
    const s = await ship(b), l = await b.call('sea_battle');
    assert.equal(s.state, 'docked'); assert.ok(s.calm_until > new Date());
    assert.deepEqual([l.st.end, l.loot.gone, l.loot.port, l.loot.sailing], ['lost', 250, s.city, 30]);
    assert.equal((await b.hero()).location, s.city);
    assert.equal((await b.hero()).action, null);
    assert.equal((await ship(a)).state, 'anchored'); assert.equal((await a.hero()).action, null);
    assert.deepEqual((await one(`select fights, wins from public.sea_log where character_id = $1`, [a.heroId])), { fights: 1, wins: 1 });
  }
});

test('nobody is awake on the other ship: its mates fight or run, and a ship that got away sails on', async () => {
  await calmSea();
  const [w1, w2] = await sql(`select a.id, b.id next, a.near from public.sea_waters a, unnest(a.near) n join public.sea_waters b on b.id = n where a.kind = 2 and b.kind = 2 and a.id = $1 limit 1`, [await water(2)]).then(([r]) => [r.id, r.next]);
  const a = await captain('Hunter', { guns: 'long' }), b = await captain('Sleeper', { mood: 'run', build: 'slim' });
  await sql(`update public.ships set state = 'sailing', to_water = $2, route = '{}', from_x = 0, from_y = 0, started_at = now() - interval '1 minute', arrives_at = now() + interval '1 hour' where id = $1`, [b.ship, w2]);
  await asleep(b);
  const v = await seen(a, b);
  assert.deepEqual([v.no, v.awake, v.at, v.state], [null, 0, w1, 'sailing']);
  const x = await rob(a, b);
  assert.deepEqual([x.away, x.foe.awake], [false, 0]);
  await stand(a, { d: 3, a: { s: 5 } });
  const e = await give(a, 1, { helm: 'side' });   // nobody to wait for
  assert.deepEqual([e.status, e.st.end], ['over', 'gone']);
  const s = await ship(b);
  assert.deepEqual([s.state, s.to_water], ['sailing', w2], 'the voyage goes on');
  assert.equal((await b.hero()).action, 'sail');
  const l = await b.call('sea_battle');
  assert.deepEqual([l.st.end, l.away, l.loot.on], ['fled', true, true]);
  assert.match(await log(b), /You get away from The Hunter/);
});

test('caught just before the harbour: whoever gets away still docks', async () => {
  await calmSea();
  const w = await one(`select w.id, w.near[1] back, w.kind, p.city from public.sea_ports p join public.sea_waters w on p.region = any(w.shore) where p.city = 'bannerhaven' limit 1`);
  const a = await captain('Lurker'), b = await captain('Homebound', { build: 'slim' });
  await sql(`update public.ships set water = $2 where id = $1`, [a.ship, w.id]);
  await sql(`update public.ships set state = 'sailing', water = $2, to_water = $3, route = '{}', dock_at = $4, from_x = 0, from_y = 0, started_at = now() - interval '9 minutes', arrives_at = now() + interval '1 minute' where id = $1`, [b.ship, w.back, w.id, w.city]);
  assert.equal((await seen(a, b)).at, w.id, 'more than half of the way: already here');
  await rob(a, b); await stand(a, { d: 3, a: { s: 5 } });
  await give(a, 1); const e = await give(b, 1, { helm: 'away' });
  assert.deepEqual([e.st.end, e.loot.on], ['fled', true]);
  await sql(`update public.ships set arrives_at = now() - interval '1 second' where id = $1 and state = 'sailing'`, [b.ship]);
  await b.call('sea_battle');
  const s = await ship(b);
  assert.deepEqual([s.state, s.city], ['docked', w.city]);
});

test('both crews leave their screens: the mates end it', async () => {
  await calmSea();
  const a = await captain('Ghosty'), b = await captain('Phantom');
  await rob(a, b);
  await sql(`update public.sea_duels set turn_ends_at = now() - interval '10 minutes' where a_ship = $1`, [a.ship]);
  await asleep(a, b);
  await sql(`select public.ship_settle_hero($1)`, [b.heroId]);
  const d = await duel(a);
  assert.equal(d.status, 'over'); assert.ok(['struck', 'sunk', 'apart'].includes(d.st.end), d.st.end);
  assert.ok(!['battle'].includes((await ship(a)).state) && !['battle'].includes((await ship(b)).state));
  for (const p of [a, b]) assert.equal((await p.hero()).action, null);
});

test('over to their deck: heroes against heroes, and whoever wins it has the ship', async () => {
  await calmSea();
  for (const win of ['a', 'b', 'draw']) {
    const n = { a: 'one', b: 'two', draw: 'three' }[win], a = await captain(`Storm${n}`, { crew: [await hero(`Buddy${n}`)] }), b = await captain(`Guard${n}`, { cargo: { ore_6: 400 } });
    await rob(a, b); await stand(a, { d: 0 });
    await sql(`update public.sea_duels set a_posts = '{}' where a_ship = $1`, [a.ship]);
    const buddy = (await one(`select character_id id from public.ship_aboard where ship_id = $1 and character_id <> $2`, [a.ship, a.heroId])).id;
    await give(b, 1, { board: 'shoot' }); const x = await give(a, 1, { board: 'board' });
    assert.deepEqual([x.status, x.fighting, (await b.call('sea_battle')).fighting], ['boarding', true, true]);
    const f = await one(`select * from public.pvp_fights where id = $1`, [x.fight]);
    assert.deepEqual([f.status, f.side_a.length, f.side_b.length, f.open, f.kind], ['active', 2, 1, false, 'party_v_one']);
    assert.equal((await a.hero()).action, 'pvp');
    assert.equal((await one(`select action from public.characters where id = $1`, [buddy])).action, 'pvp');
    assert.equal((await a.call('sea_battle')).status, 'boarding', 'it waits for the fight');
    assert.equal((await b.call('pvp_state', { p_id: x.fight })).sea, true);
    const r0 = (await a.hero()).pvp_rating;
    await sql(`with p as (select public.pvp_finish(x, $2) q from public.pvp_fights x where id = $1) select public.pvp_save(q) from p`, [x.fight, win]);
    const y = await a.call('sea_battle');
    assert.equal((await a.hero()).pvp_rating, r0, 'a fight at sea does not touch the ladder');
    if (win === 'a') {
      assert.deepEqual([y.status, y.st.end, y.loot.res], ['over', 'taken', { ore_6: 100 }]);
    } else {
      assert.deepEqual([y.status, y.st.d, y.st.turn], ['active', 1, 2], 'thrown back');
      assert.ok(y.st.mc < x.st.mc);
      assert.equal((await a.hero()).action, 'sail');
      assert.ok(y.st.log.some((l) => l.k === 'l_sea_thrown'));
      assert.ok((await b.call('sea_battle')).st.log.some((l) => l.k === 'l_sea_d_threw'));
    }
  }
});

test('boarders and knives: an answer for everything', async () => {
  await calmSea();
  const st = (o = {}) => { const side = { name: 'X', h: 100, h0: 100, s: 100, c: 40, c0: 40, men: 30, fill: 1, gun: 1, tk: 1, pace: 1, far: [1, 1, 1, 1], fx: {}, load: 'round', burn: 0, sk: {}, save: false };
    return JSON.stringify({ d: 1, turn: 2, hook: false, a: { ...side, ...o.a }, b: { ...side, ...o.b }, log_a: [], log_b: [], storm: '', shots: [], ...o.st }); };
  const go = async (o, a, b) => (await one(`select public.sea_clash($1::jsonb, $2::jsonb, $3::jsonb) r`, [st(o), JSON.stringify(a), JSON.stringify(b)])).r;
  const base = { helm: 'side', guns: 'round', deck: 'fix', board: 'shoot' };
  let r = await go({}, { ...base, board: 'hook' }, base); assert.deepEqual([r.hook, r.d], [true, 0]);
  let cut = 0; for (let i = 0; i < 60; i++) if (!(await go({}, { ...base, board: 'hook' }, { ...base, board: 'repel' })).hook) cut++;
  assert.ok(cut > 22 && cut < 50, `three of five hooks are cut: ${cut}`);
  r = await go({ st: { hook: true, d: 0 } }, base, { ...base, helm: 'away' }); assert.equal(r.d, 0, 'ropes hold');
  r = await go({ st: { hook: true, d: 0 } }, base, { ...base, board: 'repel' }); assert.equal(r.hook, false, 'until somebody cuts them');
  r = await go({ st: { d: 0 } }, { ...base, board: 'board' }, base); assert.equal(r.storm, 'a');
  r = await go({ st: { d: 0 } }, { ...base, board: 'board' }, { ...base, board: 'board' }); assert.equal(r.storm, 'ab');
  r = await go({ st: { d: 0 } }, { ...base, board: 'board' }, { ...base, board: 'repel' }); assert.deepEqual([r.storm, r.d], ['', 1]); assert.ok(r.a.c < 34 && r.b.c === 37);
  // Whoever is faster decides how far apart they are.
  r = await go({ st: { d: 2 }, a: { pace: 1.5 } }, { ...base, helm: 'close' }, { ...base, helm: 'away' }); assert.equal(r.d, 1);
  r = await go({ st: { d: 3 }, b: { pace: 1.5 } }, { ...base, helm: 'close' }, { ...base, helm: 'away' }); assert.deepEqual([r.end, r.ran], ['apart', 'b']);
  r = await go({ st: { d: 3 } }, { ...base, helm: 'away' }, { ...base, helm: 'away' }); assert.deepEqual([r.end, r.ran], ['apart', 'ab']);
  r = await go({ st: { d: 0 }, a: { pace: 1.5 } }, { ...base, helm: 'close' }, { ...base, helm: 'away' }); assert.equal(r.d, 0, 'and can stay beside the other one');
  // Weaving and bracing help against a volley here as well, and both volleys fly: a sinking ship still shoots.
  const hurt = async (o) => { let s = 0; for (let i = 0; i < 25; i++) s += 100 - (await go({}, base, { ...base, deck: 'mend', ...o })).b.h; return s / 25; };
  const plain = await hurt({}); assert.ok(await hurt({ helm: 'dodge' }) < plain * 0.6); assert.ok(await hurt({ deck: 'brace' }) < plain * 0.8);
  r = await go({ a: { h: 3 }, b: { h: 60 } }, base, base); assert.deepEqual([r.end, r.win], ['sunk', 'b']); assert.ok(r.b.h < 60);
  // Every line has its code, and nothing in it is missing.
  for (let i = 0; i < 150; i++) {
    const pick = (a) => a[Math.floor(Math.random() * a.length)], o = () => ({ helm: pick(['close', 'side', 'dodge', 'away']), guns: pick(['round', 'chain', 'grape']), deck: pick(['fix', 'mend', 'brace']), board: pick(['shoot', 'repel', 'hook', 'board']) });
    r = await go({ st: { d: i % 4, turn: 1 + i % 25 }, a: { h: 1 + i % 60, s: i % 100, burn: i % 3, load: pick(['round', 'chain', 'grape', null]), fx: { twice: 0.5, burn: 3 } }, b: { c: 1 + i % 40, save: i % 2 > 0, far: i % 5 ? [1, 1, 1, 1] : null, load: i % 5 ? 'grape' : null } }, o(), o());
    for (const l of [...r.log_a, ...r.log_b]) assert.ok(l.k?.startsWith('l_sea_') && l.x && !/\{|%s|null/.test(l.x), JSON.stringify(l));
    for (const s of [r.a, r.b]) for (const k of ['h', 's', 'c']) assert.ok(s[k] >= 0 && s[k] <= 100, `${k} ${s[k]}`);
    assert.ok(r.d >= 0 && r.d <= 3);
  }
});

test('the window says what will happen: the same rules and sums as the server', async () => {
  const { duelCannot, duelHarm, duelMended, duelVolley } = await import('../../src/lib/seaduel.ts');
  const { ORDERS, POSTS } = await import('../../src/lib/seabattle.ts');
  const side = (o) => ({ name: 'X', h: 60, h0: 100, s: 60, c: 40, c0: 40, men: 30, fill: 1, gun: 1.2, tk: 0.9, pace: 1, far: [1.2, 1.1, 0.8, 0.5], fx: { twice: 0.2, near: 0.1, side: 0.1 }, load: 'round', burn: 0, sk: { helm: 0.1, guns: 0.2, deck: 0.15, board: 0.1 }, save: false, ...o });
  for (const [d, load, foe] of [[0, 'round', 'grape'], [1, 'grape', 'round'], [2, 'chain', 'chain'], [3, 'round', 'round']]) for (const hook of [false, true]) {
    if (hook && d) continue;
    const st = { d, turn: 3, hook, a: side({ load }), b: side({ load: foe, fx: {}, h: 100, s: 100, c: 90, gun: 1 }), log_a: [], log_b: [], storm: '', shots: [] };
    const v = (await one(`select public.sea_view($1::jsonb, 'a') v`, [JSON.stringify(st)])).v;
    for (const p of POSTS) for (const o of ORDERS[p]) assert.equal(duelCannot(v, p, o) ?? null, (await one(`select public.duel_cannot($1::jsonb, $2, $3) n`, [JSON.stringify(v), p, o])).n, `${p} ${o} at ${d}`);
    for (const helm of ['side', 'dodge']) for (const deck of ['mend', 'brace', 'fix']) {
      const o = { helm, deck, guns: 'round', board: 'repel' };
      const r = await one(`select avg((r -> 'b' ->> 'h')::numeric)::float h, avg((r -> 'b' ->> 's')::numeric)::float s, avg((r -> 'b' ->> 'c')::numeric)::float c, avg((r -> 'a' ->> 'h')::numeric)::float ah, avg((r -> 'a' ->> 's')::numeric)::float as_, avg((r -> 'a' ->> 'c')::numeric)::float ac
        from (select public.sea_clash($1::jsonb, $2::jsonb, '{"helm":"away","guns":"round","deck":"mend","board":"repel"}'::jsonb) r from generate_series(1, 120)) q where not r ? 'end' and r ->> 'd' = $3`, [JSON.stringify({ ...st, hook: false, b: { ...st.b, s: 0 } }), JSON.stringify(o), String(d)]);
      const out = { round: 100 - r.h, chain: 0, grape: 90 - r.c }[load], want = duelVolley(v, helm, load, d, v.sk);
      if (load !== 'chain') assert.ok(Math.abs(out - want) < 0.12 * want + 0.8, `${load} at ${d}, ${helm}: ${out} against ${want}`);
      const h = duelHarm(v, o, v.sk), got = { hull: 60 + duelMended(v, deck, v.sk) * (deck === 'fix') - r.ah, sails: 60 + duelMended(v, deck, v.sk) * (deck === 'mend') - r.as_, crew: 40 - r.ac };
      for (const k of ['hull', 'sails', 'crew']) assert.ok(Math.abs(h[k] * 0.45 - got[k]) < 0.12 * h[k] + 0.8, `${foe} does ${got[k]} ${k} at ${d} with ${helm} and ${deck}, the window says ${h[k]} for a ship that does not flee`);
    }
  }
});

test('friends aboard take posts, and only what the players may call is open to them', async () => {
  await calmSea();
  const f = await hero('Friendo'), a = await captain('Leader', { crew: [f] }), b = await captain('Target');
  const x = await rob(a, b);
  assert.deepEqual([x.posts.helm.id, x.posts.guns.id], [a.heroId, f.heroId]);
  await fails(a.call('sea_order', { p_turn: 1, p_orders: { guns: 'chain' } }), 'e_sea_post');
  await fails(a.call('sea_post', { p_post: 'guns' }), 'e_sea_post');
  assert.equal((await f.call('sea_post', { p_post: 'board' })).posts.board.id, f.heroId);
  await give(b, 1);
  assert.equal((await a.call('sea_order', { p_turn: 1, p_orders: { helm: 'side', guns: 'round' } })).st.turn, 1, 'the friend is still thinking');
  assert.equal((await f.call('sea_order', { p_turn: 1, p_orders: { board: 'repel' } })).st.turn, 2);
  for (const fn of ['duel_finish(bigint, timestamptz)', 'duel_step(bigint, timestamptz)', 'duel_json(public.sea_duels, uuid)', 'duel_order(public.characters, bigint, int, jsonb)', 'sea_clash(jsonb, jsonb, jsonb)', 'duel_begin(public.ships, public.ships, public.characters, public.sea_waters)'])
    assert.equal((await one(`select has_function_privilege('authenticated', 'public.' || $1, 'execute') y`, [fn])).y, false, fn);
  assert.equal((await one(`select has_table_privilege('authenticated', 'public.sea_duels', 'select') y`)).y, false);
});
