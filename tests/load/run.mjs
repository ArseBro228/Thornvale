#!/usr/bin/env node
// One load test: N synthetic players doing one kind of thing for a while, as the OLD client (v0.30.9: one HTTP
// request per call, five polling timers) or as the NEW one (v0.31.1: play() batches, one heartbeat).
// What each client sends was taken from request traces of the real clients in a browser (see README.md).
//
//   node tests/load/run.mjs --mode old|new --work idle|clicks|auto|fight|mix|reconnect|return|flood|bigbatch
//                           --players 100 --secs 60 [--ramp 10] [--out result.json] [--label text]
//                           [--hours 8]          (return: how long they were away)
//                           [--words whole|news] (reconnect after a release: the Ukrainian dictionary as before v0.41.6, or what is new in it)
import { writeFileSync } from 'node:fs';
import { cityKey } from '../../src/lib/citykey.ts';
import { connect, players, Meter, rpc, get, play, turn, sleep, pct, round, watchContainers, dbCounters, PER_PLACE } from './lib.mjs';

const arg = (k, d) => { const i = process.argv.indexOf(`--${k}`); return i > 0 ? process.argv[i + 1] : d; };
const MODE = arg('mode', 'new');
const WORK = arg('work', 'idle');
const N = Number(arg('players', 50));
const SECS = Number(arg('secs', 60));
const RAMP = Number(arg('ramp', Math.min(15, Math.max(3, N / 40))));
const OUT = arg('out', null);
const isNew = MODE === 'new';
const WORDS = arg('words', null);

const meter = new Meter();
meter.on = false;
let over = false;
const jitter = (ms, by = 0.15) => ms * (1 - by + 2 * by * Math.random());   // the load generator's own timing, not game logic

/** Runs fn every `ms` (with jitter, a random first delay, never two at once), until the test is over. */
function every(ms, fn) {
  (async () => {
    await sleep(Math.random() * ms);
    while (!over) {
      const t = performance.now();
      try { await fn(); } catch { /* counted by the meter */ }
      await sleep(Math.max(0, jitter(ms) - (performance.now() - t)));
    }
  })();
}

// ---- the two clients -----------------------------------------------------------------------------------------

/** OLD client: the polls that always run (measured: duels every 6 s, who-is-here and the ground every 15 s,
 *  trades every 12 s, party every 15 s, mail every 2 min). */
function oldBackground(p) {
  every(6000, () => rpc(meter, p, 'pvp_poll'));
  every(15000, () => rpc(meter, p, 'nearby'));
  every(15000, () => rpc(meter, p, 'ground_here'));
  every(12000, () => rpc(meter, p, 'trade_state'));
  every(15000, () => rpc(meter, p, 'party_state'));
  every(120000, () => rpc(meter, p, 'mail_count'));
}
/** OLD client: fetching the hero (sync + skill points at once), then what its effects reload after every state. */
async function oldRefresh(p, extra = []) {
  const [s] = await Promise.all([rpc(meter, p, 'sync'), rpc(meter, p, 'get_skill_points')]);
  // not awaited by the player: these reloads follow on their own
  void Promise.all([rpc(meter, p, 'pvp_poll'), rpc(meter, p, 'ground_here'), ...extra.map((f) => f())]);
  return s;
}
const oldCity = (p) => [() => rpc(meter, p, 'get_town'), () => rpc(meter, p, 'get_city_state')];

