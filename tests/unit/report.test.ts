// v0.39.8: what a crash report may hold (src/lib/report.ts): enough to find the trouble, nothing that belongs to a person.
import assert from 'node:assert/strict';
import { test } from 'node:test';
(globalThis as Record<string, unknown>).__APP_VERSION__ = '0.39.8';
const { browserOf, sayOf, scrub } = await import('../../src/lib/report.ts');

test('a report holds no login, address, id or link parameter', () => {
  const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.dBjftJeZ4CVP-mB92K27uhbUJU1p1r';
  assert.equal(scrub(`bad token ${jwt} here`), 'bad token <token> here');
  assert.equal(scrub('user some.one+x@mail.example.com not found'), 'user <email> not found');
  assert.equal(scrub('no row 0b9fdf0e-1f0a-4c62-9f1f-0123456789ab'), 'no row <id>');
  assert.equal(scrub('at go (https://play.example/assets/index-Ab12.js?v=3#access_token=abc:10:5)'), 'at go (https://play.example/assets/index-Ab12.js:10:5)');
  assert.ok(!/secret/.test(scrub('refresh v1' + 'secret'.repeat(12))));
});

test('text somebody typed does not travel in the words of an error', () => {
  const typed = 'meet me at the old mill tonight, bring the gold and tell nobody';
  assert.ok(!scrub(`Unexpected token 'm', "${typed}" is not valid JSON`).includes('mill'));
  assert.ok(!scrub(`cannot read '${typed}'`).includes('mill'));
});

test('trouble of the line, of the browser and of its extensions is not told', () => {
  for (const m of ['Failed to fetch', 'NetworkError when attempting to fetch resource.', 'Load failed', 'ResizeObserver loop completed with undelivered notifications.', 'Script error.'])
    assert.equal(sayOf('promise', new TypeError(m)), null, m);
  assert.equal(sayOf('error', Object.assign(new Error('x is undefined'), { stack: 'at chrome-extension://abc/x.js:1:1' })), null);
  assert.equal(sayOf('promise', null), null);
  assert.ok(sayOf('file', new TypeError('Failed to fetch dynamically imported module')), 'a missing file of the game is');
});

test('a real crash is told with its version, its place and a plain name of the browser', () => {
  const s = sayOf('window', new TypeError('gear is null'), 'Hero')!;
  assert.deepEqual(Object.keys(s).sort(), ['kind', 'lang', 'message', 'place', 'stack', 'ua', 'version']);
  assert.equal(s.version, '0.39.8');
  assert.equal(s.message, 'gear is null');
  assert.ok(sayOf('error', new Error('a'.repeat(3) + ' b'.repeat(900)))!.message.length <= 300);
});

test('the browser is a name and a number, not a fingerprint', () => {
  assert.equal(browserOf('Mozilla/5.0 (Linux; Android 14; SM-S911B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36'), 'Chrome 131 on Android');
  assert.equal(browserOf('Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.2903.70'), 'Edge 131 on Windows');
  assert.equal(browserOf('Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1'), 'Safari 18 on iOS');
  assert.equal(browserOf('Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0'), 'Firefox 133 on Linux');
});
