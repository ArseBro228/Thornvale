// v0.22.4: the world's unchanging data (lands, places, monsters, items, skills...) is kept on the player's device.
// At login the game asks the server one small question (content_revs: a change count per table) and downloads only
// the tables whose count differs from the copy it kept. Before, every login fetched all of it: about 5.5 MB.
//
// A kept copy is used only when all of these are the same as when it was saved: the table's change count, the
// language and the revision of its dictionary (answers arrive already translated, see supabase.ts), and, for the
// tables that hide the Wanderer's Path or a class nobody talks about, what this hero knows. Anything else: fetch again.
import { supabase, url as serverUrl } from './supabase';
import { keep, kept } from './localstore';
import { hashOf } from './bake';
import { i18n } from './i18n/index.svelte';

type Revs = Record<string, number | boolean>;
/** Tables whose rows depend on the hero (the hidden Wanderer's Path; v0.35.7: the classes that are on no list). */
const PERSONAL = new Set(['perks', 'skills', 'masteries', 'answers']);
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

type Kept = { stamp: string; json: string };

/**
 * The rows of `table` (or of a part of it: give each different selection its own `name`), from the device when its
 * copy is current, else from `load`, which must give null when the download failed (a failed or partial answer is
 * never kept).
 */
export function keptRows<T>(name: string, table: string, load: () => Promise<T[] | null>): Promise<T[] | null> {
  // Two askers at the same moment share one answer.
  const going = inflight.get(name) as Promise<T[] | null> | undefined;
  if (going) return going;
  const job = rowsOf(name, table, load).finally(() => inflight.delete(name));
  inflight.set(name, job);
  return job;
}
const inflight = new Map<string, Promise<unknown[] | null>>();
async function rowsOf<T>(name: string, table: string, load: () => Promise<T[] | null>): Promise<T[] | null> {
  const lang = i18n.lang, dict = i18n.rev;
  const [revs, old] = await Promise.all([contentRevs(), kept<Kept>('data', `${SITE}:${name}`)]);
  const rev = revs?.[table];
  if (typeof rev !== 'number') return load();
  const stamp = `${rev}|${lang}|${dict}|${PERSONAL.has(table) ? `${revs?._w}|${revs?._h ?? 0}` : ''}`;
  if (old && old.stamp === stamp) {
    try {
      const rows = JSON.parse(old.json) as T[];
      if (Array.isArray(rows)) return rows;
    } catch {
      // a broken copy: fetch again below
    }
  }
  const rows = await load();
  // Kept only if the language did not change while it was on its way (the words would be the wrong ones).
  if (rows && i18n.lang === lang && i18n.rev === dict) void keep('data', `${SITE}:${name}`, { stamp, json: JSON.stringify(rows) } satisfies Kept);
  return rows;
}

/**
 * v0.25.9: keptRows for one query that reads a whole small table: `keptQuery('races', 'races', () =>
 * supabase.from('races').select('...').order('sort'))`. A failed query is never kept.
 */
export function keptQuery<T>(name: string, table: string, query: () => PromiseLike<{ data: unknown; error: unknown }>): Promise<T[] | null> {
  return keptRows<T>(name, table, async () => {
    try {
      const { data, error } = await query();
      return error || !Array.isArray(data) ? null : (data as T[]);
    } catch {
      return null;
    }
  });
}
