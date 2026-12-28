// What backup.mjs and restore.mjs share: the programs of PostgreSQL (in Docker, or those of this computer), the way to the database of a
// project, and what the game needs outside the schemas that a backup holds.
import { spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { createInterface } from 'node:readline';

export const PROJECTS = { live: 'xziudquvqhtipdupznku', test: 'lbtgkxpsjhgdwwnicthx' };   // public anyway: they are in the site's address of the server
const IMAGE = 'postgres:17';

export const stop = (text) => { console.error(`\n${text}`); process.exit(1); };

export function ask(question, { hidden = false } = {}) {
  return new Promise((resolve) => {
    const rl = createInterface({ input: process.stdin, output: process.stdout, terminal: process.stdin.isTTY });
    if (hidden && process.stdin.isTTY) rl._writeToOutput = (s) => { if (s.includes(question)) process.stdout.write(question); };   // nothing of what is typed
    rl.question(question, (answer) => { rl.close(); if (hidden) process.stdout.write('\n'); resolve(answer.trim()); });
  });
}

/** Docker, or the programs of this computer when they are new enough. */
function tool(program) {
  if (spawnSync('docker', ['info'], { stdio: 'ignore' }).status === 0 && !process.env.TV_PG_MIN) return 'docker';
  const v = Number(/(\d+)\./.exec(spawnSync(program, ['--version'], { encoding: 'utf8' }).stdout ?? '')?.[1] ?? 0);
  const min = Number(process.env.TV_PG_MIN ?? 17);
  if (v >= min && spawnSync('psql', ['--version'], { stdio: 'ignore' }).status === 0) return 'local';
  return stop(`Start Docker Desktop first, or install the PostgreSQL ${min} programs (${program}, psql)${v ? `: the ${program} here is version ${v}, too old` : ''}.`);
}

/**
 * The way to the database of a project: asks for the host of its session pooler the first time and for the password every time.
 * `name`: how the project is called here and in host.json. `ref`: its reference.
 */
export async function database({ name, ref, program }) {
  const how = tool(program), dir = process.env.TV_BACKUP_DIR ?? join(homedir(), 'ThornvaleBackups'), remembered = join(dir, 'host.json');
  mkdirSync(dir, { recursive: true, mode: 0o700 });
  const hosts = existsSync(remembered) ? JSON.parse(readFileSync(remembered, 'utf8')) : {};
  let host = process.env.TV_BACKUP_HOST ?? hosts[name];
  if (!host) {
    // a whole address may be pasted: only the name of the host is taken from it
    host = /([a-z0-9.-]+\.[a-z]{2,})/i.exec((await ask(`Host of the session pooler of the ${name} database: `)).replace(/^.*@/, ''))?.[1];
    if (!host) stop('That is not a host. Supabase: Connect -> Session pooler.');
    writeFileSync(remembered, JSON.stringify({ ...hosts, [name]: host }, null, 2), { mode: 0o600 });
  }
  const password = await ask(`Password of the ${name} database (it is not shown and not kept): `, { hidden: true });
  if (!password) stop('No password, nothing was done.');
  const env = { ...process.env, PGPASSWORD: password, PGSSLMODE: process.env.PGSSLMODE ?? 'require', PGCONNECT_TIMEOUT: '20' };
  const to = ['-h', host, '-p', process.env.TV_BACKUP_PORT ?? '5432', '-U', process.env.TV_BACKUP_USER ?? `postgres.${ref}`, '-d', process.env.TV_BACKUP_DB ?? 'postgres'];
  if (how === 'docker' && spawnSync('docker', ['image', 'inspect', IMAGE], { stdio: 'ignore' }).status !== 0) {
    console.log(`Docker fetches ${IMAGE}, only this once...`);
    if (spawnSync('docker', ['pull', '-q', IMAGE], { stdio: 'inherit' }).status !== 0) stop('Docker could not fetch the image. Is the internet there?');
  }
  /** The password travels in the environment: "-e NAME" without a value hands it on without writing it anywhere. */
  const cmd = (what, args) => how === 'local' ? [what, args]
    : ['docker', ['run', '--rm', '-i', '-e', 'PGPASSWORD', '-e', 'PGSSLMODE', '-e', 'PGCONNECT_TIMEOUT', ...(process.env.TV_BACKUP_DOCKER_ARGS?.split(' ') ?? []), IMAGE, what, ...args]];
  return { dir, env, to, cmd };
}

/** The background work: name, time, what it calls. tests/db/backup.test.mjs compares it with what the migrations made. */
export const JOBS = [
  ['tv-minute', '* * * * *', 'call public.minute_run()'],
  ['tv-trade-tick', '7 * * * *', `select public.tick_part('trade', 'select public.trade_tick()')`],
  ['tv-war-tick', '0 */6 * * *', `select public.tick_part('fronts', 'select public.war_tick()')`],
];
/** What the migrations set for the role of the Data API: the look at every request (0304), how it plans (0322). Its other settings are the host's. */
export const SETTINGS = { 'pgrst.db_pre_request': 'public.before_request', plan_cache_mode: 'force_generic_plan', random_page_cost: '1.1' };
const q = (s) => `'${s.replaceAll(`'`, `''`)}'`;

/** What the game needs outside the schemas `public` and `auth`: its jobs, who hears live news (0138), and the settings above. May be run again. */
export const OUTSIDE = `create extension if not exists pg_cron;
${JOBS.map((j) => `select cron.schedule(${j.map(q).join(', ')});`).join('\n')}
do $$ begin
  if to_regclass('realtime.messages') is not null then
    execute 'drop policy if exists "tv listen" on realtime.messages';
    execute $p$create policy "tv listen" on realtime.messages for select to authenticated
      using (realtime.messages.extension = 'broadcast' and public.rt_can_listen(realtime.topic()))$p$;
  end if;
end $$;
${Object.entries(SETTINGS).map(([k, v]) => `alter role authenticator set ${k} = ${q(v)};`).join('\n')}
notify pgrst, 'reload config';
notify pgrst, 'reload schema';`;
