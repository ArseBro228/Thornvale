// v0.42.6: what a backup put back needs besides the file (scripts/lib/pgtools.mjs, for scripts/restore.mjs) is what the migrations made.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { useDb, sql } from './helpers.mjs';
import { JOBS, OUTSIDE, SETTINGS } from '../../scripts/lib/pgtools.mjs';

useDb();

test('the background jobs, the settings of the Data API and the ears for live news are those of the migrations', async () => {
  const jobs = await sql(`select jobname, schedule, command from cron.job where jobname like 'tv-%' order by jobid`);
  const sorted = (l) => l.map((j) => j.join(' | ')).sort();
  assert.deepEqual(sorted(JOBS), sorted(jobs.map((j) => [j.jobname, j.schedule, j.command])), 'a job changed: JOBS in scripts/lib/pgtools.mjs');
  const [{ has }] = await sql(`select s.setconfig has from pg_db_role_setting s join pg_roles r on r.oid = s.setrole where r.rolname = 'authenticator' and s.setdatabase = 0`);
  const ours = has.filter((x) => !/^(session_preload_libraries|statement_timeout|lock_timeout|idle_in_transaction_session_timeout)=/.test(x));   // those are the host's
  assert.deepEqual(ours.sort(), Object.entries(SETTINGS).map(([k, v]) => `${k}=${v}`).sort(), 'a setting changed: SETTINGS in scripts/lib/pgtools.mjs');
  for (const f of ['before_request()', 'rt_can_listen(text)']) {
    assert.equal((await sql(`select to_regprocedure('public.' || $1) is not null ok`, [f]))[0].ok, true, f);
    assert.ok(OUTSIDE.includes(f.split('(')[0]), f);
  }
});
