// v0.42.0 (migration 0324): a Group Auto-Battle whose heroes are all away is looked at now and then: one real fight, and the others since the last look
// worked out from the latest real ones. While one of its players is at the game every fight is fought. Two requests at the same moment: groups_away_queue.test.mjs.
// Migration 0350: a leader who goes for good leaves the run to the others.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, clime } from './helpers.mjs';

useDb();

const one = async (q, v = []) => Object.values((await sql(q, v))[0] ?? { x: undefined })[0];
const FEN = 'weeping_fen', KNIGHT = 'drowned_knight';           // level 11, in the land of the Sylvarran

/**
 * n heroes of one party; the first of them starts a Group Auto-Battle for all. Far above the monster and well practised, so that nobody
 * soon rises in anything: that would start the sample over.
 */
async function group(prefix, n, { level = 20, keep = false, cls = [], zone = FEN, monster = KNIGHT, style = [] } = {}) {
  const ps = [];
  for (let i = 0; i < n; i++) ps.push(await Player.create(`${prefix}${'abcdefgh'[i]}`));
  const ids = ps.map((p) => p.heroId);
  for (let i = 0; i < n; i++) await sql(`update public.characters set class = $2, group_style = coalesce($3::jsonb, group_style) where id = $1`, [ids[i], cls[i] ?? 'warden', style[i] ? JSON.stringify(style[i]) : null]);
  await sql(`update public.characters set level = $2, str = 80, agi = 60, intellect = 60, vit = 200, gold = 1000, side = 'sylvarran', location = $3, city_spot = null, seen_at = now(), watch_at = now() where id = any($1)`, [ids, level, zone]);
  await sql(`insert into public.character_proficiencies (character_id, prof_id, xp) select c, p.id, public.prof_xp_for(60) from unnest($1::uuid[]) c, public.proficiencies p where p.kind in ('weapon', 'armor') on conflict (character_id, prof_id) do update set xp = excluded.xp`, [ids]);
  await sql(`select public.set_hp(id, 1000000) from unnest($1::uuid[]) id`, [ids]);
  const party = await one(`insert into public.parties (leader_id) values ($1) returning id`, [ids[0]]);
  await sql(`insert into public.party_members (party_id, character_id, joined_at) select $1, x.id, now() + x.o * interval '1 second' from unnest($2::uuid[]) with ordinality x(id, o)`, [party, ids]);
  await sql(`insert into public.monster_records (character_id, monster_id, kills) values ($1, $2, 1000)`, [ids[0], monster]);
  await ps[0].call('party_auto_start', { p_monster: monster, p_opts: { keep_going: keep } });
  return { ps, ids, party, id: Number(await one(`select group_auto from public.characters where id = $1`, [ids[0]])) };
}
const run = async (g) => (await sql(`select *, next_at > now() as ahead from public.party_autos where id = $1`, [g.id]))[0];
const sessions = async (g) => (await sql(`select s.* from public.auto_sessions s join unnest($2::uuid[]) with ordinality u(id, o) on u.id = s.character_id where s.group_run = $1 order by u.o`, [g.id, g.ids]))
  .map((s) => ({ ...s, xp: Number(s.xp), gold: Number(s.gold) }));
const heroes = (g) => sql(`select c.* from public.characters c join unnest($1::uuid[]) with ordinality u(id, o) on u.id = c.id order by u.o`, [g.ids]);
/** Fights of the group that were fought for real (a defeat that was worked out has a row too). */
const real = async (g) => Number(await one(`select count(*) from public.party_fights where party_id = $1 and not m_state ? 'ff'`, [g.party]));

/** As if so many minutes had passed since; `at` = those who have been at the game all the time. */
async function pass(g, min, at = []) {
  const v = [g.id, `${min} minutes`];
  await sql(`update public.party_autos set started_at = started_at - $2::interval, next_at = next_at - $2::interval, look_at = look_at - $2::interval,
      asks = coalesce((select jsonb_agg(x || jsonb_build_object('at', (x ->> 'at')::timestamptz - $2::interval)) from jsonb_array_elements(asks) x), '[]') where id = $1`, v);
  await sql(`update public.characters set seen_at = case when id = any($3) then now() else seen_at - $2::interval end, hp_updated_at = hp_updated_at - $2::interval, mana_updated_at = mana_updated_at - $2::interval,
      action_started_at = action_started_at - $2::interval, action_ends_at = action_ends_at - $2::interval where group_auto = $1`, [...v, at]);
  await sql(`update public.auto_sessions set started_at = started_at - $2::interval where group_run = $1`, v);
  await sql(`update public.battles set started_at = started_at - $2::interval, ended_at = ended_at - $2::interval where group_id in (select id from public.party_fights where party_id = $1)`, [g.party, v[1]]);
  await sql(`update public.party_fights set created_at = created_at - $2::interval, ended_at = ended_at - $2::interval where party_id = $1`, [g.party, v[1]]);
}
const minute = () => one('select public.party_auto_tick()');
/** One block of worked-out fights, up to now. */
const block = (g) => one(`select public.party_auto_ff(r, r.next_at, now()) from public.party_autos r where id = $1`, [g.id]);
/** The job of the minute until nothing is due any more. */
async function settle(g, max = 40) {
  for (let i = 0; i < max; i++) {
    const r = await run(g);
    if (r.status !== 'active' || r.ahead) return i;
    await sql('update public.party_autos set look_at = null where id = $1', [g.id]);
    await minute();
  }
  assert.fail('still behind');
}
/** A group that everybody left a while ago; its latest fights are known, each of them four times over: so no block ends early because little is known. */
async function away(...a) {
  const g = await group(...a);
  await pass(g, 30);
  await settle(g);
  assert.equal((await run(g)).known, true);
  await sql(`update public.auto_sessions s set sample = (select jsonb_agg(case k when 0 then x.e else x.e || jsonb_build_object('f', -4 * (x.e ->> 'f')::bigint - k) end order by k desc, x.o)
      from jsonb_array_elements(s.sample) with ordinality x(e, o) cross join generate_series(0, 3) k) where group_run = $1`, [g.id]);
  return g;
}
/** Every hero of the group has the fights of the group, each of them once. */
async function agree(g) {
  const r = await run(g);
  for (const s of await sessions(g)) assert.deepEqual([s.fights, s.won + s.lost + s.fled], [r.fights, r.fights], s.character_id);
  return r;
}
const lines = async (p, like) => (await sql(`select body from public.adventure_log where character_id = $1 and body like $2 order by id`, [p.heroId, like])).map((r) => r.body);
const errors = () => one(`select coalesce(current_setting('tv.tick_err', true), '')`);

test('nobody is looking: a look every six minutes, one real fight each', async () => {
  const g = await away('Lonely', 2);
  let [r, n, s] = [await agree(g), await real(g), await sessions(g)];
  assert.ok(r.look_at > new Date(Date.now() + 5 * 60_000) && r.look_at < new Date(Date.now() + 7 * 60_000));
  assert.equal(await minute(), 0, 'nothing to do');
  await pass(g, 3);
  assert.equal(await minute(), 0, 'fights are due, but nobody waits for them');
  assert.equal((await run(g)).fights, r.fights);
  for (let i = 0; i < 3; i++) {
    await pass(g, i ? 6 : 3);
    assert.equal(await minute(), 1);
    const [r1, s1] = [await agree(g), await sessions(g)];
    assert.equal(await real(g), n + 1);
    assert.ok(r1.fights - r.fights > 4, `${r1.fights - r.fights} fights in six minutes`);
    assert.ok(r1.ahead && r1.next_at < new Date(Date.now() + 3 * 60_000), 'and no further than that');
    assert.deepEqual(s1.map((x, h) => x.est - s[h].est), g.ids.map(() => r1.fights - r.fights - 1));
    [r, n, s] = [r1, n + 1, s1];
  }
  assert.equal(await errors(), '');
});

