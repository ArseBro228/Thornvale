// Only what really changed is seen as changed.
//
// Every answer of the server is a new object, also where nothing in it is new. Taken over as a whole it makes every component
// that reads the hero work again: 300 gear tiles for one gold more. So an answer is first compared with the last one (share: the
// old object stays wherever nothing changed), and then only the differences are written into the live state (show).
// Two things are the same thing when they have the same id: rows of a list are found by it, and another fight in the place of
// the last one is a new object. Plain functions without Svelte, so they are easy to test.

type Obj = Record<string, unknown>;
const isObj = (x: unknown): x is Obj => typeof x === 'object' && x !== null;
const rowId = (x: unknown): unknown => (isObj(x) && !Array.isArray(x) ? x.id : undefined);

/** `now`, with the old object wherever nothing in it changed. Neither of the two is written to. */
export function share<T>(was: unknown, now: T): T {
  if (was === now || !isObj(was) || !isObj(now)) return now;
  if (Array.isArray(now)) {
    if (!Array.isArray(was)) return now;
    let byId: Map<unknown, unknown> | null = null;
    let same = was.length === now.length;
    const out = now.map((row, i) => {
      const id = rowId(row);
      let old: unknown = was[i];
      if (id !== undefined && rowId(old) !== id) {
        byId ??= new Map(was.map((r) => [rowId(r), r]));
        old = byId.get(id);
      }
      const v = share(old, row);
      if (v !== was[i]) same = false;
      return v;
    });
    return (same ? was : out) as T;
  }
  if (Array.isArray(was)) return now;
  const out: Obj = {};
  const keys = Object.keys(now);
  let same = keys.length === Object.keys(was).length;
  for (const k of keys) {
    out[k] = share(was[k], now[k]);
    if (out[k] !== was[k] || !(k in was)) same = false;
  }
  return (same ? was : out) as T;
}

/** What has to stand where `live` (which shows `was`) stands, so that it shows `now`: the same object, brought up to date, or another one. */
function put(live: unknown, was: unknown, now: unknown): unknown {
  if (!isObj(live) || !isObj(was) || !isObj(now) || Array.isArray(was) !== Array.isArray(now) || rowId(was) !== rowId(now)) return now;
  show(live, was, now);
  return live;
}

/** Writes the differences between `was` and `now` (both plain, `now` from share) into `live`, a $state object that shows `was`. */
export function show(live: object, was: object, now: object): void {
  if (was === now) return;
  if (Array.isArray(now) && Array.isArray(was)) return showRows(live as unknown[], was, now);
  const l = live as Obj, w = was as Obj, n = now as Obj;
  for (const k of Object.keys(n)) {
    if (n[k] === w[k] && k in w) continue;
    const v = put(l[k], w[k], n[k]);
    if (l[k] !== v) l[k] = v;
  }
  for (const k of Object.keys(w)) if (!(k in n)) delete l[k];
}

function showRows(live: unknown[], was: unknown[], now: unknown[]): void {
  const stays = (i: number) => i < was.length && was[i] === now[i];
  // A live row stands in one place only: two places with one row would change together from then on.
  const used = new Set<number>(), at = new Map<unknown, number>();
  was.forEach((r, i) => { const id = rowId(r); if (id !== undefined) at.set(id, i); if (i < now.length && stays(i)) used.add(i); });
  const next = new Map<number, unknown>();
  now.forEach((r, i) => {
    if (stays(i)) return;
    const id = rowId(r);
    const j = i < was.length && rowId(was[i]) === id && !used.has(i) ? i : id === undefined ? -1 : at.get(id) ?? -1;
    if (j < 0 || used.has(j)) { next.set(i, r); return; }
    used.add(j);
    next.set(i, put(live[j], was[j], r));
  });
  for (const [i, r] of next) if (live[i] !== r) live[i] = r;
  if (live.length !== now.length) live.length = now.length;
}