/** NEW client: the heartbeat (pulse, with who-is-here riding along) every 15 s unless a sync just carried it. */
function newBackground(p) {
  p.lastPulse = 0;
  every(1000, async () => {
    if (Date.now() - p.lastPulse < p.beat) return;
    p.beat = jitter(15000);
    p.lastPulse = Date.now();
    await play(meter, p, [{ f: 'pulse' }, { f: 'nearby', cond: true }], 'play[pulse+nearby]');
  });
  p.beat = jitter(15000);
}
/** NEW client: one request for the hero, the skill points and the heartbeat's stamps. */
async function newRefresh(p, first = [], name) {
  const g = first.length ? `a${(p.chain = (p.chain ?? 0) + 1)}` : undefined;
  const calls = [...first.map((c) => ({ ...c, g })), { f: 'sync', g }, { f: 'get_skill_points', cond: true, g }, { f: 'pulse', g }];
  if (Date.now() - p.lastPulse >= p.beat) calls.push({ f: 'nearby', cond: true });
  p.lastPulse = Date.now();
  const r = await play(meter, p, calls, name ?? (first.length ? `play[${first[0].f}+state]` : 'play[state]'));
  const at = first.length;
  return { ok: r.ok, state: r.r[at]?.d ?? null, first: r.r[0], stamps: r.r[at + 2]?.d ?? null };
}
/** NEW client: the city again, when something in it may be different (src/lib/citykey.ts); `more` goes along, or alone. */
async function newCity(p, state, more = [], name = 'more') {
  const key = state?.character ? cityKey(state) : p.cityKey, same = key === p.cityKey;
  p.cityKey = key;
  if (same && !more.length) return;
  await play(meter, p, [...more, ...(same ? [] : [{ f: 'get_town', cond: true }, { f: 'get_city_state', cond: true }])], `play[${same ? name : more.length ? `${name}+city` : 'city'}]`);
}

/** NEW client: the ground is looked at when its stamp changed (somebody dropped something here, or a full bag left it). */
const groundNews = (p, stamps) => { const was = p.ground; p.ground = stamps?.ground ?? was; return was === p.ground ? [] : [{ f: 'ground_here', cond: true }]; };

/** Fights on by hand to the end of the fight: an attack every 2.1 s, each one a request of its own in both clients (fights never travel in a batch). */
async function fightOn(p, battle) {
  let lines = battle.log?.length ?? 0, misses = 0;
  while (!over && battle.status === 'active') {
    await sleep(2100);
    const t = performance.now();
    const a = await (isNew ? turn : (m, q, x) => rpc(m, q, 'fight_action', x))(meter, p, { p_action: 'attack', p_since: lines, p_battle: battle.id });
    meter.action(performance.now() - t, a.ok);
    // a refused turn (too early, overloaded server): try again like a player would, give up after five
    if (!a.ok) { if (++misses > 5) break; continue; }
    lines += a.data.log?.length ?? 0;
    battle = { ...a.data, id: battle.id };
  }
}
/** The night watch may set a beast on a hero between two fights. Whatever the hero starts then is refused, and the rest of its batch with it: the state alone
 *  tells which fight it is in. */
async function ambush(p) {
  const b = (isNew ? (await newRefresh(p)).state : (await rpc(meter, p, 'sync')).data)?.battle;
  return b?.status === 'active' ? b : null;
}

// ---- what players do -----------------------------------------------------------------------------------------

