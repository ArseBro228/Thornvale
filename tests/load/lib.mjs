// Shared pieces of the load tests: where they may run, synthetic players, the HTTP client that measures.
//
// SAFETY: these tests create accounts and hammer the API. They refuse to run against anything but a database
// and an API on this machine (127.0.0.1 / localhost, or a Docker bridge address such as 172.18.0.3: the API
// container itself, which skips Docker's port forwarder; that forwarder dies under thousands of open connections).
// Never point them at the live game or the testers' database.
import { createHmac, randomBytes } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import pg from 'pg';
import { heldHashes, IN_PARTS, mergeParts, whole } from '../../src/lib/parts.ts';

export const API = process.env.LOAD_API ?? 'http://127.0.0.1:54321';
export const DB = process.env.LOAD_DB ?? 'postgresql://postgres:postgres@127.0.0.1:54322/postgres';
// The local Supabase stack's well-known demo secret and anon key (public values, the same on every install).
const JWT_SECRET = process.env.LOAD_JWT_SECRET ?? 'super-secret-jwt-token-with-at-least-32-characters-long';
export const ANON = process.env.LOAD_ANON_KEY ?? mint({ role: 'anon', iss: 'supabase-demo' });

for (const [name, u] of [['LOAD_API', API], ['LOAD_DB', DB]]) {
  const host = new URL(u).hostname;
  const bridge = /^172\.(1[6-9]|2\d|3[01])\.\d+\.\d+$/.test(host);
  if (!['127.0.0.1', 'localhost', '::1'].includes(host) && !bridge) {
    console.error(`${name} points at ${host}. Load tests only run against a local, throwaway stack.`);
    process.exit(2);
  }
}

export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
export function b64(x) { return Buffer.from(typeof x === 'string' ? x : JSON.stringify(x)).toString('base64url'); }
/** A signed token like the ones the auth service hands out (so the auth service itself is not part of the test). */
export function mint(claims, secret = JWT_SECRET) {
  const head = b64({ alg: 'HS256', typ: 'JWT' });
  const body = b64({ aud: 'authenticated', exp: Math.floor(Date.now() / 1000) + 6 * 3600, ...claims });
  return `${head}.${body}.${createHmac('sha256', secret).update(`${head}.${body}`).digest('base64url')}`;
}

export async function connect() {
  const db = new pg.Client({ connectionString: DB });
  await db.connect();
  return db;
}

/**
 * Makes sure `n` synthetic heroes exist (Zz00001...), each a level 12 hero in Mossy Hollow with gear in the bag,
 * some passives and plenty of stat points, and brings every one of them back to a clean start.
 */
/** How many heroes share one place. Real players are spread over the map; `LOAD_PER_PLACE=100000` puts everyone
 *  in one spot (a crowd), which is its own test: what each player sees of the others grows with the crowd. */
export const PER_PLACE = Math.max(1, Number(process.env.LOAD_PER_PLACE ?? 25));
const placeOf = (n) => Math.floor((n - 1) / PER_PLACE);
const zoneOf = (k) => (k === 0 ? 'mossy_hollow' : `zz_load_${String(k).padStart(3, '0')}`);
const ratOf = (k) => (k === 0 ? 'thornrat' : `zz_rat_${String(k).padStart(3, '0')}`);

/** Enough places for n heroes: copies of Mossy Hollow, each with its own copy of the Thornrat, so that every
 *  hero plays exactly the same fights wherever it stands. (Local, synthetic rows in a throwaway database.) */
async function places(db, n) {
  for (let k = 1; k <= placeOf(n); k++) {
    await db.query(`insert into public.zones select (jsonb_populate_record(null::public.zones, to_jsonb(z) || jsonb_build_object('id', $1::text, 'name', $2::text))).*
                      from public.zones z where z.id = 'mossy_hollow' on conflict (id) do nothing`, [zoneOf(k), `Load Hollow ${k}`]);
    await db.query(`insert into public.monsters select (jsonb_populate_record(null::public.monsters, to_jsonb(m) || jsonb_build_object('id', $1::text, 'zone_id', $2::text))).*
                      from public.monsters m where m.id = 'thornrat' on conflict (id) do nothing`, [ratOf(k), zoneOf(k)]);
  }
}

