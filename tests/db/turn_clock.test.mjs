// v0.22.24: no knockout before you can act, the turn clock (2 s - 30 s), monsters that come to help,
// switching targets, and Auto-Battle fights that take time.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, playFight, turnClock } from './helpers.mjs';

useDb();

const codes = (b) => b.log.map((l) => l.k).filter(Boolean);
const tune = (key, val) => sql(`update public.combat_tune set val = $2 where key = $1`, [key, val]);
const battleRow = async (p) => (await sql(`select * from public.battles where character_id = $1 order by id desc limit 1`, [p.heroId]))[0];

async function hero(name, level = 8) {
  const p = await Player.create(name);
  await sql(`update public.characters set class = 'warden', level = $2, str = 30, agi = 20, intellect = 15, vit = 30 where id = $1`, [p.heroId, level]);
  await sql(`update public.characters set hp = (select max_hp from public.char_stats($1)), hp_updated_at = now() where id = $1`, [p.heroId]);
  await p.moveTo('mossy_hollow');
  return p;
}

test('an ambusher that strikes first can wound but never knocks you out', async () => {
  const p = await hero('Lastbreath');
  await sql(`update public.characters set hp = 1, hp_updated_at = now(), action = 'fight', action_zone = 'mossy_hollow' where id = $1`, [p.heroId]);
  const [{ b }] = await sql(`select to_jsonb(public.battle_new($1, 'briarback_boar', 'manual', now(), true)) b`, [p.heroId]);
  assert.equal(b.status, 'active', 'the fight goes on');
  assert.ok(b.hero_hp >= 1);
  assert.ok(codes(b).includes('l_ambush_lv_leaps_at'));
  assert.ok(!codes(b).includes('l_fall'), 'no "You fall."');
  // The rest of the fight is fought as usual: the next blows can kill.
  const { battle } = await playFight(p, 'skip');
  assert.equal(battle.status, 'lost');
});

