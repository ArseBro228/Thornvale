// v0.40.1: the build splits src/lib/patchnotes.ts into the newest notes and the older ones (scripts/lib/patchnotes.mjs).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { PATCH_NOTES } from '../../src/lib/patchnotes.ts';
import { LEAST, splitNotes } from '../../scripts/lib/patchnotes.mjs';

const notes = (...v: string[]) => v.map((version) => ({ version }));
const split = (...v: string[]) => { const s = splitNotes(notes(...v)); return [s.recent.length, s.older.length]; };

test('the newest minor version stays together, however long it is', () => {
  assert.deepEqual(split('0.40.5', '0.40.4', '0.40.3', '0.40.2', '0.40.1', '0.39.9', '0.39.8'), [5, 2]);
});
test('a minor version that has just begun takes the one before with it', () => {
  assert.deepEqual(split('0.40.0', '0.39.9', '0.39.8', '0.39.7', '0.39.6', '0.38.9', '0.38.8'), [5, 2]);
  assert.deepEqual(split('0.41.0', '0.40.1', '0.40.0', '0.39.9', '0.39.8', '0.38.9'), [5, 1]);
});
test('a short list is all new', () => {
  assert.deepEqual(split('0.1.1', '0.1.0'), [2, 0]);
  assert.deepEqual(split(), [0, 0]);
});
test('no note is lost, and a release does not change the older ones', () => {
  const { recent, older } = splitNotes(PATCH_NOTES);
  assert.deepEqual([...recent, ...older], PATCH_NOTES);
  assert.ok(recent.length >= LEAST);
  const [a, b, c] = PATCH_NOTES[0].version.split('.').map(Number);
  // v0.41.2: once in the life of a minor version the older ones do change: with its fourth note it has enough of its own, and
  // the minor version before it goes over to them.
  const own = PATCH_NOTES.filter((n) => n.version.startsWith(`${a}.${b}.`)).length;
  const goesOver = own + 1 === LEAST ? recent.slice(own) : [];
  const next = splitNotes([{ ...PATCH_NOTES[0], version: `${a}.${b}.${c + 1}` }, ...PATCH_NOTES]);
  assert.deepEqual(next.older, [...goesOver, ...older]);
});
