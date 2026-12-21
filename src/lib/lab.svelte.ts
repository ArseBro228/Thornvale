// i18n:skip
// v0.31.4: the Test lab. Test heroes ("bots") that an admin makes, sets up, moves, commands and fast-forwards
// in bulk, on every server where the lab is switched on (migration 0222; v0.31.5 / 0224: the players' server too,
// where real players see and meet these heroes: lab.release is true there and the screen says so).
//
// One set of functions serves three users:
//   - the lab screen in the admin panel (components/AdminLab.svelte),
//   - saved scenarios (lists of steps, see Step below),
//   - scripts: everything here is on `window.tvlab` while the lab is on, so a browser console or an
//     automated test can drive it:  await tvlab.spawn(5, { set: { level: 20 } });  await tvlab.order('all', 'send_chat', { p_body: 'hi' })
import { SvelteSet } from 'svelte/reactivity';
import { supabase } from './supabase';
import { game, refresh, toast } from './game.svelte';


export interface Bot {
  id: string; name: string; n: number; squad: string; level: number; class: string | null; role: string | null; subclass: string | null;
  race: string | null; side: string | null; gold: number; location: string; location_name: string | null; city_spot: string | null;
  action: string | null; action_ends_at: string | null; auto_monster: string | null; hp: number; seen_at: string | null;
  last: { at: string; fn: string; ok: boolean; err?: string } | null;
  fight: { id: number; monster: string; hp: number; max_hp: number; m_hp: number; m_max: number; group: number | null } | null;
  duel: { id: number; status: string; kind: string } | null;
  party: { id: number; leader: boolean; size: number } | null;
  guild: { id: string; tag: string; name: string; rank: string } | null;
  waiting: number;
  /** v0.31.6: how the hero lives on the server without a browser (null: it does not), and its last turn. */
  live: Live | null; live_at: string | null; live_did: string | null; lang: string;
}
export interface Result { id: string; name: string; ok: boolean; err?: string; code?: string; r?: unknown; did?: string[] }
export interface LogEntry { id: number; at: number; title: string; ok: number; bad: number; results: Result[]; note?: string; error?: string; ms: number }
export interface Me { id: string; name: string; location: string; city_spot: string | null; side: string | null; level: number; guild: string | null }
export interface Action { fn: string; ret: string; kind: string | null; args: { n: string; t: string; opt: boolean }[] }

/** What a hero is to be given or made into. Every key is optional; see lab_setup_one in migration 0222. */
export interface Kit {
  squad?: string; free?: boolean; level?: number; class?: string; role?: string; spec?: string; race?: string; side?: string;
  profs?: number; stats?: 'auto'; gear?: 'auto'; skills?: 'auto'; gold?: number;
  items?: { id: string; count?: number; rarity?: string; quality?: string; enchanted?: boolean }[];
  consumables?: { id: string; qty: number }[]; resources?: { id: string; qty: number }[];
  place?: string | { zone: string; spot?: string | null }; heal?: boolean; hp_pct?: number;
}
/**
 * What bots do on their own in one autopilot step. `chat` is the chance of a line per step; the lines come from
 * the lab's phrase list and keep its waiting times unless `chat_free` is set (for chat load tests).
 */
export interface Mode { answer?: boolean; duels?: boolean; duel?: boolean; siege?: boolean; fight?: 'attack' | 'skills' | 'defend' | ''; hunt?: boolean; monster?: string; chat?: number; chat_free?: boolean }
/**
 * v0.31.6: life on the server, with no browser open. The server gives the hero a turn every minute or few:
 * hunt (fights by hand, Auto-Battle once the monster allows it), wander (walks to neighbouring places),
 * answer (party, friend and guild invitations, trades), duels (accepts and fights duels), chat (how often it
 * speaks) and langs (the languages of its lines, one is drawn per hero).
 */
export interface Live { hunt?: boolean; wander?: boolean; answer?: boolean; duels?: boolean; chat?: 'off' | 'rare' | 'some' | 'often'; langs?: string[] }
export interface Life { living: number; ran_at: string | null; note: string | null; live_batch: number; chat_gap_global: number; chat_gap_place: number; chat_gap_hero: number; phrases: Record<string, number> }
export interface Phrase { id: number; lang: string; kind: 'any' | 'wild' | 'city'; scope: 'both' | 'place' | 'global'; body: string; used_at: string | null }

/**
 * Whom an order is for: 'selected' (the ticked heroes), 'all', 'squad:<label>', 'first:<n>' and 'rest' (of the
 * ticked ones: the first n / all but the first), 'odd' / 'even' (every other ticked one), 'name:<part of a name>',
 * or a list of ids or names.
 */
export type Who = string | string[];

/** One step of a scenario. `who` defaults to 'selected'; a `spawn` step ticks the heroes it made. */
export type Step =
  | { do: 'spawn'; count: number; name?: string; squad?: string; set?: Kit; natural?: boolean }
  | { do: 'live'; who?: Who; mode: Live | null }
  | { do: 'setup'; who?: Who; set: Kit }
  | { do: 'order'; who?: Who; fn: string; args?: Record<string, unknown>; each?: Who }
  | { do: 'me'; fn: string; args?: Record<string, unknown>; each?: Who }
  | { do: 'step'; who?: Who; mode: Mode; times?: number; every?: number; skip?: number }
  | { do: 'auto'; who?: Who; mode: Mode; every?: number; label?: string }
  | { do: 'auto_stop' }
  | { do: 'warp'; who?: Who; secs: number; me?: boolean; guild?: boolean }
  | { do: 'wait'; secs: number }
  | { do: 'select'; who: Who }
  | { do: 'remove'; who?: Who };

export interface Scenario { id?: number; name: string; about: string; steps: Step[]; made_by?: string | null; builtin?: boolean }
export interface Auto { id: number; label: string; who: Who; ids: string[] | null; mode: Mode; every: number; ticks: number; acts: number; last: string; busy: boolean; timer: ReturnType<typeof setTimeout> | null }

