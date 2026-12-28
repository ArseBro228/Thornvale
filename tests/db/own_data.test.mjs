// "Download my data" (Settings, Account): whatever a hero has a row in, the file comes, and the row is in it.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql } from './helpers.mjs';

useDb();

const lists = async () => (await sql('select to_jsonb(public.export_tables()) t'))[0].t;   // [name in the file, table, column of the hero]

/** A row of this hero in any table: what must be there gets a plain value. Foreign keys, triggers and checks are off in this test. */
async function rowIn(table, column, heroId) {
  const cols = await sql(`select a.attname n, t.typcategory c, t.typname t, (select e.enumlabel from pg_enum e where e.enumtypid = t.oid order by e.enumsortorder limit 1) first
      from pg_attribute a join pg_type t on t.oid = a.atttypid
     where a.attrelid = $1::regclass and a.attnum > 0 and not a.attisdropped and a.attnotnull and not a.atthasdef and a.attidentity = '' and a.attname <> $2`, [`public.${table}`, column]);
  const plain = ({ c, t, first }) => (first != null ? `'${first}'` : c === 'N' ? '1' : c === 'B' ? 'false' : c === 'D' ? 'now()' : c === 'A' ? `'{}'` : c === 'T' ? `'1 hour'`
    : t === 'uuid' ? 'gen_random_uuid()' : t === 'json' || t === 'jsonb' ? `'{}'` : `'x'`);
  await sql(`insert into public.${table} (${[column, ...cols.map((c) => `"${c.n}"`)].join(', ')}) values (${['$1', ...cols.map(plain)].join(', ')}) on conflict do nothing`, [heroId]);
}

test('the file comes for a hero who has a row in every list it is made of', async () => {
  const p = await Player.create('Collector'), all = await lists();
  assert.ok(all.length > 70, `${all.length} lists`);
  await sql(`set local session_replication_role = 'replica'`);
  for (const t of new Set(all.map((l) => l[1])))
    for (const { conname } of await sql(`select conname from pg_constraint where conrelid = $1::regclass and contype = 'c'`, [`public.${t}`])) await sql(`alter table public.${t} drop constraint "${conname}"`);
  for (const [name, table, column] of all) {
    const mine = async () => (await sql(`select count(*)::int n from public.${table} where ${column} = $1`, [p.heroId]))[0].n;
    if (!await mine()) await rowIn(table, column, p.heroId);
    assert.ok(await mine(), `${name}: a row in ${table}`);
  }
  await sql(`set local session_replication_role = 'origin'`);
  const d = await p.call('export_my_data');
  for (const [name, table] of all) assert.ok(Array.isArray(d[name]) && d[name].length > 0 && d[name].every((r) => typeof r === 'object'), `${name} (${table}) is in the file`);
});

test('a hero on the ladders gets the file, with the places', async () => {
  const p = await Player.create('Laddered');
  await sql(`update public.characters set level = 20, xp = 1234 where id = $1`, [p.heroId]);
  await sql(`update public.ladders set at = '-infinity' where kind = 'level'`);
  assert.ok((await p.call('ladder', { p_kind: 'level' })).me.place > 0);
  const d = await p.call('export_my_data');
  const [l] = d.ladders;
  assert.deepEqual([l.kind, l.v, l.x], ['level', 20, 1234]);
  assert.equal(l.character_id, undefined);
});
