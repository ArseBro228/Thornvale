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
  /** The rows from the server, in English; null when they did not come. */
  load: () => Promise<T[] | null>;
  /** Puts the chosen language into the rows, in place. */
  translate: (rows: T[]) => T[];
  /** Whether language and dictionary are still the ones above. */
  same: () => boolean;
}

/** The order of the parts is older than this file: copies made before v0.40.1 stay good. */
const stampOf = (a: { rev: string }, lang: string, dict: number) => { const [n, ...more] = a.rev.split('|'); return [n, lang, dict, ...more].join('|'); };

function read<T>(copy: Kept | null, stamp: string): T[] | null {
  if (copy?.stamp !== stamp) return null;
  try {
    const rows = JSON.parse(copy.json) as T[];
    return Array.isArray(rows) ? rows : null;
  } catch {
    return null;   // a broken copy
  }
}

export async function rowsFor<T>(a: Ask<T>): Promise<T[] | null> {
  const own = stampOf(a, a.lang, a.dict), english = stampOf(a, 'en', 0);
  const mine = await a.kept('own');
  const now = read<T>(mine, own);
  if (now) return now;
  if (a.lang === 'en') {
    const rows = await a.load();
    if (rows && a.same()) a.keep('own', { stamp: own, json: JSON.stringify(rows) });
    return rows;
  }
  const twin = await a.kept('english');
  // (Somebody who has just changed the language still has the English copy in the first place.)
  let rows = read<T>(twin, english), found = !!rows;
  if (!rows) rows = read<T>(mine, english);
  if (!rows) rows = await a.load();
  if (!rows) return null;
  // Kept only if the language did not change while the rows were on their way (the words would be the wrong ones).
  const good = a.same();
  if (!found) a.keep('english', { stamp: english, json: JSON.stringify(rows) });
  rows = a.translate(rows);
  if (good) a.keep('own', { stamp: own, json: JSON.stringify(rows) });
  return rows;
}
