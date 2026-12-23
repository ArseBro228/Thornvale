// v0.36.0: what the long random play found. Duels with a ban, a first blow or a Mimic, the time a fight takes to begin, and the two logs that every player reads in their own language.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { Player, sql, useDb } from './helpers.mjs';
import { theySay } from '../../scripts/serverphrases.mjs';

useDb();

const one = async (q, p = []) => Object.values((await sql(q, p))[0])[0];
const BIG = 100000;

/** Two heroes in the ring. go(state, who, deed) plays one move on that state and gives the state and the log back. */
async function ring(nameA, nameB) {
  const a = await Player.create(nameA), b = await Player.create(nameB);
  const [{ f }] = await sql(`select jsonb_build_array(public.pvp_fighter_live($1, 'a'), public.pvp_fighter_live($2, 'b')) f`, [a.heroId, b.heroId]);
  const plain = { hp: BIG, max: BIG, mana: 500, dodge: 0, block: 0, crit: 0, swings: 1, swings_total: 1, cds: {} };
  const st = (x = {}, y = {}, more = {}) => ({ f: [{ ...f[0], ...plain, ...x }, { ...f[1], ...plain, ...y }], order: [0, 1], pos: 0, round: 4, actor: 0, dist: 1, ...more });
  const [{ id }] = await sql(`insert into public.pvp_fights (location, challenger, target, side_a, side_b, kind, stake, status, live, started_at, state, log)
    values ('hearthmoor', $1, $2, array[$1]::uuid[], array[$2]::uuid[], 'duel', 0, 'active', true, now(), $3::jsonb, '[]') returning id`, [a.heroId, b.heroId, JSON.stringify(st())]);
  const go = async (state, who, deed) => (await sql(`select (x).state st, (x).log log from (select public.pvp_do(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), $3, $4, $5) x
    from public.pvp_fights p where p.id = $1) q`, [id, JSON.stringify(state), who, deed, 1 - who]))[0];
  const use = async (state, who, skill) => (await sql(`select (x).state st, (x).log log from (select public.pvp_use_skill(jsonb_populate_record(p, jsonb_build_object('state', $2::jsonb)), $3, $4, k) x
    from public.pvp_fights p, public.skills k where p.id = $1 and k.id = $5) q`, [id, JSON.stringify(state), who, 1 - who, skill]))[0];
  return { a, b, id, st, go, use };
}

test('a ban on skills and a first blow do not stop a duel, and both leave the way back free', async () => {
  const { st, go, use } = await ring('Forbidder', 'Forbidden');
  const banned = await use(st(), 0, 'look_me_in_the_eye');
  const struck = await go(st({}, { web: { w: { 'first:taken': -0.5 } } }), 0, 'attack');
  for (const [what, r] of Object.entries({ banned, struck })) {
    const next = { ...r.st, actor: 1, pos: 1, dist: 1 };
    for (const deed of ['attack', 'guard', 'skip']) assert.equal((await go(next, 1, deed)).st.f[1].name, 'Forbidden', `${what}: ${deed}`);
    const back = await go(next, 1, 'retreat');
    assert.ok(back.st.dist > 1, `${what}: ${JSON.stringify(back.log)}`);
    assert.equal(typeof back.st.f[1].fb, 'number', 'the round from which they may fall back again');
  }
});

test('the last skill of a fighter is still known after they strike', async () => {
  const { st, go, use } = await ring('Copier', 'Copied');
  const spell = await one(`select id from public.skills where mult > 0 and kind = 'magic' and class = 'arcanist' and scope = 'class' order by min_level limit 1`);
  const cast = await use(st({}, {}, { actor: 1 }), 1, spell);
  assert.ok(cast.st.f[1].lmv?.mv, JSON.stringify(cast.log));
  const r = await go(cast.st, 1, 'attack');
  assert.deepEqual(r.st.f[1].lmv, cast.st.f[1].lmv);
});

test('the numbers of a hero are kept only while a fight is being set up', async () => {
  const p = await Player.create('Quickstart');
  await p.moveTo('mossy_hollow');
  await p.call('start_fight', { p_monster: 'thornrat' });
  assert.notEqual(await one(`select coalesce(current_setting('tv.cs_on', true), '')`), '1', 'nothing is kept after the start');
  assert.equal(await one(`select has_function_privilege('authenticated', 'public.stats_keep(boolean)', 'execute')`), false);
  // Gear put on while the numbers are kept counts at once.
  await sql(`select public.stats_keep(true)`);
  const before = await one(`select max_hp from public.char_stats($1)`, [p.heroId]);
  await sql(`update public.characters set vit = vit + 50 where id = $1`, [p.heroId]);
  assert.ok(await one(`select max_hp from public.char_stats($1)`, [p.heroId]) > before);
  await sql(`select public.stats_keep(false)`);
});

test("a line of the ring's log carries the fighter's name and the sentence as they read it", async () => {
  const { id } = await ring('Speaker', 'Listener');
  const said = ['You root yourself and bark closes over your skin.', 'The blow staggers you: your Momentum is lost.', 'Your oath goes with the blow: 3 Weight.', 'A shield of 40 rises around you.'];
  const log = await one(`select (public.p_log(p, 1, $2::jsonb)).log from public.pvp_fights p where id = $1`, [id, JSON.stringify(said)]);
  assert.deepEqual(log.map((l) => [l.n, l.y, l.s]), said.map((x) => ['Listener', x, 'b']));
  assert.equal(log[0].x, 'Listener: they root themselves and bark closes over their skin.');
  assert.equal(log[1].x, 'Listener: The blow staggers them: their Momentum is lost.');
  // The word list of the translations and the browser turn a sentence round in the same way.
  const src = readFileSync(new URL('../../src/lib/ringtext.ts', import.meta.url), 'utf8');
  const client = new Function(`return ${/export const theySay = (\(t: string\) => [\s\S]*?);\n/.exec(src)[1].replace(': string', '')}`)();
  for (const x of said) {
    const db = await one(`select public.they_say($1)`, [x]);
    assert.equal(theySay(x), db); assert.equal(client(x), db);
  }
});

test("a party's log keeps the code of a line, and the sentence of a line without one", async () => {
  const a = await Player.create('Leader'), b = await Player.create('Helper');
  await a.call('party_invite', { p_name: 'Helper' });
  await b.call('party_accept', { p_party: (await b.call('party_state')).invites[0].party_id });
  await a.moveTo('mossy_hollow'); await b.moveTo('mossy_hollow');
  await a.call('party_start_fight', { p_monster: 'thornrat' });
  const lines = [{ t: 1, w: 'hero', x: 'You hit.', k: 'l_hit', p: ['You strike', 5] }, { t: 1, w: 'hero', x: 'You recover 34 HP.' }];
  const log = await one(`select (public.party_copy_log(g, jsonb_populate_record(null::public.battles, $1::jsonb), 0)).log from public.party_fights g order by id desc limit 1`,
    [JSON.stringify({ character_id: b.heroId, hero: { name: 'Helper' }, log: lines })]);
  const [hit, heal] = log.slice(-2);
  assert.deepEqual([hit.k, hit.p, hit.n, hit.y], ['l_hit', ['You strike', 5], b.heroId, undefined]);
  assert.deepEqual([heal.k, heal.y, heal.x], [undefined, 'You recover 34 HP.', 'Helper recovers 34 HP.']);
});
