// v0.39.8: loading what a screen shows: a lost answer empties nothing, is asked for again, and says so in the end.
import test from 'node:test';
import assert from 'node:assert/strict';
import { makeLoader, type Why } from '../../src/lib/loadinto.ts';

type Reply = { data: unknown; error: unknown };
const lost: Reply = { data: null, error: { message: 'TypeError: Failed to fetch', code: '' } };
function setup(replies: (Reply | Promise<Reply>)[]) {
  const notes: (Why | null)[] = [], slept: number[] = [];
  let asked = 0;
  const load = makeLoader(async () => replies[Math.min(asked++, replies.length - 1)], (_k, why) => { notes.push(why); }, [20, 60], async (ms) => { slept.push(ms); await null; });
  return { load, notes, slept, asked: () => asked };
}
const settle = () => new Promise((r) => setTimeout(r, 5));

test('an answer that did not come is asked for again; what is shown stays', async () => {
  const t = setup([lost, lost, { data: 'new', error: null }]);
  let shown = 'old';
  assert.equal(await t.load<string>('bank_state', (d) => { shown = d; }), false);
  assert.equal(shown, 'old');
  await settle();
  assert.equal(shown, 'new');
  assert.deepEqual(t.slept, [20, 60]);
  assert.deepEqual(t.notes, [null]);
});

test('after the last try the screen is told', async () => {
  const t = setup([lost]);
  let shown = 'old';
  await t.load<string>('bank_state', (d) => { shown = d; });
  await settle();
  assert.deepEqual([shown, t.asked(), t.notes], ['old', 3, ['late']]);
});

test('a refusal of the game is shown and not repeated; a function the server lacks is its own case', async () => {
  const no = setup([{ data: null, error: { message: 'You are not there', code: 'P0001', details: '{"k":"e_x"}' } }]);
  let gone = false;
  assert.equal(await no.load('trade_post', () => {}, { refused: () => { gone = true; } }), true);
  await settle();
  assert.deepEqual([no.asked(), no.notes, gone], [1, ['no'], true]);
  const old = setup([{ data: null, error: { message: 'Could not find the function', code: 'PGRST202' } }]);
  await old.load('trade_post', () => {});
  await settle();
  assert.deepEqual([old.asked(), old.notes], [1, ['old']]);
});

test('an answer overtaken by a newer one is dropped', async () => {
  let late: (r: Reply) => void = () => {};
  const t = setup([new Promise<Reply>((r) => { late = r; }), { data: 'second', error: null }]);
  let shown = '';
  const first = t.load<string>('x', (d) => { shown = d; });
  await t.load<string>('x', (d) => { shown = d; });
  late({ data: 'first', error: null });
  await first;
  assert.equal(shown, 'second');
});