export const lab = $state({
  /** The server said the lab may be used here by this admin. */
  on: false,
  checked: false,
  maxBots: 300,
  /** True on the players' (release) server: real players see and meet the test heroes there. */
  release: false,
  /** v0.31.6: heroes living on the server, the pace and the chat waiting times. */
  life: null as Life | null,
  phrases: null as Phrase[] | null,
  me: null as Me | null,
  bots: [] as Bot[],
  loaded: false,
  busy: false,
  log: [] as LogEntry[],
  autos: [] as Auto[],
  feed: [] as { at: number; text: string }[],
  catalog: null as Action[] | null,
  saved: [] as Scenario[],
  /** A scenario that is running now: its name and how far it is. */
  running: null as { name: string; at: number; total: number; what: string } | null,
  /** While true every order given is also written down (to save as a scenario). */
  recording: false,
  recorded: [] as Step[],
});
/** The ticked heroes. */
export const selected = new SvelteSet<string>();

let logId = 0;
let autoId = 0;
let stopRun = false;

// ---- talking to the server ---------------------------------------------------------------------------------

async function call<T>(fn: string, args: Record<string, unknown> = {}): Promise<T> {
  let { data, error } = await supabase.rpc(fn, args);
  // A small server that has not done this for a while can be too slow the first time. A request cut off by the
  // server's time limit changed nothing (it is undone as a whole), so it is safe to ask once more, now warmed up.
  if (error && /statement timeout/i.test(error.message ?? '')) ({ data, error } = await supabase.rpc(fn, args));
  if (error) throw new Error(error.message || String(error));
  return data as T;
}

function note(title: string, results: Result[], t0: number, extra: Partial<LogEntry> = {}): LogEntry {
  const e: LogEntry = { id: ++logId, at: Date.now(), title, ok: results.filter((r) => r.ok).length, bad: results.filter((r) => !r.ok).length, results, ms: Math.round(performance.now() - t0), ...extra };
  lab.log = [e, ...lab.log].slice(0, 80);
  return e;
}

/** Runs `work` as one order: busy flag, a line in the lab's log, the hero list reloaded, errors shown not thrown. */
async function order_<T extends Result[]>(title: string, step: Step | null, work: () => Promise<T>, reload = true): Promise<LogEntry> {
  const t0 = performance.now();
  lab.busy = true;
  try {
    const results = await work();
    if (step && lab.recording) lab.recorded = [...lab.recorded, step];
    if (reload) await loadBots();
    return note(title, results, t0);
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e);
    toast(msg, 'error');
    return note(title, [], t0, { error: msg });
  } finally {
    lab.busy = false;
  }
}

const chunks = <T>(list: T[], n: number): T[][] => Array.from({ length: Math.ceil(list.length / n) }, (_, i) => list.slice(i * n, i * n + n));
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
// How many heroes one request may carry: few when each needs much work (gear, skills), so that a small test server
// answers well inside its time limit and the list fills as you watch.
const batch = (k: Kit | undefined, plain: number) =>
  !k || !Object.keys(k).length ? plain : k.gear === 'auto' || k.skills === 'auto' ? 2 : k.level || k.class || k.stats || k.items?.length ? 4 : Math.min(plain, 10);

// ---- opening the lab ---------------------------------------------------------------------------------------

/** Asks the server whether the lab may be used here. Cheap, and silent when it may not. */
export async function labInit(): Promise<boolean> {
  if (lab.checked) return lab.on;
  lab.checked = true;
  if (!game.isAdmin) return false;
  try {
    const info = await call<{ on: boolean; release?: boolean; max_bots?: number; me?: Me | null; life?: Life }>('lab_info');
    lab.on = info?.on === true;
    lab.life = info?.life ?? null;
    lab.maxBots = info?.max_bots ?? 300;
    lab.release = info?.release === true;
    lab.me = info?.me ?? null;
  } catch {
    lab.on = false; // an older database without the lab
  }
  if (lab.on && typeof window !== 'undefined') (window as unknown as { tvlab: unknown }).tvlab = api;
  return lab.on;
}

export async function loadBots(): Promise<Bot[]> {
  const [bots, info] = await Promise.all([call<Bot[]>('lab_list'), call<{ me?: Me | null; max_bots?: number; life?: Life }>('lab_info')]);
  lab.bots = bots ?? [];
  lab.me = info?.me ?? lab.me;
  lab.life = info?.life ?? lab.life;
  lab.loaded = true;
  const alive = new Set(lab.bots.map((b) => b.id));
  for (const id of [...selected]) if (!alive.has(id)) selected.delete(id);
  return lab.bots;
}

// ---- choosing heroes ---------------------------------------------------------------------------------------

export function squads(): { name: string; count: number }[] {
  const m = new Map<string, number>();
  for (const b of lab.bots) if (b.squad) m.set(b.squad, (m.get(b.squad) ?? 0) + 1);
  return [...m].map(([name, count]) => ({ name, count })).sort((a, b) => a.name.localeCompare(b.name));
}

/** The heroes a `who` means, in their own order (by number). */
export function pick(who: Who = 'selected'): Bot[] {
  const ticked = () => lab.bots.filter((b) => selected.has(b.id));
  if (Array.isArray(who)) {
    const want = new Set(who.map((w) => w.toLowerCase()));
    return lab.bots.filter((b) => want.has(b.id) || want.has(b.name.toLowerCase()));
  }
  if (who === 'selected') return ticked();
  if (who === 'all') return [...lab.bots];
  if (who === 'rest') return ticked().slice(1);
  if (who === 'odd') return ticked().filter((_, i) => i % 2 === 0);
  if (who === 'even') return ticked().filter((_, i) => i % 2 === 1);
  if (who.startsWith('first:')) return ticked().slice(0, Math.max(0, Number(who.slice(6)) || 0));
  if (who.startsWith('squad:')) return lab.bots.filter((b) => b.squad === who.slice(6));
  if (who.startsWith('name:')) return lab.bots.filter((b) => b.name.toLowerCase().includes(who.slice(5).toLowerCase()));
  return lab.bots.filter((b) => b.id === who || b.name.toLowerCase() === who.toLowerCase());
}

export function select(who: Who, add = false): Bot[] {
  const list = pick(who);
  if (!add) selected.clear();
  for (const b of list) selected.add(b.id);
  return list;
}