test('a win followed by an ambush leaves you on your feet with a fight to play', async () => {
  const p = await hero('Unlucky');
  await sql(`update public.characters set hp = 2, hp_updated_at = now() where id = $1`, [p.heroId]);
  // Every fresh kill draws an ambusher now.
  await sql(`alter function public.ambush_pick(uuid, text, numeric) rename to ambush_pick_real`);
  await sql(`create function public.ambush_pick(cid uuid, z text, f numeric) returns text language sql as $$ select 'briarback_boar'::text $$`);
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set monster_hp = 1, hero_hp = 2, distance = 0 where character_id = $1 and status = 'active'`, [p.heroId]);
  const won = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(won.status, 'won');
  const me = await p.call('get_my_state');
  assert.equal(me.battle.status, 'active', 'the ambush is a fight, not a defeat screen');
  assert.ok(me.battle.ambush);
  assert.ok(me.battle.hero_hp >= 1);
});

test('when the next of a pack steps up, it fights on from the flank and cannot knock you out that turn', async () => {
  const p = await hero('Packbane');
  await p.call('start_fight', { p_monster: 'thornrat' });
  // A helper already at the flank that hits like a falling tree, and the rat about to fall.
  await sql(`update public.battles set monster_hp = 1, distance = 0, hero = hero || '{"dodge": 0}'::jsonb,
               m_state = public.m_add_member(coalesce(nullif(m_state, '{}'::jsonb), '{"phase":1,"phases":1,"traits":[],"moves":[],"every":0}'::jsonb),
                 public.m_member((select m from public.monsters m where id = 'bramble_wolf'), 1, 0) || '{"in":true, "atk": 100000}'::jsonb, 0.6)
             where character_id = $1 and status = 'active'`, [p.heroId]);
  const before = await battleRow(p);
  const b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(b.status, 'active', 'no defeat in the turn of the kill');
  assert.equal(b.monster_name, 'Bramble Wolf');
  assert.ok(b.hero_hp < before.hero_hp / 10, `its blow landed all the same: ${before.hero_hp} -> ${b.hero_hp}`);   // 1, and what a hero recovers at the start of a turn
  assert.ok(codes(b).includes('l_falls_lv'));
  assert.ok(codes(b).includes('l_flanks_for'));
  assert.ok(!codes(b).includes('l_breath_sizes_up'));
  assert.equal(b.m_state.fresh, before.turn);
  // From the next turn on it fights as the one in front, and its blows can kill.
  const b2 = await p.call('fight_action', { p_action: 'guard' });
  assert.equal(b2.status, 'lost');
});

test('a turn cannot be shorter than the minimum', async () => {
  const p = await hero('Hasty');
  await turnClock(2);
  await p.call('start_fight', { p_monster: 'thornrat' });
  await assert.rejects(p.call('fight_action', { p_action: 'attack' }), (e) => e instanceof GameError && JSON.parse(e.details).k === 'e_turn_too_soon');
  await sql(`update public.battles set turn_at = now() - interval '3 seconds' where character_id = $1 and status = 'active'`, [p.heroId]);
  const b = await p.call('fight_action', { p_action: 'guard' });
  assert.equal(b.turn, 2);
  // Each new turn starts its own clock, and the answer carries it.
  const row = await battleRow(p);
  assert.equal(new Date(b.turn_at).getTime(), new Date(row.turn_at).getTime());
  const [{ ago }] = await sql(`select extract(epoch from now() - $1::timestamptz)::numeric ago`, [b.turn_at]);
  assert.ok(Number(ago) < 1, `the new turn began ${ago} s ago`);
  await assert.rejects(p.call('fight_action', { p_action: 'attack' }), /only just begun/);
});

test('a turn cannot be longer than the maximum: time is up, you fight on instinct', async () => {
  const p = await hero('Dreamer');
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set turn_at = now() - interval '65 seconds', monster_hp = monster_max_hp * 50, monster_max_hp = monster_max_hp * 50
             where character_id = $1 and status = 'active'`, [p.heroId]);
  const start = await battleRow(p);
  const b = await p.call('fight_action', { p_action: 'tick' });
  const lines = b.log.filter((l) => l.k === 'l_time_up_instinct');
  assert.equal(lines.length, 2, 'two whole turns ran out');
  assert.equal(b.turn, start.turn + 2);
  // The new turn began when the last one ran out, not now.
  const left = new Date(b.turn_at).getTime() + 30_000 - Date.now();
  assert.ok(left > 20_000 && left <= 25_500, `${left} ms left`);
  // A click that arrives after the deadline is not used for the next turn.
  await sql(`update public.battles set turn_at = now() - interval '31 seconds' where character_id = $1 and status = 'active'`, [p.heroId]);
  const c = await p.call('fight_action', { p_action: 'flee' });
  assert.equal(c.status, 'active');
  assert.equal(c.turn, b.turn + 1);
  assert.equal(c.log.filter((l) => l.k === 'l_time_up_instinct').length, 3);
});

