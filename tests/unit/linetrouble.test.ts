// v0.39.8: trouble on the way to the server is told apart from what the game refuses.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { innerTrouble, lineTrouble, noFunction } from '../../src/lib/textcodes.ts';
import { older } from '../../src/lib/versions.ts';

test('the four kinds of trouble, and none', () => {
  assert.equal(lineTrouble({ message: 'TypeError: Failed to fetch', details: 'TypeError: Failed to fetch at x', code: '' }), 'off');
  assert.equal(lineTrouble({ message: 'TypeError: Load failed' }), 'off');
  assert.equal(lineTrouble({ message: 'TypeError: no-answer-in-time' }), 'off');
  assert.equal(lineTrouble({ message: 'JWT expired', code: 'PGRST301' }), 'login');
  assert.equal(lineTrouble({ message: 'permission denied for function play', code: '42501' }), 'login');
  assert.equal(lineTrouble({ message: 'canceling statement due to statement timeout', code: '57014' }), 'busy');
  assert.equal(lineTrouble({ message: '<html><body>502 Bad Gateway</body></html>' }), 'busy');
  assert.equal(lineTrouble({ message: 'email rate limit exceeded', status: 429 }), 'many');
  assert.equal(lineTrouble({ message: 'Too many requests. Wait a moment.', code: 'P0001', details: '{"k":"e_play_rate"}' }), null, 'has words of its own');
  assert.equal(lineTrouble({ message: 'You are not in a fight', code: 'P0001' }), null);
  assert.equal(lineTrouble({ message: 'Invalid login credentials', status: 400, code: 'invalid_credentials' }), null);
  assert.equal(lineTrouble('text'), null);
});

test('only PGRST202 means that the server does not have a function', () => {
  assert.ok(noFunction({ code: 'PGRST202', message: 'Could not find the function' }));
  assert.ok(!noFunction({ code: '42501', message: 'permission denied for function party_state' }));
  assert.ok(!noFunction({ message: 'TypeError: Failed to fetch' }));
  assert.ok(!noFunction(null));
});

test('versions are compared by their numbers', () => {
  assert.ok(older('0.39.8', '0.39.10'));
  assert.ok(!older('0.39.10', '0.39.8'));
  assert.ok(older('0.39.8', '0.40'));
  assert.ok(!older('0.39.8', '0.39.8'));
});

test('a time of the server is never compared with the clock of the device', () => {
  const bad: string[] = [];
  for (const dir of ['src/lib/', 'src/components/']) for (const f of readdirSync(dir)) {
    // Where the two clocks are compared to find the difference, and a window another change is being made to.
    if (!/\.(svelte|ts)$/.test(f) || /^(game\.svelte\.ts|siege\.svelte\.ts|TradeWindow\.svelte|Admin.*)$/.test(f)) continue;
    readFileSync(dir + f, 'utf8').split('\n').forEach((l, i) => { if (/Date\.now\(\)/.test(l) && /new Date\([^)]|Date\.parse\(/.test(l)) bad.push(`${f}:${i + 1}`); });
  }
  assert.deepEqual(bad, [], 'use serverNow() (src/lib/game.svelte.ts)');
});

test('v0.42.6: an error from inside the database is told with its number, without the values in it', () => {
  assert.equal(innerTrouble({ code: '22P02', message: 'invalid input syntax for type integer: "my secret"', details: null }), '22P02 invalid input syntax for type integer: …');
  assert.equal(innerTrouble({ code: '22003', message: 'value "99999999999" is out of range for type integer' }), '22003 value … is out of range for type integer');
  assert.equal(innerTrouble({ code: '23505', message: 'duplicate key value violates unique constraint "x_pkey"', details: 'Key (id)=(5) already exists.' }), '23505 duplicate key value violates unique constraint "x_pkey"');
  assert.equal(innerTrouble({ code: '42703', message: 'column a.b does not exist' }), '42703 column a.b does not exist');
  for (const e of [{ code: 'P0001', message: 'You are not in a fight' }, { code: 'P0001', message: 'x', details: '{"k":"e_play_rate"}' }, { code: '57014', message: 'canceling statement due to statement timeout' },
    { code: '42501', message: 'permission denied' }, { code: 'PGRST202', message: 'Could not find the function' }, { code: '55P03' }, { message: 'TypeError: Failed to fetch' }, null, 'text']) assert.equal(innerTrouble(e), null, JSON.stringify(e));
});
