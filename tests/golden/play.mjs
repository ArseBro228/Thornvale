// Plays one scenario: every step is done on both sides at once, at the same moment and with the same dice, and compared.
import { secs } from '../../scripts/lib/dbbox.mjs';
import { Side } from './server.mjs';

/** `games`: before and after, { server, db, H } each. `log`: what is counted over all scenarios: { played, took, refused: show what was refused }. `n`: the number of the worker, which has databases of its own. */
export async function play(s, games, T0, cmp, log, n = 1) {
  const t = Date.now(), names = [`gm_a${n}`, `gm_b${n}`];
  for (const [i, g] of games.entries()) await g.server.copy(g.db, names[i]);
  const [A, B] = await Promise.all(games.map((g, i) => Side.open(g.server, names[i])));
  for (const S of [A, B]) await S.keep();
  const [H, theirs] = games.map((g) => g.H);
  let now = T0, step = 0, refused = 0;
  const tick = () => {
    now++;
    step++;
    for (const S of [A, B]) S.clock(now, `${s.name}/${step}`);
  };
  const game = {
    H,
    /** A call of a hero on both sides, not compared yet: [before, after], each { r: the answer } or { e: [message, code] }. */
    async both(h, fn, args = {}, theirArgs = cmp.translated(args)) {
      tick();
      const answers = await Promise.all([A.call(H[h].uid, fn, args), B.call(theirs[h].uid, fn, theirArgs)]);
      if (!log.took.has(fn)) log.took.set(fn, { n: 0, a: 0, b: 0 });
      const e = log.took.get(fn);
      e.n++;
      e.a += A.ms;
      e.b += B.ms;
      if (answers[0].e) {
        refused++;
        if (log.refused) console.log(`    ${s.name} ${step}: ${h} ${fn}(${JSON.stringify(args)}): ${answers[0].e.join(' / ')}`);
      }
      return answers;
    },
    compare: (x, y, hero, fn, args) => cmp.answers(x, y, { scenario: s.name, step, hero, fn, args }),
    /** A call of a hero. Gives back the answer from before the change: what the player does next follows from that, on both sides. */
    async call(h, fn, args = {}) {
      const [x, y] = await game.both(h, fn, args);
      game.compare(x, y, h, fn, args);
      return x.r;
    },
    /** Something arranged by hand on both sides, or a part of the work in the background. */
    async arrange(sql) {
      tick();
      const what = sql.trim().replace(/\s+/g, ' ').slice(0, 90);
      const [x, y] = await Promise.all([A, B].map((S) => (/^call /.test(sql) ? S.procedure(sql) : S.own(sql))));
      if (x.e || y.e) game.note(`step ${step}, ${what}: ${(x.e ?? y.e)[0]}`);
      game.compare(x, y, 'the server', what);
      return x.r;
    },
    /** A look into the database from before the change, to find out what can be done next. */
    ask: (sql, args) => A.sql(sql, args),
    wait: (seconds) => { now += seconds; },
    now: () => now,
    note: (text) => cmp.note(`${s.name}: ${text}`),
  };
  try {
    await s.play(game);
  } catch (e) {
    cmp.found.push({ scenario: s.name, step, hero: 'nobody', fn: 'the scenario itself', path: 'could not go on', kind: 'other', a: e.message, b: e.stack.split('\n')[1]?.trim() });
  }
  await cmp.tables(A, B, s.name);
  for (const { funcname } of await B.sql(`select funcname from pg_stat_user_functions where schemaname = 'public'`)) log.played.add(funcname);
  await Promise.all([A.close(), B.close()]);
  const many = cmp.found.length;
  console.log(`${many ? '✖' : '✔'} ${s.name.padEnd(16)} ${String(step).padStart(5)} steps${(refused ? ` (${refused} refused)` : '').padEnd(15)} ${secs(Date.now() - t).padStart(5)} s${many ? `   ${many} differences` : ''}`);
}
