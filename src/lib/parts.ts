// v0.41.6: only what changed travels (server: play_parts() in migration 0321).
//
// The hero's state is asked for after everything the player does. It weighs over 20 KB, and most of it is the same as
// last time. So the client says which pieces it holds (a short hash of each), and the server sends the others. Here the
// pieces are kept and put together again.
//
// An answer is an object of things ("hp", "character", "inventory"); a list is one thing without a name (""). A number, a
// yes or no and a short text come as they are, and the client says them back to tell what it holds. Everything else comes
// as ["hash", value]. A big thing that changes after that comes in pieces, ["hash", pieces, gone, count], each piece
// ["path", "hash", value]:
//   ".gold"        a field of an object
//   "#"            the order of a list, as the ids of its rows
//   "#4711"        a row of that list
//   "#4711 item"   a big field of that row
// `gone` are the numbers of the pieces that are no longer true, counted as the client named them.

/** The answers that travel this way: big ones that are asked for again and again, and those that carry the time beside a lot that stays. */
export const IN_PARTS: ReadonlySet<string> = new Set(['sync', 'get_my_state', 'get_city_state', 'get_town', 'nearby', 'ground_here', 'auto_sessions_mine',
  'battles_recent', 'junk_state', 'friends_state', 'trade_state', 'pvp_poll', 'party_state', 'my_guild', 'siege_state', 'settlement_state',
  'auction_browse', 'auction_browse_resources', 'mail_state', 'clime_map', 'trade_news']);
/** The same for a call that never travels in a batch: a turn of a fight. The server is told what we hold as p_held. */
export const ALONE_IN_PARTS: ReadonlySet<string> = new Set(['fight_action']);

type Plain = string | number | boolean | null;
type Piece = { h: string; v: unknown };
/** `h` is missing on a plain value: it speaks for itself. */
type Thing = { h?: string; v?: unknown; pieces?: Map<string, Piece> };
/** What the client holds of one answer. Never changed, only replaced: a batch can carry the same question twice. */
export type Held = ReadonlyMap<string, Thing>;
export type PartAnswer = {
  c?: Record<string, Plain | [string, unknown] | [string, [string, string, unknown][], number[], number]>;
  /** Things that are no longer there. */
  x?: string[];
  /** The server left out what we said we hold: everything there is comes with this answer. */
  z?: 1;
  /** Nothing changed. */
  u?: 1;
};

/** What the server needs to know: per thing its hash and the hashes of its pieces one after another, or its plain value. */
export function heldHashes(held: Held | null | undefined): Record<string, string | [Plain]> {
  const out: Record<string, string | [Plain]> = {};
  for (const [k, t] of held ?? []) {
    if (t.h === undefined) { out[k] = [t.v as Plain]; continue; }
    let s = t.h;
    if (t.pieces) for (const p of t.pieces.values()) s += p.h;
    out[k] = s;
  }
  return out;
}

/** The new state of things, or null when the pieces do not add up (then the whole answer has to be asked for again). */
export function mergeParts(held: Held | null | undefined, a: PartAnswer): Held | null {
  const next = new Map<string, Thing>(a.z ? [] : held ?? []);
  for (const k of a.x ?? []) next.delete(k);
  for (const [k, t] of Object.entries(a.c ?? {})) {
    if (!Array.isArray(t)) { next.set(k, { v: t }); continue; }
    if (t.length === 2) { next.set(k, { h: t[0], v: t[1] }); continue; }
    const [h, pieces, gone, count] = t;
    const had = next.get(k)?.pieces;
    const names = had ? [...had.keys()] : [];
    const now = new Map<string, Piece>(had ?? []);
    const fresh = new Set<string>();
    // A piece that is there again keeps its place, so that nothing jumps about on the screen.
    for (const [path, ph, v] of pieces) { now.set(path, { h: ph, v }); fresh.add(path); }
    for (const g of gone) { const path = names[g]; if (path !== undefined && !fresh.has(path)) now.delete(path); }
    if (now.size !== count) return null;
    next.set(k, { h, pieces: now });
  }
  return next;
}

function build(pieces: ReadonlyMap<string, Piece>): unknown {
  const order = pieces.get('#');
  if (!order) {
    const o: Record<string, unknown> = {};
    for (const [path, p] of pieces) o[path.slice(1)] = p.v;
    return o;
  }
  const rows = new Map<string, Record<string, unknown>>();
  const row = (id: string) => { let r = rows.get(id); if (!r) rows.set(id, (r = {})); return r; };
  for (const [path, p] of pieces) {
    if (path === '#') continue;
    const at = path.indexOf(' ');
    if (at < 0) Object.assign(row(path.slice(1)), p.v); else row(path.slice(1, at))[path.slice(at + 1)] = p.v;
  }
  return (order.v as string[]).map((id) => rows.get(id));
}

/** The answer as the server's function gave it. */
export function whole(held: Held): unknown {
  const list = held.get('');
  if (list && held.size === 1) return list.pieces ? build(list.pieces) : list.v;
  const o: Record<string, unknown> = {};
  for (const [k, t] of held) o[k] = t.pieces ? build(t.pieces) : t.v;
  return o;
}
