// v0.42.0 (migration 0323): test heroes that live on the server move with the heartbeats of the players, not with a job of their own.
// Every scene is played the way the game plays it: the player's pulse() travels in play(). The clock of a transaction stands still, so
// `later(seconds)` moves the times of the heroes back instead of waiting.
import test from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, sql, Player } from './helpers.mjs';

useDb();

const PLACE = 'mossy_hollow';
const one = async (q, p) => Object.values((await sql(q, p))[0] ?? {})[0];
let n = 0;
/** A request that only asks: the heartbeat, and whatever else is wanted with it. */
const beat = (p, more = []) => p.call('play', { p: JSON.stringify({ i: 'tab-1', n: ++n, t: Date.now(), c: [{ f: 'pulse' }, ...more] }) });
/** A request a player waits for: an action with a sync, and the heartbeat behind them. */
const act = (p) => p.call('play', { p: JSON.stringify({ k: `beat-key-${String(++n).padStart(6, '0')}`, i: 'tab-1', n, t: Date.now(), c: [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 } }, { f: 'sync' }, { f: 'pulse' }] }) });

/** Heroes that live here, and a player beside them. `mode` as in the Test lab. */
async function scene(count = 1, mode = {}, place = PLACE) {
  await sql('update public.lab_switch set enabled = true where true');
  const boss = await Player.create('Beatboss');
  await sql(`insert into public.admins (user_id, added_by) values ($1, 'test')`, [boss.userId]);
  await boss.moveTo(place);
  const made = await boss.call('lab_spawn', { p_count: count, p_opts: { set: { level: 14, class: 'spread', role: 'auto', stats: 'auto', gear: 'auto', skills: 'auto', heal: true } } });
  const bots = made.map((m) => m.id);
  await boss.call('lab_live_set', { p_bots: bots, p_mode: { hunt: false, wander: false, answer: true, duels: false, chat: 'off', ...mode } });
  const p = await Player.create('Beatplayer');
  await p.moveTo(place);
  await sql(`update public.characters set level = 14, side = null, hp = 100000, hp_updated_at = now(), seen_at = now(), gold = 5000, stat_points = 5 where id = $1`, [p.heroId]);
  await sql(`update public.characters set seen_at = now() - interval '1 hour' where id = $1`, [boss.heroId]);
  await quiet(bots);
  return { p, boss, bots, names: made.map((m) => m.name) };
}
/** They have just had their turn, and the next one is an hour away. */
const quiet = (bots) => sql(`update public.lab_bots set live_next = now() + interval '1 hour', live_at = now() - interval '10 seconds', live_did = null where character_id = any ($1)`, [bots]);
/** The regular turn of this one has come. */
const due = (bot) => sql(`update public.lab_bots set live_next = now(), live_did = null where character_id = $1`, [bot]);
/** That much time has passed, for the test heroes and for everything that waits for an answer. */
async function later(secs) {
  const iv = `make_interval(secs => ${Number(secs)})`;
  // They note the real time of their turn, and that has gone on since this transaction began: on a busy machine by many seconds.
  await sql(`update public.lab_bots set live_next = live_next - greatest(live_at - now(), interval '0') - ${iv}, live_at = least(live_at, now()) - ${iv} where true`);
  for (const t of ['party_invites', 'friend_requests', 'guild_invites']) await sql(`update public.${t} set created_at = created_at - ${iv} where true`);
  await sql(`update public.trades set updated_at = updated_at - ${iv}, a_moved = a_moved - ${iv}, b_moved = b_moved - ${iv} where status = 'open'`);
  await sql(`update public.pvp_fights set created_at = created_at - ${iv}, turn_ends_at = turn_ends_at - ${iv} where status in ('pending', 'active')`);
}
const did = (bot) => one('select live_did from public.lab_bots where character_id = $1', [bot]);
const turns = async (bots) => Number(await one(`select count(*) from public.lab_bots where character_id = any ($1) and live_did is not null`, [bots]));
const partyOf = (id) => one('select party_id::int from public.party_members where character_id = $1', [id]);

