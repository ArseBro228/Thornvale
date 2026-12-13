// v0.19.7: friends and the block list.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql } from './helpers.mjs';

useDb();

test('ask, accept, list and remove a friend', async () => {
  const a = await Player.create('Amity');
  const b = await Player.create('Bonder');
  assert.equal(await a.call('friend_add', { p_name: 'bonder' }), 'sent');
  let sb = await b.call('friends_state');
  assert.equal(sb.incoming.length, 1);
  assert.equal(sb.incoming[0].name, 'Amity');
  await b.call('friend_answer', { p_from: a.heroId, p_accept: true });
  const sa = await a.call('friends_state');
  assert.deepEqual(sa.friends.map((f) => f.name), ['Bonder']);
  assert.equal(sa.outgoing.length, 0);
  assert.ok('land' in sa.friends[0] && 'online' in sa.friends[0]);
  await assert.rejects(a.call('friend_add', { p_name: 'Bonder' }), /already your friend/);
  await b.call('friend_remove', { p_friend: a.heroId });
  assert.equal((await a.call('friends_state')).friends.length, 0);
});

test('asking someone who already asked you makes you friends at once', async () => {
  const a = await Player.create('Mutual');
  const b = await Player.create('Reply');
  await a.call('friend_add', { p_name: 'Reply' });
  assert.equal(await b.call('friend_add', { p_name: 'Mutual' }), 'friends');
  assert.equal((await b.call('friends_state')).friends.length, 1);
});

test('declining and cancelling drop the request', async () => {
  const a = await Player.create('Asker');
  const b = await Player.create('Decliner');
  await a.call('friend_add', { p_name: 'Decliner' });
  await b.call('friend_answer', { p_from: a.heroId, p_accept: false });
  assert.equal((await a.call('friends_state')).outgoing.length, 0);
  await a.call('friend_add', { p_name: 'Decliner' });
  await a.call('friend_cancel', { p_to: b.heroId });
  assert.equal((await b.call('friends_state')).incoming.length, 0);
  await assert.rejects(b.call('friend_answer', { p_from: a.heroId, p_accept: true }), /gone/);
});

test('blocking ends the friendship and stops requests, invites, trades and challenges both ways', async () => {
  const a = await Player.create('Blocker');
  const b = await Player.create('Pest');
  await a.call('friend_add', { p_name: 'Pest' });
  await b.call('friend_answer', { p_from: a.heroId, p_accept: true });
  await a.call('block_hero', { p_name: 'Pest' });
  assert.equal((await a.call('friends_state')).friends.length, 0);
  assert.deepEqual((await a.call('friends_state')).blocked.map((x) => x.name), ['Pest']);
  await b.moveTo('mossy_hollow');
  await a.moveTo('mossy_hollow');
  for (const [p, fn, args] of [
    [b, 'friend_add', { p_name: 'Blocker' }],
    [a, 'friend_add', { p_name: 'Pest' }],
    [b, 'party_invite', { p_name: 'Blocker' }],
    [b, 'trade_open', { p_char: a.heroId }],
    [b, 'pvp_challenge', { p_target: a.heroId, p_stake: 0 }],
  ]) {
    await assert.rejects(p.call(fn, args), (e) => e instanceof GameError && /blocked/.test(e.message), fn);
  }
  await a.call('unblock_hero', { p_id: b.heroId });
  assert.equal(await b.call('friend_add', { p_name: 'Blocker' }), 'sent');
});

test('no friending yourself or nobody', async () => {
  const a = await Player.create('Loner');
  await assert.rejects(a.call('friend_add', { p_name: 'Loner' }), /own best friend/);
  await assert.rejects(a.call('friend_add', { p_name: 'Nobodyhere' }), /No hero is called/);
  await sql('select 1');
});
