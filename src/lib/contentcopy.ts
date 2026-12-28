// v0.40.1: which of a table's copies on the device can be used (contentcache.ts keeps them; free of Svelte, so tests can import it).
//
// A player with a translated game keeps two copies: the table in their language, and the English one it was made from. Until now one
// corrected word in the dictionary made every player of that language download all tables again (1.2 MB); now the
// words are put into the English copy on the device. An English player keeps one copy, as before.

export type Kept = { stamp: string; json: string };
export interface Ask<T> {
  /** The table's change count, with what else decides its rows (see PERSONAL in contentcache.ts). */
  rev: string;
  lang: string;
  dict: number;
  kept: (which: 'own' | 'english') => Promise<Kept | null>;
  keep: (which: 'own' | 'english', copy: Kept) => void;
  /** The rows in English, as JSON; null when they did not come. */
  load: () => Promise<string | null>;
  /** v0.42.0: waits for the words (on the first visit they can come after the rows) and gives the dictionary's revision then. */
  words?: () => Promise<number>;
  /** Puts the chosen language into the rows, in place. */
  translate: (rows: T[]) => T[];
  /** Whether language and dictionary are still the ones above. */
  same: () => boolean;
}

/** The order of the parts is older than this file: copies made before v0.40.1 stay good. */
const stampOf = (a: { rev: string }, lang: string, dict: number) => { const [n, ...more] = a.rev.split('|'); return [n, lang, dict, ...more].join('|'); };

function rowsIn<T>(json: string | null): T[] | null {
  if (json === null) return null;
  try {
    const rows = JSON.parse(json) as T[];
    return Array.isArray(rows) ? rows : null;
  } catch {
    return null;   // a broken copy
  }
}
const read = <T>(copy: Kept | null, stamp: string) => rowsIn<T>(copy?.stamp === stamp ? copy.json : null);

export async function rowsFor<T>(a: Ask<T>): Promise<T[] | null> {
  const own = stampOf(a, a.lang, a.dict), english = stampOf(a, 'en', 0);
  const mine = await a.kept('own');
  const now = read<T>(mine, own);
  if (now) return now;
  if (a.lang === 'en') {
    const json = await a.load(), rows = rowsIn<T>(json);
    if (rows && a.same()) a.keep('own', { stamp: own, json: json! });
    return rows;
  }
  const twin = await a.kept('english');
  // (Somebody who has just changed the language still has the English copy in the first place.)
  let rows = read<T>(twin, english), json: string | null = null;
  if (!rows) rows = read<T>(mine, english), json = mine?.json ?? null;
  if (!rows) rows = rowsIn<T>(json = await a.load());
  if (!rows) return null;
  if (json) a.keep('english', { stamp: english, json });
  const stamp = a.words ? stampOf(a, a.lang, await a.words()) : own;
  // Kept only if the language did not change while the rows were on their way (the words would be the wrong ones).
  const good = a.same();
  rows = a.translate(rows);
  if (good) a.keep('own', { stamp, json: JSON.stringify(rows) });
  return rows;
}
