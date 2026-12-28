// Shared helpers for server tests. Each test runs inside one transaction that is rolled back at the end,
// so tests never see each other's heroes and the database stays clean.
//
// The game's API is the set of Postgres functions the client calls with supabase.rpc(...). A test calls
// the very same functions, as a signed-in player, the way PostgREST does: role `authenticated` and the
// player's id in request.jwt.claim.sub (what auth.uid() reads).
import { after, before, beforeEach, afterEach } from 'node:test';
import pg from 'pg';

// TEST_DB_AT (scripts/test-db.mjs) runs the server at another moment: this process goes along.
const shift = Number(process.env.TEST_DB_SHIFT ?? 0);
if (shift) {
  const Real = Date;
  globalThis.Date = class extends Real {
    constructor(...args) { super(...(args.length ? args : [Real.now() + shift])); }
    static now() { return Real.now() + shift; }
  };
}

/** The database connection for this test file. */
export const db = new pg.Client({ connectionString: process.env.TEST_DB_URL });

/**
 * Hooks for a test file: one connection, a fresh transaction per test, fixed random seed so fights
 * play out the same way every run.
 */
export function useDb(seed = 0.42) {
  before(async () => {
    if (!process.env.TEST_DB_URL) throw new Error('Run these with `npm run test:db`.');
    await db.connect();
  });
  after(() => db.end());
  beforeEach(async () => {
    await db.query('begin');
    await db.query('select setseed($1)', [seed]);
    // v0.31.1: the game rolls with the operating system's secure generator (rnd()). Tests switch back to
    // random(), which setseed() fixes, so a fight plays out the same way every run. secureDice() undoes it.
    await db.query(`select set_config('tv.rng_pg', '1', true)`);
    // v0.22.20: monsters are rolled a size and a rarity. Tests fight plain ones unless they ask otherwise.
    await variant('normal/common');
    // v0.22.24: a transaction keeps one clock, so the 2 s turn minimum would refuse every second action.
    // Tests that check the turn clock turn it back on with turnClock().
    await turnClock(0);
    // v0.22.29: monsters come to help often now; tests that want them call monsterAid(chance).
    await monsterAid(0);
    // v0.27.1: night, gloom, weather and seasons follow the real clock. Tests run under a plain daytime sky
    // unless they call clime({ on: true, night: ... }).
    await clime({ on: false });
    // v0.33.0: no battle for a land starts in the quiet hours (Kyiv night). Tests run at any hour, so the quiet hours
    // are off unless a test sets them.
    await db.query(`update public.combat_tune set val = 0 where key in ('quiet_from', 'quiet_to')`);
    // The King's Night follows the clock too (Saturday evening): off unless a test sets one (king_night.test.mjs).
    // A database made on such an evening has one going on already: it is put away as well.
    await db.query(`update public.combat_tune set val = 0 where key = 'king_mins'`);
    await db.query('delete from public.king_nights where true');
  });
  afterEach(() => db.query('rollback'));
}

/** Rolls with the real (secure, unseedable) generator for the rest of the test, as the live game does. */
export function secureDice() {
  return db.query(`select set_config('tv.rng_pg', '', true)`);
}

/** Sets the shortest turn in seconds (0 = off, the game's 2 s in turnClock(2)). */
export function turnClock(min) {
  return db.query(`update public.combat_tune set val = $1 where key = 'turn_min'`, [min]);
}

/** Chance each turn that another monster comes to help a solo fight (the game's is 0.12, on turns 2 to 8). */
export function monsterAid(chance) {
  return db.query(`update public.combat_tune set val = $1 where key = 'aid_chance'`, [chance]);
}

/**
 * Night, gloom, weather and seasons (v0.27.1). `on: false` turns all of it off; `night: true / false` fixes
 * night or day whatever the clock says (null = by the clock, Kyiv time).
 */
export async function clime({ on = true, night = null } = {}) {
  await db.query(`update public.combat_tune set val = $1 where key = 'clime_on'`, [on ? 1 : 0]);
  await db.query(`update public.combat_tune set val = $1 where key = 'clime_force_night'`, [night == null ? -1 : night ? 1 : 0]);
}

/** Fixes what every new monster is ('huge/rare', 'normal/common'...); null lets the game roll. */
/** v0.31.9: cooked dishes come out Plain (no quality roll), for tests that do not look at quality. */
export function plainCooking() {
  return sql(`update public.combat_tune set val = 0 where key in ('cook_q_spread', 'cook_kitchen_q')`);
}

export function variant(v) {
  return db.query(`select set_config('tv.mvar_force', $1, true)`, [v ?? '']);
}

