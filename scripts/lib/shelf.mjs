// v0.41.6: lays a copy of the world's data and of the published dictionaries beside the files of the site (what the game does with
// it: src/lib/shelf.ts). The build of the players' and of the testers' site calls this (vite.config.ts); it reads what any visitor
// may read, one request at a time, so that nobody who is playing notices. Whatever cannot be read is left out, and the
// game asks its server for it, as it always did: a build never fails because of the shelf.
//
// What the site already has in the revision the server names now is taken over from the site: so a build costs the server's traffic
// only what is new (all of it is 3.6 MB, and the plan allows 5 GB a month).
import { createHash } from 'node:crypto';
import { allRows, revOf, WORLD } from '../../src/lib/worldtables.ts';
import { cutWords, newestWords, PIECES } from '../../src/lib/i18n/words.ts';
import { readFile, siteOf } from '../../src/lib/shelf.ts';

const print = (text) => createHash('sha256').update(text).digest('hex').slice(0, 10);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
/** A dictionary is topped up for this long, then read anew: should a copy ever lose a word, it does not stay lost. */
const WEEK = 7 * 86_400_000;

/**
 * @param {{ db: any, server: string, from?: string, log?: (s: string) => void, until?: number, pause?: number, pieceOf?: (key: string) => any }} o `db` is a
 *   Supabase client, `from` the address of the site as it is now, `until` the time (ms) after which nothing more is begun, `pause` the rest
 *   between tries, `pieceOf` where a text of the interface belongs (wordcut.mjs): with it the dictionaries lie there in pieces as well
 * @returns {Promise<{ files: { fileName: string, source: string }[], index: import('../../src/lib/shelf.ts').Shelf, taken: number } | null>}
 *   `taken` counts what came from the site itself
 */
export async function fillShelf({ db, server, from, log = () => {}, until = Date.now() + 120_000, pause = 1000, pieceOf }) {
  /** Three tries, then without it. */
  const tried = async (job, till = until) => {
    for (let i = 0; i < 3 && Date.now() < till; i++) {
      if (i) await sleep(pause * i);
      const got = await Promise.resolve().then(job).catch(() => null);
      if (got !== null && got !== undefined) return got;
    }
    return null;
  };
  const rpc = (fn, args, till) => tried(async () => { const { data, error } = await db.rpc(fn, args); return error ? null : data; }, till);
  const revs = await rpc('content_revs');
  if (!revs) { log('the server does not answer: nothing laid out'); return null; }
  const now = from ? await readFile(`${from}/shelf.json`) : null, old = now?.site === siteOf(server) ? now : null;
  /** A file that lies there already. */
  const there = (at) => (at ? readFile(`${from}/shelf/${at[0]}`) : null);
  let taken = 0;
  const index = { site: siteOf(server), tables: {}, words: {}, pieces: {} };
  const files = [];
  const lay = (name, value) => {
    const source = JSON.stringify(value), file = `${name}.${print(source)}.json`;
    files.push({ fileName: `shelf/${file}`, source });
    return file;
  };
  for (const [name, w] of Object.entries(WORLD)) {
    const rev = revOf(revs, w.table);
    const at = old?.tables?.[name], mine = rev !== null && at?.[1] === rev ? await there(at) : null;
    if (mine) taken++;
    const rows = mine ?? (rev === null ? null : await tried(() => allRows(db, w)));
    if (rows) index.tables[name] = [lay(name, rows), rev]; else log(`${name} left out`);
  }
  // Somebody changed the world meanwhile: a copy of that table could be older than its number says.
  // (Asked also when the time is up: without this answer all of it would have been read for nothing.)
  const later = await rpc('content_revs', {}, until + 30_000);
  if (!later) { log('the server no longer answers: nothing laid out'); return null; }
  for (const [name, at] of Object.entries(index.tables)) if (revOf(later, WORLD[name].table) !== at[1]) { delete index.tables[name]; log(`${name} left out: it changed while it was read`); }
  for (const l of (await rpc('tr_languages')) ?? []) {
    if (!l.published) continue;
    const had = await there(old?.words?.[l.code]), kept = had?.at && Date.parse(had.at) > Date.now() - WEEK ? had : null;
    const got = await tried(() => newestWords(kept, async (p_rev, p_since, p_after) => {
      const { data, error } = await db.rpc('tr_news', { p_lang: l.code, p_rev, p_since, p_after });
      return error ? null : data;
    }, async () => null));
    if (kept && got) taken++;
    const words = got === 'same' ? kept : got;
    if (!words?.at) { log(`the words of ${l.code} left out`); continue; }
    index.words[l.code] = [lay(`words-${l.code}`, words), words.rev];
    if (!pieceOf) continue;
    const cut = cutWords(words, pieceOf);
    index.pieces[l.code] = { start: cut.start.ui, files: PIECES.map((p) => [lay(`words-${l.code}-${p}`, cut[p]), Buffer.byteLength(files.at(-1).source)]) };
  }
  const used = new Set([...Object.values(index.tables), ...Object.values(index.words), ...Object.values(index.pieces).flatMap((p) => p.files)].map((x) => `shelf/${x[0]}`));
  return { files: files.filter((f) => used.has(f.fileName)), index, taken };
}