test('a player of the group is at the game: every fight is fought when it is due', async () => {
  const g = await away('Watched', 2);
  const [n, est] = [await real(g), (await sessions(g)).map((s) => s.est)];
  let r = await agree(g);
  for (const min of [1, 1, 1, 2.8]) {   // the last time the job comes late: several fights are due at once
    await pass(g, min, [g.ids[1]]);
    await minute();
  }
  const r1 = await agree(g);
  assert.ok(r1.fights - r.fights >= 5, `${r1.fights - r.fights} fights in six minutes`);
  assert.equal(await real(g), n + r1.fights - r.fights);
  assert.deepEqual((await sessions(g)).map((s) => s.est), est);
});

test('five minutes: whoever has just left still counts as there', async () => {
  const g = await away('Justleft', 2);
  await sql(`update public.party_autos set next_at = now() - interval '1 minute', look_at = null where id = $1`, [g.id]);
  const est = (await sessions(g))[0].est, n = await real(g);
  await sql(`update public.characters set seen_at = now() - interval '4 minutes 50 seconds' where id = $1`, [g.ids[0]]);
  assert.equal(await one('select public.party_auto_due($1)', [[]]), String(g.id));
  await minute();
  assert.equal((await sessions(g))[0].est, est);
  assert.ok(await real(g) > n);
});

for (const [what, there] of [['with a player who waits', true], ['with everybody away', false]]) {
  test(`the server stood still for three hours, ${what}: the fights are made up for without fighting them all`, async () => {
    const g = await away(there ? 'Standa' : 'Standb', 3);
    const r = await run(g), n = await real(g), each = (r.next_at - r.started_at) / 1000 / r.fights;
    await pass(g, 180, there ? [g.ids[0]] : []);
    await settle(g);
    const r1 = await agree(g), more = r1.fights - r.fights;
    assert.ok(await real(g) - n <= more / 10, `${await real(g) - n} real fights of ${more}`);
    assert.ok(Math.abs(more * each / 10800 - 1) < 0.15, `${more} fights of ${each} s in three hours`);
    assert.equal(await errors(), '');
  });
}

test('whoever comes back has everything with the first request, and the second one adds nothing', async () => {
  const g = await away('Return', 2);
  const r = await agree(g), n = await real(g);
  await pass(g, 11);
  const s = await g.ps[1].call('sync');
  const r1 = await agree(g);
  assert.ok(r1.ahead && r1.fights - r.fights > 8);
  assert.equal(await real(g), n, 'nobody waits for a real fight');
  assert.equal(s.character.action, 'group');
  assert.ok(new Date(s.character.action_ends_at) > new Date(s.server_time));
  const mine = (await g.ps[1].call('auto_sessions_mine', { p_limit: 1 }))[0];
  assert.deepEqual([mine.fights, mine.group_run, mine.est], [r1.fights, g.id, (await sessions(g))[1].est]);
  const box = (await g.ps[0].call('party_auto_state')).run;
  assert.deepEqual([box.fights, box.won, box.members.map((m) => m.fights)], [r1.fights, r1.won, [r1.fights, r1.fights]]);
  assert.equal(box.last_status, 'won');
  assert.ok(box.last_log.length > 1);
  const before = await heroes(g);
  await g.ps[0].call('sync'); await g.ps[1].call('sync');
  assert.deepEqual((await heroes(g)).map((h) => [h.gold, h.level, h.xp, h.kills]), before.map((h) => [h.gold, h.level, h.xp, h.kills]));
  assert.equal((await run(g)).fights, r1.fights);
});

test('what the heroes have is what their sessions say', async () => {
  const g = await group('Ledger', 3, { level: 12 });
  const xpOf = async () => (await sql(`select c.xp + (select coalesce(sum(public.xp_to_next(l)), 0) from generate_series(1, c.level - 1) l) as xp from public.characters c join unnest($1::uuid[]) with ordinality u(id, o) on u.id = c.id order by u.o`, [g.ids])).map((r) => Number(r.xp));
  const [xp, h0] = [await xpOf(), await heroes(g)];
  const res = () => sql(`select character_id, resource_id, sum(qty)::int qty from public.character_resources where character_id = any($1) group by 1, 2 order by 1, 2`, [g.ids]);
  const had = new Map((await res()).map((r) => [r.character_id + r.resource_id, r.qty]));
  await pass(g, 120);
  await settle(g);
  const [s, h1, x1] = [await sessions(g), await heroes(g), await xpOf()];
  assert.ok(s[0].est > s[0].fights * 0.6, `${s[0].est} of ${s[0].fights}`);
  for (let i = 0; i < 3; i++) {
    assert.equal(h1[i].gold - h0[i].gold, s[i].gold - Number(s[i].gold_lost));
    assert.equal(x1[i] - xp[i], s[i].xp);
    assert.ok(h1[i].level > 12);
    assert.ok(h1[i].kills - h0[i].kills > s[i].won * 1.5, 'and the packs');
    assert.equal(h1[i].kills - h0[i].kills, await one(`select sum(kills)::int from public.monster_records where character_id = $1`, [g.ids[i]]) - (i ? 0 : 1000));
    const found = Object.fromEntries((await res()).filter((r) => r.character_id === g.ids[i]).map((r) => [r.resource_id, r.qty - (had.get(r.character_id + r.resource_id) ?? 0)]).filter((x) => x[1]));
    assert.deepEqual(s[i].res, found);
    assert.ok(Object.keys(found).length >= 2 && s[i].items.length > 10, JSON.stringify([found, s[i].items.length]));   // (a third kind is a matter of luck)
  }
  assert.equal(new Set(s.map((x) => JSON.stringify([x.gold, x.items, x.res]))).size, 3, 'each hero finds something else');   // (two with the same sum of gold: that is luck)
});