const describe = (who: Who | undefined, n: number) => `${n} ${n === 1 ? 'hero' : 'heroes'}${typeof who === 'string' && who !== 'selected' ? ` (${who})` : ''}`;

// ---- the orders --------------------------------------------------------------------------------------------

/** Makes `count` new test heroes and ticks them (so the next order is for them). */
export function spawn(count: number, opts: { name?: string; squad?: string; set?: Kit; natural?: boolean } = {}): Promise<LogEntry> {
  const step: Step = { do: 'spawn', count, ...opts };
  return order_(`Made ${count} ${count === 1 ? 'hero' : 'heroes'}${opts.squad ? ` (squad ${opts.squad})` : ''}`, step, async () => {
    const out: Result[] = [];
    const per = batch(opts.set, 10);
    for (let done = 0; done < count; done += per) {
      const n = Math.min(per, count - done);
      out.push(...(await call<Result[]>('lab_spawn', { p_count: n, p_opts: { ...opts, offset: done, quiet: done > 0 } })));
    }
    selected.clear();
    for (const r of out) selected.add(r.id);
    return out;
  });
}

/** Gives heroes a kit: level, class, gear, gold, a place... `me: true` includes your own hero. */
export function setup(who: Who | undefined, set: Kit, opts: { me?: boolean } = {}): Promise<LogEntry> {
  const ids = pick(who).map((b) => b.id);
  if (opts.me && lab.me) ids.push(lab.me.id);
  const step: Step = { do: 'setup', who: who ?? 'selected', set };
  return order_(`Set up ${describe(who, ids.length)}: ${kitText(set)}`, step, async () => {
    const out: Result[] = [];
    const per = batch(set, 20);
    let off = 0;
    for (const part of chunks(ids, per)) {
      out.push(...(await call<Result[]>('lab_setup', { p_bots: part, p_set: set, p_opts: { offset: off, quiet: off > 0 } })));
      off += part.length;
    }
    if (opts.me) void refresh(true);
    return out;
  });
}

function fill(args: Record<string, unknown> | undefined, t: { id: string; name: string } | null): Record<string, unknown> {
  if (!args || !t) return args ?? {};
  // what that hero has open right now, for things YOU answer: its duel, party and guild (the value itself, not text)
  const b = lab.bots.find((x) => x.id === t.id);
  const has = (v: unknown) => JSON.stringify(v ?? null);
  return JSON.parse(JSON.stringify(args).replaceAll('$each_name', t.name)
    .replaceAll('"$each_duel"', has(b?.duel?.id)).replaceAll('"$each_party"', has(b?.party?.id)).replaceAll('"$each_guild"', has(b?.guild?.id))
    .replaceAll('$each', t.id)) as Record<string, unknown>;
}

/**
 * THE order: every hero in `who` does `fn(args)` as itself, exactly as if its player had pressed the button.
 * `fn` is any action a player can take (see catalog()). Values may use $words the server fills in per hero:
 * $me $me_name $me_zone $me_region, $self $self_name $self_region, $first $prev $next (and _name), $i $n, $monster (one from the hero's
 * place), $party $duel $trade $guild_invite $friend_req (what waits for it), $guild $first_guild $me_guild, $item, $fight.
 * With `each`, the order is given once for every hero in `each`, who is $each / $each_name (e.g. a leader inviting the rest).
 */
export function order(who: Who | undefined, fn: string, args: Record<string, unknown> = {}, opts: { each?: Who; full?: boolean } = {}): Promise<LogEntry> {
  const bots = pick(who);
  const ids = bots.map((b) => b.id);
  const all = pick('selected').map((b) => b.id);
  const ring = ids.every((id) => all.includes(id)) && all.length ? all : ids;
  const targets: ({ id: string; name: string } | null)[] = opts.each ? pick(opts.each).filter((t) => !ids.includes(t.id) || ids.length > 1) : [null];
  const step: Step = { do: 'order', who: who ?? 'selected', fn, args, ...(opts.each ? { each: opts.each } : {}) };
  return order_(`${fn} · ${describe(who, ids.length)}${opts.each ? ` × ${targets.length}` : ''}`, step, async () => {
    const out: Result[] = [];
    for (const t of targets) {
      for (const part of chunks(ids, 25)) {
        const offset = ring.indexOf(part[0]);
        const res = await call<Result[]>('lab_as', { p_bots: part, p_fn: fn, p_args: fill(args, t), p_opts: { all: ring, offset: Math.max(0, offset), full: opts.full === true, quiet: out.length > 0 } });
        out.push(...res.map((r) => (t ? { ...r, name: `${r.name} → ${t.name}` } : r)));
      }
    }
    return out;
  });
}

/** Something YOU do, as your own hero, once for every hero in `each` ($each / $each_name): invite them, challenge them... */
export function mine(fn: string, args: Record<string, unknown> = {}, each: Who = 'selected'): Promise<LogEntry> {
  const targets = pick(each);
  const step: Step = { do: 'me', fn, args, each };
  return order_(`I ${fn} · ${describe(each, targets.length)}`, step, async () => {
    const out: Result[] = [];
    // $each_duel and the like come from the list, which has to be fresh (the duel may be a second old)
    if (/\$each_(duel|party|guild)/.test(JSON.stringify(args))) await loadBots();
    for (const t of targets) {
      const { error } = await supabase.rpc(fn, fill(args, t));
      out.push({ id: t.id, name: t.name, ok: !error, ...(error ? { err: error.message } : {}) });
    }
    void refresh(true);
    return out;
  });
}

/** One thing YOU do as your own hero, once, with its answer in the log (results[0].r). No hero is needed for it. */
export function me(fn: string, args: Record<string, unknown> = {}): Promise<LogEntry> {
  return order_(`I ${fn}`, null, async () => {
    const { data, error } = await supabase.rpc(fn, args);
    void refresh(true);
    const who = { id: lab.me?.id ?? '', name: lab.me?.name ?? 'me' };
    return [error ? { ...who, ok: false, err: error.message } : { ...who, ok: true, r: data }];
  });
}

