// v0.41.6: the world's data and the dictionaries, as files beside the game's own.
//
// The game server's plan allows 5 GB of traffic a month, and a device that opens the game for the first time (or after a release
// that changed the world) needs up to 4.5 MB of lands, monsters, items, skills and words. The website's hosting has no such limit. So the build of
// the site reads all of that once from the server and lays it on a shelf (scripts/lib/shelf.mjs): /shelf.json says what is there and
// which revision it has, /shelf/<name>.<fingerprint>.json is the data.
//
// A copy is used only when its revision is the one the server names (content_revs, contentcache.ts). Whatever is missing, older
// or does not come: the server is asked, as before.

/**
 * /shelf.json. `site` is the server the copies were made from; a table's revision is the one contentcache.ts compares. v0.42.0: `pieces` are the
 * same dictionaries cut by what is needed first (PIECES in i18n/words.ts): the texts of the start page themselves, and the other pieces as
 * files with the bytes they hold. `words`, each dictionary in one file, stays for pages of an older release.
 */
export interface Shelf {
  site: string; tables: Record<string, [file: string, rev: string]>; words: Record<string, [file: string, rev: number]>;
  pieces?: Record<string, { start: Record<string, string>; files: [file: string, bytes: number][] }>;
}

/** Nothing heard for so long, and the server is asked instead. v0.42.0: of silence. It was the time for the whole file, and a slow line never got the big ones. */
const WAIT_MS = 15_000;

/**
 * A file of the website, which is JSON. A missing one comes back as the start page (or not at all): null. `heard` is told how many bytes
 * came, `going` is a request for it that is already on its way.
 */
async function readText(path: string, init?: RequestInit, heard?: (bytes: number) => void, going?: Promise<Response | null>): Promise<string | null> {
  const ctl = new AbortController(), off = new Promise<never>((_, no) => ctl.signal.addEventListener('abort', () => no(new Error('silence'))));
  let t: ReturnType<typeof setTimeout> | undefined;
  const wind = () => { clearTimeout(t); t = setTimeout(() => ctl.abort(), WAIT_MS); };
  try {
    wind();
    const r = await Promise.race([going ?? fetch(path, { ...init, signal: ctl.signal }), off]);
    if (!r?.ok || !(r.headers.get('content-type') ?? '').includes('json') || !r.body) return null;
    const parts: Uint8Array<ArrayBuffer>[] = [], from = r.body.getReader();
    for (;;) {
      wind();
      const { done, value } = await Promise.race([from.read(), off]);
      if (done) break;
      parts.push(value);
      heard?.(value.byteLength);
    }
    return await new Blob(parts).text();
  } catch {
    return null;
  } finally {
    clearTimeout(t);
  }
}
export async function readFile<T>(...file: Parameters<typeof readText>): Promise<T | null> {
  const json = await readText(...file);
  try { return json === null ? null : (JSON.parse(json) as T); } catch { return null; }
}

/** The server of an address, as the shelf names it. */
export const siteOf = (server: string) => { try { return new URL(server).host; } catch { return ''; } };

let asked: Promise<Shelf | null> | null = null;
/** What is on the shelf (asked once per visit). Null: nothing, or it is another server's. (index.html asks for it at once where nobody is logged in.) */
export function shelf(server: string): Promise<Shelf | null> {
  return (asked ??= readFile<Shelf>('/shelf.json', { cache: 'no-cache' }, undefined, (globalThis as { tvShelf?: Promise<Response | null> }).tvShelf).then((s) => (s && s.site === siteOf(server) && s.tables && s.words ? s : null)));
}

/** The rows of a table in English, if the shelf has this very revision. (As JSON: the device keeps them as they came.) */
export async function shelfRows(server: string, name: string, rev: string): Promise<string | null> {
  const at = (await shelf(server))?.tables[name], json = at?.[1] === rev ? await readText(`/shelf/${at[0]}`) : null;
  return json?.startsWith('[') ? json : null;
}

/** The dictionary of a language as it was when the site was built. */
export async function shelfWords<T>(server: string, lang: string): Promise<T | null> {
  const at = (await shelf(server))?.words[lang];
  return at ? readFile<T>(`/shelf/${at[0]}`) : null;
}

/** The same in pieces: the texts of the start page, how many bytes each other piece has, and how to read one. Null: not cut (an older shelf). */
export async function shelfPieces<T>(server: string, lang: string): Promise<{ start: Record<string, string>; bytes: number[]; read: (n: number, heard: (bytes: number) => void) => Promise<T | null> } | null> {
  const cut = (await shelf(server))?.pieces?.[lang];
  if (!cut?.start || !Array.isArray(cut.files)) return null;
  return { start: cut.start, bytes: cut.files.map((x) => x[1]), read: async (n, heard) => {
    const file = cut.files[n]?.[0];   // (nobody waits for the last one: the line belongs to everything else first)
    return file ? readFile<T>(`/shelf/${file}`, n === cut.files.length - 1 ? { priority: 'low' } : undefined, heard) : null;
  } };
}
