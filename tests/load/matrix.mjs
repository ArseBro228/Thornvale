#!/usr/bin/env node
// Runs a list of load tests one after the other (each in its own process, from a clean start) and keeps every
// result as JSON plus one summary line. Usage:
//   node tests/load/matrix.mjs <plan> [out-dir]      plan: main | extra | limit | quick
import { spawnSync } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const plan = process.argv[2] ?? 'quick';
const out = process.argv[3] ?? join(here, 'results');
mkdirSync(out, { recursive: true });

const both = (work, players, secs = 60, tag = '', env = {}) => ['old', 'new'].flatMap((mode) => players.map((n) => ({ mode, work, n, secs, tag, env })));
// everyone in one place: what each player is told about the others grows with the crowd
const CROWD = { LOAD_PER_PLACE: '100000' };
const PLANS = {
  quick: [...both('mix', [50], 20)],
  // baseline vs optimized at 50 to 1,000 players, per kind of play
  main: [
    ...both('mix', [50, 100, 250, 500, 1000]),
    ...both('mix', [150, 200, 350, 750], 60, 'between'),
    ...both('auto', [100, 250, 500, 1000]),
    ...both('fight', [100, 250, 500]),
    ...both('clicks', [100, 250, 500, 1000]),
    ...both('reconnect', [100, 250, 500, 1000], 30),
    { mode: 'new', work: 'bigbatch', n: 100, secs: 60 }, { mode: 'new', work: 'bigbatch', n: 500, secs: 60 },
    { mode: 'new', work: 'flood', n: 10, secs: 30 },
  ],
  // idle players, a sustained run, and the important runs again (to see how much results move between runs)
  extra: [
    ...both('idle', [100, 500, 1000]),
    ...both('mix', [250], 600, 'sustained'),
    ...both('mix', [250, 500], 60, 'repeat2'),
    ...both('mix', [250, 500], 60, 'repeat3'),
    ...both('mix', [100, 250, 500], 60, 'crowd', CROWD),
  ],
  // closer steps around the point where the test database gives up
  limit: [...both('mix', [400, 450], 60, 'between')],
};
if (!PLANS[plan]) { console.error(`Unknown plan ${plan}`); process.exit(2); }
const api = process.env.LOAD_API ?? 'http://127.0.0.1:54321';
// right after an overload run the API is still working its queue off: give it two minutes before giving up
const up = () => { for (let i = 0; i < 24; i++) { if (spawnSync('curl', ['-s', '-o', '/dev/null', '-m', '5', `${api}/rest/v1/`]).status === 0) return true; spawnSync('sleep', ['5']); } return false; };
for (const r of PLANS[plan]) {
  const name = `${r.work}-${r.mode}-${r.n}${r.tag ? '-' + r.tag : ''}`;
  // a run that is already on disk is kept (so a stopped plan can be picked up again)
  if (existsSync(join(out, `${name}.json`))) continue;
  // a heavy run can knock the local API over: then stop, and do not write down runs against nothing
  if (!up()) { console.error(`The API at ${api} does not answer. Start it again, then run this plan again: finished runs are kept.`); process.exit(1); }
  const res = spawnSync(process.execPath, [join(here, 'run.mjs'), '--mode', r.mode, '--work', r.work, '--players', String(r.n), '--secs', String(r.secs),
    '--label', r.tag ?? '', '--out', join(out, `${name}.json`)], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'inherit'], env: { ...process.env, ...(r.env ?? {}) } });
  const line = (res.stdout ?? '').trim() || `${name}: no result (exit ${res.status})`;
  console.log(line);
  appendFileSync(join(out, 'summary.txt'), `${new Date().toISOString()} ${r.tag ? '[' + r.tag + '] ' : ''}${line}\n`);
  // a short rest so one run's leftovers (open fights, cache churn) do not colour the next
  spawnSync('sleep', ['5']);
}
