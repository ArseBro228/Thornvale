// v0.42.1: the kitchen says why a pot cannot be cooked before anybody asks the server (src/lib/pot.ts). What it says is what pot_dish() asks for.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, db, sql } from './helpers.mjs';
import { EACH_MAX, fitsMethod, POT_MAX, POT_MIN } from '../../src/lib/pot.ts';

useDb();

/** The server's word on a pot: its dish, or null when it takes no such pot. */
async function dish(items, method) {
  await db.query('savepoint pot');
  try { return (await sql('select (public.pot_dish($1, $2)).*', [items, method]))[0]; } catch { await db.query('rollback to savepoint pot'); return null; }
}

test('every way of cooking takes the families it says and no others', async () => {
  const one = Object.fromEntries((await sql('select distinct on (family) family, id from public.ingredients order by family, id')).map((x) => [x.family, x.id]));
  const families = Object.keys(one);
  assert.ok(families.length > 12, families.join(', '));
  let yes = 0, no = 0;
  for (const method of ['boil', 'stew', 'roast', 'fry', 'bake', 'raw', 'brew']) for (const family of families) for (const other of ['veg', 'spice']) {
    if (family === other) continue;
    const says = fitsMethod(method, [family, other]), does = !!(await dish({ [one[family]]: 1, [one[other]]: 1 }, method));
    assert.equal(says, does, `${method}: ${family} and ${other}`);
    if (does) yes++; else no++;
  }
  assert.ok(yes > 30 && no > 30, `${yes} pots cook, ${no} do not`);
});

test('a pot takes as many ingredients as the kitchen says', async () => {
  const ids = (await sql(`select id from public.ingredients where family = 'veg' order by id limit $1`, [POT_MAX + 1])).map((x) => x.id);
  assert.equal(ids.length, POT_MAX + 1);
  const pot = (n) => Object.fromEntries(ids.slice(0, n).map((id) => [id, 1]));
  assert.equal(await dish(pot(POT_MIN - 1), 'roast'), null);
  assert.ok(await dish(pot(POT_MIN), 'roast') && await dish(pot(POT_MAX), 'roast'));
  assert.equal(await dish(pot(POT_MAX + 1), 'roast'), null);
  const many = (q) => dish({ [ids[0]]: q, [ids[1]]: 1 }, 'roast');
  assert.notEqual((await many(EACH_MAX)).sig, (await many(EACH_MAX - 1)).sig);
  assert.equal((await many(EACH_MAX + 1)).sig, (await many(EACH_MAX)).sig, 'more of one kind changes nothing');
});
