// v0.40.1: the screens that are files of their own (src/lib/screens.ts), and which part of the client goes into which file.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { chunkNames, LAYERS } from '../../scripts/lib/chunks.mjs';
import { neededBy } from '../../scripts/lib/wordcut.mjs';

const list = readFileSync('src/lib/screens.ts', 'utf8');
const screens = [...list.matchAll(/^ {2}(\w+): \{ get: \(\) => import\('\.\.\/components\/(\w+)\.svelte'\)/gm)];
const sources = ['src', 'src/lib', 'src/components'].flatMap((d) => readdirSync(d).filter((f) => /\.(svelte|ts)$/.test(f)).map((f) => [`${d}/${f}`, readFileSync(`${d}/${f}`, 'utf8')] as const));

test('every screen on the list exists, under its own name', () => {
  assert.ok(screens.length > 50);
  assert.equal(screens.length, [...list.matchAll(/\bimport\('/g)].length, 'a line this test cannot read');
  for (const [, name, file] of screens) {
    assert.equal(name, file);
    assert.ok(existsSync(`src/components/${file}.svelte`), file);
  }
});

test('nobody imports a screen in the plain way: that would put it back into the start download', () => {
  const names = new Set(screens.map((s) => s[1])), bad: string[] = [];
  for (const [f, text] of sources) for (const m of text.matchAll(/^\s*import (?!type\b)[^;'"]*from '[^']*\/(\w+)\.svelte'/gm)) if (names.has(m[1])) bad.push(`${f}: ${m[1]}`);
  assert.deepEqual(bad, []);
});

test('the list itself is imported by main.ts alone', () => {
  assert.deepEqual(sources.filter(([, text]) => /import (?!type\b)[^;]*from '[^']*\/screens'/.test(text)).map(([f]) => f), ['src/main.ts']);
});

test('the start page needs nothing of the game', () => {
  // Everything src/Gate.svelte imports in the plain way, all the way down.
  const seen = new Set<string>(), queue = ['src/Gate.svelte'];
  while (queue.length) {
    const f = queue.pop()!;
    if (seen.has(f)) continue;
    seen.add(f);
    for (const m of readFileSync(f, 'utf8').matchAll(/^\s*(?:import|export) (?!type\b)(?:[^;'"]*from )?'(\.[^']+)'/gm)) {
      const at = new URL(m[1], `file:///${f}`).pathname.slice(1), hit = ['', '.ts'].map((x) => at + x).find((x) => existsSync(x));
      assert.ok(hit, `${f}: ${m[1]}`);
      if (/\.(ts|svelte)$/.test(hit!)) queue.push(hit!);
    }
  }
  assert.ok(seen.has('src/components/Login.svelte') && seen.has('src/lib/i18n/index.svelte.ts'));
  assert.deepEqual([...seen].filter((f) => /\/(game\.svelte|types|LazyHost|HeroBar)\b/.test(f)), []);
  assert.ok(seen.size < 40, `${seen.size} files: ${[...seen].join(' ')}`);
});

test('v0.42.0: the drawings of gear come behind the first screen', () => {
  const first = [...neededBy('.', 'src/App.svelte')];
  assert.ok(first.includes('src/lib/gearart.svelte.ts') && first.length > 150);
  assert.deepEqual(first.filter((f) => /\/(forgeart|shapeart|toolart|armorart|jewelart)\.ts$/.test(f)), []);
  const plain = sources.filter(([f, text]) => f !== 'src/lib/forgeart.ts' && /import (?!type\b)[^;]*from '[^']*\/(forgeart|shapeart)'/.test(text)).map(([f]) => f);
  assert.deepEqual(plain, [], 'one plain import puts 70 kB back into the start or into a screen: take them from gearart.svelte.ts');
});

test('modules go into layers', () => {
  const S = '/g/src/', L = `${S}lib/`, C = `${S}components/`;
  const needs: Record<string, string[]> = {
    [`${S}main.ts`]: [`${S}app.css`, `${L}screens.ts`, `${L}i18n/index.svelte.ts`],
    [`${S}app.css`]: [], [`${L}screens.ts`]: [], [`${L}textcodes.json`]: [], '/g/node_modules/svelte/a.js': [], '\0virtual:pictures/art': [],
    [`${L}i18n/index.svelte.ts`]: [`${L}textcodes.json`, '/g/node_modules/svelte/a.js'],
    [`${S}App.svelte`]: [`${C}WorldMap.svelte`, `${C}Tabs.svelte`, `${L}chat.svelte.ts`],
    [`${S}Gate.svelte`]: [`${C}Login.svelte`], [`${C}Login.svelte`]: [`${L}login.svelte.ts`, `${L}i18n/index.svelte.ts`], [`${L}login.svelte.ts`]: ['/g/node_modules/svelte/a.js'],
    [`${C}WorldMap.svelte`]: [`${C}WorldMap.svelte?svelte&type=style&lang.css`, `${C}Tabs.svelte`, `${L}areas.ts`],
    [`${C}WorldMap.svelte?svelte&type=style&lang.css`]: [], [`${C}Tabs.svelte`]: [`${L}toolart.ts`],
    [`${L}types.ts`]: [`${L}i18n/index.svelte.ts`], [`${L}areas.ts`]: [`${L}types.ts`], [`${L}toolart.ts`]: ['\0virtual:pictures/art'],
    [`${L}game.svelte.ts`]: [`${L}types.ts`, `${L}line.svelte.ts`, `${L}login.svelte.ts`], [`${L}line.svelte.ts`]: ['/g/node_modules/svelte/a.js'], [`${L}chat.svelte.ts`]: [`${L}game.svelte.ts`],
    [`${C}Guild.svelte`]: [`${L}guildonly.ts`], [`${L}guildonly.ts`]: [],
  };
  const of = chunkNames(Object.keys(needs), (id: string) => needs[id] ?? []);
  const got = Object.fromEntries(Object.keys(needs).map((id) => [id.split('/').pop(), of(id)]));
  assert.deepEqual(got, {
    'main.ts': undefined, 'app.css': undefined, 'screens.ts': undefined, 'index.svelte.ts': 'boot', 'textcodes.json': 'codes', 'a.js': 'vendor', art: 'pics',
    'Gate.svelte': 'gate', 'Login.svelte': 'gate', 'login.svelte.ts': 'gate',
    'App.svelte': 'App', 'WorldMap.svelte': 'map', 'WorldMap.svelte?svelte&type=style&lang.css': 'map', 'Tabs.svelte': 'ui', 'toolart.ts': 'draw', 'types.ts': 'types', 'areas.ts': 'facts',
    'line.svelte.ts': 'state0', 'game.svelte.ts': 'game', 'chat.svelte.ts': 'state', 'Guild.svelte': undefined, 'guildonly.ts': undefined,
  });
  for (const c of Object.values(got)) if (c) assert.ok(LAYERS.includes(c), c);
});