export async function players(db, n) {
  await db.query(`create table if not exists public._load_heroes (n int primary key, user_id uuid not null, hero_id uuid not null)`);
  const have = (await db.query(`select count(*)::int as c from public._load_heroes`)).rows[0].c;
  const perks = (await db.query(`select id from public.perks where class = 'web' and kind <> 'start' and req_start is null order by md5(id) limit 12`)).rows.map((r) => r.id);
  const items = (await db.query(`select id from public.item_templates where min_level between 5 and 12 and slot in ('weapon', 'chest', 'head', 'ring', 'legs') order by md5(id) limit 14`)).rows.map((r) => r.id);
  for (let i = have + 1; i <= n; i++) {
    await db.query('begin');
    try {
      const uid = (await db.query(`insert into auth.users (id, aud, role) values (gen_random_uuid(), 'authenticated', 'authenticated') returning id`)).rows[0].id;
      await db.query(`select set_config('request.jwt.claim.sub', $1, true), set_config('request.jwt.claims', $2, true)`, [uid, JSON.stringify({ sub: uid, role: 'authenticated' })]);
      await db.query('set local role authenticated');
      const hid = (await db.query(`select public.create_character(p_name => $1, p_class => null) as id`, [`Zz${String(i).padStart(5, '0')}`])).rows[0].id;
      await db.query('reset role');
      await db.query(`insert into public.character_perks (character_id, perk_id, rank) select $1, unnest($2::text[]), 1 on conflict do nothing`, [hid, perks]);
      for (const it of items) await db.query(`select public.roll_item($1, $2)`, [hid, it]);
      await db.query(`insert into public._load_heroes values ($1, $2, $3)`, [i, uid, hid]);
      await db.query('commit');
    } catch (e) {
      await db.query('rollback');
      throw e;
    }
    if (i % 100 === 0) console.error(`  ${i} heroes made`);
  }
  await reset(db, n);
  const rows = (await db.query(`select n, user_id, hero_id from public._load_heroes where n <= $1 order by n`, [n])).rows;
  return rows.map((r) => ({ n: r.n, uid: r.user_id, hid: r.hero_id, monster: ratOf(placeOf(r.n)), token: mint({ sub: r.user_id, role: 'authenticated' }) }));
}

/** Every synthetic hero back to the same start: idle in its place, full health, no fight, no party, clean counters,
 *  and seen by nobody (a hero that was online in the last run would still stand in everyone's "who is here"). */
export async function reset(db, n = 0) {
  // an overloaded run leaves requests behind that are still being worked off: let them finish first
  for (let i = 0; i < 90; i++) {
    const busy = (await db.query(`select count(*)::int as c from pg_stat_activity where state <> 'idle' and pid <> pg_backend_pid() and usename = 'authenticator'`)).rows[0].c;
    if (!busy) break;
    await sleep(1000);
  }
  await db.query(`delete from public.battles b using public._load_heroes h where b.character_id = h.hero_id`);
  await db.query(`delete from public.auto_sessions s using public._load_heroes h where s.character_id = h.hero_id`).catch(() => {});
  await db.query(`delete from public.adventure_log l using public._load_heroes h where l.character_id = h.hero_id`).catch(() => {});
  await db.query(`delete from public.party_members m using public._load_heroes h where m.character_id = h.hero_id`).catch(() => {});
  await db.query(`delete from public.play_done; delete from public.play_state`).catch(() => {});
  const count = Math.max(n, (await db.query(`select coalesce(max(n), 0)::int as c from public._load_heroes`)).rows[0].c);
  await places(db, count);
  for (let k = 0; k <= placeOf(count); k++) {
    await db.query(
      `update public.characters c set location = $1, city_spot = null, level = 12, xp = 0, str = 25, agi = 25, intellect = 25, vit = 30,
              stat_points = 1000000, gold = 50000, action = null, action_ends_at = null, action_zone = null, auto_monster = null, route = '{}',
              seen_at = now() - interval '1 day', prowl_at = null,
              discovered = array(select distinct unnest(c.discovered || array['hearthmoor', 'mossy_hollow', $1]))
         from public._load_heroes h where c.id = h.hero_id and h.n between $2 and $3`, [zoneOf(k), k * PER_PLACE + 1, (k + 1) * PER_PLACE]);
    await db.query(`insert into public.monster_records (character_id, monster_id, kills)
                    select h.hero_id, $1, 100 from public._load_heroes h where h.n between $2 and $3
                    on conflict (character_id, monster_id) do update set kills = 100`, [ratOf(k), k * PER_PLACE + 1, (k + 1) * PER_PLACE]);
  }
  await db.query(`update public.characters c set hp = (select max_hp from public.char_stats(c.id)), hp_updated_at = now()
                    from public._load_heroes h where c.id = h.hero_id`);
}