const work = {
  /** Standing around with the game open. Measured in the browser: the old client also fetched the whole hero
   *  every 20 s (the night watch); the new one leaves that to the heartbeat. */
  idle(p) {
    if (isNew) return;
    every(20000, () => oldRefresh(p, oldCity(p)));
  },
  /** Something small every 5 s (spending a stat point stands in for equip, buy, craft, learn...). */
  clicks(p) {
    every(5000, async () => {
      const t = performance.now();
      if (isNew) {
        const r = await newRefresh(p, [{ f: 'allocate_stat', a: { p_stat: 'str', p_amount: 1 }, act: true }]);
        meter.action(performance.now() - t, r.ok && !!r.state);
      } else {
        const a = await rpc(meter, p, 'allocate_stat', { p_stat: 'str', p_amount: 1 });
        const s = a.ok ? await oldRefresh(p, [() => rpc(meter, p, 'nearby')]) : a;
        meter.action(performance.now() - t, a.ok && s.ok);
      }
    });
  },
  /** Auto-Battle: the client asks when the fight's timer runs out, then reloads the fight list and quest progress. */
  auto(p) {
    (async () => {
      await sleep(Math.random() * 3000);
      let state;
      const start = async () => {
        const t = performance.now();
        if (isNew) {
          const r = await newRefresh(p, [{ f: 'start_auto', a: { p_monster: p.monster }, act: true }]);
          state = r.state; meter.action(performance.now() - t, r.ok && !!state);
        } else {
          const a = await rpc(meter, p, 'start_auto', { p_monster: p.monster });
          const s = a.ok ? await oldRefresh(p) : a;
          state = s.data; meter.action(performance.now() - t, a.ok && s.ok);
        }
      };
      await start();
      while (!over && !state) { const b = await ambush(p); if (b) await fightOn(p, b); else await sleep(3000); if (!over) await start(); }
      while (!over) {
        const ends = state?.character?.action_ends_at ? new Date(state.character.action_ends_at).getTime() : Date.now() + 5000;
        await sleep(Math.max(300, ends - Date.now() + 300));
        if (over) break;
        const t1 = performance.now();
        if (isNew) {
          const r = await newRefresh(p);
          state = r.state ?? state;
          meter.action(performance.now() - t1, !!r.state);
          void newCity(p, state);
        } else {
          const s = await oldRefresh(p, [
            () => get(meter, p, 'battles?select=*&status=neq.active&order=id.desc&limit=1', 'GET battles'),
            () => rpc(meter, p, 'auto_sessions_mine', { p_limit: 5 }), () => rpc(meter, p, 'nearby'), ...oldCity(p)]);
          state = s.data ?? state;
          meter.action(performance.now() - t1, s.ok);
        }
      }
    })();
  },
  /** Fighting by hand: start a fight, attack every 2.1 s until it ends, start the next one. */
  fight(p) {
    (async () => {
      await sleep(Math.random() * 4000);
      while (!over) {
        let battle = null;
        const t = performance.now();
        if (isNew) {
          const r = await newRefresh(p, [{ f: 'start_fight', a: { p_monster: p.monster }, act: true }]);
          battle = r.first?.d ?? r.state?.battle ?? null; meter.action(performance.now() - t, r.ok && !!battle);
          void newCity(p, r.state);
        } else {
          const a = await rpc(meter, p, 'start_fight', { p_monster: p.monster });
          battle = a.data;
          const s = a.ok ? await oldRefresh(p, [() => rpc(meter, p, 'nearby'), ...oldCity(p)]) : a;
          meter.action(performance.now() - t, a.ok && s.ok);
        }
        battle = battle?.id ? battle : await ambush(p);
        if (!battle) { await sleep(3000); continue; }
        await fightOn(p, battle);
        if (over) break;
        // the fight is over: the fresh hero, then quest progress and the ground
        if (isNew) { const r = await newRefresh(p); void newCity(p, r.state, groundNews(p, r.stamps), 'ground'); }
        else await oldRefresh(p, [() => rpc(meter, p, 'nearby'), ...oldCity(p)]);
        await sleep(1500);
      }
    })();
  },
  /** Everyone opens the game in the same moment (a server restart, a network blip): the calls of a page load. */
  reconnect(p) {
    (async () => {
      const t = performance.now();
      let ok;
      if (isNew) {
        await rpc(meter, p, 'play_info');
        const words = WORDS === 'whole' ? rpc(meter, p, 'tr_dict', { p_lang: 'ua', p_rev: 1 })
          : WORDS === 'news' ? rpc(meter, p, 'tr_news', { p_lang: 'ua', p_rev: 1, p_since: new Date(Date.now() - 86_400_000).toISOString(), p_after: null }) : { ok: true };
        const a = await play(meter, p, [{ f: 'rng_seeds' }, { f: 'pulse' }, { f: 'content_revs' }, { f: 'get_skill_points', cond: true }, { f: 'sync' }, { f: 'is_admin' }], 'play[login 1]');
        const rest = await Promise.all([
          play(meter, p, [{ f: 'get_city_state', cond: true }, { f: 'my_guild', cond: true }, { f: 'siege_state', cond: true }, { f: 'settlement_state', cond: true },
            { f: 'pvp_poll', cond: true }, { f: 'friends_state', cond: true }, { f: 'mail_count' }, { f: 'my_chat_status', cond: true }, { f: 'get_town', cond: true }], 'play[login 2]')
            .then(() => play(meter, p, [{ f: 'party_state', cond: true }, { f: 'trade_news' }, { f: 'clime_map' }, { f: 'auto_sessions_mine', a: { p_limit: 5 }, cond: true },
              { f: 'nearby', cond: true }, { f: 'ground_here', cond: true }], 'play[login 3]')),
          get(meter, p, 'chat_messages?select=id,author,kind,body,created_at,character_id&order=id.desc&limit=80', 'GET chat'),
          get(meter, p, 'world_boss?select=*&id=eq.1', 'GET boss'), get(meter, p, 'combat_tune?select=key,val&key=in.(turn_min,turn_max,auto_turn)', 'GET tune'), words,
        ]);
        ok = a.ok && rest.every((r) => r.ok);
      } else {
        const a = await Promise.all([rpc(meter, p, 'sync'), rpc(meter, p, 'get_skill_points'), rpc(meter, p, 'is_admin'), rpc(meter, p, 'content_revs')]);
        const rest = await Promise.all([
          ...['get_city_state', 'get_town', 'my_guild', 'siege_state', 'settlement_state', 'pvp_poll', 'friends_state', 'mail_count', 'my_chat_status',
            'party_state', 'trade_state', 'trade_news', 'clime_map', 'nearby', 'ground_here', 'pvp_poll', 'sync', 'get_skill_points', 'get_city_state',
            'get_town', 'nearby', 'ground_here', 'pvp_poll', 'pvp_poll'].map((f) => rpc(meter, p, f)),
          rpc(meter, p, 'auto_sessions_mine', { p_limit: 5 }),
          get(meter, p, 'chat_messages?select=id,author,kind,body,created_at,character_id&order=id.desc&limit=80', 'GET chat'),
          get(meter, p, 'world_boss?select=*&id=eq.1', 'GET boss'), get(meter, p, 'combat_tune?select=key,val&key=in.(turn_min,turn_max,auto_turn)', 'GET tune'),
        ]);
        ok = a.every((r) => r.ok) && rest.every((r) => r.ok);
      }
      meter.action(performance.now() - t, ok);
    })();
  },
  /**
   * Coming back all at once (say, after an outage), each with hours of Auto-Battle to be played out: every second player.
   * The others play on, and how they fare is what this measures (`play[replay]` is the ones who came back).
   */
  return(p) {
    if (p.n % 2) { work.mix(p); return newBackground(p); }
    (async () => {
      await sleep(RAMP * 1000 + Math.random() * 2000 - p.late);
      const t = performance.now();
      let r = await play(meter, p, [{ f: 'pulse' }, { f: 'content_revs' }, { f: 'sync' }], 'play[replay]');
      while (!over) {
        const s = r.ok ? r.r.find((x) => x?.d?.character)?.d : null;
        if (s && !s.catching_up) break;
        await sleep(r.ok ? 400 + 1000 * Number(s?.catch_wait ?? 0) : 10_000);
        r = await play(meter, p, [{ f: 'sync' }], 'play[replay]');
      }
      if (!over) { p.caughtUp = performance.now() - t; newBackground(p); }
    })();
  },
  /** Abuse: a client that sends batches as fast as it can. The server's per-account limit should stop it. */
  flood(p) {
    (async () => {
      while (!over) {
        const r = await play(meter, p, Array.from({ length: 24 }, () => ({ f: 'get_town' })), 'play[flood x24]');
        if (!r.ok) await sleep(50);
      }
    })();
  },
  /** The biggest batch allowed (24 calls) every 5 s. */
  bigbatch(p) {
    every(5000, async () => {
      const t = performance.now();
      const fns = ['sync', 'get_skill_points', 'pulse', 'nearby', 'ground_here', 'get_town', 'get_city_state', 'party_state', 'trade_state', 'pvp_poll', 'mail_count', 'friends_state'];
      const r = await play(meter, p, [...fns, ...fns].map((f) => ({ f })), 'play[24 reads]');
      meter.action(performance.now() - t, r.ok);
    });
  },
};
/** A realistic evening: 35% stand around, 25% Auto-Battle, 20% fight by hand, 20% manage their hero. */
work.mix = (p) => { const x = p.n % 20; (x < 7 ? work.idle : x < 12 ? work.auto : x < 16 ? work.fight : work.clicks)(p); };

