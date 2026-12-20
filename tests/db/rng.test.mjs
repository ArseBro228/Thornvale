// v0.31.1: random numbers. The counter-based generator gives the same values in the database and in the browser,
// has no modulo bias, and its public seeds can never tell a player what the server will roll.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, Player, sql, db, secureDice, clime } from './helpers.mjs';
import { rngRaw, rngFloat, rngInt, rngPick, hexToBytes, bytesToHex } from '../../src/lib/rng.ts';

useDb();

/** Chi-square statistic of observed counts against equal expected counts. */
const chi2 = (counts, n) => counts.reduce((a, c) => a + (c - n / counts.length) ** 2 / (n / counts.length), 0);
// Critical values at p = 0.001: a correct generator fails one run in a thousand; a biased one fails at once.
const CRIT = { 5: 20.52, 9: 27.88, 99: 148.23, 255: 330.52 };
/** The 8 bytes of a double as hex (how float8send() shows it), so values are compared bit for bit. */
const bits = (x) => { const b = Buffer.alloc(8); b.writeDoubleBE(x); return b.toString('hex'); };

test('the database and the browser give the same values (raw, float, int, pick)', async () => {
  const keys = ['00', 'ff'.repeat(32), '0123456789abcdef'.repeat(4), 'a1'.repeat(80)];
  const streams = ['', 'a', 'timer', 'cell 7:3', 'Погода', '🌩 storm'];
  const idx = [0, 1, 2, 255, 256, 65535, 4294967296, 9007199254740991, -1, -4294967297];
  let n = 0;
  for (const k of keys) for (const s of streams) {
    const rows = await sql(
      `select i::text as i, encode(public.rng_raw(decode($1, 'hex'), $2, i, 0), 'hex') as raw0,
              encode(public.rng_raw(decode($1, 'hex'), $2, i, 3), 'hex') as raw3,
              encode(float8send(public.rng_float(decode($1, 'hex'), $2, i)), 'hex') as f,
              public.rng_int(decode($1, 'hex'), $2, i, 6) as d6,
              public.rng_int(decode($1, 'hex'), $2, i, 1000) as k1,
              public.rng_int(decode($1, 'hex'), $2, i, 2147483647) as big,
              public.rng_int(decode($1, 'hex'), $2, i, 1610612736) as odd,
              public.rng_pick(decode($1, 'hex'), $2, i, array[1, 0, 3, 6]::numeric[]) as pick
         from unnest($3::bigint[]) i`, [k, s, idx.map(String)]);
    const key = hexToBytes(k);
    for (const r of rows) {
      const i = BigInt(r.i);
      assert.equal(bytesToHex(rngRaw(key, s, i, 0)), r.raw0);
      assert.equal(bytesToHex(rngRaw(key, s, i, 3)), r.raw3);
      assert.equal(bits(rngFloat(key, s, i)), r.f);
      assert.equal(rngInt(key, s, i, 6), r.d6);
      assert.equal(rngInt(key, s, i, 1000), r.k1);
      assert.equal(rngInt(key, s, i, 2147483647), r.big);
      assert.equal(rngInt(key, s, i, 1610612736), r.odd);
      assert.equal(rngPick(key, s, i, [1, 0, 3, 6]), r.pick);
      n++;
    }
  }
  assert.equal(n, keys.length * streams.length * idx.length);
});

test('fixed test vectors (they must never change: stored seeds would give other results)', async () => {
  const [r] = await sql(`select encode(float8send(public.rng_float('\\x01', 'a', 1)), 'hex') as f, public.rng_int('\\x01', 'a', 1, 6) as i,
                                encode(public.rng_raw('\\x01', 'a', 1, 0), 'hex') as raw`);
  assert.equal(r.f, '3f17ae9d752ae000');
  assert.equal(bits(rngFloat(hexToBytes('01'), 'a', 1)), r.f);
  assert.equal(r.i, 5);
  assert.equal(r.raw, bytesToHex(rngRaw(hexToBytes('01'), 'a', 1, 0)));
});

test('any index can be asked for in any order, and nothing is stored', async () => {
  const a = await sql(`select i, public.rng_float('\\x2a', 's', i) as f from generate_series(0, 49) i order by i`);
  const b = await sql(`select i, public.rng_float('\\x2a', 's', i) as f from generate_series(0, 49) i order by i desc`);
  assert.deepEqual(a.map((r) => r.f), b.map((r) => r.f).reverse());
  const [one] = await sql(`select encode(float8send(public.rng_float('\\x2a', 's', 1000000007)), 'hex') as f`);
  assert.equal(one.f, bits(rngFloat(hexToBytes('2a'), 's', 1000000007)));
  // another stream or another key is another sequence
  const [o] = await sql(`select public.rng_float('\\x2a', 't', 0) as t, public.rng_float('\\x2b', 's', 0) as k`);
  assert.notEqual(o.t, a[0].f);
  assert.notEqual(o.k, a[0].f);
});