/** One step of acting on their own (see Mode). */
export function step(who: Who | undefined, mode: Mode, quiet = false): Promise<LogEntry> {
  const ids = pick(who).map((b) => b.id);
  return order_(`Autopilot step · ${describe(who, ids.length)}: ${modeText(mode)}`, quiet ? null : { do: 'step', who: who ?? 'selected', mode }, async () => {
    const out: Result[] = [];
    for (const part of chunks(ids, 25)) {
      const res = await call<{ id: string; name: string; did: string[] }[]>('lab_step', { p_bots: part, p_mode: mode });
      out.push(...res.map((r) => ({ ...r, ok: true, r: r.did.join('; ') })));
    }
    return out;
  });
}

// ---- life on the server (v0.31.6) ----------------------------------------------------------------------------

/** Lets heroes live on the server with no browser open (see Live), or stops that with `null`. */
export function live(who: Who | undefined, mode: Live | null): Promise<LogEntry> {
  const ids = pick(who).map((b) => b.id);
  const title = mode ? `Life on the server · ${describe(who, ids.length)}: ${liveText(mode)}` : `Life on the server stopped · ${describe(who, ids.length)}`;
  return order_(title, { do: 'live', who: who ?? 'selected', mode }, async () => {
    const n = await call<number>('lab_live_set', { p_bots: ids, p_mode: mode });
    return [{ id: '', name: mode ? `${n} live on the server now` : `${n} stopped`, ok: true }];
  });
}
/** A turn right now for the living heroes among `who`, instead of waiting for their minute. */
export function liveNow(who: Who | undefined): Promise<LogEntry> {
  const ids = pick(who).filter((b) => b.live).map((b) => b.id);
  return order_(`A turn now · ${describe(who, ids.length)}`, null, async () => {
    let n = 0;
    for (const part of chunks(ids, 25)) n += await call<number>('lab_live_poke', { p_bots: part });
    await loadBots();
    return lab.bots.filter((b) => ids.includes(b.id) && b.live_did).map((b) => ({ id: b.id, name: b.name, ok: true, r: b.live_did })) as Result[];
  }, false);
}
/** The pace of life and the chat waiting times, in seconds: { live_batch, chat_gap_global, chat_gap_place, chat_gap_hero }. */
export async function liveConfig(cfg: Partial<Pick<Life, 'live_batch' | 'chat_gap_global' | 'chat_gap_place' | 'chat_gap_hero'>>): Promise<Life | null> {
  const info = await call<{ life?: Life }>('lab_live_config', { p: cfg });
  lab.life = info?.life ?? lab.life;
  return lab.life;
}
export async function loadPhrases(): Promise<Phrase[]> {
  lab.phrases = (await call<Phrase[]>('lab_phrases_list')) ?? [];
  return lab.phrases;
}
export async function addPhrases(lang: string, kind: Phrase['kind'], scope: Phrase['scope'], lines: string[]): Promise<number> {
  const n = await call<number>('lab_phrases_add', { p_lang: lang, p_kind: kind, p_scope: scope, p_lines: lines });
  await loadPhrases();
  return n;
}
export async function deletePhrases(ids: number[]): Promise<number> {
  const n = await call<number>('lab_phrases_del', { p_ids: ids });
  await loadPhrases();
  return n;
}
export function liveText(m: Live): string {
  const p: string[] = [];
  if (m.hunt !== false) p.push('hunt');
  if (m.wander !== false) p.push('wander');
  if (m.answer !== false) p.push('answer invitations');
  if (m.duels) p.push('duel');
  const c = m.chat ?? 'rare';
  p.push(c === 'off' ? 'silent' : c === 'rare' ? 'speak rarely' : c === 'some' ? 'speak sometimes' : 'speak often');
  if (m.langs?.length) p.push(m.langs.join(' + '));
  return p.join(', ');
}

/** "secs seconds have passed" for the heroes (and for you with me: true, for their guilds with guild: true). */
export function warp(who: Who | undefined, secs: number, opts: { me?: boolean; guild?: boolean } = {}, quiet = false): Promise<LogEntry> {
  const ids = pick(who).map((b) => b.id);
  if (opts.me && lab.me) ids.push(lab.me.id);
  const step: Step = { do: 'warp', who: who ?? 'selected', secs, ...opts };
  return order_(`Skipped ${spanText(secs)} for ${describe(who, ids.length)}${opts.guild ? ' and their guilds' : ''}`, quiet ? null : step, async () => {
    let rows = 0;
    for (const part of chunks(ids, 25)) rows += (await call<{ rows: number }>('lab_warp', { p_ids: part, p_secs: Math.round(secs), p_guild: opts.guild === true })).rows;
    if (opts.me) void refresh(true);
    return [{ id: '', name: `${rows} timers moved`, ok: true }];
  });
}

export function remove(who: Who | undefined): Promise<LogEntry> {
  const bots = pick(who);
  const step: Step = { do: 'remove', who: who ?? 'selected' };
  return order_(`Removed ${describe(who, bots.length)}`, step, async () => {
    for (const a of [...lab.autos]) if (a.ids?.some((id) => bots.some((b) => b.id === id))) stopAuto(a.id);
    let n = 0;
    for (const part of chunks(bots.map((b) => b.id), 20)) n += await call<number>('lab_remove', { p_bots: part });
    return [{ id: '', name: `${n} removed`, ok: true }];
  });
}

/** A hero's whole state, as its own game screen would get it. */
export const peek = (id: string) => call<Record<string, unknown>>('lab_peek', { p_bot: id });

export async function catalog(): Promise<Action[]> {
  if (!lab.catalog) lab.catalog = (await call<Action[]>('lab_catalog')) ?? [];
  return lab.catalog;
}

// ---- autopilot: heroes that keep acting while this screen is open --------------------------------------------

/**
 * Starts an autopilot: every `every` seconds the heroes take one step (see Mode). It runs in this browser tab and
 * stops when the tab is closed, so nothing keeps working on the server by itself. 'all' and 'squad:x' follow the
 * list as it changes; anything else is fixed to the heroes it means now.
 */