// ---- run -----------------------------------------------------------------------------------------------------

if (!work[WORK]) { console.error(`Unknown --work ${WORK}`); process.exit(2); }
const db = await connect();
console.error(`[${MODE} ${WORK}] ${N} players, ${SECS} s (+${RAMP} s ramp)`);
const ps = await players(db, N);
const hasPlay = (await db.query(`select to_regprocedure('public.play(jsonb)') is not null as x`)).rows[0].x;
if (isNew && !hasPlay) { console.error('This database has no play(): apply migration 0221 first.'); process.exit(2); }

if (WORK === 'return') {
  // Hours ago these started an Auto-Battle and left.
  const gone = ps.filter((p) => p.n % 2 === 0), hours = Number(arg('hours', 8));
  for (const p of gone) await play(meter, p, [{ f: 'start_auto', a: { p_monster: p.monster }, act: true }], 'prepare');
  const ids = gone.map((p) => p.hid);
  await db.query(`update characters set action_started_at = action_started_at - make_interval(hours => $2), action_ends_at = action_ends_at - make_interval(hours => $2) where id = any($1::uuid[])`, [ids, hours]);
  await db.query(`update auto_sessions set started_at = started_at - make_interval(hours => $2) where character_id = any($1::uuid[]) and ended_at is null`, [ids, hours]);
}
const background = !['reconnect', 'flood', 'bigbatch', 'return'].includes(WORK);
const t0 = Date.now();
ps.forEach((p, i) => setTimeout(() => {
  if (over) return;
  p.late = (i / ps.length) * RAMP * 1000;
  if (background) (isNew ? newBackground : oldBackground)(p);
  work[WORK](p);
}, WORK === 'reconnect' ? RAMP * 1000 : (i / ps.length) * RAMP * 1000));

