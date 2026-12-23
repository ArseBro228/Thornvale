// "Battles at Sea": guns, the lookout's new sights, the rules of a turn, posts, boarding, mates on their own, and what is left afterwards.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, playFight, sql } from './helpers.mjs';

useDb();

const code = (e) => { assert.ok(e instanceof GameError, String(e)); return JSON.parse(e.details ?? '{}').k; };
const fails = (promise, k) => assert.rejects(promise, (e) => { assert.equal(code(e), k, e.message); return true; });
const parts = (n) => ({ plank: `plank_${n}`, ingot: `ingot_${n}`, leather: `leather_${n}`, cutgem: 'cutgem_2', herb: 'herb_1' });
const one = async (q, p) => (await sql(q, p))[0];
const log = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 order by id`, [p.heroId])).map((r) => r.body).join('\n');
const bag = async (p, id) => (await one(`select qty from public.character_resources where character_id = $1 and resource_id = $2`, [p.heroId, id]))?.qty ?? 0;
const give = (p, id, n) => sql(`insert into public.character_resources (character_id, resource_id, qty) values ($1, $2, $3) on conflict (character_id, resource_id) do update set qty = excluded.qty`, [p.heroId, id, n]);
const always = (k) => sql(`create or replace function public.sea_sight(p_water int, t timestamptz, p_wreck numeric default 0) returns text language sql stable as $$ select ${k ? `'${k}'` : 'null'}::text $$`);
const ship = (p) => one(`select * from public.ships where id = $1`, [p.ship]);
const battle = (p) => one(`select * from public.sea_battles where ship_id = $1 order by id desc limit 1`, [p.ship]);
/** Changes how the battle stands. */
const set = (p, st, more = '') => sql(`update public.sea_battles set st = st || $2::jsonb ${more} where ship_id = $1 and status <> 'over'`, [p.ship, JSON.stringify(st)]);

async function hero(name, { level = 30, gold = 1000000 } = {}) {
  const p = await Player.create(name);
  await p.moveTo('mosshithe');
  await sql(`update public.characters set gold = $2, level = $3, city_spot = 'mosshithe_shipyard', seen_at = now() where id = $1`, [p.heroId, gold, level]);
  return p;
}
/** A captain whose ship lies at anchor on a water of this kind, or in the harbour. */
async function captain(name, { hull = 'cutter', build = 'even', n = 6, guns = 'cannon', kind = 1, docked = false, crew = [], goods = {} } = {}) {
  const p = await hero(name);
  const w = (await one(`select id from public.sea_waters where kind = $1 and level between 30 and 70 and cardinality(shore) = 0 order by id limit 1`, [kind])).id;
  const [r] = await sql(`insert into public.ships (owner_id, name, hull, build, parts, state, city, water, hp, sailors, rations, guns, gun_metal)
    select $1, $2, $3, $4, $5::jsonb, case when $6 then 'docked' else 'anchored' end, case when $6 then 'mosshithe' end, case when not $6 then $7::int end, (sp ->> 'hp')::numeric, (sp ->> 'sailors')::int, 300, $8, case when $8::text is not null then $9 end
      from public.ship_spec($3, $4, $5::jsonb) sp returning id`, [p.heroId, `The ${name}`, hull, build, JSON.stringify(parts(n)), docked, w, guns, `ingot_${n}`]);
  p.ship = Number(r.id); p.water = w;
  for (const [k, v] of Object.entries(goods)) await sql(`insert into public.ship_goods values ($1, $2, $3)`, [p.ship, k, v]);
  if (!docked) for (const o of [p, ...crew]) {
    await sql(`insert into public.ship_aboard (character_id, ship_id, since) values ($1, $2, now() + $3 * interval '1 second')`, [o.heroId, p.ship, crew.indexOf(o) + 1]);
    await sql(`update public.characters set location = 'sea_' || $2::int, city_spot = null where id = $1`, [o.heroId, w]);
  }
  return p;
}

test('guns: ingots and gold, more for a bigger ship, and half of the old metal comes back', async () => {
  const p = await captain('Gunnara', { docked: true, guns: null });
  const s0 = (await p.call('ship_state')).ships[0];
  assert.equal(s0.guns, null);
  await fails(p.call('ship_arm', { p_ship: p.ship, p_kind: 'cannon', p_metal: 'ingot_3' }), 'e_need_have');
  await give(p, 'ingot_3', 20);
  await fails(p.call('ship_arm', { p_ship: p.ship, p_kind: 'trebuchet', p_metal: 'ingot_3' }), 'e_ship_unknown');
  await fails(p.call('ship_arm', { p_ship: p.ship, p_kind: 'cannon', p_metal: 'plank_3' }), 'e_ship_unknown');
  const g0 = Number((await p.hero()).gold);
  await p.call('ship_arm', { p_ship: p.ship, p_kind: 'cannon', p_metal: 'ingot_3' });
  assert.equal(await bag(p, 'ingot_3'), 8, 'four guns of three ingots');
  assert.equal(g0 - Number((await p.hero()).gold), 1000, 'a tenth of what the hull costs');
  const g = (await p.call('ship_state')).ships[0].guns;
  assert.deepEqual([g.kind, g.metal, g.n, g.blow, g.fx.clear], ['cannon', 'ingot_3', 4, Math.round(4 * (6 + 1.6 * 3)), 1]);
  await fails(p.call('ship_arm', { p_ship: p.ship, p_kind: 'cannon', p_metal: 'ingot_3' }), 'e_ship_same');
  await give(p, 'ingot_7', 12);
  await p.call('ship_arm', { p_ship: p.ship, p_kind: 'smasher', p_metal: 'ingot_7' });
  assert.equal(await bag(p, 'ingot_7'), 3, 'a cutter carries three smashers');
  assert.equal(await bag(p, 'ingot_3'), 14, 'half of the old metal');
  await p.call('ship_break', { p_ship: p.ship });
  assert.equal(await bag(p, 'ingot_7'), 3 + 4 , 'a broken ship gives half of its guns back as well');
  assert.equal((await one(`select count(*)::int n from public.ship_gun_natures`)).n, 18);
});

test('the Brig can be built, and the Sly build hides most of the cargo from whoever wins', async () => {
  const h = Object.fromEntries((await sql(`select id, open, guns from public.ship_hulls`)).map((x) => [x.id, x]));
  assert.deepEqual([h.brig.open, h.frigate.open, h.galleon.open, h.skiff.guns, h.cutter.guns, h.brig.guns, h.frigate.guns], [true, true, true, 2, 4, 10, 24]);
  await always(null);
  for (const [build, left] of [['even', 750], ['sly', 900]]) {
    const p = await captain(build === 'sly' ? 'Slyboots' : 'Honesta', { build, goods: { ore_6: 1000 } });
    await sql(`select public.sea_begin($1, 'corsair_brig', 40, 'Red Widow', now(), false)`, [p.ship]);
    await set(p, { mh: 1, d: 1, plan: 'round', save: false });
    await p.call('sea_order', { p_turn: 1, p_orders: { helm: 'side', deck: 'mend' } });
    const b = await p.call('sea_battle');
    assert.deepEqual([b.status, b.st.end], ['over', 'lost']);
    assert.equal((await one(`select qty from public.ship_goods where ship_id = $1`, [p.ship])).qty, left);
    assert.equal(b.loot.gone, 1000 - left);
    const s = await ship(p);
    assert.equal(s.state, 'docked');
    assert.equal((await p.hero()).location, s.city, 'towed to a port, with everybody aboard');
    assert.match(await log(p), /is beaten\. Fishermen tow what is left/);
  }
});

test('the lookout: corsairs everywhere but before a port, beasts only far out, and it is always clear who they are', async () => {
  const w = await sql(`select w.id, w.kind, public.sea_sight(w.id, now() + h * interval '2 hours') k, exists (select 1 from public.sea_ports p where p.region = any(w.shore)) port from public.sea_waters w, generate_series(1, 6) h`);
  const n = (k, kind) => w.filter((x) => x.k === k && x.kind === kind).length / w.filter((x) => x.kind === kind && !x.port).length;
  assert.ok(w.every((x) => !x.port || x.k === null));
  assert.equal(n('beast', 1), 0);
  assert.ok(n('sail', 1) > 0.02 && n('sail', 1) < 0.09, String(n('sail', 1)));
  assert.ok(n('beast', 3) + n('beast', 4) > 0.03);
  const f = await sql(`select w.id, w.kind, s.k, f.* from public.sea_waters w cross join (values ('sail'), ('beast')) s(k) cross join lateral public.sea_foe_at(w.id, now(), s.k) f`);
  for (const x of f) {
    assert.ok(x.kind === 1 && x.k === 'beast' ? x.foe === null : x.foe && x.name && x.level > 0, JSON.stringify(x));
  }
  assert.ok(new Set(f.map((x) => x.foe)).size >= 7);
  const d = (await sql(`select foe, count(*) from public.sea_waters w cross join lateral public.sea_foe_at(w.id, now(), 'beast') f where kind = 4 group by 1`));
  assert.ok(d.some((x) => x.foe === 'lantern_whale'));
});

test('a turn: every order and every plan leaves numbers that make sense, and a battle comes to an end', async () => {
  await sql(`create or replace function public.zz_try(p_foe text, p_guns boolean) returns jsonb language plpgsql as $$
    declare f public.sea_foes; st jsonb; o jsonb; bad text[] := '{}'; k text; plans text[] := '{}'; begin
      select * into f from public.sea_foes where id = p_foe;
      st := jsonb_build_object('d', 2, 'turn', 1, 'mh', 100, 'ms', 100, 'mc', 40, 'm0', 40, 'fh', f.hull, 'fs', f.sails, 'fc', f.crew, 'xh', f.hull, 'xs', f.sails, 'xc', f.crew, 'ink', false, 'dive', false, 'shell', false, 'held', false,
        'hook', false, 'burn', 0, 'sleep', false, 'save', true, 'might', 1, 'sort', f.sort, 'foe', f.id, 'name', 'Test', 'log', '[]'::jsonb, 'far', case when p_guns then '[1.3,1.1,0.9,0.6]'::jsonb end, 'fx', '{"twice":0.2,"burn":3,"fear":1,"mend":1}'::jsonb,
        'sk', '{"helm":0.2}'::jsonb, 'give', 1, 'take', 1, 'pace', 0.8);
      st := st || jsonb_build_object('plan', public.sea_plan(st));
      for i in 1 .. 300 loop
        exit when st ->> 'end' is not null;
        plans := plans || (st ->> 'plan');
        o := jsonb_build_object('helm', (array['close', 'side', 'dodge', 'away'])[1 + floor(random() * 3.4)], 'guns', (array['round', 'chain', 'grape'])[1 + floor(random() * 3)], 'deck', (array['fix', 'mend', 'brace'])[1 + floor(random() * 3)], 'board', (array['shoot', 'repel', 'hook', 'board'])[1 + floor(random() * 3.1)]);
        st := public.sea_play(st, o);
        foreach k in array array['mh', 'ms', 'mc', 'fh', 'fs', 'fc'] loop if (st ->> k)::numeric < 0 or (st ->> k)::numeric > greatest(200, f.hull, f.crew) or st ->> k is null then bad := bad || (k || '=' || coalesce(st ->> k, 'null')); end if; end loop;
        if (st ->> 'd')::int not between 0 and 3 then bad := bad || ('d=' || (st ->> 'd')); end if;
        if (st ->> 'mh')::numeric > 100 or (st ->> 'ms')::numeric > 100 or (st ->> 'fh')::numeric > f.hull then bad := bad || 'too much'::text; end if;
        if st ->> 'end' is null and st ->> 'plan' is null then bad := bad || 'no plan'::text; end if;
      end loop;
      return jsonb_build_object('end', st ->> 'end', 'bad', bad, 'plans', to_jsonb(plans), 'log', st -> 'log');
    end $$`);
  const ends = new Set(), plans = new Set();
  for (const foe of (await sql(`select id from public.sea_foes`)).map((x) => x.id)) for (let i = 0; i < 25; i++) {
    const r = (await one(`select public.zz_try($1, $2) r`, [foe, i % 5 > 0])).r;
    assert.deepEqual(r.bad, [], foe);
    assert.ok(r.end, `${foe} comes to an end`);
    ends.add(r.end); for (const p of r.plans) plans.add(p);
    for (const l of r.log) assert.ok(l.k?.startsWith('l_sea_') && l.x && !/\{|%s|null/.test(l.x), JSON.stringify(l));
  }
  for (const e of ['taken', 'sunk', 'struck', 'dead', 'lost']) assert.ok(ends.has(e), `some end ${e}: ${[...ends]}`);
  assert.ok(plans.size >= 18, [...plans].join());
  // What they announce is what happens, and there is an answer to it.
  const hurt = async (plan, o, st = {}) => Number((await one(`select avg(100 - (public.sea_play($1::jsonb, $2::jsonb) ->> 'mh')::numeric) n from generate_series(1, 30)`,
    [JSON.stringify({ d: 1, turn: 2, mh: 100, ms: 100, mc: 40, m0: 40, fh: 900, fs: 100, fc: 90, xh: 900, xs: 100, xc: 90, ink: false, dive: false, shell: false, held: false, hook: false, burn: 0, sleep: false, save: false, might: 1, sort: 'corsair', foe: 'corsair_brig',
      name: 'X', log: [], far: [1, 1, 1, 1], fx: {}, sk: {}, give: 1, take: 1, pace: 1, plan, ...st }), JSON.stringify({ helm: 'side', guns: 'round', deck: 'mend', board: 'shoot', ...o })])).n);
  const plain = await hurt('round', {});
  assert.ok(await hurt('round', { helm: 'dodge' }) < plain * 0.6, 'weaving helps against guns');
  assert.ok(await hurt('round', { deck: 'brace' }) < plain * 0.8, 'so does bracing');
  assert.equal(await hurt('boardme', {}), 0, 'hooks fall into the water when they are not side by side');
  assert.equal(await hurt('patch', {}), 0);
  assert.ok(await hurt('crush', { helm: 'dodge' }, { sort: 'beast', foe: 'kraken', d: 0 }) > 15, 'nobody weaves out of the arms');
});

test('the captain attacks: everybody aboard is busy, the orders are checked, and a won battle fills the hold', async () => {
  const p = await captain('Attacka');
  await always(null);
  await fails(p.call('sea_attack'), 'e_sea_nobody');
  await always('sail');
  const see = (await p.call('ship_state')).sights[p.water];
  assert.deepEqual([see.k, see.foe, see.lv > 0, see.worth > 0], ['sail', 'corsair_brig', true, true]);
  let b = await p.call('sea_attack');
  assert.deepEqual([b.status, b.st.d, b.st.turn, b.mine, b.posts.helm.name], ['active', 3, 1, true, 'Attacka']);
  assert.equal((await ship(p)).state, 'battle');
  assert.equal((await p.hero()).action, 'sail');
  await p.call('sync');
  assert.equal((await p.hero()).action, 'sail', 'still in the battle');
  await fails(p.call('ship_sail', { p_ship: p.ship, p_route: [1] }), 'e_ship_not_ready');
  await fails(p.call('sea_order', { p_turn: 1, p_orders: { guns: 'grape' } }), 'e_sea_order');
  await fails(p.call('sea_order', { p_turn: 1, p_orders: { helm: 'fly' } }), 'e_sea_order');
  await fails(p.call('sea_order', { p_turn: 1, p_orders: { board: 'board' } }), 'e_sea_order');
  b = await p.call('sea_order', { p_turn: 1, p_orders: { helm: 'close', guns: 'round', deck: 'mend' } });
  assert.equal(b.st.turn, 2, 'alone nobody has to wait for the clock');
  assert.ok(b.st.fh < b.st.xh && b.st.log.length >= 3 && b.st.did.helm === 'close');
  const again = await p.call('sea_order', { p_turn: 1, p_orders: { helm: 'away' } });
  assert.equal(again.st.turn, 2, 'an order for a turn that is over does nothing');
  await set(p, { fh: 1, d: 1, mh: 60, mc: 30, plan: 'chase' });
  b = await p.call('sea_order', { p_turn: 2, p_orders: { guns: 'round' } });
  assert.deepEqual([b.status, b.st.end], ['over', 'sunk']);
  const goods = await sql(`select resource_id id, qty from public.ship_goods where ship_id = $1`, [p.ship]);
  assert.deepEqual(Object.fromEntries(goods.map((g) => [g.id, g.qty])), b.loot.res);
  assert.ok(goods.length === 3 && b.loot.gold > 0 && b.loot.men >= 1, JSON.stringify(b.loot));
  const s = await ship(p);
  assert.equal(s.state, 'anchored');
  assert.ok(Number(s.hp) > 0 && s.sailors < 16, 'the hull is patched a little, and some sailors are gone');
  assert.equal((await p.hero()).action, null);
  assert.equal((await p.call('ship_state')).sights[p.water], undefined, 'they are not there any more');
  await fails(p.call('sea_attack'), 'e_sea_nobody');
  const sl = (await p.call('ship_state')).sail;
  assert.deepEqual([sl.fights, sl.wins, sl.xp > 0], [1, 1, true]);
});

test('friends take posts: only they give the orders there, and the turn waits for them until the clock runs out', async () => {
  await always('sail');
  const f = await hero('Gunfriend'), p = await captain('Skipper', { crew: [f] });
  let b = await p.call('sea_attack');
  assert.deepEqual([b.posts.helm.name, b.posts.guns.name, b.posts.deck], ['Skipper', 'Gunfriend', undefined]);
  await fails(p.call('sea_order', { p_turn: 1, p_orders: { guns: 'chain' } }), 'e_sea_post');
  await fails(f.call('sea_order', { p_turn: 1, p_orders: { deck: 'fix' } }), 'e_sea_post');
  b = await p.call('sea_order', { p_turn: 1, p_orders: { helm: 'close', deck: 'mend', board: 'repel' } });
  assert.deepEqual([b.st.turn, b.posts.helm.ready, b.posts.guns.ready], [1, true, false], 'the gunner has not spoken yet');
  b = await f.call('sea_order', { p_turn: 1, p_orders: { guns: 'chain' } });
  assert.deepEqual([b.st.turn, b.st.did.guns, b.st.did.board, b.st.did.helm], [2, 'chain', 'repel', 'close']);
  await fails(f.call('sea_post', { p_post: 'helm' }), 'e_sea_post');
  b = await f.call('sea_post', { p_post: 'board' });
  assert.deepEqual([b.posts.board.name, b.posts.guns], ['Gunfriend', undefined]);
  assert.ok(b.skill.board >= 0.05 && b.skill.guns === undefined, 'a hero does better than the mates');
  // The clock runs out: the mates see to what nobody ordered.
  await p.call('sea_order', { p_turn: 2, p_orders: { helm: 'dodge' } });
  await sql(`update public.sea_battles set turn_ends_at = now() - interval '1 second' where ship_id = $1`, [p.ship]);
  b = await f.call('sea_battle');
  assert.deepEqual([b.st.turn, b.st.did.helm], [3, 'dodge']);
  // The gunner falls asleep: the captain can use the post again.
  await sql(`update public.characters set seen_at = now() - interval '10 minutes' where id = $1`, [f.heroId]);
  b = await p.call('sea_order', { p_turn: 3, p_orders: { board: 'repel', helm: 'dodge' } });
  assert.equal(b.st.turn, 4);
});

test('nobody touches the wheel any more: the mates end the battle and the ship is free again', async () => {
  await always('sail');
  const p = await captain('Sleeper', { hull: 'brig', n: 9 });
  await p.call('sea_attack');
  await sql(`update public.sea_battles set turn_ends_at = now() - interval '1 hour' where ship_id = $1`, [p.ship]);
  const b = await p.call('sea_battle');
  assert.equal(b.status, 'over');
  assert.ok(b.away && b.st.end, JSON.stringify(b.st.end));
  assert.notEqual((await ship(p)).state, 'battle');
  assert.equal((await p.hero()).action, null);
});

test('far out they do not wait to be attacked: the mates see to it while everybody is away, and the voyage goes on', async () => {
  const p = await captain('Faraway', { hull: 'brig', n: 12, kind: 2 });
  const way = await one(`select a.id a, b.id b from public.sea_waters w, unnest(w.near) x(id) join public.sea_waters a on a.id = x.id, unnest(a.near) y(id) join public.sea_waters b on b.id = y.id
    where w.id = $1 and a.kind = 2 and b.kind = 2 and b.id <> w.id order by 1, 2 limit 1`, [p.water]);
  await always('sail');
  await p.call('ship_sail', { p_ship: p.ship, p_route: [way.a, way.b] });
  await sql(`update public.ships set started_at = started_at - interval '4 hours', arrives_at = arrives_at - interval '4 hours' where id = $1`, [p.ship]);
  await p.call('sync');
  const s = await ship(p), n = await sql(`select status, away, water, st ->> 'end' e, loot from public.sea_battles where ship_id = $1 order by id`, [p.ship]);
  assert.equal(n[0].water, way.a);
  assert.ok(n[0].away && n[0].status === 'over');
  if (n[0].e === 'fled') { assert.equal(n.length, 2, 'and at the next water they wait again'); assert.equal(s.water, way.b); }
  assert.match(await log(p), /Corsairs! .* comes straight at The Faraway/);
  // A much stronger ship is left alone.
  const q = await captain('Dreadful', { hull: 'galleon', n: 15, kind: 2 });
  await p.call('sync');
  await q.call('ship_sail', { p_ship: q.ship, p_route: [way.a] });
  await sql(`update public.ships set arrives_at = now() - interval '1 second' where id = $1`, [q.ship]);
  await q.call('sync');
  assert.equal((await sql(`select 1 from public.sea_battles where ship_id = $1`, [q.ship])).length, 0);
  assert.equal((await ship(q)).state, 'anchored');
});

test('somebody is awake when they come: a battle in turns, and afterwards the ship sails on', async () => {
  const p = await captain('Awake', { hull: 'brig', n: 12, kind: 2 });
  const way = await one(`select a.id a, b.id b from public.sea_waters w, unnest(w.near) x(id) join public.sea_waters a on a.id = x.id, unnest(a.near) y(id) join public.sea_waters b on b.id = y.id
    where w.id = $1 and a.kind = 2 and b.kind = 2 and b.id <> w.id order by 1, 2 limit 1`, [p.water]);
  await always('sail');
  await p.call('ship_sail', { p_ship: p.ship, p_route: [way.a, way.b] });
  await sql(`update public.ships set arrives_at = now() - interval '1 second' where id = $1`, [p.ship]);
  await p.call('sync');
  let b = await p.call('sea_battle');
  assert.deepEqual([b.status, b.mine, b.st.d, b.away], ['active', false, 2, false]);
  await set(p, { fc: 1, d: 1, plan: 'chase', mh: 90 });
  b = await p.call('sea_order', { p_turn: 1, p_orders: { guns: 'grape' } });
  assert.deepEqual([b.status, b.st.end, b.loot.on], ['over', 'struck', true]);
  const s = await ship(p);
  assert.deepEqual([s.state, s.to_water], ['sailing', way.b]);
  assert.equal((await p.hero()).action, 'sail');
});

test('boarding is a real fight on their deck: won, and the ship is taken; lost, and the ropes are cut', async () => {
  await always('sail');
  const f = await hero('Boarder'), p = await captain('Stormer', { crew: [f] });
  await p.call('sea_attack');
  await set(p, { d: 0, fc: 20, plan: 'boardme' });
  await p.call('sea_order', { p_turn: 1, p_orders: { board: 'board', deck: 'brace' } });
  let b = await f.call('sea_order', { p_turn: 1, p_orders: { guns: 'grape' } });
  assert.deepEqual([b.status, b.fighting], ['boarding', true]);
  assert.deepEqual([(await p.hero()).action, (await f.hero()).action], ['fight', 'fight']);
  let ps = await p.call('party_state');
  assert.ok(ps.fight, 'the fight is shown like that of a party');
  await sql(`update public.party_fights set monster_hp = 1 where id = $1`, [b.fight]);
  await sql(`update public.battles set monster_hp = 1 where group_id = $1`, [b.fight]);
  for (let i = 0; i < 12 && (await one(`select status from public.party_fights where id = $1`, [b.fight])).status === 'active'; i++) for (const o of [p, f]) await o.call('fight_action', { p_action: 'attack' }).catch(() => {});
  assert.equal((await one(`select status from public.party_fights where id = $1`, [b.fight])).status, 'won');
  b = await p.call('sea_battle');
  assert.deepEqual([b.status, b.st.end], ['over', 'taken']);
  assert.ok(Object.keys(b.loot.res).length === 3);
  assert.deepEqual([(await p.hero()).action, (await f.hero()).action, (await ship(p)).state], [null, null, 'anchored']);

  const q = await captain('Thrown');
  await sql(`select public.sea_begin($1, 'corsair_brig', 40, 'Red Widow', now(), true)`, [q.ship]);
  await set(q, { d: 0, fc: 60, plan: 'grape' });
  b = await q.call('sea_order', { p_turn: 1, p_orders: { board: 'board' } });
  assert.equal(b.status, 'boarding');
  await sql(`update public.battles set hero_hp = 1 where group_id = $1`, [b.fight]);
  for (let i = 0; i < 40 && (await one(`select status from public.party_fights where id = $1`, [b.fight])).status === 'active'; i++) await q.call('fight_action', { p_action: 'guard' }).catch(() => {});
  assert.equal((await one(`select status from public.party_fights where id = $1`, [b.fight])).status, 'lost');
  b = await q.call('sea_battle');
  assert.deepEqual([b.status, b.st.d, b.st.turn], ['active', 1, 2]);
  assert.ok(b.st.mc < 40 && b.st.fc <= 60);
  assert.equal((await q.hero()).action, 'sail');
});

test('only what the players may call is open to them, and nobody reads the battles behind the scenes', async () => {
  const p = await captain('Curious');
  for (const [fn, args] of [['sea_begin', { sid: p.ship, p_foe: 'kraken', p_level: 1, p_name: 'x', t: new Date().toISOString(), p_mine: true }], ['sea_finish', { bid: 1, t: new Date().toISOString() }], ['sea_play', { st: {}, o: {} }], ['ship_towed', { sid: p.ship, t: new Date().toISOString(), p_why: 'x' }]]) {
    await assert.rejects(p.call(fn, args), /permission denied|not found|could not find/i, fn);
  }
  assert.equal((await one(`select count(*)::int n from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relname in ('sea_battles', 'sea_foes', 'sea_names', 'ship_guns', 'ship_gun_natures') and c.relrowsecurity`)).n, 5);
  await p.call('ship_mood', { p_ship: p.ship, p_mood: 'fight' });
  assert.equal((await p.call('ship_state')).ships[0].mood, 'fight');
  await fails(p.call('ship_mood', { p_ship: p.ship, p_mood: 'sulk' }), 'e_ship_unknown');
  const cat = await p.call('ship_catalog');
  assert.deepEqual([cat.guns.length, cat.gun_natures.length, cat.foes.length], [3, 18, 8]);
});

test('the window says what will happen: the same rules and sums as the server', async () => {
  const { answer, cannot, distanceAfter, mended, ORDERS, POSTS, volley } = await import('../../src/lib/seabattle.ts');
  await sql(`create or replace function public.rnd() returns double precision language sql volatile as $$ select 0.5::double precision $$`);
  let seed = 7;
  const r = (n) => { seed = (seed * 48271) % 2147483647; return seed % n; }, pick = (a) => a[r(a.length)];
  const plans = ['chase', 'round', 'chain', 'grape', 'boardme', 'patch', 'rise', 'grab', 'crush', 'wave', 'ink', 'ram', 'shell', 'snap', 'spit', 'bite', 'dive', 'breach', 'sing', 'maw'];
  const metals = [{}, { dmg: 0.06 }, { clear: 1, dmg: 0.02 }, { round: 0.12 }, { far: 0.14 }, { first: 0.5 }, { chain: 0.16 }, { grape: 0.16 }, { side: 0.15 }, { near: 0.12 }, { blind: 0.08 }];
  let refused = 0, seen = 0;
  for (let i = 0; i < 240; i++) {
    const beast = r(2) === 1, plan = pick(plans.slice(beast ? 6 : 0, beast ? undefined : 6)), d = r(4);
    const st = { d, turn: 1 + r(3), mh: 90, ms: 80, mc: 40, m0: 43, fh: 150, fs: 90, fc: 60, xh: 170, xs: 100, xc: 66, ink: r(4) === 0, dive: r(5) === 0, shell: r(5) === 0, held: beast && d === 0 && r(2) === 0, hook: false, burn: 0, sleep: r(4) === 0, save: false,
      give: 0.8 + r(50) / 100, take: 0.7 + r(60) / 100, pace: 1, might: 1.4, sort: beast ? 'beast' : 'corsair', foe: beast ? 'kraken' : 'corsair_brig', name: 'It', plan, far: r(8) ? [1.3, 1.15, 0.9, 0.6] : null, fx: pick(metals),
      sk: { helm: r(20) / 100, guns: r(20) / 100, deck: r(20) / 100, board: r(20) / 100 }, end: null, log: [] };
    const o = {};
    for (const p of POSTS) {
      for (const x of ORDERS[p]) {
        const no = (await one(`select public.sea_cannot($1::jsonb, $2, $3) x`, [JSON.stringify(st), p, x])).x;
        assert.equal(cannot(st, p, x), no, `${p} ${x} at ${d}, ${st.sort}`);
        if (no) refused++;
      }
      o[p] = pick(ORDERS[p].filter((x) => !cannot(st, p, x) && x !== 'board')) ?? 'round';
    }
    const v = (await one(`select public.sea_play($1::jsonb, $2::jsonb) x`, [JSON.stringify(st), JSON.stringify(o)])).x;
    const say = (...k) => v.log.filter((l) => k.includes(l.k)).reduce((s, l) => s + Number(l.p[0]), 0), near = (a, b, what) => assert.ok(Math.abs(a - b) <= 1.01, `${what}: ${a}, the window says ${b} (${JSON.stringify({ st, o })})`);
    if (v.end) continue;
    seen++;
    if (st.far) near(say('l_sea_round', 'l_sea_round_b', 'l_sea_chain', 'l_sea_chain_b', 'l_sea_grape', 'l_sea_grape_b'), volley(st, o, o.guns, st.sk), 'the volley');
    const h = answer(st, o, st.sk);
    near(say('l_sea_lost_hull'), h.hull, 'hull'); near(say('l_sea_lost_sails'), h.sails, 'sails'); near(say('l_sea_lost_crew'), h.crew, 'crew');
    near(say('l_sea_fix', 'l_sea_mend'), mended(st, o.deck, st.sk), 'the deck');
    if (!['chase', 'rise', 'dive', 'grab', 'ram', 'flee', 'maw'].includes(plan)) assert.equal(v.d, distanceAfter(st, o), 'the distance');
  }
  assert.ok(refused > 200 && seen > 200, `${refused} refused, ${seen} compared`);
});