test('distribution: floats are even, whole numbers have no modulo bias', async () => {
  const N = 60000;
  const [f] = await sql(
    `select array(select count(*)::int from (select floor(public.rng_float('\\x07', 'dist', i) * 100)::int as b
                    from generate_series(1, $1) i) x group by b order by b) as bins,
            (select avg(public.rng_float('\\x07', 'dist', i)) from generate_series(1, $1) i) as mean,
            (select min(public.rng_float('\\x07', 'dist', i)) from generate_series(1, $1) i) as lo,
            (select max(public.rng_float('\\x07', 'dist', i)) from generate_series(1, $1) i) as hi`, [N]);
  assert.equal(f.bins.length, 100);
  assert.ok(chi2(f.bins, N) < CRIT[99], `floats: chi2 ${chi2(f.bins, N)}`);
  assert.ok(Math.abs(f.mean - 0.5) < 0.006, `mean ${f.mean}`);
  assert.ok(f.lo >= 0 && f.hi < 1);
  for (const n of [6, 10]) {
    const [d] = await sql(
      `select array(select count(*)::int from (select public.rng_int('\\x07', 'die', i, $2) as b
                      from generate_series(1, $1) i) x group by b order by b) as bins`, [N, n]);
    assert.equal(d.bins.length, n);
    assert.ok(chi2(d.bins, N) < CRIT[n - 1], `1d${n}: chi2 ${chi2(d.bins, N)}`);
  }
  // n = 3 * 2^29: a plain "% n" over 32-bit words would put 75% of the results below 2^30. Unbiased: 66.7%.
  const [m] = await sql(
    `select count(*) filter (where public.rng_int('\\x07', 'bias', i, 1610612736) < 1073741824)::int as low
       from generate_series(1, 20000) i`);
  assert.ok(Math.abs(m.low / 20000 - 2 / 3) < 0.015, `share below 2^30: ${m.low / 20000}`);
});