// ---- measuring -------------------------------------------------------------------------------------------

export class Meter {
  constructor() { this.lat = []; this.by = new Map(); this.errors = new Map(); this.requests = 0; this.failed = 0; this.out = 0; this.in = 0; this.zip = 0;
    this.byCall = new Map(); this.actions = []; this.actionsFailed = 0; this.slowActions = 0; this.calls = 0; this.refused = 0; this.on = true; }
  /** `refusal` = the game said no by its own rules (a hero ambushed at night cannot start another fight): the
   *  server worked as it should, so it is counted apart from failures (5xx, timeouts, dropped connections). */
  note(name, ms, ok, bytesOut, answer, why, refusal = false) {
    if (!this.on) return;
    // What the answer weighs on the way: the hosted Data API sends it gzipped, and the plan's monthly traffic counts that.
    const zip = gzipSync(answer, { level: 6 }).length + 250;
    this.requests++; this.lat.push(ms); this.out += bytesOut; this.in += answer.length + 250; this.zip += zip;
    const b = this.by.get(name) ?? { n: 0, ms: 0, zip: 0, lat: [] }; b.n++; b.ms += ms; b.zip += zip; b.lat.push(ms); this.by.set(name, b);
    if (!ok) { if (refusal) this.refused++; else this.failed++; this.errors.set(why, (this.errors.get(why) ?? 0) + 1); }
  }
  /** One answer inside a batch: the first one a player gets of a kind is whole, the later ones carry only what changed. */
  noteCall(fn, first, entry) {
    if (!this.on) return;
    const b = this.byCall.get(fn) ?? { first: 0, firstZip: 0, later: 0, laterZip: 0 };
    const zip = gzipSync(JSON.stringify(entry), { level: 6 }).length;
    if (first) { b.first++; b.firstZip += zip; } else { b.later++; b.laterZip += zip; }
    this.byCall.set(fn, b);
  }
  /** One thing the player did, from the click to the fresh state on screen. */
  action(ms, ok) { if (!this.on) return; this.actions.push(ms); if (!ok) this.actionsFailed++; if (ms > 2000) this.slowActions++; }
}
export const pct = (arr, p) => { if (!arr.length) return null; const a = [...arr].sort((x, y) => x - y); return a[Math.min(a.length - 1, Math.floor((p / 100) * a.length))]; };
export const round = (x, d = 1) => (x == null ? null : Math.round(x * 10 ** d) / 10 ** d);

const HEAD = 420;   // bytes of request line + headers a browser sends with each call (apikey, bearer token, origin...): measured once, see README
/** Calls an RPC the way the Data API is called. Returns { ok, data, error, ms }. */
export async function rpc(meter, p, fn, args = {}, name = fn) {
  const body = JSON.stringify(args);
  const t0 = performance.now();
  let res, text = '', ok = false, why = '', refusal = false;
  try {
    res = await fetch(`${API}/rest/v1/rpc/${fn}`, { method: 'POST', body,
      headers: { apikey: ANON, authorization: `Bearer ${p.token}`, 'content-type': 'application/json' } });
    text = await res.text();
    ok = res.ok;
    if (!ok) {
      try {
        const e = JSON.parse(text);
        refusal = res.status === 400 && e.code === 'P0001' && fn !== 'play';
        let k = ''; try { k = JSON.parse(e.details ?? '{}').k ?? ''; } catch { /* plain text */ }
        why = `${res.status} ${k || (refusal ? `refused: ${e.message}` : e.code ?? e.message ?? '')}`.slice(0, 70);
      } catch { why = `${res.status}`; }
    }
  } catch (e) {
    why = `network ${e.cause?.code ?? e.message}`.slice(0, 60);
  }
  const ms = performance.now() - t0;
  meter.note(name, ms, ok, body.length + HEAD, text, why, refusal);
  let data = null;
  if (ok && text) { try { data = JSON.parse(text); } catch { /* empty */ } }
  return { ok, data, ms, why, status: res?.status ?? 0, text };
}
/** A table read (the old client read the latest battles this way). */
export async function get(meter, p, path, name) {
  const t0 = performance.now();
  let ok = false, text = '', why = '';
  try {
    const res = await fetch(`${API}/rest/v1/${path}`, { headers: { apikey: ANON, authorization: `Bearer ${p.token}` } });
    text = await res.text(); ok = res.ok; if (!ok) why = `${res.status}`;
  } catch (e) { why = `network ${e.cause?.code ?? e.message}`.slice(0, 60); }
  meter.note(name, performance.now() - t0, ok, HEAD + path.length, text, why);
  return { ok };
}