test('worked-out fights pay what real ones pay: XP, practice, kills and the share of a group', async () => {
  await sql(`update public.combat_tune set val = 1 where key = 'reward_gap_step'`);       // no falloff with the level, so that every fight pays the same
  const g = await away('Payday', 5);
  const practice = async () => (await sql(`select sum(x.xp)::int xp from unnest($1::uuid[]) with ordinality u(id, o) join public.character_proficiencies x on x.character_id = u.id join public.proficiencies p on p.id = x.prof_id where p.kind = 'weapon' group by u.o order by u.o`, [g.ids])).map((r) => r.xp);
  const [s0, p0, h0, n0] = [await sessions(g), await practice(), await heroes(g), await real(g)];
  await pass(g, 30);
  await block(g);
  const [s1, p1, h1, r1] = [await sessions(g), await practice(), await heroes(g), await run(g)];
  const n = s1[0].est - s0[0].est;
  assert.ok(n > 20 && s1[0].won - s0[0].won === n && await real(g) === n0, `${n} fights`);
  // As the sample has them: what one real win of a group of five teaches is known, and XP and kills lie between the least and the most of the real ones.
  const each = await one(`select round(2 * public.tier_xp(public.foe_tier(m.id, m.level)) * public.party_share(5))::int from public.monsters m where m.id = $1`, [KNIGHT]);
  for (let i = 0; i < 5; i++) {
    assert.equal(p1[i] - p0[i], each * n, 'practice');
    const paid = s0[i].sample.map((f) => f.xp), kills = s0[i].sample.map((f) => 1 + Object.values(f.x ?? {}).reduce((a, b) => a + b, 0));
    const [xp, k] = [(s1[i].xp - s0[i].xp) / n, (h1[i].kills - h0[i].kills) / n];
    assert.ok(xp >= Math.min(...paid) - 1 && xp <= Math.max(...paid) + 1, `${xp} XP a fight, real ones ${Math.min(...paid)} to ${Math.max(...paid)}`);
    assert.ok(k >= Math.min(...kills) && k <= Math.max(...kills) && k >= 5, `${k} kills a fight`);
  }
  // And a real one pays the same.
  await sql(`select public.party_auto_fight(r, now()) from public.party_autos r where id = $1`, [g.id]);
  const [p2, s2] = [await practice(), await sessions(g)];
  assert.ok((await run(g)).fights === r1.fights + 1 && s2[0].won === s1[0].won + 1);
  for (let i = 0; i < 5; i++) assert.equal(p2[i] - p1[i], each);
});

test('gear and food come with the share of a group: the more heroes, the less for each', async () => {
  const g = await group('Shares', 5);
  const [cid, sid] = [g.ids[0], (await sessions(g))[0].id], N = 4000;
  await sql(`update public.characters set auto_salvage = '{"on": true, "keep": {}, "rules": []}'::jsonb where id = $1`, [cid]);
  // Only counted, not made (that takes long).
  await sql(`create temp table found (item text) on commit drop`);
  await sql(`create or replace function public.roll_item(cid uuid, p_item text) returns bigint language plpgsql as $$ begin insert into pg_temp.found values (p_item); return null; end $$`);
  const finds = async () => {
    await sql(`delete from public.character_proficiencies where character_id = $1 and prof_id = 'skinning'`, [cid]);
    await sql(`select public.auto_ff_wins($1, $2, 'fen_snapper', $3, 0)`, [cid, sid, N]);
    const n = { gear: Number(await one('select count(*) from pg_temp.found')), meat: Number(await one(`select coalesce(sum(qty), 0) from public.character_resources r join public.ingredients i on i.id = r.resource_id where r.character_id = $1 and i.family = 'meat'`, [cid])) };
    await sql('delete from pg_temp.found where true');
    await sql('delete from public.character_resources where character_id = $1', [cid]);
    return n;
  };
  const five = await finds();
  await sql(`update public.characters set group_auto = null where id = $1`, [cid]);
  const alone = await finds();
  const near = (what, x) => assert.ok(alone[what] > 300 && Math.abs(five[what] / alone[what] / x - 1) < 4 * Math.sqrt(1 / five[what] + 1 / alone[what]), `${what}: ${five[what]} of ${alone[what]}, expected ${x}`);
  near('gear', 0.7738);
  near('meat', 0.95);
});

test('the Court, quests and the embers count these fights', async () => {
  const g = await away('Counted', 2, { level: 15 });
  const id = g.ids[0];
  await sql(`update public.court_tasks set need = 100000 where id = 'w_campaign'`);
  await sql(`insert into public.character_court (character_id, task_id, pkey, side, status, progress, need) select c.id, t.id, public.court_key(t.period), c.side, 'active', 0, t.need from public.characters c, public.court_tasks t where c.id = any($1) and t.id = 'w_campaign'`, [g.ids]);
  await sql(`update public.quests set need = 100000 where id in ('mag_fen', 'land_lisle_fens')`);
  await sql(`insert into public.character_quests (character_id, quest_id, status, progress) select h, q, 'active', 0 from unnest($1::uuid[]) h, unnest(array['mag_fen', 'land_lisle_fens']) q on conflict (character_id, quest_id) do update set status = 'active', progress = 0`, [g.ids]);
  await sql(`delete from public.hero_embers where character_id = any($1)`, [g.ids]);
  const h0 = await heroes(g), f0 = (await run(g)).fights;
  await pass(g, 12); await minute();
  const h1 = await heroes(g), n = (await run(g)).fights - f0;
  assert.ok(n > 8);
  for (let i = 0; i < 2; i++) {
    const kills = h1[i].kills - h0[i].kills;
    assert.ok(kills >= 2 * n, `${kills} kills in ${n} fights`);
    assert.equal(await one(`select progress from public.character_court where character_id = $1 and task_id = 'w_campaign'`, [g.ids[i]]), kills, 'the Court');
    for (const q of ['mag_fen', 'land_lisle_fens']) assert.equal(await one(`select progress from public.character_quests where character_id = $1 and quest_id = $2`, [g.ids[i], q]), kills, q);
    assert.equal(await one(`select done & public.ember_bit('company') from public.hero_embers where character_id = $1`, [g.ids[i]]), 256, 'side by side');
  }
});

// ---------------------------------------------------------------- what ends a block, and what ends the run

const doctored = (g, i, x) => sql(`update public.auto_sessions set sample = (select jsonb_agg(e || $3::jsonb order by o) from jsonb_array_elements(sample) with ordinality q(e, o)) where group_run = $1 and character_id = $2`, [g.id, g.ids[i], JSON.stringify(x)]);
const LOST = { st: 'lost', xp: 0, gold: 0, hp: 0, x: {} };
/** Only what is known already, without the real fight that a look of the job begins with: as for a hero who comes back. */
const back = (g) => g.ps[0].call('sync');

test('a defeat that is worked out costs each hero what a defeat costs, once, and ends the run', async () => {
  const g = await away('Beaten', 2);
  for (const i of [0, 1]) await doctored(g, i, LOST);
  const [h0, s0, r0] = [await heroes(g), await sessions(g), await run(g)];
  await pass(g, 12);
  await back(g);
  const [h1, s1, r1] = [await heroes(g), await sessions(g), await run(g)];
  assert.deepEqual([r1.status, r1.end_reason, r1.fights - r0.fights, r1.lost], ['ended', 'defeat', 1, 1]);
  const f = (await sql(`select * from public.party_fights where id = $1`, [r1.last_fight]))[0];
  assert.deepEqual([f.status, f.monster_id, f.log.map((l) => l.k)], ['lost', KNIGHT, ['l_group_auto_battle_face', 'l_auto_ff_lost']]);
  for (let i = 0; i < 2; i++) {
    assert.deepEqual([s1[i].end_reason, s1[i].lost, s1[i].fights - s0[i].fights, s1[i].est - s0[i].est], ['defeat', 1, 1, 1]);
    const fee = Math.floor(h0[i].gold * 0.1);
    assert.ok(Math.abs(h0[i].gold - h1[i].gold - fee) <= 1, `${h0[i].gold} -> ${h1[i].gold}`);
    assert.equal(Number(s1[i].gold_lost), h0[i].gold - h1[i].gold);
    assert.deepEqual([h1[i].group_auto, h1[i].action], [null, null]);
    const b = await sql(`select status, mode, group_id from public.battles where character_id = $1 and started_at >= $2 order by id desc limit 2`, [g.ids[i], f.created_at]);
    assert.deepEqual(b, [{ status: 'lost', mode: 'auto', group_id: f.id }]);
    assert.equal((await lines(g.ps[i], 'Group Auto-Battle is over: the group was beaten.%')).length, 1);
    assert.equal((await lines(g.ps[i], '%beat you%')).length, 1);
  }
  await g.ps[1].call('sync');
  assert.equal((await heroes(g))[1].gold, h1[1].gold);
});