export function startAuto(who: Who | undefined, mode: Mode, every = 3, label = ''): Auto {
  const dynamic = typeof who === 'string' && (who === 'all' || who.startsWith('squad:'));
  const a: Auto = { id: ++autoId, label: label || modeText(mode), who: who ?? 'selected', ids: dynamic ? null : pick(who).map((b) => b.id), mode, every: Math.max(1, every), ticks: 0, acts: 0, last: '', busy: false, timer: null };
  lab.autos = [...lab.autos, a];
  if (lab.recording) lab.recorded = [...lab.recorded, { do: 'auto', who: who ?? 'selected', mode, every, label }];
  const live = () => lab.autos.find((x) => x.id === a.id);
  const tick = async () => {
    const me = live();
    if (!me) return;
    const ids = me.ids ?? pick(me.who).map((b) => b.id);
    try {
      let acts = 0;
      for (const part of chunks(ids, 25)) {
        const res = await call<{ name: string; did: string[] }[]>('lab_step', { p_bots: part, p_mode: mode });
        for (const r of res) {
          acts += r.did.length;
          lab.feed = [{ at: Date.now(), text: `${r.name}: ${r.did.join('; ')}` }, ...lab.feed].slice(0, 60);
        }
      }
      const now = live();
      if (now) { now.ticks++; now.acts += acts; now.last = acts ? `${acts} action${acts === 1 ? '' : 's'}` : 'nothing to do'; }
      if (acts && now && now.ticks % 2 === 0) void loadBots().catch(() => {});
    } catch (e) {
      const now = live();
      if (now) now.last = e instanceof Error ? e.message : String(e);
    }
    const again = live();
    if (again) again.timer = setTimeout(() => void tick(), again.every * 1000);
  };
  a.timer = setTimeout(() => void tick(), 50);
  return a;
}

export function stopAuto(id?: number) {
  for (const a of lab.autos) if (id == null || a.id === id) { if (a.timer) clearTimeout(a.timer); }
  lab.autos = id == null ? [] : lab.autos.filter((a) => a.id !== id);
}

// ---- scenarios -----------------------------------------------------------------------------------------------

/** Runs a list of steps one after another. A step that fails outright, or an order that every hero refuses, stops the run; refusals by single heroes do not. */
export async function run(steps: Step[], name = 'Script'): Promise<{ done: number; stopped: boolean; error?: string }> {
  if (lab.running) return { done: 0, stopped: true, error: 'Another scenario is still running.' };
  stopRun = false;
  const wasRecording = lab.recording;
  lab.recording = false;
  let i = 0;
  let error: string | undefined;
  try {
    if (!lab.loaded) await loadBots();
    for (; i < steps.length && !stopRun; i++) {
      const s = steps[i];
      lab.running = { name, at: i + 1, total: steps.length, what: stepText(s) };
      let e: LogEntry | null = null;
      if (s.do === 'spawn') e = await spawn(s.count, { name: s.name, squad: s.squad, set: s.set, natural: s.natural });
      else if (s.do === 'live') e = await live(s.who, s.mode);
      else if (s.do === 'setup') e = await setup(s.who, s.set);
      else if (s.do === 'order') e = await order(s.who, s.fn, s.args ?? {}, { each: s.each });
      else if (s.do === 'me') e = await mine(s.fn, s.args ?? {}, s.each ?? 'selected');
      else if (s.do === 'step') {
        // with `skip`, that many seconds pass for the heroes before each step (a cooldown gone at once), the
        // steps follow each other without waiting, and they stop as soon as nobody has anything left to do
        for (let k = 0; k < Math.max(1, s.times ?? 1) && !stopRun; k++) {
          if (s.skip) await warp(s.who, s.skip, {}, true);
          e = await step(s.who, s.mode, true);
          if (e.error || (s.skip && !e.results.length)) break;
          if (!s.skip && k + 1 < (s.times ?? 1)) await sleep((s.every ?? 2) * 1000);
        }
      } else if (s.do === 'auto') startAuto(s.who, s.mode, s.every ?? 3, s.label);
      else if (s.do === 'auto_stop') stopAuto();
      else if (s.do === 'warp') e = await warp(s.who, s.secs, { me: s.me, guild: s.guild });
      else if (s.do === 'wait') await sleep(s.secs * 1000);
      else if (s.do === 'select') select(s.who);
      else if (s.do === 'remove') e = await remove(s.who);
      else throw new Error(`Unknown step: ${JSON.stringify(s)}`);
      if (e?.error) { error = e.error; break; }
      // an order every hero refused: what follows would only pile confusing refusals on top of the real reason
      if ((s.do === 'order' || s.do === 'me') && e && e.ok === 0 && e.bad > 0) {
        const first = e.results.find((r) => !r.ok);
        error = `${stepName(s)}: ${first?.err ?? 'refused'}`;
        toast(`${name} stopped at step ${i + 1}. ${error}`, 'error');
        i++;
        break;
      }
    }
  } catch (e) {
    error = e instanceof Error ? e.message : String(e);
    toast(error, 'error');
  } finally {
    lab.running = null;
    lab.recording = wasRecording;
  }
  return { done: i, stopped: stopRun, ...(error ? { error } : {}) };
}
const stepName = (s: Step) => ('fn' in s ? s.fn : s.do);
export const stopScenario = () => { stopRun = true; };

export async function loadSaved() {
  lab.saved = (await call<Scenario[]>('lab_scenarios')) ?? [];
}
export async function saveScenario(name: string, about: string, steps: Step[]) {
  await call('lab_scenario_save', { p_name: name, p_about: about, p_steps: steps });
  await loadSaved();
}
export async function deleteScenario(id: number) {
  await call('lab_scenario_delete', { p_id: id });
  await loadSaved();
}

