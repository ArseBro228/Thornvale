// v0.39.8: an e-mail link logs in by itself only where nobody else is logged in.
import test from 'node:test';
import assert from 'node:assert/strict';
import { keptUser, linkIsOurs, saveDue, saveStep } from '../../src/lib/authlink.ts';

const b = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');
const jwt = (sub: string, more = {}) => `${b({ alg: 'HS256' })}.${b({ sub, ...more })}.sig`;
const kept = (id: string, guest: boolean) => JSON.stringify({ access_token: jwt(id), refresh_token: 'r', expires_at: 100, user: { id, is_anonymous: guest } });

test('the kept login is read', () => {
  assert.deepEqual(keptUser(kept('a', true)), { id: 'a', guest: true, step: 'guest', until: 100_000 });
  assert.deepEqual(keptUser(JSON.stringify({ access_token: jwt('a', { is_anonymous: true }), refresh_token: 'r' })), { id: 'a', guest: true, step: 'guest', until: 0 });
  assert.equal(keptUser(null), null);
  assert.equal(keptUser('{"x"'), null);
  assert.equal(keptUser('{"user":{"id":"a"}}'), null, 'without a refresh token there is nothing to come back with');
});

test('a link for the same account passes, one for another account does not', () => {
  assert.ok(linkIsOurs(jwt('a'), keptUser(kept('a', true))));
  assert.ok(!linkIsOurs(jwt('b'), keptUser(kept('a', true))));
  assert.ok(!linkIsOurs('nonsense', keptUser(kept('a', false))));
  assert.ok(linkIsOurs(jwt('b'), null), 'nobody is logged in here');
});

test('saving a guest hero: the e-mail, its letter, the password', () => {
  assert.equal(saveStep({ is_anonymous: true }), 'guest');
  assert.equal(saveStep({ is_anonymous: true, new_email: 'a@b.c', user_metadata: { no_password: true } }), 'letter');
  assert.equal(saveStep({ is_anonymous: false, user_metadata: { no_password: true } }), 'password');
  assert.equal(saveStep({ is_anonymous: false, user_metadata: {} }), 'saved');
  assert.equal(saveStep({ is_anonymous: false, new_email: 'x@y.z' }), 'saved', 'a full account that changes its e-mail');
  assert.equal(saveStep(null), 'saved');
});

test('the card comes at level 5 and once more at level 10, and for a missing password at any level', () => {
  assert.deepEqual([1, 4, 5, 9, 10, 40].map((l) => saveDue('guest', l)), [0, 0, 5, 5, 10, 10]);
  assert.deepEqual([1, 2, 3, 4, 5, 10].map((l) => saveDue('guest', l, true)), [0, 0, 3, 3, 5, 10], 'earlier on an iPhone');
  assert.equal(saveDue('password', 1), 11);
  assert.equal(saveDue('saved', 40), 0);
});