test('a group that keeps going gets up again after a defeat', async () => {
  const g = await away('Stubborn', 2, { keep: true });
  for (const i of [0, 1]) await doctored(g, i, LOST);
  const r0 = await run(g), h0 = await heroes(g);
  await pass(g, 12);
  await settle(g);
  const r1 = await agree(g);
  assert.equal(r1.status, 'active');
  assert.ok(r1.lost >= 1 && r1.fights > r0.fights);
  // Each defeat is told once and takes its tenth.
  for (const p of g.ps) assert.equal((await lines(p, '%beat you%')).length, r1.lost);
  assert.equal(Number(await one(`select count(*) from public.party_fights where party_id = $1 and status = 'lost'`, [g.party])), r1.lost);
  assert.ok((await heroes(g))[0].gold < h0[0].gold * 0.9 ** r1.lost + 600);
});

test('one hero falls and the others win: the fight is won, the fallen pays', async () => {
  const g = await away('Oneofus', 3, { keep: true });
  await doctored(g, 1, LOST);
  const [h0, s0, r0] = [await heroes(g), await sessions(g), await run(g)];
  await pass(g, 4);
  await block(g);
  const [h1, s1, r1] = [await heroes(g), await sessions(g), await run(g)];
  assert.deepEqual([r1.fights - r0.fights, r1.won - r0.won, r1.lost, r1.last_fight], [1, 1, 0, r0.last_fight]);
  assert.deepEqual(s1.map((s, i) => [s.won - s0[i].won, s.lost, s.est - s0[i].est]), [[1, 0, 1], [0, 1, 1], [1, 0, 1]]);
  assert.ok(h1[0].gold > h0[0].gold && h1[1].gold < h0[1].gold && h1[2].gold > h0[2].gold);
  assert.equal(h1[1].hp, 0);
  assert.equal(h1[1].location, FEN);
  assert.equal(h1[1].kills, h0[1].kills);
});

test('nobody came back for twelve hours: the run ends at that hour, with every fight up to it', async () => {
  const g = await away('Forgotten', 2);
  const r0 = await run(g), each = (r0.next_at - r0.started_at) / r0.fights;
  await sql(`update public.characters set seen_at = now() - interval '10 hours' where id = any($1)`, [g.ids]);
  await pass(g, 4 * 60);
  await settle(g);
  const r = await agree(g), last = (await heroes(g)).map((h) => h.seen_at).sort((a, b) => b - a)[0];
  assert.deepEqual([r.status, r.end_reason], ['ended', 'offline']);
  assert.equal(r.ended_at - last, 12 * 3600_000);
  assert.ok(Math.abs(r.fights * each / (r.ended_at - r.started_at) - 1) < 0.15, `${r.fights} fights of ${each / 1000} s`);
  for (const [i, s] of (await sessions(g)).entries()) {
    assert.deepEqual([s.end_reason, s.ended_at - r.ended_at], ['offline', 0]);
    assert.equal((await lines(g.ps[i], `Group Auto-Battle is over: nobody came back for too long. Fights ${s.fights}, won ${s.won}.%`)).length, 1);
  }
});

test('a level more pays by the new level from the next fight on, and after one level a real fight has to come', async () => {
  const g = await away('Riser', 2, { level: 12 });
  const s0 = (await sessions(g))[0], xp = Math.max(...s0.sample.map((f) => f.xp));
  await sql(`update public.characters set level = 12, xp = public.xp_to_next(12) - $2::int where id = $1`, [g.ids[0], xp * 4]);
  await sql(`update public.auto_sessions set sample = (select jsonb_agg(e || '{"lv": 12}' order by o) from jsonb_array_elements(sample) with ordinality q(e, o)) where group_run = $1`, [g.id]);
  await sql(`update public.characters set level = 12, xp = 0 where id = $1`, [g.ids[1]]);
  await pass(g, 12);
  const step = () => block(g);
  assert.equal(await step(), 'go');
  let h = (await heroes(g))[0];
  assert.deepEqual([h.level, h.xp < xp * 2], [13, true]);
  const s1 = (await sessions(g))[0];
  assert.ok(s1.fights - s0.fights >= 3 && s1.fights - s0.fights <= 10, `${s1.fights - s0.fights} fights`);
  assert.equal(await step(), 'ok');
  const s2 = (await sessions(g))[0], gap = Number(await one('select public.xp_gap(13, 11) / public.xp_gap(12, 11)'));
  if (gap < 1) assert.ok((s2.xp - s1.xp) / (s2.fights - s1.fights) < (s1.xp - s0.xp) / (s1.fights - s0.fights), 'less from a monster below them');
  // Two levels above what the last real fight saw.
  await sql(`update public.characters set level = 14 where id = $1`, [g.ids[0]]);
  await pass(g, 12);
  assert.equal(await step(), null);
});

test('no more is used up than there is', async () => {
  const g = await away('Frugal', 2);
  const ctx = (await sessions(g))[0].sample_ctx, belt = ctx.belt;
  assert.ok(belt, 'something to heal with is on the belt');
  await doctored(g, 0, { uh: 2 });
  await sql(`update public.character_consumables set qty = 5 where character_id = $1 and consumable_id = $2`, [g.ids[0], belt]);
  const r0 = await run(g);
  await pass(g, 12);
  assert.equal(await block(g), 'stop');
  assert.equal((await run(g)).fights - r0.fights, 2);
  assert.equal(await one(`select qty from public.character_consumables where character_id = $1 and consumable_id = $2`, [g.ids[0], belt]), 1);
  assert.equal(await block(g), null, 'then a real one shows how it goes without');
});