/** Ready-made scenarios. Each starts by making its own heroes beside you, so they need nothing prepared. */
export function builtins(): Scenario[] {
  const lv = Math.max(1, lab.me?.level ?? 10);
  const ready: Kit = { level: lv, class: 'spread', role: 'auto', race: 'spread', side: 'mine', stats: 'auto', gear: 'auto', skills: 'auto', gold: 2000, heal: true };
  const s = (name: string, about: string, steps: Step[]): Scenario => ({ name, about, steps, builtin: true });
  // a fresh guild for the ticked heroes: the first founds it (open to all), the rest walk in
  const foundGuild = (name: string, t: string): Step[] => {
    const l = Array.from({ length: 4 }, () => 'abcdefghijklmnopqrstuvwxyz'[Math.floor(Math.random() * 26)]).join('');
    return [
      { do: 'order', who: 'first:1', fn: 'guild_found', args: { p_name: `${name} ${l[0].toUpperCase()}${l.slice(1)}`, p_tag: `${t}${l.slice(0, 3).toUpperCase()}`, p_motto: 'Made in the test lab' } },
      { do: 'order', who: 'first:1', fn: 'guild_settings', args: { p_motto: 'Made in the test lab', p_open: true, p_color: null } },
      { do: 'order', who: 'rest', fn: 'guild_request', args: { p_guild: '$first_guild' } },
    ];
  };
  // guild names take letters only and must be new each time
  const letters = Array.from({ length: 4 }, () => 'abcdefghijklmnopqrstuvwxyz'[Math.floor(Math.random() * 26)]).join('');
  return [
    s('A crowd around me', 'Twelve heroes of your level appear where you stand and chat now and then. For "who is here", the map, crowded places.', [
      { do: 'spawn', count: 12, squad: 'crowd', set: ready },
      { do: 'auto', who: 'squad:crowd', mode: { answer: true, chat: 0.08 }, every: 5, label: 'Crowd: answers and chats' },
    ]),
    s('A party for me', 'Three heroes of your level join your party and fight beside you: start any fight and they take their turns.', [
      { do: 'spawn', count: 3, squad: 'party', set: ready },
      { do: 'me', fn: 'party_invite_id', args: { p_char: '$each' } },
      { do: 'step', mode: { answer: true } },
      { do: 'auto', who: 'squad:party', mode: { answer: true, fight: 'skills' }, every: 3, label: 'Party: fights beside me' },
    ]),
    s('A duel partner', 'One hero of your level accepts your challenge and fights back. Challenge it from "Heroes here".', [
      { do: 'spawn', count: 1, name: 'Rival', squad: 'duel', set: { ...ready, class: 'random' } },
      { do: 'auto', who: 'squad:duel', mode: { answer: true, duel: true }, every: 3, label: 'Rival: accepts and duels' },
    ]),
    s('Challenged by a stranger', 'A hero of your level challenges YOU to a duel and fights it out.', [
      { do: 'spawn', count: 1, name: 'Rival', squad: 'duel', set: { ...ready, class: 'random' } },
      { do: 'order', fn: 'pvp_challenge', args: { p_target: '$me', p_stake: 0 } },
      { do: 'auto', who: 'squad:duel', mode: { duel: true }, every: 3, label: 'Rival: duels' },
    ]),
    s('Hunters all around', 'Eight heroes hunt the monsters of the place you stand in, on their own, fight after fight. Stand in a hunting place first.', [
      { do: 'spawn', count: 8, squad: 'hunters', set: ready },
      { do: 'auto', who: 'squad:hunters', mode: { hunt: true, fight: 'skills' }, every: 3, label: 'Hunters: hunt and fight' },
    ]),
    s('Friend requests and letters', 'Five heroes in Hearthmoor ask to be your friends and each sends you a letter (it arrives after about a minute).', [
      { do: 'spawn', count: 5, squad: 'friends', set: { level: lv, gold: 500, place: { zone: 'hearthmoor' } } },
      { do: 'order', fn: 'friend_add', args: { p_name: '$me_name' } },
      { do: 'order', fn: 'mail_send', args: { p_to: '$me_name', p_subject: 'Greetings from $self_name', p_body: 'A test letter, number $i of $n.' } },
    ]),
    s('A trade offer', 'One hero offers you a trade and accepts whatever you agree to. To make it put something in, use Orders, Trade once you have joined.', [
      { do: 'spawn', count: 1, name: 'Trader', squad: 'trade', set: { level: lv, gold: 5000 } },
      { do: 'order', fn: 'trade_open', args: { p_char: '$me' } },
      { do: 'auto', who: 'squad:trade', mode: { answer: true }, every: 3, label: 'Trader: accepts' },
    ]),
    s('A guild of bots', 'Six level 30 heroes go to the Hearthmoor guild hall; the first founds an open guild and the rest join it.', [
      { do: 'spawn', count: 6, squad: 'guild', set: { level: 30, class: 'spread', side: 'mine', gold: 5000000, place: { zone: 'hearthmoor', spot: 'hm_guildhall' }, heal: true } },
      { do: 'order', who: 'first:1', fn: 'guild_found', args: { p_name: `Lab Company ${letters[0].toUpperCase()}${letters.slice(1)}`, p_tag: `L${letters.slice(0, 3).toUpperCase()}`, p_motto: 'Made in the test lab' } },
      { do: 'order', who: 'first:1', fn: 'guild_settings', args: { p_motto: 'Made in the test lab', p_open: true, p_color: null } },
      { do: 'order', who: 'rest', fn: 'guild_request', args: { p_guild: '$first_guild' } },
    ]),
    s('Bots duel each other', 'Six heroes pair off and fight live duels among themselves. For watching duels, the ladder and ratings.', [
      { do: 'spawn', count: 6, squad: 'arena', set: ready },
      { do: 'order', who: 'odd', fn: 'pvp_challenge', args: { p_target: '$next', p_stake: 0 } },
      { do: 'auto', who: 'squad:arena', mode: { answer: true, duel: true }, every: 3, label: 'Arena: duels' },
    ]),
    s('A siege opens here', 'Six heroes found a guild, come to the land you stand in and declare a siege on it; the 12 hours of warning are skipped, so the assault is open. They strike the walls once a minute and fight the battle for the land. In your own guild\'s land you are the defender. Stand in a land that can be besieged.', [
      { do: 'spawn', count: 6, name: 'Ram', squad: 'siege', set: { level: Math.max(lv, 30), class: 'spread', role: 'auto', race: 'spread', side: 'mine', stats: 'auto', gear: 'auto', skills: 'auto', gold: 5000000, place: { zone: 'hearthmoor', spot: 'hm_guildhall' }, heal: true } },
      ...foundGuild('Lab Rams', 'R'),
      { do: 'setup', set: { place: '$me', heal: true } },
      { do: 'order', who: 'first:1', fn: 'siege_declare', args: { p_region: '$me_region' } },
      { do: 'warp', secs: 12 * 3600 + 30, guild: true },
      { do: 'auto', who: 'squad:siege', mode: { siege: true, duel: true }, every: 5, label: 'Besiegers: walls and land battle' },
    ]),
    s('A whole siege in a minute', 'The same siege, played fast: the warning, every breath between strikes and the muster before the battle are skipped. A ruler\'s land falls to the heroes\' guild; in a guild\'s land the battle for the land begins and its defenders standing there are in it.', [
      { do: 'spawn', count: 6, name: 'Ram', squad: 'siege', set: { level: Math.max(lv, 30), class: 'spread', role: 'auto', race: 'spread', side: 'mine', stats: 'auto', gear: 'auto', skills: 'auto', gold: 5000000, place: { zone: 'hearthmoor', spot: 'hm_guildhall' }, heal: true } },
      ...foundGuild('Lab Rams', 'R'),
      { do: 'setup', set: { place: '$me', heal: true } },
      { do: 'order', who: 'first:1', fn: 'siege_declare', args: { p_region: '$me_region' } },
      { do: 'warp', secs: 12 * 3600 + 30, guild: true },
      { do: 'step', mode: { siege: true }, times: 60, skip: 61 },
      { do: 'warp', secs: 5 * 60 + 30, guild: true },
      { do: 'order', who: 'first:1', fn: 'siege_state' },
      { do: 'auto', who: 'squad:siege', mode: { duel: true }, every: 3, label: 'Besiegers: land battle' },
    ]),
    s('An army for my guild', 'Eight heroes join your guild and stand with you; they strike or mend the walls of any siege in the land they stand in and fight its land battle. Declare the siege yourself (you need to be an officer), then skip 12 hours in Time with "my own hero" and "their guilds" ticked.', [
      { do: 'spawn', count: 8, name: 'Sworn', squad: 'army', set: { ...ready, level: Math.max(lv, 30) } },
      { do: 'me', fn: 'guild_invite', args: { p_char: '$each' } },
      { do: 'step', mode: { answer: true } },
      { do: 'auto', who: 'squad:army', mode: { answer: true, siege: true, duel: true }, every: 5, label: 'My army: walls and land battle' },
    ]),
    s('Newcomers at the wreck', 'Five brand-new level 1 heroes wake at the Wreck of the Gull, exactly as new players do.', [
      { do: 'spawn', count: 5, name: 'Newbie', squad: 'new', set: { place: { zone: 'gull_wreck' } } },
    ]),
    s('Busy chat', 'Ten heroes talk a lot for a while, in Global chat and, beside a real player, in Location chat. For chat, reports and moderation. (Only here do they skip the waiting times between lines.)', [
      { do: 'spawn', count: 10, squad: 'chatty', set: { level: Math.max(lv, 5) } },
      { do: 'auto', who: 'squad:chatty', mode: { chat: 0.12, chat_free: true }, every: 4, label: 'Chatter' },
    ]),
    s('Residents who live on the server', 'Twelve heroes with ordinary names get your level and a kit, stand beside you and then live on the server: they hunt, walk to places nearby, answer invitations and rarely say a line. Your browser can be closed; stop them in Autopilot, "Life on the server".', [
      { do: 'spawn', count: 12, squad: 'residents', natural: true, set: ready },
      { do: 'live', who: 'squad:residents', mode: { hunt: true, wander: true, answer: true, duels: false, chat: 'rare', langs: ['en', 'ua'] } },
    ]),
  ];
}

