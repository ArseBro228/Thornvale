// v0.40.8 Side by Side: a defeat costs once and says where the hero wakes; a party does not stand still for a hero who is
// not there; healing power reaches everybody a heal reaches.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const WOLF = 'bramble_wolf', HOLLOW = 'mossy_hollow', FAR = 'kp_hollow_wildlands', TOWN = 'v_kl_hollow_wildlands';
const BIG = 100_000_000;

/** n heroes of level 14 with a lot of health and some gold, in one party (alone: no party). */
async function band(prefix, n, { zone = HOLLOW, level = 14, cls = 'warden' } = {}) {
  const ps = [];
  for (let i = 0; i < n; i++) ps.push(await Player.create(`${prefix}${String.fromCharCode(97 + i)}`));
  const ids = ps.map((p) => p.heroId);
  await sql(`update public.characters set class = $3, level = $4, str = 80, vit = 200, gold = 1000, location = $2, city_spot = null, watch_at = now() where id = any($1)`, [ids, zone, cls, level]);
  await sql(`select public.set_hp(id, 1000000) from unnest($1::uuid[]) id`, [ids]);
  if (n > 1) {
    const [{ id }] = await sql(`insert into public.parties (leader_id) values ($1) returning id`, [ids[0]]);
    await sql(`insert into public.party_members (party_id, character_id, joined_at) select $1, x.id, now() + x.o * interval '1 second' from unnest($2::uuid[]) with ordinality x(id, o)`, [id, ids]);
  }
  return ps;
}
const monsterOf = (zone) => one(`select m.id from public.monsters m join public.zones z on z.id = $1 where m.zone_id in (z.id, z.roam) and m.kind = 'normal' and cardinality(m.tricks) = 0 and m.phase2 is null order by m.level limit 1`, [zone]);
const fightOf = async (p) => (await sql(`select g.* from public.party_fights g join public.battles b on b.group_id = g.id where b.character_id = $1 order by g.id desc limit 1`, [p.heroId]))[0];
const row = async (p) => (await sql(`select * from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];
const act = (p, a) => p.call('fight_action', { p_action: a });
const losses = async (p) => (await sql(`select body from public.adventure_log where character_id = $1 and kind = 'loss' order by id`, [p.heroId])).map((r) => r.body);
/** A party fight nobody can win or lose soon. */
async function start(ps, monster = WOLF) {
  await ps[0].call('party_start_fight', { p_monster: monster });
  const g = await fightOf(ps[0]);
  await sql(`update public.party_fights set monster_hp = ${BIG}, monster_max_hp = ${BIG}, monster_heavy = null, m_state = '{}' where id = $1`, [g.id]);
  await sql(`update public.battles set hero_hp = 1000000, hero_max_hp = 1000000, swings_left = 1, swings_total = 1 where group_id = $1`, [g.id]);
  return Number(g.id);
}
const past = (gid, ago) => sql(`update public.party_fights set turn_ends_at = now() - $2::interval where id = $1`, [gid, ago]);
/** The strike of this turn fells that hero (and nobody else). */
async function fell(ps, victim) {
  const gid = (await fightOf(ps[0])).id;
  await sql(`update public.battles set hero_hp = 1, shield = 0, swings_left = 0, monster_atk = 100000, hero = hero || '{"dodge": 0, "block": 0}' where group_id = $1 and character_id = $2`, [gid, victim.heroId]);
  await sql(`update public.battles set hero_hp = 100000000, hero_max_hp = 100000000 where group_id = $1 and character_id <> $2`, [gid, victim.heroId]);
  for (let i = 0; i < 25 && (await row(victim)).status === 'active'; i++) {
    for (const p of ps) if ((await row(p)).swings_left > 0 && (await row(p)).status === 'active') await act(p, 'skip');
  }
  assert.equal((await row(victim)).status, 'lost');
}
async function loseAlone(p, zone) {
  await p.call('start_fight', { p_monster: await monsterOf(zone) });
  await sql(`update public.battles set hero_hp = 1, shield = 0, distance = 0, monster_atk = 100000, monster_hp = ${BIG}, monster_max_hp = ${BIG}, hero = hero || '{"dodge": 0, "block": 0}' where character_id = $1 and status = 'active'`, [p.heroId]);
  let b;
  for (let i = 0; i < 20 && b?.status !== 'lost'; i++) b = await act(p, 'skip');
  assert.equal(b.status, 'lost');
  return b;
}

for (const night of [false, true]) test(`a defeat ${night ? 'at night' : 'by day'} costs once, is one line and says where the hero wakes`, async () => {
  await clime({ on: true, night });
  const [p] = await band(night ? 'Nightloss' : 'Dayloss', 1, { zone: FAR });
  const b = await loseAlone(p, FAR);
  assert.equal(b.gold, -100);
  assert.equal(b.h_state.wake, TOWN);
  for (let i = 0; i < 2; i++) {
    const s = await p.call('sync');
    assert.deepEqual([s.character.gold, s.character.location], [900, TOWN]);
    assert.ok(s.hp >= 1);
  }
  const l = await losses(p);
  assert.equal(l.length, 1, l.join('\n'));
  assert.match(l[0], /beat you\. You drop 100 gold and wake at the hearth of /);
});

test('whoever falls to the dark right after a defeat has paid already', async () => {
  await clime({ on: true, night: true });
  const [p] = await band('Paidonce', 1, { zone: FAR });
  await loseAlone(p, FAR);
  await sql(`update public.characters set location = $2, hp = 0, hp_updated_at = now(), watch_at = now() where id = $1`, [p.heroId, FAR]);
  let s = await p.call('sync');
  assert.deepEqual([s.character.gold, s.character.location], [900, TOWN]);
  await sql(`update public.battles set ended_at = now() - interval '11 minutes' where character_id = $1`, [p.heroId]);
  await sql(`update public.characters set location = $2, hp = 0, hp_updated_at = now(), watch_at = now() where id = $1`, [p.heroId, FAR]);
  s = await p.call('sync');
  assert.equal(s.character.gold, 855, 'later the dark takes its usual twentieth');
});

test('Hearthmoor Isle takes no gold, and a dungeon lets a beaten hero lie at its mouth', async () => {
  await clime({ on: true, night: true });
  const [p] = await band('Islandloss', 1);
  await loseAlone(p, HOLLOW);
  let s = await p.call('sync');
  assert.equal(s.character.gold, 1000);
  assert.equal((await losses(p)).length, 1);
  const [d] = await sql(`select d.id, d.entry, (select m.id from public.monsters m where m.zone_id = z.id and m.kind = 'normal' limit 1) m, z.id zone
     from public.dungeons d join public.zones z on z.dungeon = d.id and z.floor = 1 where public.zone_gloom(d.entry) > 0 order by d.id limit 1`);
  const [q] = await band('Deeploss', 1, { zone: d.zone, level: 60 });
  await loseAlone(q, d.zone);
  for (let i = 0; i < 2; i++) { s = await q.call('sync'); assert.deepEqual([s.character.location, s.character.gold], [d.entry, 900]); }
  assert.ok(s.hp >= 1);
  assert.ok(!(await losses(q)).some((x) => /dark beyond/.test(x)));
});

test('a fallen member lies where they fell while the party fights, and wakes at the hearth when it is over', async () => {
  await clime({ on: true, night: true });
  const ps = await band('Lying', 3, { zone: FAR, level: 60 }), [a, b, c] = ps;
  const gid = await start(ps, await monsterOf(FAR));
  await fell(ps, b);
  for (let i = 0; i < 2; i++) {
    const s = await b.call('sync');
    assert.deepEqual([s.character.location, s.character.gold, s.hp], [FAR, 900, 0]);
  }
  // still told how the others fare, long after the own fall
  await sql(`update public.battles set ended_at = now() - interval '1 hour' where character_id = $1`, [b.heroId]);
  let st = await b.call('party_state');
  assert.deepEqual([st.fight.status, st.fight.mine.status, st.fight.mine.h_state.wake], ['active', 'lost', TOWN]);
  await sql(`update public.party_fights set monster_hp = 1, m_state = '{}' where id = $1`, [gid]);
  await sql(`update public.battles set monster_atk = 0, hero_hp = hero_max_hp where group_id = $1 and status = 'active'`, [gid]);
  for (let i = 0; i < 20 && (await fightOf(a)).status === 'active'; i++) for (const p of [a, c]) if ((await fightOf(a)).status === 'active' && (await row(p)).swings_left > 0) await act(p, 'attack');
  assert.equal((await fightOf(a)).status, 'won');
  const s = await b.call('sync');
  assert.deepEqual([s.character.location, s.character.gold], [TOWN, 900]);
  const l = await losses(b);
  assert.equal(l.length, 1, l.join('\n'));
  assert.match(l[0], /you drop 100 gold\. You lie where you fell until the fight is over, then you wake at the hearth of/);
  st = await b.call('party_state');
  assert.deepEqual([st.fight.status, st.fight.mine.h_state.wake, st.fight.mine.h_state.lie], ['won', TOWN, undefined]);
  assert.equal((await a.hero()).location, FAR, 'those who stood stay where they won');
});

test('a fallen member who got up by themselves is not carried anywhere', async () => {
  await clime({ on: true, night: false });
  const ps = await band('Risen', 3, { zone: FAR, level: 60 }), [a, b] = ps;
  const gid = await start(ps, await monsterOf(FAR));
  await fell(ps, b);
  await sql(`select public.set_hp($1, 500)`, [b.heroId]);
  await sql(`select public.party_finish(g, 'won') from public.party_fights g where id = $1`, [gid]);
  assert.equal((await b.hero()).location, FAR);
  assert.equal((await row(b)).h_state.wake, undefined);
  assert.equal((await fightOf(a)).status, 'won');
});

test('heals and shields for the party count healing power', async () => {
  const ps = await band('Healer', 3, { cls: 'priest' }), [a, b] = ps;
  const gid = await start(ps);
  const [mend] = await sql(`select id, heal_pct::float8 h, shield_pct::float8 s from public.skills where party and heal_pct > 0 and mult = 0 and shield_pct = 0 order by min_level limit 1`);
  const [wall] = await sql(`select id, shield_pct::float8 s from public.skills where party and shield_pct > 0 and heal_pct = 0 and mult = 0 order by min_level limit 1`);
  const cast = async (id, pow) => {
    await sql(`update public.battles set hero = hero || jsonb_build_object('heal_pow', $2::numeric), hero_max_hp = 10000, hero_hp = 100, shield = 0, h_state = '{}' where group_id = $1`, [gid, pow]);
    await sql(`select public.battle_use_skill_v0188(b, s) from public.battles b, public.skills s where b.character_id = $1 and b.status = 'active' and s.id = $2`, [a.heroId, id]);
    return row(b);
  };
  assert.equal((await cast(mend.id, 0)).hero_hp - 100, Math.round(10000 * mend.h));
  assert.equal((await cast(mend.id, 0.8)).hero_hp - 100, Math.round(10000 * mend.h * 1.8));
  assert.equal((await cast(wall.id, 0)).shield, Math.round(10000 * wall.s));
  assert.equal((await cast(wall.id, 0.8)).shield, Math.round(10000 * wall.s * 1.8));
  // an order of a Marshal
  const x = Number(await one(`select public.ct('order_shield')`));
  for (const pow of [0, 0.5]) {
    await sql(`update public.battles set hero = hero || jsonb_build_object('heal_pow', $2::numeric), hero_max_hp = 10000, hero_hp = 100, shield = 0, h_state = '{}' where group_id = $1`, [gid, pow]);
    await sql(`select public.order_do(b, 'shields', 'all') from public.battles b where b.character_id = $1 and b.status = 'active'`, [a.heroId]);
    assert.equal((await row(b)).shield, Math.round(10000 * x * (1 + pow)));
  }
  // and against the Briar King the hero's own heal
  assert.match(await one(`select prosrc from pg_proc where proname = 'attack_boss'`), /heal_power'\) \+ st\.heal_pow/);
});

test('the others wait two long turns for a hero who is not there, and then no more', async () => {
  const ps = await band('Absent', 3), [a, b, c] = ps;
  const gid = await start(ps);
  const turn = async () => (await fightOf(a)).turn;
  for (const [n, away] of [[1, false], [2, true]]) {
    const t = await turn();
    await act(a, 'skip'); await act(b, 'skip');
    assert.equal(await turn(), t, `turn ${n}: they wait`);
    await past(gid, '1 second');
    const st = await a.call('party_state');
    assert.equal(st.fight.turn, t + 1);
    assert.deepEqual(st.fight.heroes.map((h) => h.away), [false, false, away]);
  }
  for (let i = 0; i < 3; i++) {
    const t = await turn();
    await act(a, 'skip');
    assert.equal(await turn(), t, 'for one who is there they still wait');
    await act(b, 'skip');
    assert.equal(await turn(), t + 1, 'instinct has played the third at once');
  }
  assert.equal((await fightOf(a)).log.filter((l) => l.k === 'l_party_away').length, 1, 'said once');
  // back again: the first own act counts, and from then on they are waited for
  await act(c, 'guard');
  const t = await turn();
  assert.equal((await row(c)).h_state.away, undefined);
  await act(a, 'skip'); await act(b, 'skip');
  assert.equal(await turn(), t + 1);
  await act(a, 'skip'); await act(b, 'skip');
  assert.equal(await turn(), t + 1);
});

test('with nobody there, the clock goes on and nothing is hurried', async () => {
  const ps = await band('Allgone', 2), gid = await start(ps);
  await past(gid, '1 second'); await ps[0].call('party_state');
  await past(gid, '1 second'); await ps[0].call('party_state');
  const t = (await fightOf(ps[0])).turn;
  assert.ok((await sql(`select public.hero_away(h_state) w from public.battles where group_id = $1`, [gid])).every((r) => r.w));
  await ps[0].call('party_state');
  assert.equal((await fightOf(ps[0])).turn, t);
  await past(gid, '1 second'); await ps[0].call('sync');
  assert.equal((await fightOf(ps[0])).turn, t + 1);
});

test('instinct in a party follows the Auto-Battle settings of the hero', async () => {
  const ps = await band('Instinct', 2), gid = await start(ps);
  await sql(`insert into public.monster_records (character_id, monster_id, auto_style) values ($1, $2, '{"heal_below": 90, "skill": false}') on conflict (character_id, monster_id) do update set auto_style = excluded.auto_style`, [ps[1].heroId, WOLF]);
  await sql(`update public.battles set hero_hp = 500000, bandages = 1 where group_id = $1`, [gid]);
  // an announced crushing blow is met with Defend
  await sql(`update public.party_fights set monster_heavy = 1 where id = $1`, [gid]);
  await sql(`update public.battles set monster_heavy = 1 where group_id = $1`, [gid]);
  await past(gid, '1 second'); await ps[0].call('party_state');
  assert.ok((await fightOf(ps[0])).log.some((l) => l.n === ps[1].heroId && /uses a Bandage|binds/.test(l.x)), 'binds wounds below 90%');
  await sql(`update public.battles set hero_hp = hero_max_hp where group_id = $1`, [gid]);
  await past(gid, '1 second'); await ps[0].call('party_state');
  const g = await fightOf(ps[0]);
  assert.ok(g.log.some((l) => l.t === g.turn - 1 && l.n === ps[1].heroId && l.k === 'l_defend'), JSON.stringify(g.log.slice(-8)));
});

test('a fight left for hours is caught up by a look at it, and by the background work when nobody looks', async () => {
  const ps = await band('Leftalone', 2);
  let gid = await start(ps);
  await past(gid, '8 hours');
  for (let i = 0; i < 60 && (await fightOf(ps[0])).status === 'active'; i++) await ps[i % 2].call(i % 3 ? 'party_state' : 'sync');
  let g = await fightOf(ps[0]);
  assert.equal(g.status, 'fled', 'it lost interest when its turns were over');
  assert.equal((await ps[1].hero()).action, null);

  gid = await start(ps);
  await past(gid, '10 minutes');
  const t = (await fightOf(ps[0])).turn;
  for (let i = 0; i < 10; i++) await sql(`select public.party_fights_late()`);
  g = await fightOf(ps[0]);
  assert.equal(g.turn, t + 21, 'twenty turns of half a minute and the one that ran out');
  assert.ok(await one(`select turn_ends_at > now() + interval '25 seconds' from public.party_fights where id = $1`, [gid]), 'the turn that runs now has its whole time');
});

test('twenty heroes who come back do not keep a request busy for more than a moment', async () => {
  const ps = await band('Crowded', 20), gid = await start(ps);
  await past(gid, '8 hours');
  const t0 = Date.now();
  await ps[0].call('party_state');
  const ms = Date.now() - t0, g = await fightOf(ps[0]);
  assert.ok(g.turn > 1);
  if (process.env.SHOW) console.log(ms, 'ms', g.turn - 1, 'turns');
  assert.ok(ms < 3000, `${ms} ms for ${g.turn - 1} turns`);
  assert.ok(await one(`select turn_ends_at <= now() from public.party_fights where id = $1`, [gid]), 'and the rest is still owed');
});

test('a click that comes after the time ran out is not spent on the next turn', async () => {
  const ps = await band('Lateclick', 2), gid = await start(ps);
  await act(ps[1], 'skip');
  await past(gid, '1 second');
  const b = await act(ps[0], 'guard'), g = await fightOf(ps[0]);
  assert.equal(g.turn, 2);
  assert.deepEqual([b.guarding, b.swings_left > 0, b.h_state.away], [false, true, undefined]);
  assert.ok(!g.log.some((l) => l.t === 2 && l.n === ps[0].heroId && l.k === 'l_defend'));
});

test('spoils of a monster whose name begins with "The"', async () => {
  const [p] = await band('Spoils', 1);
  for (let k = 0; k < 8; k++) {
    await sql(`update public.characters set action = null where id = $1`, [p.heroId]);
    await p.call('start_fight', { p_monster: WOLF });
    await sql(`update public.battles set monster_name = 'The Shift Boss', monster_hp = 1, distance = 0, monster_level = 40 where character_id = $1 and status = 'active'`, [p.heroId]);
    for (let i = 0; i < 20 && (await row(p)).status === 'active'; i++) await act(p, 'attack');
    assert.equal((await row(p)).status, 'won');
  }
  const l = (await sql(`select body from public.adventure_log where character_id = $1 and kind = 'loot'`, [p.heroId])).map((r) => r.body);
  assert.ok(l.some((x) => /^You (gather|take) .* from The Shift Boss\.$/.test(x)), l.join('\n'));
  assert.ok(!l.some((x) => /the The/.test(x)));
});

test('a call for help takes the shared row before the hero\'s own', async () => {
  const src = await one(`select prosrc from pg_proc where proname = 'call_for_help'`);
  assert.ok(src.indexOf('from public.party_fights where id = (select group_id') < src.indexOf('from public.battles where character_id = c.id and status = \'active\' for update'));
  const ps = await band('Caller', 2); await start(ps);
  assert.equal((await ps[0].call('call_for_help')).status, 'active');
  assert.equal((await fightOf(ps[0])).open_help, true);
});