/** Runs SQL as the database owner (for arranging a test: moving a hero, giving gold...). */
export async function sql(text, params = []) {
  await db.query('set local role postgres');
  return (await db.query(text, params)).rows;
}

/**
 * How often a plpgsql function runs from here on in this test, whoever calls it: `const sheets = await counted('char_stats_calc')`,
 * then `await sheets()`. Work is counted, not timed: a slow machine does the same work.
 */
export async function counted(fn) {
  const key = `tv.count_${fn}`, value = `coalesce(nullif(current_setting('${key}', true), ''), '0')::int`;
  const [{ def }] = await sql(`select pg_get_functiondef(oid) def from pg_proc where proname = $1 and pronamespace = 'public'::regnamespace`, [fn]);
  const more = def.replace(/^\s*begin\b/im, (begin) => `${begin} perform set_config('${key}', (${value} + 1)::text, true);`);
  if (more === def) throw new Error(`${fn} has no line that starts with "begin"`);
  await sql(more);
  return async () => (await sql(`select ${value} n`))[0].n;
}

/** An error raised by a game function: `message` and `details` as PostgREST would send them. */
export class GameError extends Error {
  constructor(message, details) {
    super(message);
    this.details = details ?? null;
  }
}

/** A signed-in player. `call` runs an RPC as that player and returns its JSON result. */
export class Player {
  constructor(userId) {
    this.userId = userId;
    this.heroId = null;
  }

  /** Makes a new account (and a hero, when a name is given). */
  static async create(name, { wreck = false } = {}) {
    const [{ id }] = await sql('insert into auth.users (id) values (gen_random_uuid()) returning id');
    const p = new Player(id);
    if (name) p.heroId = await p.call('create_character', { p_name: name, p_class: null });
    // v0.22.8: new heroes wake at the Wreck of the Gull. Most tests want them at the city gate, as before.
    if (name && !wreck) {
      await sql(`update public.characters set location = 'hearthmoor', city_spot = 'hm_gate',
                   discovered = array(select distinct unnest(discovered || array['hearthmoor'])) where id = $1`, [p.heroId]);
    }
    return p;
  }

  /** Calls public.<fn>(name => value, ...) as this player. Throws GameError with the game's message. */
  async call(fn, args = {}) {
    const names = Object.keys(args);
    const list = names.map((n, i) => `${n} => $${i + 1}`).join(', ');
    await db.query('savepoint rpc');
    try {
      await db.query('set local role authenticated');
      await db.query(`select set_config('request.jwt.claim.sub', $1, true)`, [this.userId]);
      const r = await db.query(`select public.${fn}(${list}) as r`, names.map((n) => args[n]));
      await db.query('release savepoint rpc');
      return r.rows[0].r;
    } catch (e) {
      await db.query('rollback to savepoint rpc');
      throw new GameError(e.message, e.detail);
    } finally {
      await db.query('set local role postgres');
    }
  }

  /** Puts the hero somewhere directly (skips walking and travel timers). */
  async moveTo(zone) {
    await sql(`update public.characters set location = $2, action = null, action_ends_at = null,
                 discovered = array(select distinct unnest(discovered || array[$2::text]))
               where id = $1`, [this.heroId, zone]);
  }

  /** v0.31.9: cooking is a timed job. Starts it, lets it run out, and returns what the pots made (or throws). */
  async cook(args) {
    await this.call('cook', args);
    await sql(`update public.characters set action_started_at = now() - interval '1 day', action_ends_at = now() - interval '1 second' where id = $1`, [this.heroId]);
    await sql('select public.craft_finish($1)', [this.heroId]);
    const h = await this.hero();
    if (h.craft_last?.error) throw new GameError(h.craft_last.error);
    return h.craft_last?.cook;
  }

  async hero() {
    return (await sql('select * from public.characters where id = $1', [this.heroId]))[0];
  }
}

/**
 * Plays a fight to the end by pressing `action` every turn.
 * `extra(steps)` adds arguments to each call (e.g. the log position). Returns the final battle and every
 * response on the way. Stops after `maxTurns` so a broken fight fails instead of hanging.
 */
export async function playFight(player, action = 'attack', maxTurns = 300, extra = () => ({})) {
  const steps = [];
  for (let i = 0; i < maxTurns; i++) {
    const b = await player.call('fight_action', { p_action: action, ...extra(steps) });
    steps.push(b);
    if (b.status !== 'active') return { battle: b, steps };
  }
  throw new Error(`Fight still going after ${maxTurns} actions`);
}