test('an invitation is answered three seconds later, and the same heartbeat already tells of it', async () => {
  const { p, bots: [bot] } = await scene();
  await p.call('party_invite_id', { p_char: bot });
  await later(1); await beat(p);
  assert.equal(await partyOf(bot), undefined, 'it thinks for a moment');
  await later(3);
  const r = await beat(p, [{ f: 'party_state' }, { f: 'nearby' }]);
  const party = await partyOf(p.heroId);
  assert.ok(party); assert.equal(await partyOf(bot), party);
  assert.match(await did(bot), /joined a party/);
  assert.ok(r.r[0].d.party.startsWith(`${party}:2:`), r.r[0].d.party);
  assert.equal(r.r[1].d.party.members.length, 2);
  assert.ok(r.r.every((x) => x.d && !x.e), 'the rest of the request is answered as always');
  // it stays ready beside its leader
  await later(70); await due(bot); await beat(p);
  assert.match(await did(bot), /^ready beside Beatplayer/);
  // and walks after them
  const next = await one(`select case when a = $1 then b else a end from public.zone_paths join public.zones z on z.id = case when a = $1 then b else a end where $1 in (a, b) and a <> b and z.min_level <= 14 and z.dungeon is null limit 1`, [PLACE]);
  await p.moveTo(next); await due(bot); await beat(p);
  assert.match(await did(bot), /follows Beatplayer/);
  assert.deepEqual((await sql('select action, action_zone from public.characters where id = $1', [bot]))[0], { action: 'travel', action_zone: next });
});
test('friends, guilds and trades: an offer that has just changed is looked at first', async () => {
  const { p, bots: [a, b, c], names } = await scene(3);
  await p.call('friend_add', { p_name: names[0] });
  await later(4); await beat(p);
  assert.equal(await one('select count(*)::int from public.friends where owner = $1 and friend = $2', [p.heroId, a]), 1, await did(a));

  const g = await one(`insert into public.guilds (name, tag, side) values ('Heartbeat', 'HBT', (select side from public.characters where id = $1)) returning id`, [b]);
  await sql(`update public.characters set side = (select side from public.characters where id = $2) where id = $1`, [p.heroId, b]);
  await sql(`insert into public.guild_members (character_id, guild_id, rank) values ($1, $2, 'leader')`, [p.heroId, g]);
  await p.call('guild_invite', { p_char: b });
  await later(4); await beat(p);
  assert.equal(await one('select guild_id from public.guild_members where character_id = $1', [b]), g, await did(b));

  const gold = Number(await one('select gold from public.characters where id = $1', [c]));
  await p.call('trade_open', { p_char: c });
  const t = await one('select max(id)::int from public.trades');
  await later(4); await beat(p);
  assert.equal(await one('select b_joined from public.trades where id = $1', [t]), true, await did(c));
  await p.call('trade_set', { p_trade: t, p_items: [], p_gold: 50 });
  await p.call('trade_accept', { p_trade: t });
  await later(4); await beat(p);
  assert.equal(await one('select status from public.trades where id = $1', [t]), 'open', 'not accepted blindly');
  await later(8); await beat(p);
  assert.equal(await one('select status from public.trades where id = $1', [t]), 'done', await did(c));
  assert.equal(Number(await one('select gold from public.characters where id = $1', [c])), gold + 50);
});

test('duels: a challenge waits unless duels are on, then it is accepted and fought', async () => {
  const { p, bots: [bot], boss } = await scene();
  await p.call('pvp_challenge', { p_target: bot, p_stake: 0 });
  await later(5); await beat(p);
  const duel = async () => (await sql(`select id::int, status, state from public.pvp_fights where challenger = $1 order by id desc limit 1`, [p.heroId]))[0];
  assert.equal((await duel()).status, 'pending');
  await boss.call('lab_live_set', { p_bots: [bot], p_mode: { hunt: false, wander: false, duels: true, chat: 'off' } });
  await quiet([bot]); await later(5); await beat(p);
  assert.equal((await duel()).status, 'active', await did(bot));
  // what comes up while it moves (here perhaps its own first blow) is newer than that turn, however slow the server is
  assert.equal(await one('select b.live_at <= f.started_at from public.pvp_fights f join public.lab_bots b on b.character_id = f.target where f.challenger = $1 order by f.id desc limit 1', [p.heroId]), true);
  const mine = async () => { const d = await duel(); return d.status === 'active' && d.state.f[d.state.actor].id === p.heroId; };
  let struck = 0;
  for (let i = 0; i < 6 && (await duel()).status === 'active'; i++) {
    if (await mine()) await p.call('pvp_act', { p_id: (await duel()).id, p_action: 'attack' });
    await later(4); await sql('update public.lab_bots set live_did = null where true'); await beat(p);
    if (/struck in the duel/.test((await did(bot)) ?? '')) struck++;
  }
  assert.ok(struck > 0 || (await duel()).status === 'done', 'it strikes back when its turn comes');
});

