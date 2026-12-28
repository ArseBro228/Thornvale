// v0.40.2: the pages about privacy and terms (public/privacy.html, public/terms.html and their Ukrainian twins).
import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';
import { DISCORD, legal } from '../../src/lib/contact.ts';

const file = (p: string) => new URL(`../../public${p}.html`, import.meta.url);
const read = (p: string) => readFileSync(file(p), 'utf8');
const PAGES = ['privacy', 'terms'] as const;

test('every language of the game leads to a page that is there', () => {
  assert.equal(legal('privacy', 'uk'), '/privacy-uk');
  assert.equal(legal('terms', 'ua'), '/terms-uk');
  for (const p of PAGES) for (const l of ['en', 'ru', 'uk']) assert.ok(existsSync(file(legal(p, l))), `${p} ${l}`);
});

test('both languages say the same: sections, points, links and date', () => {
  for (const p of PAGES) {
    const [en, uk] = [read(`/${p}`), read(`/${p}-uk`)];
    for (const tag of ['<h2>', '<li>', '<p>', '<strong>', '<a ']) assert.equal(en.split(tag).length, uk.split(tag).length, `${p}: ${tag}`);
    const day = { privacy: 28, terms: 25 }[p];
    assert.ok(en.includes(`Version of ${day} December 2026`));
    assert.ok(uk.includes(`Версія від ${day} грудня 2026 року`));
    assert.deepEqual(en.match(/\d+/g)!.join(), uk.match(/\d+/g)!.join(), `${p}: the numbers`);
  }
});

test('the pages need no script, load nothing from elsewhere and leave no note to ourselves', () => {
  for (const p of PAGES) for (const l of ['en', 'uk']) {
    const html = read(legal(p, l));
    assert.doesNotMatch(html, /<script|\son[a-z]+=|<iframe|<img|@import|url\(|TODO|FIXME/i);
    assert.doesNotMatch(html.replace(/https:\/\/\S+/g, ''), /[\w.]+@[\w-]+\.\w+/, 'no address of a person');
    assert.ok(html.includes(`"${DISCORD}"`));
    for (const [, to] of html.matchAll(/href="(\/[a-z-]+)"/g)) assert.ok(existsSync(file(to)), to);
  }
});

test('the service worker leaves these pages alone and answers for the game', () => {
  const on: Record<string, (e: unknown) => void> = {};
  const self = { location: { origin: 'https://game.test' }, addEventListener: (k: string, f: never) => { on[k] = f; } };
  const none = { open: async () => ({ match: async () => undefined, put: async () => {} }), match: async () => undefined, keys: async () => [] };
  vm.runInNewContext(readFileSync(new URL('../../pwa/sw.js', import.meta.url), 'utf8').replace('__FILES__', '[]').replace('__LATER__', '[]'),
    { self, caches: none, fetch: async () => new Response('x'), Response, URL, setTimeout, clearTimeout, console });
  const kept = (path: string) => {
    let answered = false;
    on.fetch({ request: { method: 'GET', mode: 'navigate', url: `https://game.test${path}`, headers: new Headers() }, respondWith: (p: Promise<unknown>) => { answered = true; p.catch(() => {}); }, waitUntil: () => {} });
    return answered;
  };
  for (const p of ['/privacy', '/privacy-uk', '/terms', '/terms-uk', '/watch']) assert.equal(kept(p), false, p);
  assert.equal(kept('/'), true);
});
