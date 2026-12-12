// v0.17.8: every log line and error the server can send has a code the client knows, and the client's
// English from that code reads exactly like the server's own text.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, GameError, sql, playFight } from './helpers.mjs';
import { logCalls, raises, template, branches } from '../../scripts/sqlscan.mjs';
import { CODES, CUSTOM, lineText, errorText } from '../../src/lib/textcodes.ts';

useDb();

const functions = () =>
  sql(`select p.oid::regprocedure::text as sig, p.prosrc as src from pg_proc p
        where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'`);

test('every code the server sends is in src/lib/textcodes.json (run scripts/textcodes.mjs)', async () => {
  const missing = [];
  for (const { sig, src } of await functions()) {
    for (const m of src.matchAll(/log_ev\s*\(\s*[^,]+,\s*[^,]+,\s*'([a-z0-9_]+)'/g)) if (!CODES[m[1]] && !CUSTOM[m[1]]) missing.push(`${sig}: ${m[1]}`);
    for (const m of src.matchAll(/err_ev\s*\(\s*'([a-z0-9_]+)'/g)) if (!CODES[m[1]]) missing.push(`${sig}: ${m[1]}`);
  }
  assert.deepEqual(missing, []);
});

test('new log lines and errors use codes (log_ev / err_ev)', async () => {
  const plain = [];
  for (const { sig, src } of await functions()) {
    if (['log_entry(integer,text,text)', 'log_ev(integer,text,text,jsonb,text)'].includes(sig)) continue;
    for (const c of logCalls(src)) {
      if (c.args.length === 3 && (template(c.args[2]) || branches(c.args[2]))) plain.push(`${sig}: log_entry(..., ${c.args[2].slice(0, 50)})`);
    }
    for (const r of raises(src)) {
      if (!r.hasUsing && r.fmt != null && !/^\s*%\s*$/.test(r.fmt)) plain.push(`${sig}: raise exception '${r.fmt.slice(0, 50)}'`);
    }
  }
  assert.deepEqual(plain, [], 'Write log_ev(...) / raise ... using detail = public.err_ev(...), then run node scripts/textcodes.mjs');
});

// Plays fights and checks each coded line's client text against the server's English.
async function checkFight(name, monster, setup) {
  const p = await Player.create(name);
  await p.moveTo('mossy_hollow');
  if (setup) await setup(p);
  await p.call('start_fight', { p_monster: monster });
  const { battle } = await playFight(p);
  const bad = battle.log.filter((l) => l.k && lineText(l) !== l.x).map((l) => `${l.k}: "${lineText(l)}" vs "${l.x}"`);
  return { bad, coded: battle.log.filter((l) => l.k).length, total: battle.log.length };
}

test('client English for coded lines matches the server text', async () => {
  const runs = [
    await checkFight('Plain', 'thornrat'),
    await checkFight('Wolfer', 'bramble_wolf'),
    await checkFight('Magpie', 'thieving_magpie'),
    await checkFight('Beetle', 'moss_beetle', (p) => sql('update public.characters set level = 6 where id = $1', [p.heroId])),
  ];
  assert.deepEqual(runs.flatMap((r) => r.bad), []);
  const coded = runs.reduce((a, r) => a + r.coded, 0), total = runs.reduce((a, r) => a + r.total, 0);
  assert.ok(coded / total > 0.9, `only ${coded} of ${total} lines have codes`);
});

test('errors carry their code, and the client text matches the message', async () => {
  const p = await Player.create('Oops');
  const errs = [];
  for (const [fn, args] of [
    ['fight_action', { p_action: 'attack' }],
    ['start_fight', { p_monster: 'nope' }],
    ['start_fight', { p_monster: 'thornrat' }],
    ['create_character', { p_name: 'Again', p_class: null }],
  ]) {
    try { await p.call(fn, args); assert.fail(`${fn} should fail`); } catch (e) { assert.ok(e instanceof GameError, e.message); errs.push(e); }
  }
  for (const e of errs) {
    assert.ok(e.details, `no code on "${e.message}"`);
    const d = JSON.parse(e.details);
    assert.ok(CODES[d.k], d.k);
    assert.equal(errorText(e), e.message);
  }
});
