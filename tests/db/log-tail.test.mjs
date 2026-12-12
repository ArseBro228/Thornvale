// v0.17.7: fight answers carry only the new log lines when the client says what it has.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const fullLog = async (battleId) => (await sql('select log from public.battles where id = $1', [battleId]))[0].log;

test('without p_since the answer has the whole log (older clients)', async () => {
  const p = await Player.create('OldClient');
  await p.moveTo('mossy_hollow');
  const start = await p.call('start_fight', { p_monster: 'thornrat' });
  const b = await p.call('fight_action', { p_action: 'attack' });
  assert.equal(b.log_from, undefined);
  assert.deepEqual(b.log, await fullLog(start.id));
});

test('with p_since each answer has only the new lines, and they add up to the full log', async () => {
  const p = await Player.create('NewClient');
  await p.moveTo('mossy_hollow');
  const start = await p.call('start_fight', { p_monster: 'thornrat' });
  let log = start.log;
  for (let i = 0; i < 300; i++) {
    const b = await p.call('fight_action', { p_action: 'attack', p_since: log.length, p_battle: start.id });
    assert.equal(b.log_from, log.length);
    log = log.concat(b.log);
    assert.deepEqual(log, await fullLog(start.id), `log differs after action ${i + 1}`);
    if (b.status !== 'active') return;
  }
  assert.fail('fight did not end');
});

test('a wrong battle id or a too-large p_since gets the full log', async () => {
  const p = await Player.create('Confused');
  await p.moveTo('mossy_hollow');
  const start = await p.call('start_fight', { p_monster: 'thornrat' });
  const other = await p.call('fight_action', { p_action: 'attack', p_since: 1, p_battle: start.id + 999 });
  assert.equal(other.log_from, undefined);
  const tooFar = await p.call('fight_action', { p_action: 'attack', p_since: 10_000, p_battle: start.id });
  assert.equal(tooFar.log_from, undefined);
  assert.deepEqual(tooFar.log, await fullLog(start.id));
});

test('log_tail on its own', async () => {
  const j = { id: 1, log: [{ x: 'a' }, { x: 'b' }, { x: 'c' }] };
  const tail = async (since) => (await sql('select public.log_tail($1::jsonb, $2) as r', [j, since]))[0].r;
  assert.deepEqual(await tail(null), j);
  assert.deepEqual(await tail(1), { id: 1, log: [{ x: 'b' }, { x: 'c' }], log_from: 1 });
  assert.deepEqual(await tail(3), { id: 1, log: [], log_from: 3 });
  assert.deepEqual(await tail(4), j);
  assert.deepEqual(await tail(-1), j);
});

test('party poll: only new lines for the fight, own battle log left out while it runs', async () => {
  const lead = await Player.create('Leader');
  const mate = await Player.create('Mate');
  await lead.call('party_invite', { p_name: 'Mate' });
  const invites = (await mate.call('party_state')).invites;
  await mate.call('party_accept', { p_party: invites[0].party_id });
  await lead.moveTo('mossy_hollow');
  await mate.moveTo('mossy_hollow');
  await lead.call('party_start_fight', { p_monster: 'bramble_wolf' });

  let fight = (await mate.call('party_state')).fight;
  assert.equal(fight.status, 'active');
  assert.ok(Array.isArray(fight.mine.log), 'a full poll keeps the own log');
  let log = fight.log;

  for (let i = 0; i < 300 && fight.status === 'active'; i++) {
    for (const p of [lead, mate]) {
      const s = await p.call('party_state', { p_fight: fight.id, p_since: log.length });
      if (s.fight.status !== 'active') break;
      await p.call('fight_action', { p_action: 'attack' }).catch(() => {}); // a hero may be down or done
    }
    const s = (await mate.call('party_state', { p_fight: fight.id, p_since: log.length }));
    assert.equal(s.fight.log_from, log.length);
    log = log.concat(s.fight.log);
    fight = s.fight;
    const shared = (await sql('select log from public.party_fights where id = $1', [fight.id]))[0].log;
    assert.deepEqual(log, shared, `party log differs after round ${i + 1}`);
    if (fight.status === 'active') {
      assert.equal(fight.mine.log, undefined);
      assert.equal(fight.mine.log_omitted, true);
    }
  }
  assert.notEqual(fight.status, 'active');
  // After the end your battle row comes with its log, or marked as the same as the fight's.
  assert.ok(fight.mine.log_shared === true || Array.isArray(fight.mine.log));
});
