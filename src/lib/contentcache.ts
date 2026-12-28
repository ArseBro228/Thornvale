// v0.22.4: the world's unchanging data (lands, places, monsters, items, skills...) is kept on the player's device.
// At login the game asks the server one small question (content_revs: a change count per table) and downloads only
// the tables whose count differs from the copy it kept. Before, every login fetched all of it: about 5.5 MB.
//
// A kept copy is used only when all of these are the same as when it was saved: the table's change count, the
// language and the revision of its dictionary (answers arrive already translated, see supabase.ts), and, for the
// tables that hide the Wanderer's Path or a class nobody talks about, what this hero knows. Anything else: fetch again.
import { ENGLISH, supabase, url as serverUrl } from './supabase';
import { keep, kept } from './localstore';
import { hashOf } from './bake';
import { i18n, translateData } from './i18n/index.svelte';
import { wordsFor } from './i18n/words';
import { rowsFor, type Kept } from './contentcopy';
import { shelfRows } from './shelf';
import { revOf, WORLD, type Revs } from './worldtables';

/** Copies are kept apart per server, so a test server and the live one never mix. */
const SITE = hashOf(serverUrl || 'local');

let asked: Promise<Revs | null> | null = null;
/** The server's change counts, asked once per login (null on a server without them: then nothing is kept). */
export function contentRevs(again = false): Promise<Revs | null> {
  if (again || !asked)
    asked = Promise.resolve(supabase.rpc('content_revs')).then(
      ({ data, error }) => (error || !data || typeof data !== 'object' ? null : (data as Revs)),
      () => null,
    );
  return asked;
}

/** Marks a query whose answer is wanted in English, whatever the player's language (hookedFetch in supabase.ts takes the mark off again). */
export type English = <Q extends { setHeader: (name: string, value: string) => unknown }>(query: Q) => Q;
const english: English = (q) => (q.setHeader(ENGLISH, '1'), q);
const asItIs: English = (q) => q;

/**
 * The rows of `table` (or of a part of it: give each different selection its own `name`), from the device when its
 * copy is current, else from `load`, which must give null when the download failed (a failed or partial answer is
 * never kept). v0.40.1: `load` puts `en` around each query, so the English rows can be kept too (contentcopy.ts).
 */
export function keptRows<T>(name: string, table: string, load: (en: English) => Promise<T[] | null>): Promise<T[] | null> {
  // Two askers at the same moment share one answer.
  const going = inflight.get(name) as Promise<T[] | null> | undefined;
  if (going) return going;
  const job = Promise.resolve(early.get(name)).then(() => rowsOf(name, table, load)).finally(() => inflight.delete(name));
  inflight.set(name, job);
  return job;
}
const inflight = new Map<string, Promise<unknown[] | null>>();

/**
 * v0.42.0: while somebody reads the start page, the world comes onto the device, and the game finds it there. Only what lies with the website's
 * files: the game server is asked for nothing but the revisions, because most of these visitors may never play.
 */
export async function fetchWorldAhead() {
  if ((navigator as { connection?: { saveData?: boolean } }).connection?.saveData) return;
  await wordsFor('names');   // first the words: these rows need them
  for (const [name, w] of Object.entries(WORLD)) early.set(name, rowsOf(name, w.table, async () => null).catch(() => null).finally(() => early.delete(name)));
}
const early = new Map<string, Promise<unknown>>();
// v0.42.0: when the words come, twenty tables wait for them: one after the other, and the page may breathe in between.
let line = Promise.resolve();
const turn = () => (line = line.then(() => new Promise<void>((go) => {
  const { port1, port2 } = new MessageChannel();
  port1.onmessage = () => { port1.close(); go(); };
  port2.postMessage(0);
})));
async function rowsOf<T>(name: string, table: string, load: (en: English) => Promise<T[] | null>): Promise<T[] | null> {
  const rev = revOf(await contentRevs(), table);
  if (rev === null) return load(asItIs);
  const lang = i18n.lang, key = `${SITE}:${name}`;
  let dict = i18n.rev;
  const at = (which: 'own' | 'english') => (which === 'own' ? key : `${key}:en`);
  return rowsFor<T>({
    rev, lang, dict,
    kept: (which) => kept<Kept>('data', at(which)),
    keep: (which, copy) => void keep('data', at(which), copy),
    // v0.41.6: the website has a copy of most of the world (shelf.ts); the server is asked only for what is newer than that.
    load: async () => {
      const there = await shelfRows(serverUrl ?? '', name, rev), rows = there ? null : await load(english);
      return there ?? (rows && JSON.stringify(rows));
    },
    words: async () => { await wordsFor('names'); await turn(); return (dict = i18n.rev); },
    translate: translateData,
    // (Revision 0 of another language: its names did not come. Such rows are for this visit only.)
    same: () => i18n.lang === lang && i18n.rev === dict && (lang === 'en' || dict > 0),
  });
}

/**
 * v0.25.9: keptRows for one query that reads a whole small table: `keptQuery('races', 'races', () =>
 * supabase.from('races').select('...').order('sort'))`. A failed query is never kept.
 */
export function keptQuery<T>(name: string, table: string, query: () => PromiseLike<{ data: unknown; error: unknown }> & { setHeader: (name: string, value: string) => unknown }): Promise<T[] | null> {
  return keptRows<T>(name, table, async (en) => {
    try {
      const { data, error } = await en(query());
      return error || !Array.isArray(data) ? null : (data as T[]);
    } catch {
      return null;
    }
  });
}
