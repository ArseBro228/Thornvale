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

// ---- v0.42.0: a dictionary in pieces ----
// On the website's shelf a dictionary lies whole (pages of an older release take it so) and cut by what is needed when. What belongs
// where: scripts/lib/wordcut.mjs.
/** `start` what the start page says (a few dozen texts, in the shelf's index itself); the others are files, in this order. */
export const PIECES = ['ui', 'names', 'books'] as const;
export type Piece = 'start' | (typeof PIECES)[number];

export function cutWords(w: Words, of: (key: string) => Piece): Record<Piece, Words> {
  const none = (): Words => ({ rev: w.rev, at: w.at, ui: {}, content: {}, code: {} });
  const out = { start: none(), ui: none(), names: { ...none(), content: w.content, code: w.code }, books: none() };
  for (const k in w.ui) out[of(k)].ui[k] = w.ui[k];
  return out;
}

/**
 * The pieces, each asked for when the one before it is here, so that the line belongs to what is needed first. `use` gets each one as it
 * comes. Gives the whole dictionary, or null when a piece did not come: a part never passes for the whole.
 */
export async function allPieces(start: Dict, read: (n: number) => Promise<Words | null>, use: (piece: Piece, w: Words) => void): Promise<Words | null> {
  const out: Words = { ...noWords(), ui: { ...start } };
  use('start', out);
  for (const [n, piece] of PIECES.entries()) {
    const w = await read(n);
    if (!w?.at || (n && w.rev !== out.rev)) return null;
    out.rev = w.rev;
    out.at = w.at;
    for (const s of ['ui', 'content', 'code'] as const) Object.assign(out[s], w[s]);
    use(piece, w);
  }
  return out;
}

/** What somebody waits for: the words of the start page, those of the interface, or what the server's answers need (names, sentences). */
export type Part = 'start' | 'ui' | 'names';
let missing = new Set<Part>(), waiting: [Part, () => void][] = [], lull: ReturnType<typeof setTimeout> | undefined;
const letGo = () => { waiting = waiting.filter(([p, go]) => missing.has(p) || go()); };
/** These words are on their way: from now on wordsFor() waits for them. */
export function expectWords(...parts: Part[]) { missing = new Set(parts); }
export function wordsCame(...parts: Part[]) { for (const p of parts) missing.delete(p); if (!missing.size) clearTimeout(lull); letGo(); }
/** Something came. After `ms` in which nothing more does, everybody goes on with the words that are here, and `silence` hears of it. */
export function wordsMove(silence: () => void, ms = 10_000) {
  clearTimeout(lull);
  if (missing.size) lull = setTimeout(() => { silence(); wordsCame(...missing); }, ms);
}
export const wordsMissing = (part: Part) => missing.has(part);
/** Waits until these words are here, or nothing more comes. */
export const wordsFor = (part: Part) => new Promise<void>((go) => { waiting.push([part, go]); letGo(); });

/** The language of the game a browser asks for, among those that are there; null when English comes first or none of them is. */
export function langOf(wishes: readonly string[], have: (lang: string) => boolean): string | null {
  for (const w of wishes) {
    const code = w.toLowerCase().split('-')[0], lang = code === 'uk' ? 'ua' : code;
    if (lang === 'en') return null;
    if (OFFERED.has(lang) && have(lang)) return lang;
  }
  return null;
}
/** Only a language whose translation is complete is offered by itself. */
const OFFERED = new Set(['ua']);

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
