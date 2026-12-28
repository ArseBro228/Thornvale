// A Postgres server that is told what time it is and which dice fall next (scripts/lib/clock.c), and a player's hand on one of its databases.
import { readFileSync } from 'node:fs';
import pg from 'pg';
import { Clock } from '../../scripts/lib/clock.mjs';
import { boxUrl, copyDb, findSaved, removeBox, saveBox, startBox } from '../../scripts/lib/dbbox.mjs';
import { applyMigrations, connect } from '../../scripts/lib/migrate.mjs';

export class Server {
  /** It begins with these migrations (`files`: from migrationFiles) or with the data folder of a stopped server. */
  static async start({ name, port, files, folder, log }) {
    const s = Object.assign(new Server(), { name, port, clock: new Clock() });
    try {
      await startBox({
        name, port, folder, saved: folder ? null : findSaved(files), box: s.clock.box,
        conf: ['shared_buffers=256MB', 'max_parallel_workers_per_gather=0', 'autovacuum=off', 'synchronize_seqscans=off', 'jit=off', 'track_functions=all'],
      });
      if (!folder) {
        const { secs } = await applyMigrations(boxUrl(port), { files, log });
        if (secs > 30) await saveBox(name, port, files, log);
      }
      s.admin = await connect(boxUrl(port, 'template1', 'supabase_admin'), 5);
      return s;
    } catch (e) {
      await s.stop();
      throw e;
    }
  }

  /** One after the other: a database that is being copied lets nobody in. */
  copy(from, to) { return (this.copying = (this.copying ?? Promise.resolve()).then(() => copyDb(this.admin, from, to))); }

  /** Runs SQL files on a database the way scripts/lib/migrate.mjs does, each on a connection of its own and in one transaction, at the moment `now`. */
  async run(db, files, now) {
    for (const f of files) {
      const c = await connect(boxUrl(this.port, db), 5);
      try {
        this.clock.tell((await c.query('select pg_backend_pid() pid')).rows[0].pid, now, f.name);
        await c.query('begin');
        await c.query(readFileSync(f.path, 'utf8'));
        await c.query('commit');
      } catch (e) {
        throw new Error(`${f.name}: ${e.message}${e.where ? `\n${e.where}` : ''}`);
      } finally {
        await c.end();
      }
    }
  }

  async query(db, text) {
    const c = await connect(boxUrl(this.port, db), 5);
    await c.query(text);
    await c.end();
  }

  /** Nobody tidies up behind the world and behind the change (autovacuum is off, so that nothing happens by itself): once by hand. */
  async tidy(db) {
    const c = await connect(boxUrl(this.port, db, 'supabase_admin'), 5);
    await c.query('vacuum analyze');
    await c.end();
  }

  async stop() {
    await this.admin?.end();
    removeBox(this.name);
    this.clock.remove();
  }
}

const literal = (v) => (v === null || v === undefined ? 'null' : typeof v === 'number' || typeof v === 'boolean' ? String(v) : pg.escapeLiteral(String(v)));
const PATIENCE = 300_000; // with a clock that stands still nothing inside the server runs out of time: whoever hangs is stopped from outside

/** One database seen by one connection. */
export class Side {
  static async open(server, db, label = db) {
    const s = Object.assign(new Side(), { server, db, label, ms: 0 });
    s.c = await connect(boxUrl(server.port, db), 5);
    s.pid = (await s.c.query('select pg_backend_pid() pid')).rows[0].pid;
    s.functions = new Map();
    const { rows } = await s.c.query(`
      select p.proname fn, p.proargnames names, array(select format_type(x, null) from unnest(p.proargtypes) x)::text[] types, p.proretset many, p.prorettype = 'void'::regtype nothing
        from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prorettype <> 'trigger'::regtype`);
    for (const r of rows) s.functions.set(r.fn, [...(s.functions.get(r.fn) ?? []), r]);
    return s;
  }

  async close() {
    await this.keeper?.end();
    await this.c.end();
  }

  /**
   * Keeps every old version of a row in this database from here on. Without it Postgres makes room on a page as soon as nobody needs the
   * old versions any more, so where the next one goes, and with it the order of rows nobody has sorted (whom does the monster hit?), would
   * depend on what else is running at that moment.
   */
  async keep() {
    this.keeper = await connect(boxUrl(this.server.port, this.db), 5);
    await this.keeper.query('begin isolation level repeatable read; select count(*) from pg_class');
  }

  clock(now, seed) { this.server.clock.tell(this.pid, now, seed); }

  /** A question as the owner of the database. */
  async sql(q, args) { return (await this.c.query(q, args)).rows; }

  #statement(fn, args) {
    const names = Object.keys(args);
    const f = (this.functions.get(fn) ?? []).find((x) => names.every((n) => x.names?.slice(0, x.types.length).includes(n)));
    if (!f) return null;
    const list = names.map((n) => {
      const type = f.types[f.names.indexOf(n)], v = args[n];
      if (Array.isArray(v) && type.endsWith('[]')) return `${n} => array[${v.map(literal).join(',')}]::${type}`;
      return `${n} => ${literal(v !== null && typeof v === 'object' ? JSON.stringify(v) : v)}::${type}`;
    }).join(', ');
    if (f.nothing) return `select public.${fn}(${list})::text r`;
    return f.many ? `select coalesce(jsonb_agg(to_jsonb(x)), '[]') r from public.${fn}(${list}) x` : `select to_jsonb(public.${fn}(${list})) r`;
  }

  /** A call as a player, like PostgREST: a transaction of its own. Answers { r } or { e: [message, the game's code] }. */
  async call(uid, fn, args = {}) {
    const statement = this.#statement(fn, args);
    if (!statement) return { e: [`no function ${fn}(${Object.keys(args).join(', ')})`, 'gone'] };
    const claims = JSON.stringify({ sub: uid, role: 'authenticated', aud: 'authenticated' });
    return this.#one(`select set_config('request.jwt.claim.sub', ${literal(uid)}, true), set_config('request.jwt.claim.role', 'authenticated', true), set_config('request.jwt.claims', ${literal(claims)}, true);
      set local role authenticated; ${statement}`);
  }

  /** The same as the owner of the database: a part of the background work, or something arranged by hand. */
  async own(q) { return this.#one(`select set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', '', true); ${q}`); }

  async #one(text) { return this.#patiently(`begin; ${text}; commit`, (results) => results.at(-2).rows?.[0]?.r ?? null); }

  /** A procedure that commits by itself (`call public.minute_run()`). */
  async procedure(text) { return this.#patiently(text, () => 'done'); }

  async #patiently(text, answer) {
    const t0 = performance.now();
    const stop = setTimeout(() => this.server.admin.query('select pg_cancel_backend($1)', [this.pid]).catch(() => {}), PATIENCE);
    try {
      return { r: answer(await this.c.query(text)) };
    } catch (e) {
      await this.c.query('rollback').catch(() => {});
      let code = e.code;
      try { code = JSON.parse(e.detail).k ?? code; } catch { /* not one of the game's */ }
      return { e: [e.message, code] };
    } finally {
      clearTimeout(stop);
      this.ms = performance.now() - t0;
    }
  }
}
