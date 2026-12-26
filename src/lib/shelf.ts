// v0.41.6: the world's data and the dictionaries, as files beside the game's own.
//
// The game server's plan allows 5 GB of traffic a month, and a device that opens the game for the first time (or after a release
// that changed the world) needs up to 4.5 MB of lands, monsters, items, skills and words. The website's hosting has no such limit. So the build of
// the site reads all of that once from the server and lays it on a shelf (scripts/lib/shelf.mjs): /shelf.json says what is there and
// which revision it has, /shelf/<name>.<fingerprint>.json is the data.
//
// A copy is used only when its revision is the one the server names (content_revs, contentcache.ts). Whatever is missing, older
// or does not come: the server is asked, as before.

/** /shelf.json. `site` is the server the copies were made from; a table's revision is the one contentcache.ts compares. */
export interface Shelf { site: string; tables: Record<string, [file: string, rev: string]>; words: Record<string, [file: string, rev: number]> }

/** Longer than this and the server is asked instead. */
const WAIT_MS = 20_000;

/** A file of the website as JSON. A missing one comes back as the start page (or not at all): null. */
export async function readFile<T>(path: string, init?: RequestInit): Promise<T | null> {
  try {
    const r = await fetch(path, { ...init, signal: AbortSignal.timeout(WAIT_MS) });
    return r.ok && (r.headers.get('content-type') ?? '').includes('json') ? ((await r.json()) as T) : null;
  } catch {
    return null;
  }
}

/** The server of an address, as the shelf names it. */
export const siteOf = (server: string) => { try { return new URL(server).host; } catch { return ''; } };

let asked: Promise<Shelf | null> | null = null;
/** What is on the shelf (asked once per visit). Null: nothing, or it is another server's. */
export function shelf(server: string): Promise<Shelf | null> {
  return (asked ??= readFile<Shelf>('/shelf.json', { cache: 'no-cache' }).then((s) => (s && s.site === siteOf(server) && s.tables && s.words ? s : null)));
}

/** The rows of a table in English, if the shelf has this very revision. */
export async function shelfRows<T>(server: string, name: string, rev: string): Promise<T[] | null> {
  const at = (await shelf(server))?.tables[name];
  if (!at || at[1] !== rev) return null;
  const rows = await readFile<T[]>(`/shelf/${at[0]}`);
  return Array.isArray(rows) ? rows : null;
}

/** The dictionary of a language as it was when the site was built. */
export async function shelfWords<T>(server: string, lang: string): Promise<T | null> {
  const at = (await shelf(server))?.words[lang];
  return at ? readFile<T>(`/shelf/${at[0]}`) : null;
}
