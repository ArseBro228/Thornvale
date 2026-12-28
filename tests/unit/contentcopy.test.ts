// v0.40.1: a table is downloaded again when the table changed, not when a word of the translation did (src/lib/contentcopy.ts).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { rowsFor, type Kept } from '../../src/lib/contentcopy.ts';

type Row = { id: string; name: string };
/** A device: what it keeps, how often it downloaded. `say` is the dictionary of the moment. */
function device() {
  const store: Partial<Record<'own' | 'english', Kept>> = {};
  const d = {
    store, loads: 0, say: {} as Record<string, string>, server: [{ id: 'wolf', name: 'Grey Wolf' }] as Row[] | null, same: true,
    ask: (rev: string, lang: string, dict: number) => rowsFor<Row>({
      rev, lang, dict,
      kept: async (w) => store[w] ?? null, keep: (w, c) => { store[w] = c; },
      load: async () => { d.loads++; return d.server && JSON.stringify(d.server); },
      translate: (rows) => { for (const r of rows) r.name = d.say[r.name] ?? r.name; return rows; },
      same: () => d.same,
    }),
  };
  return d;
}

test('English: one download, one copy, until the table changes', async () => {
  const d = device();
  assert.equal((await d.ask('7|', 'en', 0))![0].name, 'Grey Wolf');
  await d.ask('7|', 'en', 0);
  assert.equal(d.loads, 1);
  assert.deepEqual(Object.keys(d.store), ['own']);
  await d.ask('8|', 'en', 0);
  assert.equal(d.loads, 2);
});

test('a corrected word is put into the rows on the device, without a download', async () => {
  const d = device();
  d.say = { 'Grey Wolf': 'Сірий вовк' };
  assert.equal((await d.ask('7|', 'ua', 1))![0].name, 'Сірий вовк');
  d.say = { 'Grey Wolf': 'Сіроманець' };
  assert.equal((await d.ask('7|', 'ua', 2))![0].name, 'Сіроманець');
  assert.equal((await d.ask('7|', 'ua', 2))![0].name, 'Сіроманець');
  assert.equal(d.loads, 1);
  await d.ask('8|', 'ua', 2);
  assert.equal(d.loads, 2, 'the table itself changed');
});

test('a changed language uses the English rows that are there', async () => {
  const d = device();
  await d.ask('7|', 'en', 0);
  d.say = { 'Grey Wolf': 'Сірий вовк' };
  assert.equal((await d.ask('7|', 'ua', 1))![0].name, 'Сірий вовк');
  assert.equal(d.loads, 1);
});

test('v0.42.0: rows that are here before the words wait for them, and are kept under the revision the words had then', async () => {
  const d = device();
  let come = (_: number) => {};
  const rows = rowsFor<Row>({
    rev: '7|', lang: 'ua', dict: 0, kept: async (w) => d.store[w] ?? null, keep: (w, c) => { d.store[w] = c; }, load: async () => JSON.stringify(d.server),
    words: () => new Promise((r) => { come = r; }), translate: (all) => { for (const r of all) r.name = d.say[r.name] ?? r.name; return all; }, same: () => d.same,
  });
  await new Promise((r) => setTimeout(r, 5));
  assert.deepEqual([JSON.parse(d.store.english!.json)[0].name, d.store.own], ['Grey Wolf', undefined], 'the English rows are safe at once');
  d.say = { 'Grey Wolf': 'Сірий вовк' };
  come(4);
  assert.equal((await rows)![0].name, 'Сірий вовк');
  assert.equal((await d.ask('7|', 'ua', 4))![0].name, 'Сірий вовк');
  assert.equal(d.loads, 0, 'found on the device');
});

test('copies made before v0.40.1 stay good; what a hero may see is part of the stamp', async () => {
  const d = device();
  d.store.own = { stamp: '7|ua|3|', json: '[{"id":"wolf","name":"Вовк"}]' };
  assert.equal((await d.ask('7|', 'ua', 3))![0].name, 'Вовк');
  d.store.own = { stamp: '7|ua|3|true|2', json: '[{"id":"wolf","name":"Вовк"}]' };
  assert.equal((await d.ask('7|true|2', 'ua', 3))![0].name, 'Вовк');
  assert.equal(d.loads, 0);
  await d.ask('7|true|3', 'ua', 3);
  assert.equal(d.loads, 1);
});

test('a failed download and a broken copy are not kept; a dictionary that changed on the way keeps only the English', async () => {
  const d = device();
  d.server = null;
  assert.equal(await d.ask('7|', 'ua', 1), null);
  assert.deepEqual(d.store, {});
  d.server = [{ id: 'wolf', name: 'Grey Wolf' }];
  d.store.english = { stamp: '7|en|0|', json: '[{' };
  d.same = false;
  assert.equal((await d.ask('7|', 'ua', 1))!.length, 1);
  assert.equal(d.store.own, undefined);
  assert.equal(JSON.parse(d.store.english!.json)[0].name, 'Grey Wolf');
});