test('mana goes on from fight to fight: whoever spends more than comes back drinks as often as the difference asks for', async () => {
  const g = await group('Thirsty', 2);
  const tonic = await one(`select id from public.consumables where mana_pct = 0.45 and coalesce(heal_pct, 0) = 0 order by id limit 1`);
  await sql(`insert into public.character_belt (character_id, mana_id) values ($1, $2) on conflict (character_id) do update set mana_id = excluded.mana_id`, [g.ids[0], tonic]);
  await sql(`insert into public.character_consumables (character_id, consumable_id, qty) values ($1, $2, 30) on conflict (character_id, consumable_id) do update set qty = 30`, [g.ids[0], tonic]);
  await pass(g, 30); await settle(g);
  const mm = await one(`select max_mana from public.char_stats($1)`, [g.ids[0]]), e = (await sessions(g))[0].sample.at(-1);
  assert.ok(e.ms > 0 && e.ms <= mm && e.mp <= mm, 'a real fight leaves the mana before and after it');
  // Every fight costs half of all mana, and a tenth of it comes back until the next one.
  await doctored(g, 0, { ms: mm, mp: mm / 2, um: 0, secs: 30 });
  await doctored(g, 1, { secs: 30 });
  await sql(`update public.characters set mana = $2, mana_updated_at = now() where id = $1`, [g.ids[0], mm]);
  const r0 = await run(g);
  await pass(g, 10); await block(g);
  const n = (await run(g)).fights - r0.fights, drunk = 30 - await one(`select qty from public.character_consumables where character_id = $1 and consumable_id = $2`, [g.ids[0], tonic]);
  assert.ok(n >= 9, `${n} fights`);
  const left = Number(await one(`select mana from public.characters where id = $1`, [g.ids[0]]));
  const should = mm - n * (mm - mm / 2) + (n - 1) * mm / 10 + drunk * Math.round(0.45 * mm);
  assert.ok(Math.abs(left - should) <= 2, `${left} left, ${should} by the books after ${n} fights and ${drunk} tonics`);
  assert.ok(left >= 0.3 * mm - 1 && drunk > n / 2, `${left} of ${mm}, ${drunk} tonics in ${n} fights`);
  // Without tonics the fights go on, with what comes back by itself.
  await sql(`delete from public.character_consumables where character_id = $1 and consumable_id = $2`, [g.ids[0], tonic]);
  const r1 = await run(g);
  await pass(g, 10); await block(g);
  assert.ok((await run(g)).fights - r1.fights >= 9, `${(await run(g)).fights - r1.fights} fights without tonics`);
  assert.equal(await one(`select mana from public.characters where id = $1`, [g.ids[0]]), 0);
});

test('the block ends with the fight in which something breaks, and a real fight has to show how it goes without', async () => {
  const g = await away('Threadbare', 2);
  const worn = Number(await one(`select count(*) from public.inventory where character_id = $1 and equipped and durability is not null`, [g.ids[0]]));
  assert.ok(worn > 0);
  await sql(`update public.inventory set durability = case when character_id = $2 then 3 else 50 end where character_id = any ($1) and equipped and durability is not null`, [g.ids, g.ids[0]]);
  const r0 = await run(g);
  await pass(g, 60);
  await sql(`create or replace function public.rnd() returns double precision language sql volatile as 'select 0.05::double precision'`);   // everything worn loses a point in every fight
  assert.equal(await block(g), 'stop');
  assert.equal((await run(g)).fights - r0.fights, 3);
  assert.equal(Number(await one(`select count(*) from public.inventory where character_id = $1 and equipped and durability = 0`, [g.ids[0]])), worn);
  assert.equal(Number(await one(`select min(durability) from public.inventory where character_id = $1 and equipped`, [g.ids[1]])), 47);
  assert.equal((await lines(g.ps[0], 'Your % broke!%')).length, worn);
});

test('night, weather and a meal: no block goes on past the edge, and a real fight comes after it', async () => {
  const g = await away('Dusk', 2);
  await pass(g, 60);
  const edge = await one(`select next_at + interval '8 minutes' from public.party_autos where id = $1`, [g.id]);
  await sql(`create or replace function public.clime_until(p_zone text, t timestamptz) returns timestamptz language sql stable as $$
    select case when t < '${edge.toISOString()}' then '${edge.toISOString()}' else t + interval '1 day' end::timestamptz $$`);
  const n = await real(g);
  assert.equal(await block(g), 'stop');
  const r = await run(g);
  assert.ok(r.next_at > edge && r.next_at - edge < 3 * 60_000, `${(r.next_at - edge) / 1000} s after the edge`);
  await settle(g);
  assert.ok(await real(g) > n);
  assert.deepEqual(await one(`select min(created_at) from public.party_fights where party_id = $1 and created_at >= $2`, [g.party, edge]), r.next_at);
});

// ---------------------------------------------------------------- stopping, leaving, being called away

for (const [what, act, why] of [
  ['the leader stops', (g) => g.ps[0].call('party_auto_stop'), ['stopped', 'stopped', 'stopped']],
  ['a member stops', (g) => g.ps[1].call('party_auto_stop'), [null, 'left', null]],
  ['a member leaves the party', (g) => g.ps[1].call('party_leave'), [null, 'left', null]],
  ['a member is removed from the party', (g) => g.ps[0].call('party_kick', { p_char: g.ids[1] }), [null, 'left', null]],
  ['the leader leaves the party', (g) => g.ps[0].call('party_leave'), ['stopped', 'stopped', 'stopped']],
]) {
  test(`${what}: everybody has the fights up to that moment first`, async () => {
    const g = await away('Goodbye', 3);
    const r0 = await run(g);
    await pass(g, 10);
    await act(g);
    const [s, r1] = [await sessions(g), await run(g)];
    assert.ok(r1.fights - r0.fights > 6, `${r1.fights - r0.fights} fights`);
    assert.deepEqual(s.map((x) => x.end_reason), why);
    assert.deepEqual(s.map((x) => x.fights), [r1.fights, r1.fights, r1.fights]);
    assert.deepEqual((await heroes(g)).map((h) => h.group_auto === null), why.map((x) => x !== null));
    assert.equal(await errors(), '');
    if (why[0]) return;
    // The two others fight on, and what was known about three does not count for two.
    assert.deepEqual([r1.status, r1.ahead], ['active', true]);
    const n = await real(g);
    await pass(g, 30); await settle(g);
    assert.ok(await real(g) - n >= 3);
    assert.deepEqual((await sessions(g)).map((x) => x.fights === s[0].fights), [false, true, false]);
  });
}

test('the leader stops while the group is far behind: nobody loses a fight, and nobody waits for long', async () => {
  const g = await away('Backlog', 3);
  const r = await run(g), each = (r.next_at - r.started_at) / 1000 / r.fights;
  await sql(`update public.combat_tune set val = 1000 where key = 'group_min_sample'`);      // as if something had changed before every fight: only real ones would do
  await pass(g, 180);
  const t0 = Date.now();
  await g.ps[0].call('party_auto_stop');
  const secs = (Date.now() - t0) / 1000, r1 = await agree(g), more = r1.fights - r.fights;
  assert.equal(r1.end_reason, 'stopped');
  assert.ok(Math.abs(more * each / 10800 - 1) < 0.15, `${more} fights of ${each} s in three hours`);
  assert.ok(secs < 8, `${secs} s`);
  assert.equal(await errors(), '');
});

// ---------------------------------------------------------------- 0348: a slow server

const tune = (k, v) => sql(`update public.combat_tune set val = $2 where key = $1`, [k, v]);
/** As if the server were so slow that its seconds for looking are over at once (`rest`) and nobody can wait any longer after the first step (`wait`). */
async function slow(fn, { rest = 0, wait = 6 } = {}) {
  await tune('group_rest_secs', rest); await tune('group_wait_secs', wait);
  try { return await fn(); } finally { await tune('group_rest_secs', 3); await tune('group_wait_secs', 6); }
}
/** Seconds of one fight, rest and way included. */
const pace = (r) => (r.next_at - r.started_at) / 1000 / r.fights;

