// v0.45.0: the blunderbuss fires five pellets. Each is its own hit with its own damage; together they are the one blow of before.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const PELLETS = /\(pellets: ([\d!+ ]+)\)/;
const pellets = (x) => PELLETS.exec(x)?.[1].split(' + ').map((s) => parseInt(s, 10));
const sum = (a) => a.reduce((x, y) => x + y, 0);

async function gunner(name, gun = 'shop_blunderbuss_7', loaded = true) {
  const p = await Player.create(name);
  await sql(`update public.characters set level = 30, class = 'warden', role = (select role from public.subclasses where class = 'warden' order by role limit 1),
      str = 500, dex = 500, agi = 500, intellect = 500 where id = $1`, [p.heroId]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select $1, id, public.prof_xp_for(100) from public.proficiencies
      on conflict (character_id, prof_id) do update set xp = excluded.xp`, [p.heroId]);
  const [{ id }] = await sql(`insert into public.inventory (character_id, item_id) values ($1, $2) returning id`, [p.heroId, gun]);
  await p.call('equip_item', { p_inventory_id: id, p_slot: null });
  if (loaded) await sql(`select public.arrows_add($1, 'shot_rough', 500)`, [p.heroId]);
  return p;
}
const gear = async (p) => (await sql(`select public.gear_info($1) g`, [p.heroId]))[0].g;
/** A fight with a rat that does not fall, and the row of it. */
async function fight(p) {
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' });
  const [{ id }] = await sql(`update public.battles set monster_hp = 100000000, monster_max_hp = 100000000, distance = 1 where character_id = $1 and status = 'active' returning id`, [p.heroId]);
  return id;
}

test('only a loaded blunderbuss has pellets', async () => {
  assert.equal((await gear(await gunner('Scatter'))).pellets, 5);
  assert.equal((await gear(await gunner('Dry', 'shop_blunderbuss_7', false))).pellets, undefined);
  assert.equal((await gear(await gunner('Long', 'shop_musket_7'))).pellets, undefined);
});

test('a shot is five hits whose damage adds up, and one piece of ammunition', async () => {
  const p = await gunner('Scatter');
  const id = await fight(p);
  await sql(`update public.battles set hero = jsonb_set(hero, '{gear,stun}', '0') #- '{gear,double}' where id = $1`, [id]);
  const b = await p.call('fight_action', { p_action: 'attack' });
  const line = b.log.find((l) => l.k === 'l_hit' && l.x.startsWith('You fire'));
  const each = pellets(line.x);
  assert.equal(each.length, 5, line.x);
  assert.equal(sum(each), line.p[1], line.x);
  const [row] = await sql(`select hits, monster_hp, monster_max_hp, h_state ? 'gun' as gun from public.battles where id = $1`, [id]);
  assert.equal(row.gun, false);
  assert.equal(row.hits, b.log.filter((l) => l.k === 'l_hit').length, 'one hit, one shot, however many pellets');
});

test('on average the pellets do what the one blow did, and critical hits are counted as often', async () => {
  const p = await gunner('Scatter');
  const id = await fight(p);
  await sql(`update public.battles set hero = jsonb_set(hero, '{crit}', '0.3') where id = $1`, [id]);
  const mean = async (fn) => (await sql(`select avg((x).dmg_dealt - (x).seen)::float d, avg((x).crits)::float c from
      (select public.${fn}(b, 1, false, 'x', 'physical') x2, b.dmg_dealt seen0 from public.battles b, generate_series(1, 2000) where b.id = $1) q,
      lateral (select (q.x2).dmg_dealt, q.seen0 seen, (q.x2).crits) x`, [id]))[0];
  const one = await mean('battle_hit'), five = await mean('battle_shot');
  assert.ok(Math.abs(five.d / one.d - 1) < 0.04, `damage ${five.d} against ${one.d}`);
  assert.ok(Math.abs(five.c - one.c) < 0.04, `critical hits ${five.c} against ${one.c}`);
});

test('a weapon skill fires pellets, a spell does not', async () => {
  const p = await gunner('Scatter');
  const id = await fight(p);
  await sql(`update public.battles set mana = 100000, max_mana = 100000 where id = $1`, [id]);
  const used = async (kind) => (await sql(`with s as (select * from public.skills where kind = $2 and mult > 0 and hits <= 1 order by id limit 1)
      select (public.battle_use_skill_core(b, s)).log as log from public.battles b, s where b.id = $1`, [id, kind]))[0].log;
  assert.match(JSON.stringify(await used('physical')), PELLETS);
  assert.doesNotMatch(JSON.stringify(await used('magic')), PELLETS);
});

test('in the ring the shot lists its pellets and they add up to the health lost', async () => {
  const a = await gunner('Scatter'), c = await gunner('Other', 'shop_musket_7');
  const f = [];
  for (const [p, side] of [[a, 'a'], [c, 'b']]) {
    const [{ x }] = await sql(`select public.pvp_fighter_live($1, $2) x`, [p.heroId, side]);
    f.push({ ...x, hp: 1000000, max: 1000000, dodge: 0, block: 0, shield: 0, thorns: 0 });
  }
  assert.equal(f[0].pellets, 5);
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
      values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3, '[]') returning id`,
    [a.heroId, c.heroId, JSON.stringify({ f, order: [0, 1], pos: 0, round: 2, dist: 2, actor: 0 })]);
  const [{ st, log }] = await sql(`select (x).state st, (x).log log from (select public.pvp_shot(p, 0, 1, 1, false, 'Scatter fires at', 'physical') x from public.pvp_fights p where id = $1) q`, [id]);
  const line = log.find((l) => l.x.startsWith('Scatter fires at'));
  const each = pellets(line.x);
  assert.equal(each.length, 5, line.x);
  assert.equal(sum(each), 1000000 - st.f[1].hp, line.x);
  assert.equal(st.f[0].hits, 1);
  assert.equal(st.f[0].gun, null);
});

test('an unbreakable monster caps each pellet on its own', async () => {
  const p = await gunner('Scatter');
  const id = await fight(p);
  // The blow is about 40% of the monster, far above the cap of 12%; each pellet is about 8% and stands against it alone.
  await sql(`update public.battles set hero = jsonb_set(hero, '{atk}', '40000000'), m_state = '{"traits": ["unbreakable"]}' where id = $1`, [id]);
  const dealt = async (fn) => (await sql(`select (public.${fn}(b, 1, false, 'x', 'physical')).dmg_dealt - b.dmg_dealt as d from public.battles b where b.id = $1`, [id]))[0].d;
  const one = await dealt('battle_hit'), five = await dealt('battle_shot');
  assert.ok(five > one * 1.4, `${five} against ${one}`);
});
