#!/usr/bin/env node
// One load test: N synthetic players doing one kind of thing for a while, as the OLD client (v0.30.9: one HTTP
// request per call, five polling timers) or as the NEW one (v0.31.1: play() batches, one heartbeat).
// What each client sends was taken from request traces of the real clients in a browser (see README.md).
//
//   node tests/load/run.mjs --mode old|new --work idle|clicks|auto|fight|mix|reconnect|flood|bigbatch
//                           --players 100 --secs 60 [--ramp 10] [--out result.json] [--label text]
import { writeFileSync } from 'node:fs';
import { connect, players, Meter, rpc, get, play, sleep, pct, round, watchContainers, dbCounters, PER_PLACE } from './lib.mjs';

const arg = (k, d) => { const i = process.argv.indexOf(`--${k}`); return i > 0 ? process.argv[i + 1] : d; };
const MODE = arg('mode', 'new');
const WORK = arg('work', 'idle');
const N = Number(arg('players', 50));
const SECS = Number(arg('secs', 60));
const RAMP = Number(arg('ramp', Math.min(15, Math.max(3, N / 40))));
const OUT = arg('out', null);
const isNew = MODE === 'new';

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
const newCity = (p) => play(meter, p, [{ f: 'get_town', cond: true }, { f: 'get_city_state', cond: true }], 'play[city]');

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
      const t = performance.now();
      if (isNew) {
        const r = await newRefresh(p, [{ f: 'start_auto', a: { p_monster: p.monster }, act: true }]);
        state = r.state; meter.action(performance.now() - t, r.ok && !!state);
      } else {
        const a = await rpc(meter, p, 'start_auto', { p_monster: p.monster });
        const s = a.ok ? await oldRefresh(p) : a;
        state = s.data; meter.action(performance.now() - t, a.ok && s.ok);
      }
      while (!over) {
        const ends = state?.character?.action_ends_at ? new Date(state.character.action_ends_at).getTime() : Date.now() + 5000;
        await sleep(Math.max(300, ends - Date.now() + 300));
        if (over) break;
        const t1 = performance.now();
        if (isNew) {
          const r = await newRefresh(p);
          state = r.state ?? state;
          meter.action(performance.now() - t1, !!r.state);
          void play(meter, p, [{ f: 'battles_recent', a: { p_limit: 1 }, cond: true }, { f: 'auto_sessions_mine', a: { p_limit: 5 }, cond: true },
                               { f: 'get_town', cond: true }, { f: 'get_city_state', cond: true }], 'play[fight list+city]');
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
  /** Fighting by hand: start a fight, attack every 2.1 s until it ends, start the next one. The attacks are single
   *  requests in both clients (fights never travel in a batch). */
  fight(p) {
    (async () => {
      await sleep(Math.random() * 4000);
      while (!over) {
        let battle = null;
        const t = performance.now();
        if (isNew) {
          const r = await newRefresh(p, [{ f: 'start_fight', a: { p_monster: p.monster }, act: true }]);
          battle = r.first?.d ?? r.state?.battle ?? null; meter.action(performance.now() - t, r.ok && !!battle);
          void newCity(p);
        } else {
          const a = await rpc(meter, p, 'start_fight', { p_monster: p.monster });
          battle = a.data;
          const s = a.ok ? await oldRefresh(p, [() => rpc(meter, p, 'nearby'), ...oldCity(p)]) : a;
          meter.action(performance.now() - t, a.ok && s.ok);
        }
        if (!battle?.id) { await sleep(3000); continue; }
        let lines = battle.log?.length ?? 0;
        let misses = 0;
        while (!over && battle.status === 'active') {
          await sleep(2100);
          const t1 = performance.now();
          const a = await rpc(meter, p, 'fight_action', { p_action: 'attack', p_since: lines, p_battle: battle.id });
          meter.action(performance.now() - t1, a.ok);
          // a refused turn (too early, overloaded server): try again like a player would, give up after five
          if (!a.ok) { if (++misses > 5) break; continue; }
          lines += a.data.log?.length ?? 0;
          battle = { ...a.data, id: battle.id };
        }
        if (over) break;
        // the fight is over: the fresh hero, then quest progress and the ground
        if (isNew) { await newRefresh(p); void play(meter, p, [{ f: 'get_town', cond: true }, { f: 'get_city_state', cond: true }, { f: 'ground_here', cond: true }], 'play[city+ground]'); }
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
        const a = await play(meter, p, [{ f: 'rng_seeds' }, { f: 'pulse' }, { f: 'content_revs' }, { f: 'get_skill_points', cond: true }, { f: 'sync' }, { f: 'is_admin' }], 'play[login 1]');
        const rest = await Promise.all([
          play(meter, p, [{ f: 'get_city_state', cond: true }, { f: 'my_guild', cond: true }, { f: 'siege_state', cond: true }, { f: 'settlement_state', cond: true },
            { f: 'pvp_poll', cond: true }, { f: 'friends_state', cond: true }, { f: 'mail_count' }, { f: 'my_chat_status', cond: true }, { f: 'get_town', cond: true }], 'play[login 2]')
            .then(() => play(meter, p, [{ f: 'party_state', cond: true }, { f: 'trade_news' }, { f: 'clime_map' }, { f: 'auto_sessions_mine', a: { p_limit: 5 }, cond: true },
              { f: 'nearby', cond: true }, { f: 'ground_here', cond: true }], 'play[login 3]')),
          get(meter, p, 'chat_messages?select=id,author,kind,body,created_at,character_id&order=id.desc&limit=80', 'GET chat'),
          get(meter, p, 'world_boss?select=*&id=eq.1', 'GET boss'), get(meter, p, 'combat_tune?select=*', 'GET tune'),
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
          get(meter, p, 'world_boss?select=*&id=eq.1', 'GET boss'), get(meter, p, 'combat_tune?select=*', 'GET tune'),
        ]);
        ok = a.every((r) => r.ok) && rest.every((r) => r.ok);
      }
      meter.action(performance.now() - t, ok);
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

const background = WORK !== 'reconnect' && WORK !== 'flood' && WORK !== 'bigbatch';
const t0 = Date.now();
ps.forEach((p, i) => setTimeout(() => {
  if (over) return;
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
  network: { out_kb: round(meter.out / 1024), in_kb: round(meter.in / 1024), kb_per_player_min: round(((meter.out + meter.in) / 1024 / N / secs) * 60) },
  containers,
  db: { statements: dbd.statements, statements_per_s: round(dbd.statements / secs), exec_ms: Math.round(dbd.exec_ms), commits: dbd.xact_commit, rollbacks: dbd.xact_rollback,
        rows_read: dbd.tup_returned + dbd.tup_fetched, rows_written: dbd.tup_inserted + dbd.tup_updated + dbd.tup_deleted, blocks_read: dbd.blks_read, blocks_hit: dbd.blks_hit,
        wal_kb: round(dbd.wal_bytes / 1024) },
  by_request: Object.fromEntries([...meter.by].sort((a, b) => b[1].n - a[1].n).map(([k, v]) => [k, { n: v.n, avg_ms: round(v.ms / v.n) }])),
  windows, top_statements: dbd.top,
};
// "Stable": under 1% errors, 95% of requests under 1 s, and nobody's action took over 2 s more than 1 time in 100.
res.stable = res.error_rate_pct < 1 && (res.latency_ms.p95 ?? 0) < 1000 && (res.actions.n === 0 || res.actions.slower_than_2s / res.actions.n < 0.01);
if (OUT) writeFileSync(OUT, JSON.stringify(res, null, 1));
const c = res.containers;
console.log(`${MODE.padEnd(3)} ${WORK.padEnd(9)} ${String(N).padStart(4)}p  ${String(res.rps).padStart(7)} req/s  ${String(res.req_per_player_min).padStart(5)}/player/min  ` +
  `lat avg ${res.latency_ms.avg} p50 ${res.latency_ms.p50} p95 ${res.latency_ms.p95} p99 ${res.latency_ms.p99} ms  err ${res.error_rate_pct}%  ` +
  `act p95 ${res.actions.p95 ?? '-'} ms  db cpu ${c.db?.cpu_avg_pct}% (max ${c.db?.cpu_max_pct}) mem ${c.db?.mem_max_mb} MB  rest cpu ${c.rest?.cpu_avg_pct}%  kong cpu ${c.kong?.cpu_avg_pct}%  ` +
  `stmts/s ${res.db.statements_per_s}  ${res.stable ? 'STABLE' : 'NOT STABLE'}`);
if (meter.failed || meter.errors.size) console.log('   errors and refusals:', JSON.stringify(res.error_kinds));
await db.end();
process.exit(0);