test('nobody waits for a test hero in a fight of a group', async () => {
  const { p, bots: [bot] } = await scene();
  await p.call('party_invite_id', { p_char: bot });
  await later(4); await beat(p);
  const monster = await one(`select id from public.monsters where zone_id = $1 and kind = 'normal' and cardinality(tricks) = 0 order by level limit 1`, [PLACE]);
  await p.call('party_start_fight', { p_monster: monster });
  const fight = async () => (await sql('select turn, status, log::text as log from public.party_fights order by id desc limit 1'))[0];
  const t0 = (await fight()).turn;
  for (let i = 0; i < 6 && (await fight()).turn === t0 && (await fight()).status === 'active'; i++) await p.call('fight_action', { p_action: 'attack' });
  const f = await fight();
  assert.ok(f.turn > t0 || f.status !== 'active', `turn ${f.turn}, ${f.status}`);
  assert.doesNotMatch(f.log, /is away|hesitates/);
});

test('one turn a heartbeat, soon beside the player and seldom far away, and nobody fights where nobody looks', async () => {
  const { p, bots, boss } = await scene(3, { hunt: true });
  const [near, far] = bots;
  await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hm_gate' where id = $1`, [far]);
  await sql(`update public.lab_bots set live = null where character_id = $1`, [bots[2]]);
  const all = () => sql(`update public.lab_bots set live_next = now() - interval '1 second', live_did = null where live is not null`);
  await all(); await beat(p);
  assert.equal(await turns(bots), 1, 'one of the two that were due');
  assert.ok(await did(near), 'first who stands beside the player');
  const wait = (b) => one('select extract(epoch from live_next - clock_timestamp())::int from public.lab_bots where character_id = $1', [b]);
  let w = await wait(near); assert.ok(w >= 20 && w <= 66, `${w} s`);
  await beat(p);
  assert.match(await did(far), /looking around|resting/, 'far away it does not even begin a fight');
  w = await wait(far); assert.ok(w >= 595 && w <= 1201, `${w} s`);
  await beat(p);
  assert.equal(await turns(bots), 2, 'nobody else is due');
  // beside the player it hunts
  let fights = 0;
  for (let i = 0; i < 12 && !fights; i++) { await all(); await beat(p); fights = Number(await one(`select count(*) from public.battles where character_id = $1`, [near])); }
  assert.ok(fights > 0, await did(near));
  // between two turns the clock of its own fight stands still
  await sql(`update public.battles set turn_at = now() - interval '10 minutes', turn = 1 where character_id = $1 and status = 'active'`, [near]);
  await all(); await beat(p);
  assert.ok(Number(await one(`select max(turn) from public.battles where character_id = $1`, [near])) <= 3, 'ten minutes are not played out');
  // "a turn now" in the Test lab still works
  await sql('update public.lab_bots set live_did = null where true');
  assert.equal(await boss.call('lab_live_poke', { p_bots: [near, far] }), 2);
  assert.equal(await turns(bots), 2);
});

test('a request that a player waits for takes a turn only when nobody has taken it for a while', async () => {
  const { p, bots } = await scene();
  await sql(`update public.lab_bots set live_next = now() - interval '5 seconds', live_did = null where character_id = $1`, [bots[0]]);
  const r = await act(p);
  assert.ok(r.r.every((x) => !x.e), JSON.stringify(r.r.map((x) => x.e)));
  assert.equal(await turns(bots), 0);
  await sql(`update public.lab_bots set live_next = now() - interval '41 seconds' where character_id = $1`, [bots[0]]);
  const s = await act(p);
  assert.equal(await turns(bots), 1);
  assert.equal(s.r[1].d.character.id, p.heroId, 'the state in the same request is the player\'s own');
});