const inParts = (c) => IN_PARTS.has(c.f) && !process.env.LOAD_WHOLE;
/** A turn of a fight, which travels alone: the player says what it holds of the last one. Returns the answer of rpc() with the whole fight. */
export async function turn(meter, p, args) {
  if (process.env.LOAD_WHOLE) return rpc(meter, p, 'fight_action', args);
  const r = await rpc(meter, p, 'fight_action', { ...args, p_held: heldHashes(p.fight) });
  if (!r.ok) return r;
  const now = r.data.u ? p.fight ?? new Map() : mergeParts(p.fight, r.data);
  if (!now) throw new Error('the parts of a fight do not add up');
  p.fight = now;
  return { ...r, data: whole(now) };
}
/**
 * The new client's transport in small: one play() request for a list of calls. `calls` = [{f, a?, g?, cond?}].
 * Returns the entries. Keeps the player's sequence number, the hashes of conditional answers and what it holds of the
 * big ones (v0.41.6: only what changed travels; LOAD_WHOLE=1 asks for whole answers, as the client before it did).
 */
export async function play(meter, p, calls, name) {
  p.held ??= new Map(); p.parts ??= new Map(); p.seq ??= 0; p.inst ??= randomBytes(6).toString('hex');
  const hasAct = calls.some((c) => c.act);
  const env = { i: p.inst, t: Date.now(), c: calls.map((c) => {
    const o = { f: c.f };
    if (c.a) o.a = c.a;
    if (c.g) o.g = c.g;
    if (c.cond) o.h = p.held.get(c.f + JSON.stringify(c.a ?? {})) ?? '';
    if (inParts(c)) o.p = heldHashes(p.parts.get(c.f));
    return o;
  }) };
  if (hasAct) { env.k = randomBytes(12).toString('hex'); env.n = ++p.seq; }
  const r = await rpc(meter, p, 'play', { p: env }, name ?? `play[${calls.map((c) => c.f).join('+')}]`);
  if (meter.on) meter.calls += calls.length - 1;
  if (!r.ok || !r.data) return { ok: false, r: [], why: r.why };
  let bad = 0;
  p.seen ??= new Set();
  r.data.r.forEach((e, i) => {
    meter.noteCall(calls[i].f, !p.seen.has(calls[i].f), e);
    p.seen.add(calls[i].f);
    if (inParts(calls[i]) && (e.c || e.z || e.u)) {
      const now = e.u ? p.parts.get(calls[i].f) ?? new Map() : mergeParts(p.parts.get(calls[i].f), e);
      if (!now) throw new Error(`the parts of ${calls[i].f} do not add up`);
      p.parts.set(calls[i].f, now); e.d = whole(now);
    }
    if (e.h) p.held.set(calls[i].f + JSON.stringify(calls[i].a ?? {}), e.h);
    if (e.e) { bad++; if (meter.on) { meter.refused++; const k = `in batch: ${calls[i].f}: ${(() => { try { return JSON.parse(e.e[1]).k; } catch { return e.e[0]; } })()}`.slice(0, 70); meter.errors.set(k, (meter.errors.get(k) ?? 0) + 1); } }
  });
  return { ok: bad === 0, r: r.data.r, hs: r.data.hs, rev: r.data.rev };
}

// ---- what the server did meanwhile ---------------------------------------------------------------------------