// ---- wording -------------------------------------------------------------------------------------------------

export function spanText(secs: number): string {
  if (secs < 60) return `${secs} s`;
  if (secs < 3600) return `${Math.round(secs / 60)} min`;
  if (secs < 86400) return `${+(secs / 3600).toFixed(1)} h`;
  return `${+(secs / 86400).toFixed(1)} d`;
}
export function modeText(m: Mode): string {
  const p: string[] = [];
  if (m.answer) p.push('answer invitations');
  if (m.hunt) p.push(m.monster ? `hunt ${m.monster}` : 'hunt');
  if (m.fight) p.push(m.fight === 'skills' ? 'fight with skills' : m.fight === 'defend' ? 'defend' : 'attack');
  if (m.duel) p.push('duel');
  if (m.siege) p.push('strike or mend siege walls');
  if (m.chat) p.push('chat');
  return p.join(', ') || 'nothing';
}
export function kitText(k: Kit): string {
  const p: string[] = [];
  if (k.free) p.push('freed');
  if (k.level) p.push(`level ${k.level}`);
  if (k.class) p.push(k.class === 'spread' ? 'classes in turn' : `class ${k.class}`);
  if (k.race) p.push(k.race === 'spread' ? 'races in turn' : `race ${k.race}`);
  if (k.side) p.push(k.side === 'mine' ? 'my side' : k.side === 'spread' ? 'sides in turn' : `side ${k.side}`);
  if (k.profs != null) p.push(`proficiencies ${k.profs}`);
  if (k.stats) p.push('stats');
  if (k.gear) p.push('gear');
  if (k.skills) p.push('skills');
  if (k.gold != null) p.push(`${k.gold.toLocaleString()} gold`);
  if (k.items?.length) p.push(`${k.items.length} item kind(s)`);
  if (k.consumables?.length) p.push('consumables');
  if (k.resources?.length) p.push('materials');
  if (k.place) p.push(k.place === '$me' ? 'beside me' : `to ${typeof k.place === 'string' ? k.place : k.place.zone}${typeof k.place !== 'string' && k.place.spot ? ` (${k.place.spot})` : ''}`);
  if (k.heal) p.push('healed');
  if (k.hp_pct != null) p.push(`health ${k.hp_pct}%`);
  if (k.squad != null) p.push(k.squad ? `squad ${k.squad}` : 'no squad');
  return p.join(', ') || 'nothing';
}
export function stepText(s: Step): string {
  const who = 'who' in s && s.who && s.who !== 'selected' ? ` (${Array.isArray(s.who) ? s.who.length + ' heroes' : s.who})` : '';
  switch (s.do) {
    case 'spawn': return `Make ${s.count} ${s.count === 1 ? 'hero' : 'heroes'}${s.natural ? ' with ordinary names' : ''}${s.squad ? `, squad ${s.squad}` : ''}${s.set ? `: ${kitText(s.set)}` : ''}`;
    case 'live': return s.mode ? `Live on the server${who}: ${liveText(s.mode)}` : `Stop living on the server${who}`;
    case 'setup': return `Set up${who}: ${kitText(s.set)}`;
    case 'order': return `${s.fn}${who}${s.each ? ` for each of ${s.each}` : ''} ${argText(s.args)}`;
    case 'me': return `I ${s.fn} each of ${s.each ?? 'selected'} ${argText(s.args)}`;
    case 'step': return `${s.times && s.times > 1 ? `Up to ${s.times} autopilot steps` : 'One autopilot step'}${who}: ${modeText(s.mode)}${s.skip ? `, ${spanText(s.skip)} skipped between them` : ''}`;
    case 'auto': return `Start autopilot${who}: ${modeText(s.mode)}, every ${s.every ?? 3} s`;
    case 'auto_stop': return 'Stop every autopilot';
    case 'warp': return `Skip ${spanText(s.secs)}${who}${s.me ? ' and for me' : ''}${s.guild ? ' and their guilds' : ''}`;
    case 'wait': return `Wait ${s.secs} s`;
    case 'select': return `Tick ${Array.isArray(s.who) ? s.who.length + ' heroes' : s.who}`;
    case 'remove': return `Remove${who || ' the ticked heroes'}`;
  }
}
const argText = (a?: Record<string, unknown>) => (a && Object.keys(a).length ? JSON.stringify(a) : '');