test('after the turn of a test hero the request is the player\'s own again', async () => {
  const { p, bots } = await scene();
  await due(bots[0]);
  const claims = JSON.stringify({ sub: p.userId, role: 'authenticated', email: 'somebody@example.test' });
  await db.query('set local role authenticated');
  await db.query(`select set_config('request.jwt.claims', $1, true), set_config('request.jwt.claim.sub', $2, true), set_config('lab.look', '1', true), set_config('lock_timeout', '1234ms', true)`, [claims, p.userId]);
  await db.query('select public.pulse()');
  const { rows: [r] } = await db.query(`select current_user as who, auth.uid() as uid, current_setting('request.jwt.claims', true) as claims, current_setting('request.jwt.claim.sub', true) as sub,
    current_setting('lock_timeout') as patience, current_setting('lab.no_state', true) as a, current_setting('lab.quiet', true) as b, public.get_my_state() -> 'character' ->> 'id' as me`);
  assert.equal(await turns(bots), 1);
  assert.deepEqual(r, { who: 'authenticated', uid: p.userId, claims, sub: p.userId, patience: '1234ms', a: '', b: '', me: p.heroId });
});

test('a test hero that breaks spoils nobody\'s heartbeat, and the list of the lab says what happened', async () => {
  const { p, bots } = await scene();
  await due(bots[0]);
  await sql(`create or replace function public.lab_live_one(b lab_bots) returns text language plpgsql security definer set search_path to 'public' as $$
    begin perform set_config('request.jwt.claim.sub', b.user_id::text, true); perform 1 / 0; return 'x'; end $$`);
  const r = await beat(p, [{ f: 'get_my_state' }, { f: 'nearby' }]);
  assert.ok(r.r.every((x) => x.d && !x.e), JSON.stringify(r.r.map((x) => x.e)));
  assert.equal(r.r[1].d.character.id, p.heroId);
  assert.match(await did(bots[0]), /^error: division by zero/);
  assert.ok(await one(`select live_next > now() + interval '20 seconds' from public.lab_bots where character_id = $1`, [bots[0]]), 'its next turn comes as always');
});

test('they are online while somebody plays, and nobody moves when the lab is switched off or nobody lives', async () => {
  const { p, bots, names, boss } = await scene(2);
  await sql(`update public.characters set seen_at = now() - interval '1 hour' where id = any ($1)`, [bots]);
  await sql(`update public.lab_switch set live_ran_at = null where true`);
  await beat(p);
  const online = await p.call('online_now');
  assert.ok(names.every((x) => online.includes(x)), online.join());
  assert.match((await boss.call('lab_info')).life.note, /heartbeats/);
  await sql(`update public.lab_bots set live_next = now() - interval '1 hour', live_did = null where true`);
  await sql('update public.lab_switch set enabled = false where true');
  await beat(p);
  assert.equal(await turns(bots), 0);
  await sql('update public.lab_switch set enabled = true where true');
  await sql('update public.lab_bots set live = null where true');
  await beat(p);
  assert.equal(await turns(bots), 0);
  for (const [fn, args] of [['lab_beat', { p_me: p.heroId, p_zone: PLACE }], ['lab_asked', { p_me: p.heroId }], ['lab_rest', { p_hero: bots[0] }]]) {
    await assert.rejects(p.call(fn, args), /permission denied/, fn);
  }
});

test('no job of their own is left', async () => {
  if (await one(`select to_regclass('cron.job') is not null`)) {
    assert.equal(await one(`select count(*)::int from cron.job where jobname = 'tv-lab-life' or command like '%lab_live_run%'`), 0);
    assert.ok(await one(`select count(*)::int from cron.job where jobname = 'tv-minute'`) > 0, 'the minute still runs');
  }
  const src = async (f) => one('select prosrc from pg_proc where oid = $1::regprocedure', [f]);
  assert.match(await src('public.pulse()'), /lab_beat\(c\.id, c\.location\)/);
  assert.ok((await src('public.pulse()')).indexOf('lab_beat') < (await src('public.pulse()')).indexOf('jsonb_build_object'), 'before the stamps are read');
});