test('a slow server and an edge that is nearer than two fights: one real fight, and on it goes to the end', async () => {
  const g = await away('Edges', 3);
  const r = await run(g), each = pace(r);
  await pass(g, 40);
  // The weather turns, and again 1.7 fights after that, all the time: a block passes the first edge by less than a fight, and then stands too close to the next one.
  const t0 = (await run(g)).next_at;
  await sql(`create or replace function public.clime_until(p_zone text, t timestamptz) returns timestamptz language sql stable as $$
    select min(e) from (select '${t0.toISOString()}'::timestamptz + make_interval(secs => ${each} * (n * 11.7 + o)) e from generate_series(0, 200) n, unnest(array[10, 11.7]) o) q where e > t $$`);
  const n = await real(g);
  await slow(() => g.ps[0].call('party_auto_stop'), { wait: 60 });
  const r1 = await agree(g), more = r1.fights - r.fights;
  assert.equal(r1.end_reason, 'stopped');
  assert.ok(Math.abs(more * each / 2400 - 1) < 0.2, `${more} fights of ${each} s in forty minutes`);
  assert.ok(await real(g) > n, 'where nothing was known a real fight showed it');
  assert.equal(await errors(), '');
  await sql(`create or replace function public.clime_until(p_zone text, t timestamptz) returns timestamptz language sql stable as $$ select t + interval '1 day' $$`);
});

test('nobody waits any longer: what is open stays in the books, and the next requests go on from there up to the moment of the stop', async () => {
  const g = await away('Patience', 3);
  const r = await run(g), each = pace(r);
  await pass(g, 300);
  const st = await slow(() => g.ps[0].call('party_auto_stop'), { wait: 0 });
  const r1 = await agree(g);
  assert.deepEqual([r1.status, st.run.status, r1.asks.map((x) => x.who)], ['active', 'active', [g.ids[0]]]);
  assert.ok(r1.fights > r.fights && !r1.ahead, `${r1.fights - r.fights} fights`);
  // A minute later he asks once more: it goes on, and he still goes at the moment he asked for first.
  await pass(g, 1);
  const asks = (await run(g)).asks, at = new Date(asks[0].at);
  await slow(() => g.ps[0].call('party_auto_stop'), { wait: 0 });
  const r2 = await run(g);
  assert.equal(await errors(), '');
  assert.ok(r2.fights > r1.fights, `${r1.fights} -> ${r2.fights}`);
  assert.deepEqual(r2.asks, asks);
  // Somebody else of the group asks for something: that is the rest.
  await g.ps[1].call('sync');
  const r3 = await agree(g), s = await sessions(g);
  assert.deepEqual([r3.status, r3.end_reason, s.map((x) => x.end_reason)], ['ended', 'stopped', ['stopped', 'stopped', 'stopped']]);
  assert.deepEqual([r3.ended_at, r3.asks], [at, []]);
  assert.ok(r3.next_at >= at && r3.next_at - at < 5 * 60_000, 'and no fight after that moment');
  assert.ok(Math.abs((r3.fights - r.fights) * each / 18000 - 1) < 0.15, `${r3.fights - r.fights} fights of ${each} s in five hours`);
  assert.deepEqual((await heroes(g)).map((h) => [h.group_auto, h.action]), [[null, null], [null, null], [null, null]]);
  assert.equal(await errors(), '');
});

test('a member leaves the party of a group that is far behind: out at once, his fights follow, and the others go on without him', async () => {
  const g = await away('Farewell', 3);
  const r = await run(g);
  await pass(g, 120);
  await slow(() => g.ps[2].call('party_leave'), { wait: 0 });
  assert.equal(await one('select count(*)::int from public.party_members where character_id = $1', [g.ids[2]]), 0);
  assert.deepEqual([(await heroes(g))[2].group_auto, (await run(g)).asks.length], [String(g.id), 1]);
  await g.ps[2].call('sync');
  const [r1, s] = [await run(g), await sessions(g)], h = await heroes(g);
  assert.deepEqual([h[2].group_auto, h[2].action, s[2].end_reason, h[0].group_auto], [null, null, 'left', String(g.id)]);
  assert.ok(s[2].fights - r.fights > 60 && s[2].fights <= r1.fights, `${s[2].fights - r.fights} of ${r1.fights - r.fights}`);
  assert.deepEqual([r1.status, r1.asks], ['active', []]);
  const n = await real(g);
  await pass(g, 30); await settle(g);
  assert.ok(await real(g) - n >= 3, 'what was known about three does not count for two');
  assert.equal(await errors(), '');
});

test('a party of two parts while it is far behind: the job of the minute writes down the rest for both of them', async () => {
  const g = await away('Sundered', 2);
  const r = await run(g), each = pace(r);
  await pass(g, 120);
  await slow(() => g.ps[1].call('party_leave'), { wait: 0 });
  assert.deepEqual([await one('select count(*)::int from public.parties where id = $1', [g.party]), (await run(g)).asks.map((x) => x.who).sort()], [0, [...g.ids].sort()]);
  for (let i = 0; i < 20 && (await run(g)).status === 'active'; i++) await minute();
  const [r1, s] = [await agree(g), await sessions(g)];
  assert.deepEqual([r1.end_reason, s.map((x) => x.end_reason)], ['alone', ['alone', 'left']]);
  assert.ok(Math.abs((r1.fights - r.fights) * each / 7200 - 1) < 0.2, `${r1.fights - r.fights} fights of ${each} s in two hours`);
  assert.equal(await errors(), '');
});

test('a group that falls far behind: the job of the minute works out the rest, up to half an hour before now', async () => {
  const g = await away('Laggard', 3);
  const r = await run(g), each = pace(r);
  await tune('group_min_sample', 1000);      // only real fights would do, and the server does not get through with those
  await pass(g, 180);
  let looks = 0, behind = 180;
  for (; looks < 8 && behind > 30; looks++) {
    await sql('update public.party_autos set look_at = null where id = $1', [g.id]);
    await minute();
    behind = Number(await one('select extract(epoch from now() - next_at) / 60 from public.party_autos where id = $1', [g.id]));
  }
  const r1 = await agree(g), left = Math.max(0, behind) * 60;
  assert.ok(behind <= 30, `${Math.round(behind)} minutes behind after ${looks} looks`);
  assert.ok(Math.abs((r1.fights - r.fights) * each / (10800 - left) - 1) < 0.15, `${r1.fights - r.fights} fights of ${each} s`);
  assert.equal(r1.status, 'active');
  assert.equal(await errors(), '');
});

test('the rest of a group that falls again and again: a real fight follows every defeat', async () => {
  const g = await away('Toppled', 2, { keep: true });
  for (const i of [0, 1]) await doctored(g, i, LOST);
  const n = await real(g);
  await pass(g, 15);
  await slow(() => g.ps[0].call('party_auto_stop'), { wait: 60 });
  const r1 = await agree(g), fell = Number(await one(`select count(*) from public.party_fights where party_id = $1 and status = 'lost' and m_state ? 'ff'`, [g.party]));
  assert.equal(r1.end_reason, 'stopped');
  assert.ok(fell >= 1 && fell <= await real(g) - n + 1, `${fell} defeats worked out, ${await real(g) - n} real fights`);
  assert.equal(await errors(), '');
});