const CONTAINERS = (process.env.LOAD_CONTAINERS ?? 'supabase_db_sb,supabase_rest_sb,supabase_kong_sb').split(',');
const CG = process.env.LOAD_CGROUP ?? '/sys/fs/cgroup';
/**
 * CPU and memory of the stack's containers while a test runs, read from the kernel's own counters (cgroup v1):
 * exact CPU time over the whole window, and the busiest single second. (`docker stats` would block this process
 * for two seconds per sample, which would pause the players.)
 */
export function watchContainers() {
  const ids = {};
  for (const c of CONTAINERS) {
    try { ids[c] = execFileSync('docker', ['inspect', '-f', '{{.Id}}', c], { encoding: 'utf8' }).trim(); } catch { /* not running */ }
  }
  const cpu = (id) => { try { return Number(readFileSync(`${CG}/cpuacct/docker/${id}/cpuacct.usage`, 'utf8')); } catch { return null; } };
  const mem = (id) => {
    try {
      const usage = Number(readFileSync(`${CG}/memory/docker/${id}/memory.usage_in_bytes`, 'utf8'));
      const inactive = Number(/total_inactive_file (\d+)/.exec(readFileSync(`${CG}/memory/docker/${id}/memory.stat`, 'utf8'))?.[1] ?? 0);
      return (usage - inactive) / 1048576;      // what `docker stats` shows: usage without reclaimable file cache
    } catch { return null; }
  };
  const t0 = performance.now();
  const first = Object.fromEntries(Object.entries(ids).map(([c, id]) => [c, cpu(id)]));
  const prev = { ...first };
  let prevT = t0;
  const peak = Object.fromEntries(Object.keys(ids).map((c) => [c, { cpu: 0, mem: [] }]));
  const timer = setInterval(() => {
    const t = performance.now();
    for (const [c, id] of Object.entries(ids)) {
      const u = cpu(id);
      if (u != null && prev[c] != null) peak[c].cpu = Math.max(peak[c].cpu, ((u - prev[c]) / 1e6 / (t - prevT)) * 100);
      prev[c] = u;
      const m = mem(id);
      if (m != null) peak[c].mem.push(m);
    }
    prevT = t;
  }, 1000);
  return async () => {
    clearInterval(timer);
    const dt = performance.now() - t0;
    return Object.fromEntries(Object.entries(ids).map(([c, id]) => {
      const u = cpu(id);
      const m = peak[c].mem;
      return [c.replace(/^supabase_|_sb$/g, ''), {
        // 100% = one CPU core busy the whole time
        cpu_avg_pct: u != null && first[c] != null ? round(((u - first[c]) / 1e6 / dt) * 100) : null, cpu_max_pct: round(peak[c].cpu),
        mem_avg_mb: round(m.reduce((a, b) => a + b, 0) / Math.max(1, m.length)), mem_max_mb: round(Math.max(0, ...m)) }];
    }));
  };
}

const DBSTAT = `select xact_commit, xact_rollback, blks_read, blks_hit, tup_returned, tup_fetched, tup_inserted, tup_updated, tup_deleted,
                       (select wal_bytes from pg_stat_wal) as wal_bytes,
                       (select coalesce(sum(calls), 0) from extensions.pg_stat_statements) as statements,
                       (select coalesce(sum(total_exec_time), 0) from extensions.pg_stat_statements) as exec_ms
                  from pg_stat_database where datname = current_database()`;
/** Database counters before and after: transactions, rows read and written, statements run. */
export async function dbCounters(db) {
  await db.query(`select extensions.pg_stat_statements_reset()`).catch(() => {});
  const a = (await db.query(DBSTAT)).rows[0];
  return async () => {
    await db.query(`select pg_stat_clear_snapshot()`);
    const b = (await db.query(DBSTAT)).rows[0];
    const d = Object.fromEntries(Object.keys(a).map((k) => [k, Number(b[k]) - Number(a[k])]));
    const top = (await db.query(`select left(regexp_replace(query, '\\s+', ' ', 'g'), 90) as q, calls::int, round(total_exec_time::numeric, 0)::int as ms, round(mean_exec_time::numeric, 2)::float as mean_ms
                                   from extensions.pg_stat_statements order by total_exec_time desc limit 12`)).rows;
    return { ...d, top };
  };
}