await sleep(RAMP * 1000);
// The measured window starts when everyone is in.
meter.on = true;
const stopStats = watchContainers();
const stopDb = await dbCounters(db);
const m0 = Date.now();
const windows = [];
let last = { req: 0, lat: 0 };
while (Date.now() - m0 < SECS * 1000) {
  await sleep(Math.min(10_000, SECS * 1000 - (Date.now() - m0)));
  const slice = meter.lat.slice(last.lat);
  windows.push({ at: Math.round((Date.now() - m0) / 1000), rps: round((meter.requests - last.req) / 10), p50: round(pct(slice, 50)), p95: round(pct(slice, 95)), failed: meter.failed });
  last = { req: meter.requests, lat: meter.lat.length };
}
const secs = (Date.now() - m0) / 1000;
meter.on = false;
over = true;
const [containers, dbd] = [await stopStats(), await stopDb()];
await sleep(1500);

const res = {
  label: arg('label', ''), mode: MODE, work: WORK, players: N, per_place: Math.min(PER_PLACE, N), secs: round(secs), ramp: RAMP, started: new Date(t0).toISOString(),
  requests: meter.requests, calls: meter.requests + meter.calls, rps: round(meter.requests / secs), req_per_player_min: round((meter.requests / N / secs) * 60),
  latency_ms: { avg: round(meter.lat.reduce((a, b) => a + b, 0) / Math.max(1, meter.lat.length)), p50: round(pct(meter.lat, 50)), p95: round(pct(meter.lat, 95)), p99: round(pct(meter.lat, 99)), max: round(meter.lat.reduce((a, b) => (b > a ? b : a), 0)) },
  errors: meter.failed, error_rate_pct: round((meter.failed / Math.max(1, meter.requests)) * 100, 3), refused_by_game_rules: meter.refused, error_kinds: Object.fromEntries(meter.errors),
  actions: { n: meter.actions.length, failed: meter.actionsFailed, slower_than_2s: meter.slowActions, avg: round(meter.actions.reduce((a, b) => a + b, 0) / Math.max(1, meter.actions.length)),
             p50: round(pct(meter.actions, 50)), p95: round(pct(meter.actions, 95)), p99: round(pct(meter.actions, 99)) },
  network: { out_kb: round(meter.out / 1024), in_kb: round(meter.in / 1024), kb_per_player_min: round(((meter.out + meter.in) / 1024 / N / secs) * 60),
             // what the hosted plan counts: answers only, gzipped
             zip_kb_per_player_min: round((meter.zip / 1024 / N / secs) * 60), zip_mb_per_player_hour: round((meter.zip / 1048576 / N / secs) * 3600, 2) },
  containers,
  db: { statements: dbd.statements, statements_per_s: round(dbd.statements / secs), exec_ms: Math.round(dbd.exec_ms), commits: dbd.xact_commit, rollbacks: dbd.xact_rollback,
        rows_read: dbd.tup_returned + dbd.tup_fetched, rows_written: dbd.tup_inserted + dbd.tup_updated + dbd.tup_deleted, blocks_read: dbd.blks_read, blocks_hit: dbd.blks_hit,
        wal_kb: round(dbd.wal_bytes / 1024) },
  by_request: Object.fromEntries([...meter.by].sort((a, b) => b[1].n - a[1].n).map(([k, v]) => [k, { n: v.n, avg_ms: round(v.ms / v.n), p95_ms: round(pct(v.lat, 95)), zip_kb: round(v.zip / 1024 / v.n, 2), zip_share_pct: round((v.zip / Math.max(1, meter.zip)) * 100) }])),
  // each call inside the batches: gzipped KB of the first answer a player gets, and of the later ones
  by_call: Object.fromEntries([...meter.byCall].sort((a, b) => b[1].laterZip - a[1].laterZip).map(([k, v]) => [k, { n: v.first + v.later,
    first_kb: round(v.firstZip / 1024 / Math.max(1, v.first), 2), later_kb: round(v.laterZip / 1024 / Math.max(1, v.later), 2), later_share_pct: round((v.laterZip / Math.max(1, meter.zip)) * 100) }])),
  windows, top_statements: dbd.top,
};
if (WORK === 'return') {
  const back = ps.filter((p) => p.n % 2 === 0), done = back.map((p) => p.caughtUp).filter(Boolean);
  res.returned = { players: back.length, caught_up: done.length, p50_s: round(pct(done, 50) / 1000), max_s: round(Math.max(0, ...done) / 1000) };
}
// "Stable": under 1% errors, 95% of requests under 1 s, and nobody's action took over 2 s more than 1 time in 100.
res.stable = res.error_rate_pct < 1 && (res.latency_ms.p95 ?? 0) < 1000 && (res.actions.n === 0 || res.actions.slower_than_2s / res.actions.n < 0.01);
if (OUT) writeFileSync(OUT, JSON.stringify(res, null, 1));
const c = res.containers;
console.log(`${MODE.padEnd(3)} ${WORK.padEnd(9)} ${String(N).padStart(4)}p  ${String(res.rps).padStart(7)} req/s  ${String(res.req_per_player_min).padStart(5)}/player/min  ` +
  `lat avg ${res.latency_ms.avg} p50 ${res.latency_ms.p50} p95 ${res.latency_ms.p95} p99 ${res.latency_ms.p99} ms  err ${res.error_rate_pct}%  ` +
  `act p95 ${res.actions.p95 ?? '-'} ms  db cpu ${c.db?.cpu_avg_pct}% (max ${c.db?.cpu_max_pct}) mem ${c.db?.mem_max_mb} MB  zip ${res.network.zip_mb_per_player_hour} MB/player/h  rest cpu ${c.rest?.cpu_avg_pct}%  kong cpu ${c.kong?.cpu_avg_pct}%  ` +
  `stmts/s ${res.db.statements_per_s}  ${res.stable ? 'STABLE' : 'NOT STABLE'}`);
if (res.returned) console.log('   came back:', JSON.stringify(res.returned), ' the others:', JSON.stringify(Object.fromEntries(Object.entries(res.by_request).filter(([k]) => k !== 'play[replay]').slice(0, 5).map(([k, v]) => [k, `${v.avg_ms} / p95 ${v.p95_ms} ms`]))));
if (meter.failed || meter.errors.size) console.log('   errors and refusals:', JSON.stringify(res.error_kinds));
await db.end();
process.exit(0);
