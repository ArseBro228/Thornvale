// v0338: the surveyor's story in the client: her tables are places with quests, and the last quest is answered by an end scene.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build, transform, type Plugin } from 'esbuild';
import { compile, compileModule } from 'svelte/compiler';

const lib = fileURLToPath(new URL('../../src/lib/', import.meta.url)), root = fileURLToPath(new URL('../../', import.meta.url));
/** What city.svelte.ts and StoryScene.svelte ask of the rest of the game, as small stand-ins. */
const w: Record<string, unknown> = {
  game: { me: { character: { location: 'emberdeep' }, inventory: [] } },
  rows: [] as unknown[], answer: 'ok' as unknown,
  trData: (x: string) => x, __t: (x: string) => x, trObj: (x: unknown) => x, plural: (n: number, a: string, b: string) => `${n} ${n === 1 ? a : b}`,
  store: { get: () => null, set() {} }, artUrl: () => null, supabase: {}, errText: () => '', toast() {}, refresh: async () => {}, holdFocus: () => {},
  loadInto: async () => {}, contentRevs: async () => {},
};
w.worldRows = async () => w.rows;
w.act = async () => w.answer;
(globalThis as unknown as { __s: unknown }).__s = w;
const stand: Plugin = { name: 'stand', setup(b) {
  b.onResolve({ filter: /^\./ }, (a) => {
    if (a.importer.includes('/node_modules/')) return;
    const path = new URL(a.path, `file://${a.importer ? a.importer.replace(/[^/]+$/, '') : lib}`).pathname;
    return /\/(city\.svelte(\.ts)?|StoryScene\.svelte)$/.test(path) ? { path: path.endsWith('city.svelte') ? `${path}.ts` : path } : { path, namespace: 'stand' };
  });
  b.onLoad({ filter: /.*/, namespace: 'stand' }, () => ({ contents: 'module.exports = globalThis.__s;', loader: 'js' }));
  b.onLoad({ filter: /city\.svelte\.ts$/ }, async (a) => ({ contents: compileModule((await transform(readFileSync(a.path, 'utf8'), { loader: 'ts' })).code, { filename: a.path, generate: 'server' }).js.code, loader: 'js', resolveDir: root }));
  b.onLoad({ filter: /StoryScene\.svelte$/ }, (a) => ({ contents: compile(readFileSync(a.path, 'utf8'), { filename: a.path, generate: 'server' }).js.code, loader: 'ts', resolveDir: root }));
} };
const load = async () => {
  const out = await build({ stdin: { contents: "export * from './city.svelte.ts'; export { default as Scene } from '../components/StoryScene.svelte'; export { render } from 'svelte/server';", resolveDir: lib, sourcefile: `${lib}entry.ts` },
    bundle: true, write: false, format: 'esm', platform: 'node', plugins: [stand], logLevel: 'silent' });
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`);
};
const m = await load();
const words = () => String(m.render(m.Scene).body).replace(/<!--.*?-->/g, '').replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim();

test('a table of the surveyor is a place with quests', async () => {
  w.rows = [{ id: 'emberdeep_surveyor', city: 'emberdeep', name: "Surveyor's table", kind: 'survey', npc: 'surveyor', blurb: null }, { id: 'emberdeep_gate', city: 'emberdeep', name: 'Gate', kind: 'gate', npc: null, blurb: null }];
  await m.loadTown();
  assert.deepEqual(m.city.spots.map((s: { kind: string }) => s.kind), ['quests', 'gate']);
  assert.equal(m.questGiver('surveyor'), 'Perpetua Thwaite');
});

test('the last quest is answered by an end scene, the others are not, nor one that was refused', async () => {
  await m.claimQuest('first_varnholt_29');
  assert.equal(m.story.scene, null);
  w.answer = null;
  await m.claimQuest('first_varnholt_30');
  assert.equal(m.story.scene, null);
  w.answer = 'ok';
  await m.claimQuest('first_varnholt_30');
  assert.equal(m.story.scene.title, 'A white place');
  assert.match(words(), /Perpetua Thwaite A white place Her answer comes.*something to come back for\."/);
  assert.match(words(), /Continue$/, 'the smaller ink is a page of its own');
  m.story.scene = { ...m.story.scene, intro: 'One. Two.' };
  assert.match(words(), /Close$/, 'nothing begins after it');
  m.story.scene = { ...m.story.scene, end: false };
  assert.match(words(), /Begin$/);
});

test('a page of a scene never ends inside a quotation, in Ukrainian either', () => {
  m.story.scene = { title: '', npc: '', intro: 'Вона пише: «Раз. Два. Три. Я лишаю його білим». А нижче інше. І ще.' };
  assert.match(words(), /Три\. Я лишаю його білим»\. (Skip|А нижче)/);
});