test('two in a party and one leaves: the run ends for both, after the fights up to that moment', async () => {
  const g = await away('Parting', 2);
  const r0 = await run(g);
  await pass(g, 10);
  await g.ps[1].call('party_leave');
  const [s, r1] = [await sessions(g), await run(g)];
  assert.ok(r1.fights - r0.fights > 6);
  assert.deepEqual([r1.status, r1.end_reason, s.map((x) => x.end_reason)], ['ended', 'alone', ['alone', 'left']]);
  assert.equal(await one('select count(*)::int from public.parties where id = $1', [g.party]), 0);
  assert.equal(await errors(), '');
});

test('a hero who is called to the battle for a land has the fights up to that moment first', async () => {
  const g = await away('Called', 3);
  const LAND = 'lisle_fens';
  const guild = await one(`insert into public.guilds (name, tag, side) values ('Called Away', 'CAW', 'sylvarran') returning id`);
  await sql(`delete from public.sieges where region = $1`, [LAND]);
  const sid = await one(`insert into public.sieges (region, attacker, attacker_name, attacker_tag, attacker_color, defender_kind, starts_at, ends_at, garrison_max, garrison_hp, breached_at, crown_soldiers)
      values ($1, $2, 'Called Away', 'CAW', '#c33', 'crown', now() - interval '1 hour', now() + interval '1 hour', 1000, 0, now(), 5) returning id`, [LAND, guild]);
  await sql(`create or replace function public.siege_side_heroes(p_region text, p_guild uuid) returns uuid[] language sql stable as $$ select case when p_guild = '${guild}' then array['${g.ids[2]}'::uuid] else '{}' end $$`);
  const r0 = await run(g);
  await pass(g, 10);
  await sql('select public.siege_battle($1)', [sid]);
  const [s, r1] = [await sessions(g), await run(g)];
  assert.ok(r1.fights - r0.fights > 6, `${r1.fights - r0.fights} fights`);
  assert.deepEqual(s.map((x) => [x.fights, x.end_reason]), [[r1.fights, null], [r1.fights, null], [r1.fights, 'called to the battle for the land']]);
  assert.equal((await heroes(g))[2].group_auto, null);
  assert.ok(await one('select battle is not null from public.sieges where id = $1', [sid]));
});

// ---------------------------------------------------------------- 0350: the leader goes for good

/** Nobody stands in a run that is no longer there. */
const nobodyStuck = async () => assert.equal(await one(`select count(*)::int from public.characters c where group_auto is not null and not exists (select 1 from public.party_autos r where r.id = c.group_auto and r.status = 'active')`), 0);
const deletes = (g, i) => g.ps[i].call('delete_my_account', { p_name: g.names[i] });
/** A group that everybody left `min` minutes ago; then this happens, on a server that is too slow to work it all out at once. */
async function behind(prefix, n, min, act) {
  const g = await away(prefix, n), r = await run(g);
  g.names = (await heroes(g)).map((h) => h.name); g.each = pace(r); g.had = r.fights;
  await pass(g, min);
  await slow(() => act(g), { wait: 0 });
  return g;
}
/** The fights since then, as minutes. */
const minutes = async (g) => ((await run(g)).fights - g.had) * g.each / 60;

test('the leader deletes his account while hours are open: the others get all of them, and from then on it is their run', async () => {
  const g = await behind('Heirs', 4, 300, (x) => deletes(x, 0));
  let r = await run(g);
  assert.equal((await heroes(g)).length, 3);
  assert.deepEqual([r.status, r.ahead, g.ids.slice(1).includes(r.leader_id), r.asks.length], ['active', false, true, 1]);
  await settle(g);
  r = await agree(g);
  assert.ok(Math.abs(await minutes(g) / 300 - 1) < 0.15, `${await minutes(g)} of 300 minutes`);
  assert.deepEqual([r.status, r.asks], ['active', []]);
  // A member leaves for himself, the new leader stops it for everybody.
  const [boss, ...rest] = [g.ids.indexOf(r.leader_id), ...[1, 2, 3].filter((i) => g.ids[i] !== r.leader_id)];
  await g.ps[rest[0]].call('party_auto_stop');
  assert.deepEqual([(await run(g)).status, (await g.ps[rest[0]].hero()).group_auto, (await g.ps[rest[1]].hero()).group_auto], ['active', null, String(g.id)]);
  await g.ps[boss].call('party_auto_stop');
  assert.deepEqual([(await run(g)).end_reason, (await heroes(g)).map((h) => [h.group_auto, h.action])], ['stopped', [[null, null], [null, null], [null, null]]]);
  await nobodyStuck();
  assert.equal(await errors(), '');
});

for (const [what, act] of [
  ['deletes his account', (g) => deletes(g, 0)],
  ['is taken out by an administrator', (g) => sql('delete from auth.users where id = $1', [g.ps[0].userId])],
]) {
  test(`the leader of two ${what} while hours are open: the other one gets them, is sent into no fight alone, and is free`, async () => {
    const g = await behind('Widow', 2, 120, act), { last_fight: fought } = await run(g);
    await settle(g);
    const r = await agree(g), [h] = await heroes(g);
    assert.deepEqual([r.status, r.end_reason, h.group_auto, h.action], ['ended', 'alone', null, null]);
    assert.ok(Math.abs(await minutes(g) / 120 - 1) < 0.15, `${await minutes(g)} of 120 minutes`);
    assert.equal(r.last_fight, fought);
    await nobodyStuck();
    assert.equal(await errors(), '');
  });
}

test('whoever is left alone with open hours gets past every change of the weather', async () => {
  const g = await behind('Sheds', 2, 120, async (x) => {
    const t0 = (await run(x)).next_at;      // it turns, and again 1.7 fights after that, all the time
    await sql(`create or replace function public.clime_until(p_zone text, t timestamptz) returns timestamptz language sql stable as $$
      select min(e) from (select '${t0.toISOString()}'::timestamptz + make_interval(secs => ${x.each} * (n * 11.7 + o)) e from generate_series(0, 200) n, unnest(array[10, 11.7]) o) q where e > t $$`);
    await deletes(x, 0);
  });
  await settle(g);
  await agree(g);
  assert.ok(Math.abs(await minutes(g) / 120 - 1) < 0.15, `${await minutes(g)} of 120 minutes`);
});

test('whoever is left alone with open hours: where his bandages end the run ends, and he is sent into no fight alone', async () => {
  const g = await behind('Spare', 2, 120, (x) => deletes(x, 0)), r = await run(g);
  await doctored(g, 1, { uh: 2 });
  await sql(`update public.character_consumables set qty = 5 where character_id = $1 and consumable_id = $2`, [g.ids[1], (await sessions(g))[0].sample_ctx.belt]);
  await settle(g);
  const r1 = await agree(g);
  assert.deepEqual([r1.fights - r.fights, r1.end_reason, r1.last_fight, (await g.ps[1].hero()).group_auto], [2, 'alone', r.last_fight, null]);
  assert.deepEqual([r.asks.some((x) => x.who === g.ids[0]), r1.asks], [true, []], 'the hero who left is named nowhere after that');
  assert.equal(await errors(), '');
});

test('the leader leaves the party while hours are open, and deletes his account after that: they are there for the others all the same', async () => {
  const g = await behind('Early', 3, 200, (x) => x.ps[0].call('party_leave'));
  assert.equal(g.ids.indexOf((await run(g)).leader_id), 0);
  await slow(() => deletes(g, 0), { wait: 0 });
  await settle(g);
  await agree(g);
  assert.ok(Math.abs(await minutes(g) / 200 - 1) < 0.15, `${await minutes(g)} of 200 minutes`);
  await nobodyStuck();
});