test('a fight left open while away is finished on instinct by sync', async () => {
  const p = await hero('Wanderoff');
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set turn_at = now() - interval '2 hours' where character_id = $1 and status = 'active'`, [p.heroId]);
  const me = await p.call('sync');
  const b = await battleRow(p);
  assert.notEqual(b.status, 'active');
  assert.ok(codes(b).includes('l_time_up_instinct'));
  assert.notEqual(me.character.action, 'fight');
});

test('another monster of the place can come to help, and you can turn on it', async () => {
  const p = await hero('Beset');
  await tune('aid_chance', 1);
  await tune('aid_max', 1);
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set monster_hp = monster_max_hp * 40, monster_max_hp = monster_max_hp * 40, distance = 0
             where character_id = $1 and status = 'active'`, [p.heroId]);
  let b;
  for (let i = 0; i < 4; i++) b = await p.call('fight_action', { p_action: 'guard' });
  const heard = b.log.find((l) => l.k === 'l_aid_hears_fight');
  assert.ok(heard, 'a helper came');
  assert.equal(heard.t, 2, 'from turn 2 (v0.22.29)');
  assert.equal(b.m_state.aid, 1, 'only one helper');
  assert.equal(b.m_state.pack_n, 1);
  assert.ok(b.m_state.pack[0].in, 'it reached the flank');
  const helper = b.m_state.pack[0].name;
  const mainHp = b.monster_hp;

  // Turning on it is free: same turn, it is now in front, the rat waits at the flank with its wounds.
  const t = await p.call('fight_action', { p_action: 'target:0' });
  assert.equal(t.turn, b.turn);
  assert.equal(t.monster_name, helper);
  assert.ok(codes(t).includes('l_turn_on'));
  const rat = t.m_state.pack.find((e) => e.main);
  assert.equal(rat.hp, mainHp);
  assert.equal(rat.mx, b.monster_max_hp);
  assert.equal(t.m_state.main.name, 'Thornrat');
  await assert.rejects(p.call('fight_action', { p_action: 'target:5' }), /not reached you/);

  // Back to the rat: it keeps the health it had, and it is the one you attacked again.
  const back = await p.call('fight_action', { p_action: `target:${t.m_state.pack.indexOf(rat)}` });
  assert.equal(back.monster_name, 'Thornrat');
  assert.equal(back.monster_hp, mainHp);
  assert.equal(back.monster_max_hp, b.monster_max_hp);
  assert.equal(back.m_state.main, undefined);

  // Win the fight: both fall, the helper pays on top.
  await sql(`update public.battles set monster_hp = 1 where character_id = $1 and status = 'active'`, [p.heroId]);
  await sql(`update public.battles set m_state = jsonb_set(m_state, '{pack,0,hp}', '1') where character_id = $1 and status = 'active'`, [p.heroId]);
  const { battle } = await playFight(p);
  assert.equal(battle.status, 'won');
  assert.ok(Number(battle.m_state.pack_xp) > 0);
});

test('monsters do not come to help a new hero or in the first turns', async () => {
  const p = await hero('Fresh', 2);
  await tune('aid_chance', 1);
  await p.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set monster_hp = monster_max_hp * 40, monster_max_hp = monster_max_hp * 40 where character_id = $1 and status = 'active'`, [p.heroId]);
  let b;
  for (let i = 0; i < 5; i++) b = await p.call('fight_action', { p_action: 'guard' });
  assert.ok(!codes(b).includes('l_aid_hears_fight'), 'not below level 3');
  // A level 3 hero: nobody comes in turn 1, someone does from turn 2.
  const q = await hero('Fresher', 3);
  await q.call('start_fight', { p_monster: 'thornrat' });
  await sql(`update public.battles set monster_hp = monster_max_hp * 40, monster_max_hp = monster_max_hp * 40 where character_id = $1 and status = 'active'`, [q.heroId]);
  for (let i = 0; i < 3; i++) b = await q.call('fight_action', { p_action: 'guard' });
  assert.ok(b.log.filter((l) => l.k === 'l_aid_hears_fight').every((l) => l.t >= 2));
  assert.ok(codes(b).includes('l_aid_hears_fight'));
});

test('Auto-Battle fights take 2 seconds a turn, and the next search starts after the fight', async () => {
  const p = await hero('Autobot');
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, 'thornrat', 100)
             on conflict (character_id, monster_id) do update set kills = 100`, [p.heroId]);
  await p.call('start_auto', { p_monster: 'thornrat' });
  await sql(`update public.characters set action_ends_at = now() - interval '5 seconds' where id = $1`, [p.heroId]);
  const ends0 = (await p.hero()).action_ends_at;
  await p.call('sync');
  const b = await battleRow(p);
  assert.equal(b.mode, 'auto');
  const secs = (new Date(b.ended_at) - new Date(b.started_at)) / 1000;
  assert.equal(secs, b.turn * 2);
  const h = await p.hero();
  assert.equal(new Date(h.action_started_at).getTime(), new Date(b.ended_at).getTime(), 'the search starts when the fight ends');
  assert.ok(new Date(h.action_started_at) > new Date(ends0));
});

test('party turns, duels and land battles share the same longest turn', async () => {
  const [r] = await sql(`select public.party_turn_secs(3) a, public.party_turn_secs(25) b, public.pvp_turn_secs() c, public.ct('turn_max')::int d`);
  assert.deepEqual([r.a, r.b, r.c, r.d], [30, 30, 30, 30]);
});
