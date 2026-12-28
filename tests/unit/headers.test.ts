// v0.39.9: the security headers of the site (public/_headers, scripts/headers.mjs). The policy names the inline script of
// index.html by its hash; a wrong one would switch off the repair of a stuck start without a word.
import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { DATABASES, fill, forEveryPage, policy, scriptHashes } from '../../scripts/headers.mjs';

const read = (f: string) => readFileSync(new URL(`../../${f}`, import.meta.url), 'utf8');
const pages = [read('index.html'), read('watch.html')];
const sha = (t: string) => `'sha256-${createHash('sha256').update(t).digest('base64')}'`;

test('the policy lets the inline scripts of the start page run, and only those', () => {
  assert.deepEqual(scriptHashes('<script src="/a.js"></script><script type="module" src="/b.js"></script><script>\n go();\n</script>'), [sha('\n go();\n')]);
  const own = pages.flatMap(scriptHashes);
  assert.equal(own.length, 3);   // what fetches the game's files, what shows the kept frame, and what repairs a start that got stuck
  const p = policy(pages, undefined);
  assert.ok(p.includes(`script-src 'self' ${own.join(' ')};`), p);
  assert.ok(!/script-src[^;]*unsafe/.test(p));
});

test('a handler written into the markup is refused at build time', () => {
  assert.throws(() => policy(['<button onclick="go()">x</button>'], undefined), /inline handler/);
  for (const m of pages[0].matchAll(/<script>([\s\S]*?)<\/script>/g)) assert.ok(!/\son[a-z]+=["']/.test(m[1]), 'nor written by a script of the start page');
});

test('both databases are reachable from every site, a local one only in a build for it', () => {
  const p = policy(pages, DATABASES[0]);
  for (const d of DATABASES) assert.ok(p.includes(d) && p.includes(d.replace('https', 'wss')), d);
  assert.ok(!p.includes('127.0.0.1'));
  assert.match(policy(pages, 'http://127.0.0.1:54321/'), /http:\/\/127\.0\.0\.1:54321 ws:\/\/127\.0\.0\.1:54321/);
  const watch = read('src/watch/watch.ts');
  assert.deepEqual([...watch.matchAll(/https:\/\/[a-z]+\.supabase\.co/g)].map((m) => m[0]).sort(), [...DATABASES].sort());
});

test('_headers keeps its cache rules and says the rest for every page', () => {
  const out = fill(read('public/_headers'), pages, undefined);
  const all = forEveryPage(out);
  assert.deepEqual(Object.keys(all).filter((k) => !/^Content-Security-Policy/.test(k)).sort(),
    ['Cross-Origin-Opener-Policy', 'Permissions-Policy', 'Referrer-Policy', 'Strict-Transport-Security', 'X-Content-Type-Options', 'X-Frame-Options']);
  assert.match(all['Content-Security-Policy-Report-Only'] ?? all['Content-Security-Policy'], /^default-src 'self';.*frame-ancestors 'none'$/);
  assert.match(out, /\/assets\/\*\n {2}Cache-Control: public, max-age=31536000, immutable/);
  assert.ok(out.split('\n').every((l) => l.length <= 2000));
  assert.throws(() => fill('/*\n  X: y\n', pages, undefined), /__CSP__/);
});
