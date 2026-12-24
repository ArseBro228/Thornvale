// v0.39.8: crashes told by the players' browsers (0306): what is kept, what is not, the limits, and who may read them.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { db, useDb, Player, sql } from './helpers.mjs';

useDb();

const say = (over = {}) => ({ p: JSON.stringify({ kind: 'draw', message: "Cannot read properties of null (reading 'gear')", stack: 'TypeError: x\n    at hero (https://play.example/assets/App-abc.js:10:20)',
  place: 'Hero bar', version: '0.39.8', ua: 'Chrome 131 on Android', lang: 'ua', ...over }) });
const rows = () => sql('select * from public.error_reports order by first_at, fp');
async function admin(name) {
  const p = await Player.create(name);
  await sql('insert into public.admins (user_id) values ($1)', [p.userId]);
  return p;
}
/** The call as somebody who is not logged in. */
async function nobody(over) {
  await sql("select set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', '{\"role\":\"anon\"}', true)");
  await db.query('set local role anon');
  await db.query('select public.report_error($1::jsonb)', [say(over).p]);
  await assert.rejects(async () => { await db.query('savepoint a'); try { await db.query('select public.admin_errors()'); } finally { await db.query('rollback to savepoint a'); } }, /permission denied/);
}

test('the same trouble is one row for each version, with a count and the last hero', async () => {
  const p = await Player.create('Crasher'), q = await Player.create('Crashtwo');
  await p.call('report_error', say());
  await q.call('report_error', say({ message: "Cannot read properties of null (reading 'gear')" }));
  await q.call('report_error', say({ version: '0.39.9' }));
  await nobody();
  const r = await rows();
  assert.equal(r.length, 2);
  const a = r.find((x) => x.version === '0.39.8');
  assert.equal(a.n, 3);
  assert.equal(a.last_hero, q.heroId, 'a report of nobody does not wipe the last hero');
  assert.deepEqual([a.kind, a.place, a.ua, a.lang], ['draw', 'Hero bar', 'Chrome 131 on Android', 'ua']);
});

test('numbers in the message do not make a new trouble, another place in the code does', async () => {
  const p = await Player.create('Counter');
  await p.call('report_error', say({ message: 'row 12 is odd' }));
  await p.call('report_error', say({ message: 'row 977 is odd' }));
  await p.call('report_error', say({ message: 'row 12 is odd', stack: 'x\n at y (https://play.example/assets/B.js:1:2)' }));
  assert.deepEqual((await rows()).map((x) => x.n).sort(), [1, 2]);
});

test('nothing personal is kept, everything is cut to size, and odd input is ignored without an error', async () => {
  const p = await Player.create('Privacy');
  await p.call('report_error', say({ message: `mail to some.body+1@example.org ${'x'.repeat(500)}`, stack: 'token eyJhbGciOi.eyJzdWIi.c2ln\n at a (b.js:1:2)' }));
  const [r] = await rows();
  assert.match(r.message, /^mail to <email> x+$/);
  assert.equal(r.message.length <= 300, true);
  assert.doesNotMatch(r.stack, /eyJ/);
  for (const bad of [null, '[]', '"x"', '{}', '{"kind":"x"}', JSON.stringify({ kind: 'x', message: 'y'.repeat(9000) })]) await p.call('report_error', { p: bad });
  await p.call('report_error', say({ message: 'other', version: "1'; drop" }));
  assert.deepEqual((await rows()).map((x) => x.version).sort(), ['0.39.8', '?']);
});

test('twenty reports an hour from one account, and 300 new kinds of trouble a day', async () => {
  const p = await Player.create('Flooder');
  for (let i = 0; i < 25; i++) await p.call('report_error', say());
  assert.equal((await rows())[0].n, 20);
  await sql(`insert into public.error_reports (fp, version, kind, message) select 'f' || g, '0.1', 'x', 'y' from generate_series(1, 299) g`);
  const q = await Player.create('Late');
  await q.call('report_error', say({ message: 'one too many' }));
  assert.equal((await sql(`select count(*)::int as n from public.error_reports where message = 'one too many'`))[0].n, 0);
  await q.call('report_error', say());
  assert.equal((await sql(`select n from public.error_reports where fp not like 'f%' or length(fp) = 32`))[0].n, 21, 'a known one still counts');
});

test('what was not seen for 30 days goes, with the hourly work too', async () => {
  await sql(`insert into public.error_reports (fp, version, kind, message, last_at) values ('old', '0.1', 'x', 'y', now() - interval '31 days'), ('new', '0.1', 'x', 'y', now() - interval '29 days')`);
  await sql('select public.trade_tick()');
  assert.deepEqual((await rows()).map((x) => x.fp), ['new']);
});

test('only admins read and clear them; a deleted hero leaves the row', async () => {
  const p = await Player.create('Reader');
  await p.call('report_error', say());
  await p.call('report_error', say({ version: '0.39.7' }));
  await assert.rejects(p.call('admin_errors'), /Admins only/);
  await assert.rejects(p.call('admin_errors_clear', {}), /Admins only/);
  await assert.rejects(p.call('error_sweep'), /permission denied/);
  const a = await admin('Errorboss');
  let list = await a.call('admin_errors');
  assert.equal(list.length, 2);
  assert.equal(list[0].hero, 'Reader');
  assert.equal(await a.call('admin_errors_clear', { p_version: '0.39.7' }), 1);
  await sql('delete from public.characters where id = $1', [p.heroId]);
  list = await a.call('admin_errors');
  assert.deepEqual([list.length, list[0].hero], [1, null]);
  assert.equal(await a.call('admin_errors_clear', { p_version: null, p_fp: list[0].fp }), 1);
});

test('nobody reaches the tables directly', async () => {
  const g = await sql(`select grantee, table_name from information_schema.role_table_grants where table_name in ('error_reports', 'error_counts') and grantee in ('anon', 'authenticated', 'PUBLIC')`);
  assert.deepEqual(g, []);
});

test('play_info names the oldest version that may play, once it is set', async () => {
  const p = await Player.create('Oldtab');
  assert.equal((await p.call('play_info')).min_client, null);
  await sql(`update public.net_tune set val = 39008 where key = 'min_client'`);
  assert.equal((await p.call('play_info')).min_client, '0.39.8');
});