test('gameplay dice: every function rolls with rnd(), which is even, unseedable and never repeats', async () => {
  const direct = await sql(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace
                             and p.prokind = 'f' and p.prosrc ~ '\\mrandom\\(\\)' and p.proname <> 'rnd'`);
  assert.deepEqual(direct.map((r) => r.proname), [], 'these still call random() directly');
  const users = await sql(`select count(*)::int as n from pg_proc p where p.pronamespace = 'public'::regnamespace
                            and p.prosrc like '%public.rnd()%'`);
  assert.ok(users[0].n >= 70, `${users[0].n} functions roll with rnd()`);

  // With the test switch on, setseed() fixes the dice (that is what keeps the other tests repeatable).
  const seeded = async () => { await db.query('select setseed(0.5)'); return (await sql('select public.rnd() as r'))[0].r; };
  assert.equal(await seeded(), await seeded());
  // The game itself: no seed, no repeats.
  await secureDice();
  assert.notEqual(await seeded(), await seeded());
  const N = 200000;
  const [s] = await sql(
    `with x as materialized (select public.rnd() as r from generate_series(1, $1))
     select array(select count(*)::int from (select floor(r * 256)::int as b from x) y group by b order by b) as bins,
            (select count(distinct r)::int from x) as uniq, (select min(r) from x) as lo, (select max(r) from x) as hi,
            (select avg(r) from x) as mean`, [N]);
  assert.equal(s.bins.length, 256);
  assert.ok(chi2(s.bins, N) < CRIT[255], `rnd: chi2 ${chi2(s.bins, N)}`);
  assert.equal(s.uniq, N);
  assert.ok(s.lo >= 0 && s.hi < 1);
  assert.ok(Math.abs(s.mean - 0.5) < 0.004, `mean ${s.mean}`);
});

test('seeds: a player gets public seeds only, with the next one ready before the current one ends', async () => {
  const a = await Player.create('Seeda');
  const b = await Player.create('Seedb');
  const sa = await a.call('rng_seeds');
  const sb = await b.call('rng_seeds');
  assert.equal(sa.period, 1800);
  for (const k of [sa.cur.key, sa.next.key, sa.world.key]) assert.match(k, /^[0-9a-f]{64}$/);
  // the windows join, and "now" is inside the current one
  assert.equal(sa.cur.until, sa.next.from);
  assert.equal(sa.cur.until - sa.cur.from, 1800 * 1000);
  assert.ok(sa.cur.from <= Date.now() + 5000 && Date.now() - 5000 < sa.cur.until);
  assert.equal(sa.next.id, sa.cur.id + 1);
  // asking again (a reconnect, two tabs at once) gives the very same seeds: nothing is stored or used up
  assert.deepEqual(await a.call('rng_seeds'), sa);
  // each hero has their own, the world's is shared
  assert.notEqual(sa.cur.key, sb.cur.key);
  assert.notEqual(sa.cur.key, sa.next.key);
  assert.equal(sa.world.key, sb.world.key);
  // when the period turns, today's "next" is tomorrow's "current"
  const [k] = await sql(`select encode(public.rng_key('pub|' || $1 || '|' || $2), 'hex') as k`, [a.heroId, sa.cur.id + 1]);
  assert.equal(k.k, sa.next.key);
  // a player without a hero gets nothing
  assert.equal(await (await Player.create(null)).call('rng_seeds'), null);
});

test('seeds: nothing a player can read leads to a server key', async () => {
  const p = await Player.create('Snoop');
  // the master key, the derivation and the generator itself are closed to players (and to visitors)
  for (const role of ['authenticated', 'anon']) {
    const [g] = await sql(
      `select has_table_privilege($1, 'public.rng_keys', 'select') as master,
              has_function_privilege($1, 'public.rng_key(text)', 'execute') as derive,
              has_function_privilege($1, 'public.rng_raw(bytea, text, bigint, int)', 'execute') as raw,
              has_function_privilege($1, 'public.rnd()', 'execute') as rnd,
              has_table_privilege($1, 'public.net_tune', 'select') as tune`, [role]);
    assert.deepEqual(g, { master: false, derive: false, raw: false, rnd: false, tune: false }, role);
  }
  await assert.rejects(p.call('rng_key', { p_label: 'srv|weather' }), /permission denied/);
  // server streams use other keys than anything sent out, and a public key says nothing about them
  const s = await p.call('rng_seeds');
  const [k] = await sql(`select encode(public.rng_key('srv|weather'), 'hex') as weather, encode(key, 'hex') as master,
                                length(key) as len from public.rng_keys, (select 1) x`);
  assert.equal(k.len, 32);
  const sent = JSON.stringify(s);
  assert.ok(!sent.includes(k.weather) && !sent.includes(k.master));
  // the labels a player can cause to be derived always start with 'pub'
  const [src] = await sql(`select prosrc from pg_proc where oid = 'public.rng_seeds()'::regprocedure`);
  const labels = [...src.prosrc.matchAll(/rng_key\('([^']*)'/g)].map((m) => m[1]);
  assert.ok(labels.length >= 3 && labels.every((l) => l.startsWith('pub')), labels.join(', '));
});

test('weather is a keyed stream: the same for everyone in a cell, unknowable without the key', async () => {
  await clime({ on: true });
  const zones = await sql(`select id from public.regions where terrain <> 'cavern' order by id limit 40`);
  const t = '2026-06-10 12:00:00+00';
  const w1 = await sql(`select z, public.weather_at(z, $2::timestamptz) as w from unnest($1::text[]) z`, [zones.map((z) => z.id), t]);
  const w2 = await sql(`select z, public.weather_at(z, $2::timestamptz) as w from unnest($1::text[]) z`, [zones.map((z) => z.id), t]);
  assert.deepEqual(w1, w2);
  const [src] = await sql(`select prosrc from pg_proc where oid = 'public.weather_at(text, timestamptz)'::regprocedure`);
  assert.ok(!/hashtext/.test(src.prosrc), 'weather still uses hashtext');
  assert.match(src.prosrc, /rng_key\('srv\|weather'\)/);
  // with another master key the weather is another weather: it really depends on the secret
  const week = `select string_agg(coalesce(public.weather_at(z, $2::timestamptz + make_interval(hours => h)), '-'), ',' order by z, h) as s
                  from unnest($1::text[]) z, generate_series(0, 165, 3) h`;
  const before = (await sql(week, [zones.map((z) => z.id), t]))[0].s;
  await sql(`update public.rng_keys set key = decode(repeat('5a', 32), 'hex')`);
  const after = (await sql(week, [zones.map((z) => z.id), t]))[0].s;
  assert.notEqual(before, after);
});
