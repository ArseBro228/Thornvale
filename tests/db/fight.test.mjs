// Scripted solo fights through the same RPCs the client uses.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, playFight } from './helpers.mjs';

useDb();

test('a new hero starts classless at the Wreck of the Gull', async () => {
  const p = await Player.create('Tester', { wreck: true });
  const h = await p.hero();
  assert.equal(h.class, null);
  assert.equal(h.location, 'gull_wreck');
  assert.equal(h.city_spot, null);
  const me = await p.call('get_my_state');
  assert.equal(me.character.name, 'Tester');
  assert.equal(me.battle, null);
});

test('hero names are checked', async () => {
  const p = await Player.create();
  await assert.rejects(p.call('create_character', { p_name: '1bad', p_class: null }), /Name must be/);
  await Player.create('Taken');
  await assert.rejects(p.call('create_character', { p_name: 'taken', p_class: null }), /name is taken/);
});

test('cannot fight a monster from another zone', async () => {
  const p = await Player.create('Wanderer');
  await assert.rejects(p.call('start_fight', { p_monster: 'thornrat' }), GameError);
  await assert.rejects(p.call('fight_action', { p_action: 'attack' }), /not in a fight/);
});

test('attacking a thornrat until the fight ends', async () => {
  const p = await Player.create('Ratcatcher');
  await p.moveTo('mossy_hollow');
  const before = await p.hero();

  const start = await p.call('start_fight', { p_monster: 'thornrat' });
  assert.equal(start.status, 'active');
  assert.equal(start.monster_id, 'thornrat');
  assert.equal(start.monster_hp, start.monster_max_hp);
  assert.ok(start.hero_hp > 0 && start.hero_hp <= start.hero_max_hp);

  const { battle, steps } = await playFight(p);
  // Monster HP only goes down and never below zero; the log only grows.
  let hp = start.monster_hp;
  let len = start.log.length;
  for (const b of steps) {
    assert.ok(b.monster_hp <= hp, 'monster HP went up');
    assert.ok(b.monster_hp >= 0 && b.hero_hp >= 0);
    assert.ok(b.log.length >= len, 'log shrank');
    hp = b.monster_hp;
    len = b.log.length;
  }
  assert.ok(['won', 'lost'].includes(battle.status), battle.status);

  const after = await p.hero();
  assert.notEqual(after.action, 'fight');
  if (battle.status === 'won') {
    assert.equal(battle.monster_hp, 0);
    assert.ok(after.xp > before.xp || after.level > before.level, 'no XP for a win');
  }
});

test('the same seed plays the same fight', async () => {
  // useDb sets the seed before each test, so replaying inside one test needs a fresh seed each time.
  const play = async (name) => {
    const p = await Player.create(name);
    await p.moveTo('mossy_hollow');
    await p.call('start_fight', { p_monster: 'moss_beetle' });
    const { battle } = await playFight(p);
    return { status: battle.status, turns: battle.turn, hp: battle.hero_hp };
  };
  const { db } = await import('./helpers.mjs');
  await db.query('select setseed(0.1)');
  const a = await play('SeedA');
  await db.query('select setseed(0.1)');
  const b = await play('SeedB');
  assert.deepEqual(a, b);
});