test('a leader who is banned while hours are open goes out of the run, which goes on for the others', async () => {
  const g = await behind('Banned', 3, 200, async () => {});
  const boss = await Player.create('Bannedboss');
  await sql('insert into public.admins (user_id) values ($1)', [boss.userId]);
  await slow(() => boss.call('admin_mod_sanction', { p_char: g.ids[0], p_kind: 'ban', p_minutes: 60, p_reason: 'x' }), { wait: 0 });
  await settle(g);
  await pass(g, 1);   // a minute later the job has been there again
  await settle(g);
  const r = await run(g), [his, ...others] = await sessions(g);
  assert.equal(his.end_reason, 'left');
  for (const x of others) assert.equal(x.fights, r.fights);
  assert.deepEqual([r.status, r.leader_id === g.ids[0], (await heroes(g)).map((h) => h.group_auto)], ['active', false, [null, String(g.id), String(g.id)]]);
  await nobodyStuck();
});

test('a leader who is called away, or banned, holds nobody: the others go on, and each of them can go', async () => {
  const g = await away('Holder', 4);
  await sql(`select public.party_auto_release($1, $2, 'called to the battle for the land')`, [g.ids[0], g.id]);
  const r = await run(g), next = g.ids.indexOf(r.leader_id);
  assert.ok(r.status === 'active' && next > 0, `${next}`);
  await sql(`update public.characters set banned_until = now() + interval '1 day' where id = $1`, [r.leader_id]);
  for (const i of [1, 2, 3].filter((x) => x !== next)) {
    await g.ps[i].call('party_auto_stop');
    assert.equal((await g.ps[i].hero()).group_auto, null);
  }
  assert.equal((await run(g)).end_reason, 'alone');
  await nobodyStuck();
});

test('whoever asks to go is at the game at that moment: the hours since the others were there are booked up to it', async () => {
  const g = await away('Longago', 3);
  g.each = pace(await run(g)); g.had = (await run(g)).fights;
  await pass(g, 300);
  await sql(`update public.characters set seen_at = now() - interval '13 hours' where group_auto = $1`, [g.id]);      // longer than fights are made up for
  await slow(() => g.ps[0].call('delete_my_account', { p_name: 'Longagoa' }), { wait: 0 });
  await settle(g);
  await agree(g);
  assert.ok(Math.abs(await minutes(g) / 300 - 1) < 0.15, `${await minutes(g)} of 300 minutes`);
});

test('whoever left the party while hours are open sees the run on his page until they are in the books, also in a party of his own, and can stop it there', async () => {
  const g = await behind('Lingers', 3, 200, (x) => x.ps[2].call('party_leave'));
  const own = await one(`insert into public.parties (leader_id) values ($1) returning id`, [g.ids[2]]);
  await sql(`insert into public.party_members (party_id, character_id) values ($1, $2)`, [own, g.ids[2]]);
  await sql('savepoint busy');
  await sql(`create or replace function public.party_auto_run(rid bigint, p_wait boolean default false, p_job boolean default false) returns void language plpgsql as $$ begin end $$`);   // somebody else is at it
  for (const [fn, auto] of [['party_state', (r) => r.auto], ['party_auto_state', (r) => r]]) {
    const { run: r } = auto(await g.ps[2].call(fn));
    assert.deepEqual([r?.id, r?.status, r?.members.find((m) => m.id === g.ids[2])?.active], [g.id, 'active', true], fn);
  }
  await sql('rollback to savepoint busy');
  await pass(g, 1);
  await g.ps[2].call('party_auto_stop');
  assert.deepEqual([(await sessions(g))[2].end_reason, (await g.ps[2].hero()).group_auto, (await g.ps[2].call('party_state')).auto.run], ['left', null, null]);
  assert.equal((await run(g)).status, 'active');
});

// ---------------------------------------------------------------- who counts, and what must not be in anybody's way

test('a test hero that lives on the server neither keeps a group awake nor wakes it', async () => {
  const g = await away('Livehero', 2);
  const uid = g.ps[1].userId;
  await sql(`insert into public.lab_bots (character_id, user_id, n, live) values ($1, $2, 1, '{}')`, [g.ids[1], uid]);
  const r0 = await run(g);
  await pass(g, 8, [g.ids[1]]);
  await g.ps[1].call('sync');
  assert.equal((await run(g)).fights, r0.fights);
  await pass(g, 5, [g.ids[1]]);
  const n = await real(g);
  await minute();
  const r1 = await agree(g);
  assert.ok(r1.fights - r0.fights > 8);
  assert.equal(await real(g), n + 1, 'a look, not every fight');
  // Its player comes back: now the fights are fought for both.
  await sql(`update public.characters set seen_at = now() where id = $1`, [g.ids[0]]);
  await pass(g, 1, g.ids);
  await g.ps[1].call('sync');
  assert.ok((await run(g)).fights > r1.fights);
});

test('a group that cannot go on keeps none of its heroes from playing', async () => {
  const g = await away('Stuck', 2);
  await pass(g, 10);
  await sql(`create function pg_temp.zz_stuck() returns trigger language plpgsql as $$ begin raise exception 'stuck'; end $$`);
  await sql(`create trigger zz_stuck before update of fights on public.party_autos for each row execute function pg_temp.zz_stuck()`);
  const s = await g.ps[0].call('sync');
  assert.equal(s.character.id, g.ids[0]);
  assert.match(await errors(), new RegExp(`^group ${g.id}: .*stuck`));
  await g.ps[0].call('party_auto_stop');
  assert.equal((await run(g)).end_reason, 'stopped');
});

test('changed circumstances start over: real fights until the new ones are known', async () => {
  const g = await away('Changed', 2);
  const n = await real(g);
  await sql(`update public.characters set str = str + 60 where id = $1`, [g.ids[0]]);
  await pass(g, 12); await settle(g);
  assert.ok(await real(g) - n >= 3, `${await real(g) - n} real fights`);
  assert.ok((await sessions(g))[0].sample.length < 24);
  const m = await real(g);
  await sql(`update public.characters set group_style = coalesce(group_style, '{}') || '{"role": "tank"}' where id = $1`, [g.ids[1]]);
  await pass(g, 12); await settle(g);
  assert.ok(await real(g) - m >= 3);
});

test('an augur who supports the group can heal the one who needs it', async () => {
  const g = await group('Mender', 2, { cls: ['warden', 'augur'], style: [null, { role: 'support', heal_ally_below: 100 }] });
  await sql(`update public.characters set level = 30, intellect = 120 where id = $1`, [g.ids[1]]);
  await sql(`select public.set_hp(id, 1000000) from unnest($1::uuid[]) id`, [g.ids]);
  for (let i = 0; i < 3; i++) {
    await sql(`select public.set_hp($1, 60)`, [g.ids[0]]);
    await sql(`select public.party_auto_fight(r, now()) from public.party_autos r where id = $1`, [g.id]);
    assert.ok(Number(await one(`select count(*) from public.party_fights f, jsonb_array_elements(f.log) l where f.id = (select last_fight from public.party_autos where id = $1) and l ->> 'k' = 'l_ally_heal'`, [g.id])) >= 1);
  }
});
