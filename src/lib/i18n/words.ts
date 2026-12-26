// v0.41.6: the newest words of a language, without fetching the whole dictionary (free of Svelte and Supabase, so tests can import it).
//
// The Ukrainian dictionary has 54,000 texts and weighs 3.4 MB on the way. After every release each player fetched all of it again
// for a few dozen new sentences. Now:
//   - a device that has a copy says how old it is, and the server sends what came or went since (tr_news, migration 0321);
//   - a device without one takes the copy that lies with the website's own files (shelf.ts) and then asks for the news;
//   - without that copy the server sends the dictionary in pages, never in one piece.

export type Dict = Record<string, string>;
/** A dictionary as it is kept on the device. `at` is missing in copies made before v0.41.6: they cannot be topped up. */
export interface Words { rev: number; at?: string; ui: Dict; content: Dict; code: Record<string, [string, string | null]> }
export interface News { rev: number; at?: string; same?: boolean; ui?: Dict; content?: Dict; code?: Words['code']; gone?: ['ui' | 'content' | 'code', string][]; next?: [string, string] }
/** Asks the server for one page. Null: no answer. */
export type AskNews = (rev: number | null, since: string | null, after: [string, string] | null) => Promise<News | null>;

export const noWords = (): Words => ({ rev: 0, ui: {}, content: {}, code: {} });

/** One page of news written into a copy (the copy given is not changed). */
export function addNews(have: Words, page: News): Words {
  const out: Words = { ...have, ui: { ...have.ui }, content: { ...have.content }, code: { ...have.code } };
  // What went first: a text that was taken out and put back is among the new ones.
  for (const [s, k] of page.gone ?? []) delete out[s]?.[k];
  Object.assign(out.ui, page.ui);
  Object.assign(out.content, page.content);
  Object.assign(out.code, page.code);
  return out;
}

/**
 * The newest dictionary: 'same' when the kept one is it, null when neither the server nor the website had anything better to give.
 * `early` hears of the website's copy at once, before the server has been asked for the rest.
 */
export async function newestWords(kept: Words | null, ask: AskNews, fromShelf: () => Promise<Words | null>, early?: (w: Words) => void): Promise<Words | 'same' | null> {
  const mine = kept?.at ? kept : null;
  let base = mine;
  if (!base) {
    base = await fromShelf();
    if (!base?.at) base = null;
    if (base) early?.(base);
  }
  const better = base === mine ? null : base;
  let out = base, first: News | null = null;
  let after: [string, string] | null = null;
  do {
    const page = await ask(base?.rev ?? null, base?.at ?? null, after);
    if (!page) return better;                       // a part is never kept as the whole
    if (page.same) return better ?? 'same';
    out = addNews(out ?? noWords(), page);
    first ??= page;
    after = page.next ?? null;
  } while (after);
  return { ...out!, rev: first!.rev, at: first!.at };
}