// ---- for scripts (window.tvlab) ------------------------------------------------------------------------------

const HELP = `Thornvale test lab (wherever it is switched on; tvlab.info().release is true on the players' server). Everything returns a promise.
  tvlab.bots()                        the test heroes (after tvlab.load())
  tvlab.spawn(5, { squad: 'a', set: { level: 20, class: 'spread', gear: 'auto', skills: 'auto', stats: 'auto' } })
  tvlab.select('squad:a')             tick heroes: 'all', 'squad:x', 'first:3', 'rest', 'odd', 'even', 'name:bot_00', [ids or names]
  tvlab.setup('selected', { gold: 5000, place: '$me', heal: true })       place: '$me', 'zone_id' or { zone, spot }
  tvlab.order('selected', 'send_chat', { p_body: 'Hi $me_name, I am $self_name' })   any player action, as each hero
  tvlab.order('first:1', 'party_invite_id', { p_char: '$each' }, { each: 'rest' })
  tvlab.mine('pvp_challenge', { p_target: '$each', p_stake: 0 }, 'first:1')          something YOU do to each hero
  tvlab.mine('pvp_accept', { p_id: '$each_duel' }, 'squad:duel')                     $each_duel $each_party $each_guild: what that hero has open
  tvlab.me('start_fight', { p_monster: 'gull_thornrat' })                            one thing YOU do, answer in log()[0].results[0].r
  tvlab.step('selected', { answer: true, fight: 'skills', hunt: true, duel: true, siege: true, chat: 0.1 })   one step on their own
  tvlab.startAuto('all', { answer: true, fight: 'attack' }, 3)   /  tvlab.stopAuto()   /  tvlab.autos()  tvlab.feed()
  tvlab.live('squad:a', { hunt: true, wander: true, answer: true, duels: false, chat: 'rare', langs: ['en', 'ua'] })   they live on the SERVER, no browser needed
  tvlab.live('squad:a', null)  stops it  /  tvlab.liveNow('squad:a')  a turn at once  /  tvlab.life()  pace and chat waiting times
  tvlab.liveConfig({ live_batch: 60, chat_gap_global: 300, chat_gap_place: 180, chat_gap_hero: 1500 })   seconds
  tvlab.phrases()  /  tvlab.addPhrases('en', 'any', 'both', ['a line'])  /  tvlab.deletePhrases([ids])     kind any|wild|city, scope both|place|global
  tvlab.spawn(5, { natural: true })   ordinary names instead of Bot_001
  tvlab.warp('selected', 3600, { me: true, guild: false })       an hour passes for them (and you)
  tvlab.peek(id)                      a hero's whole game state
  tvlab.run([{ do: 'spawn', count: 3 }, { do: 'order', fn: 'friend_add', args: { p_name: '$me_name' } }])
  tvlab.catalog()                     every player action with its arguments
  tvlab.remove('all')
  tvlab.log()                         what the last orders answered, hero by hero`;

const api = {
  help: () => HELP,
  info: () => ({ on: lab.on, release: lab.release, me: lab.me, bots: lab.bots.length, max: lab.maxBots }),
  load: loadBots,
  bots: () => JSON.parse(JSON.stringify(lab.bots)) as Bot[],
  selected: () => pick('selected').map((b) => b.name),
  log: (n = 5) => JSON.parse(JSON.stringify(lab.log.slice(0, n))) as LogEntry[],
  autos: () => lab.autos.map((a) => ({ id: a.id, label: a.label, who: a.who, every: a.every, ticks: a.ticks, acts: a.acts, last: a.last })),
  feed: (n = 20) => lab.feed.slice(0, n).map((f) => f.text),
  pick: (who: Who) => pick(who).map((b) => ({ id: b.id, name: b.name })),
  select, spawn, setup, order, mine, me, step, warp, remove, peek, catalog, startAuto, stopAuto, run, stopScenario, builtins,
  live, liveNow, liveConfig, life: () => JSON.parse(JSON.stringify(lab.life)) as Life | null,
  phrases: async () => JSON.parse(JSON.stringify(await loadPhrases())) as Phrase[], addPhrases, deletePhrases,
  scenarios: async () => { await loadSaved(); return JSON.parse(JSON.stringify(lab.saved)) as Scenario[]; },
  saveScenario, deleteScenario,
};
