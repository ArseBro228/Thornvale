// Interface language. English is the source text; other languages are dictionaries keyed by the English text
// (see scripts/i18n-preprocess.js, which wraps component text in __t()).
//
// v0.19.2: languages and their translations live in the database and admins edit them in the admin panel's
// Localization tab. A dictionary has three parts:
//   ui       interface text by English text (__t, trObj, plural)
//   content  names and descriptions from the game's data (items, skills, monsters, places...) by English text;
//            applied to every server answer as it arrives (see translateData), and by trData
//   code     fight log lines / errors by code, with the English template they were made from; turned into ui
//            entries keyed by the template (textcodes.ts translates a template like any other text)
// The chosen language's dictionary is kept on the device (IndexedDB); at every start the game asks what is new (words.ts).
import { store } from '../store';
import { supabase, setResponseHook, url as serverUrl } from '../supabase';
import { forget, keepAnywhere, keptAnywhere } from '../localstore';
import { shelf, shelfPieces, shelfWords } from '../shelf';
import catalog from '../textcodes.json';
import { SHAPES, WORDS } from '../shapesdata';
import { FORMS, HERBS, STEMS } from '../brewsdata';
import { wayBack } from './english';
import { allPieces, expectWords, langOf, newestWords, wordsCame, wordsFor, wordsMissing, wordsMove, type Dict, type News, type Piece, type Words } from './words';

export type Lang = string;
export interface LangInfo { code: string; name: string; native: string; published: boolean; rev: number }

const ENGLISH: LangInfo = { code: 'en', name: 'English', native: 'English', published: true, rev: 0 };
const LS_LANG = 'tv-lang';
const LS_LANGS = 'tv-langs';
const dictKey = (l: string) => `tv-dict-${l}`;

/** Languages a player can pick (English first). Admins also get hidden ones, to preview them. */
export const LANGS = $state<LangInfo[]>([ENGLISH, ...store.json<LangInfo[]>(LS_LANGS, []).filter((l) => l.code !== 'en')]);

/** `turn` counts the times the words changed under what stands on the screen, which is drawn anew then (Gate.svelte, App.svelte). */
export const i18n = $state<{ lang: Lang; rev: number; turn: number }>({ lang: store.get(LS_LANG) || 'en', rev: 0, turn: 0 });
if (typeof document !== 'undefined') document.documentElement.lang = localeOf(i18n.lang);

let UI: Dict | null = null;
let CONTENT: Dict | null = null;
/** v0.40.1: the server's own sentences (serverphrases.json, see below), fetched only by those who need them: other languages, admins. */
let PHRASES: string[][] = [];
export const loadPhrases = () => import('../serverphrases.json').then((m) => { PHRASES = (m.default as { phrases: string[][] }).phrases; }).catch(() => {});

const placeholders = (s: string) => (s.match(/\{\d+\}/g) ?? []).sort().join();

/** v0.38.0: a shape of gear is named by two texts: "Copper {0}" and "Sabre" are translated, "Copper Sabre" comes from them. */
function shapeNames(c: Dict): Dict {
  const out: Dict = {};
  for (const s of SHAPES) for (const w of WORDS[s.mat]) if (c[s.name] && c[`${w} {0}`]) out[`${w} ${s.name}`] = c[`${w} {0}`].replace('{0}', c[s.name]);
  // v0.38.7: brews too: "Healing {0}" and "Cordial"
  for (const w of Object.values(STEMS)) for (const f of FORMS) if (c[f.name] && c[`${w} {0}`]) out[`${w} ${f.name}`] = c[`${w} {0}`].replace('{0}', c[f.name]);
  return out;
}

/** Makes a dictionary active, or (v0.42.0) adds a piece of it. Code translations become ui entries for today's English templates. */
function apply(d: Words, piece?: Piece) {
  const have = piece ? UI ?? {} : {}, ui: Dict = { ...d.ui };
  const codes = (catalog as { codes: Record<string, { text: string }> }).codes;
  for (const [k, [text, src]] of Object.entries(d.code ?? {})) {
    const tpl = codes[k]?.text;
    if (!tpl || ui[tpl] || have[tpl]) continue;
    // A translation of an older template is still used while it has the same {0} slots.
    if (src === tpl || placeholders(text) === placeholders(tpl)) ui[tpl] = text;
  }
  // v0.36.0: ' (critical!)' was stored as '(крит!)': the space at the edge belongs to the text ("72(крит!)").
  for (const k in ui) {
    if (/^\s/.test(k) && !/^\s/.test(ui[k])) ui[k] = /^\s+/.exec(k)![0] + ui[k];
    if (/\s$/.test(k) && !/\s$/.test(ui[k])) ui[k] += /\s+$/.exec(k)![0];
  }
  UI = piece ? { ...have, ...ui } : ui;
  if (!piece || piece === 'names') {
    CONTENT = { ...shapeNames(d.content ?? {}), ...d.content };
    buildMatcher(UI);
    i18n.rev = d.rev;
  }
  setResponseHook(intoLanguage);
}

/** Every answer of the server passes here (supabase.ts). v0.42.0: one that holds words waits for the names while they are on their way. */
const intoLanguage = (data: unknown, text: string): unknown =>
  (wordsMissing('names') && /[A-Z][a-z]/.test(text) ? wordsFor('names').then(() => translateData(data)) : translateData(data));

async function fetchDict(lang: string, kept: Words | null, early: (w: Words) => void, website = () => shelfWords<Words>(serverUrl ?? '', lang)): Promise<Words | 'same' | null> {
  let old = false;   // a server before v0.41.6 knows only the whole dictionary
  const got = await newestWords(kept, async (rev, since, after) => {
    const { data, error } = await supabase.rpc('tr_news', { p_lang: lang, p_rev: rev, p_since: since, p_after: after });
    if (error?.code === 'PGRST202') old = true;
    return error || !data ? null : (data as News);
  }, website, early);
  if (!old) return got;
  const { data, error } = await supabase.rpc('tr_dict', { p_lang: lang, p_rev: kept?.rev ?? null });
  if (error || !data) return null;
  return (data as { same?: boolean }).same ? 'same' : (data as Words);
}

async function refreshLangs() {
  const { data, error } = await supabase.rpc('tr_languages');
  if (error || !Array.isArray(data)) return;
  const list = (data as LangInfo[]).filter((l) => l.code !== 'en');
  LANGS.splice(0, LANGS.length, ENGLISH, ...list);
  store.setJson(LS_LANGS, list);
}

const pause = (ms: number) => new Promise<void>((r) => setTimeout(r, ms));

/** v0.42.0: somebody who is here for the first time gets the language the browser asks for, if the website has its words. */
async function offer() {
  const wishes = navigator.languages ?? [navigator.language ?? ''];
  if (store.get(LS_LANG) || store.get('tv-known') || !langOf(wishes, () => true)) return;
  const there = (await Promise.race([shelf(serverUrl ?? ''), pause(4000)]))?.pieces ?? {}, lang = langOf(wishes, (l) => l in there);
  if (!lang) return;
  i18n.lang = lang;
  store.set(LS_LANG, lang);
  document.documentElement.lang = localeOf(lang);
}

/** How much of the words is here, under the name of the game while nothing else is on the screen (index.html). */
function tell(share: number) {
  const hall = typeof document === 'undefined' ? null : document.getElementById('hall');
  if (hall) hall.dataset.note = `${Math.floor(100 * share)}%`;
}

/**
 * v0.42.0: no words on this device yet. They come from the website in pieces, and each is used as soon as it is here: whoever needs some
 * waits for them (wordsFor in words.ts), as long as anything comes. Without the pieces: the whole dictionary, from the website or the server.
 */
async function firstWords(lang: string) {
  let late = false, on: Words | null = null;
  const still = () => i18n.lang === lang;   // somebody may choose another one meanwhile
  const moved = () => { if (still()) wordsMove(() => { late = true; }); };
  const all = (w: Words) => { if (!still()) return; if (w !== on) apply(w); on = w; wordsCame('start', 'ui', 'names'); };
  expectWords('start', 'ui', 'names');
  setResponseHook(intoLanguage);
  moved();
  const phrases = loadPhrases();
  const got = await fetchDict(lang, null, all, async () => {
    const cut = await shelfPieces<Words>(serverUrl ?? '', lang);
    if (cut) {
      let came = 0;
      on = await allPieces(cut.start, async (n) => {
        if (n === 2) await pause(6000);   // the books can wait until the first screen is filled: on a slow line they took it 5 s
        const w = await cut.read(n, (bytes) => { moved(); if (n < 2) tell((came += bytes) / (cut.bytes[0] + cut.bytes[1])); });
        if (n) await phrases;
        return w;
      }, (piece, w) => { if (!still()) return; apply(w, piece); if (piece !== 'books') wordsCame(piece); });
      if (on) return on;
    }
    await phrases;
    moved();
    return shelfWords<Words>(serverUrl ?? '', lang);
  }).catch(() => null);
  if (got && got !== 'same') {
    void keepAnywhere('data', dictKey(lang), got);
    all(got);
  }
  if (!still()) return;
  wordsCame('start', 'ui', 'names');
  if (late && got) anewUnseen();
}

/**
 * The words came after the game had begun without them. What stands on the screen is drawn anew as soon as nothing is open and nobody writes (App.svelte,
 * Gate.svelte). What the server had told before that is in English: for it the page starts anew while nobody looks at it, once per visit.
 */
function anewUnseen() {
  const busy = () => !!document.querySelector('[role="dialog"]') || !!document.activeElement?.matches('input, textarea, select');
  const wait = setInterval(() => { if (!busy()) { clearInterval(wait); i18n.turn++; } }, 500);
  if (atGate) return;
  const go = () => {
    if (!document.hidden || busy()) return;
    try {
      if (sessionStorage.getItem('tv-words-late')) return;
      sessionStorage.setItem('tv-words-late', '1');
    } catch { return; }
    location.reload();
  };
  document.addEventListener('visibilitychange', go);
  go();
}

/**
 * Call once before the app mounts (`gate`: only the start page comes now). Starts with the kept dictionary when the server says it is still
 * the newest one. After an update it waits up to 5 s for the new words, because many labels are read only once; on failure the game runs with
 * the words it has. The first visit: firstWords().
 * v0.36.3: the words used to be kept in localStorage, which holds about 5 million letters for the whole site. The Ukrainian dictionary
 * outgrew it: the new one was not saved, so every start began with the old words and new names stayed English. IndexedDB has room.
 */
export async function initLang(gate = false): Promise<void> {
  const langs = refreshLangs();
  atGate = gate;
  if (gate) await offer();
  return begin(i18n.lang, gate, langs);
}

/** v0.42.3: whether only the start page stands. There a change of the language needs no new page: it is drawn anew in its place. */
let atGate = false;
/** The game takes the place of the start page: names of things lie everywhere in it, in the language they came in. */
export const leaveGate = () => { atGate = false; };
async function changeHere(l: Lang) {
  UI = CONTENT = null;
  wordsCame('start', 'ui', 'names');   // nobody waits any more for the words of the language before
  document.documentElement.lang = localeOf(l);
  await begin(l, true, Promise.resolve());
  if (i18n.lang === l) i18n.turn++;
}

async function begin(lang: Lang, gate: boolean, langs: Promise<void>): Promise<void> {
  if (lang === 'en') return;
  const cached = await keptAnywhere<Words>('data', dictKey(lang));
  if (!cached) {
    void firstWords(lang);
    return wordsFor(gate ? 'start' : 'ui');
  }
  await loadPhrases();
  if (i18n.lang !== lang) return;
  apply(cached);
  let known = false; // the server has told whether there are newer words
  void langs.then(() => { known = true; });
  let ready = false;
  // v0.41.6: the list of languages already says whether there are new words: mostly not, and then nothing more is asked.
  const load = langs.then(() => (cached.at && LANGS.some((l) => l.code === lang && l.rev === cached.rev) ? 'same' as const : fetchDict(lang, cached, (w) => { if (i18n.lang === lang) apply(w); }))).then((d) => {
    if (d && d !== 'same') {
      void keepAnywhere('data', dictKey(lang), d);
      if (i18n.lang === lang) apply(d);
    }
  }).catch(() => {}).then(() => { ready = true; });
  await Promise.race([load, pause(700)]);
  if (!ready && (!known || LANGS.some((l) => l.code === lang && l.rev !== cached.rev))) await Promise.race([load, pause(5000)]);
}

export function setLang(l: Lang) {
  i18n.lang = l;
  store.set(LS_LANG, l);
  if (atGate) return void changeHere(l);
  // Admins editing a language want to see their newest words: drop the kept copy.
  store.del(dictKey(l));
  // What the server told is here in the language it was told in (names of things, places, foes), so the page starts anew.
  void Promise.race([forget('data', dictKey(l)), pause(1000)]).then(() => location.reload());
}

/** Translate an English text; {0}, {1}… are filled from args. */
export function __t(key: string, args?: unknown[]): string {
  let s = (UI && UI[key]) || key;
  if (args) s = s.replace(/\{(\d+)\}/g, (m, i) => (Number(i) < args.length ? String(args[Number(i)] ?? '') : m));
  return s;
}
export const t = __t;
/**
 * v0.19.3: the word for a count, without the number: `then ${n} more ${n === 1 ? 'land' : 'lands'}` becomes
 * __t('then {0} more {1}', [n, __t.w(n, 'land', 'lands')]) at build time. Same "one|other" key as plural().
 */
__t.w = (n: number, one: string, other: string): string => {
  const forms = UI?.[`${one}|${other}`];
  if (!forms) return n === 1 ? one : other;
  const list = forms.split('|');
  let idx = 0;
  try {
    idx = pluralCategories(i18n.lang).indexOf(new Intl.PluralRules(localeOf(i18n.lang)).select(n));
  } catch { /* unknown locale */ }
  return list[Math.min(Math.max(idx, 0), list.length - 1)];
};

const escHtml = (v: unknown) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);
/**
 * v0.19.3: a sentence with inline tags (<strong>, <em>, <b>, <i>, <br>) for {@html}. The translation is escaped
 * and only those tags are let through; values are escaped too.
 */
export function __tH(key: string, args?: unknown[]): string {
  const raw = (UI && UI[key]) || key;
  const safe = raw.replace(/&(?!(lt|gt|amp|quot|#39);)/g, '&amp;').replace(/<(?!\/?(strong|em|b|i)>|br\s*\/?>)/g, '&lt;')
    .replace(/<(\/?)(strong|em|b|i)>/g, '<$1$2>');
  return safe.replace(/\{(\d+)\}/g, (m, i) => (args && Number(i) < args.length ? escHtml(args[Number(i)]) : m));
}

/**
 * Locale for dates and numbers: the chosen language's. In English it is the browser's own where that is an English one (12 or 24 hours,
 * the order of day and month) and British English otherwise: a browser set to Russian or German must not write its weekdays into an
 * English game.
 */
export const dateLocale = (): string => (i18n.lang === 'en' ? englishLocale() : localeOf(i18n.lang));
function englishLocale(): string {
  const own = typeof navigator === 'undefined' ? '' : navigator.language ?? '';
  return /^en\b/i.test(own) ? own : 'en-GB';
}
// v0.39.8: a number written without a locale (hundreds of places) follows the game's language too, not only the dates.
const numberText = Number.prototype.toLocaleString;
Number.prototype.toLocaleString = function (this: number, locale?: Intl.LocalesArgument, opts?: Intl.NumberFormatOptions) {
  return numberText.call(this, locale ?? dateLocale(), opts);
};
/**
 * v0.22.20: a language's code as browsers know it. The game's Ukrainian is stored as "ua", which is no
 * language tag (Ukrainian is "uk"): a browser set to another language then counted and dated the English way.
 */
export function localeOf(lang: string): string {
  return lang.toLowerCase() === 'ua' ? 'uk' : lang;
}

const PLURAL_ORDER = ['zero', 'one', 'two', 'few', 'many', 'other'];
/** The plural categories of a language, in the order their forms are written: "one|few|many" for Russian. */
export function pluralCategories(lang: string): string[] {
  try {
    const have = new Intl.PluralRules(localeOf(lang)).resolvedOptions().pluralCategories as string[];
    return PLURAL_ORDER.filter((c) => have.includes(c));
  } catch {
    return ['one', 'other'];
  }
}

/**
 * "3 steps" in the player's language. A translation of the key "one|other" lists the language's forms in
 * the order of pluralCategories(), separated by | (Russian: шаг|шага|шагов); missing forms use the last one.
 */
export function plural(n: number, one: string, other: string): string {
  const forms = UI?.[`${one}|${other}`];
  if (!forms) return `${n} ${n === 1 ? one : other}`;
  const list = forms.split('|');
  let idx = 0;
  try {
    idx = pluralCategories(i18n.lang).indexOf(new Intl.PluralRules(localeOf(i18n.lang)).select(n));
  } catch { /* unknown locale */ }
  return `${n} ${list[Math.min(Math.max(idx, 0), list.length - 1)]}`;
}

/** A short time unit's word in the player's language (the keys unit:d … are translated like any text). */
function unitWord(unit: 'd' | 'h' | 'm' | 's'): string | null {
  const key = unit === 'd' ? __t('unit:d') : unit === 'h' ? __t('unit:h') : unit === 'm' ? __t('unit:m') : __t('unit:s');
  return key.startsWith('unit:') ? null : key;
}
/** A number with a short time unit in the player's language: 5m / 5 мин. */
export function U(n: number, unit: 'd' | 'h' | 'm' | 's'): string {
  const w = unitWord(unit);
  return w ? `${n} ${w}` : `${n}${unit}`;
}
/** Seconds as "1h 5m", "4m 10s" or "40s" (Russian: "1 ч 5 мин"). */
export function fmtDur(sec: number): string {
  const t = Math.max(0, Math.round(sec));
  const h = Math.floor(t / 3600), m = Math.floor((t % 3600) / 60), s = t % 60;
  if (h > 0) return m ? `${U(h, 'h')} ${U(m, 'm')}` : U(h, 'h');
  if (m > 0) return s ? `${U(m, 'm')} ${U(s, 's')}` : U(m, 'm');
  return U(s, 's');
}

/**
 * Text that comes from the server (item names, flavor). A key "ctx: text" wins over the plain one, so a
 * word can read differently as an item ("Consumable: Bandage" = Бинт) than as a button (Bandage).
 */
export function trData<T extends string | null | undefined>(s: T, ctx?: string): T {
  if (!s || (!UI && !CONTENT)) return s;
  return ((ctx && UI?.[`${ctx}: ${s}`]) || CONTENT?.[s] || UI?.[s] || s) as T;
}

// v0.38.2: the way back. Pictures of monsters are picked by words of their English names, and in another language no monster had one.
let back: { of: Dict; to: (shown: string) => string } | null = null;
/** The English of a name from the game's data that is shown in the player's language (itself when it is not one). */
export function englishOf(s: string): string {
  if (!CONTENT) return s;
  if (back?.of !== CONTENT) back = { of: CONTENT, to: wayBack(CONTENT) };
  return back.to(s);
}

// v0.19.3: every string in a server answer is looked up, whatever its field is called (belt_item, monster_name,
// boss...): first as a game name or description (exact text), then, when it is a sentence, as one of the
// server's own sentences. Text players wrote themselves (their names, chat, guild names) is skipped by field,
// and a hero's own `name` too; ids never match because they are lower_case.
const PLAYER_KEYS = new Set(['author', 'seller_name', 'buyer_name', 'admin_name', 'attacker_name', 'defender_name', 'target_name',
  'hero_name', 'char_name', 'character_name', 'leader_name', 'guild_name', 'a_name', 'b_name', 'governor_name', 'tag',
  'motto', 'about', 'email', 'name_en', 'id', 'key', 'kind', 'slot', 'type', 'k']);
// Fields that hold text, where even a lowercase word is shown as it is.
const TEXT_KEYS = new Set(['name', 'title', 'label', 'text', 'description', 'desc', 'flavor', 'blurb', 'note', 'body', 'x']);
// Objects that are heroes (their `name` is the player's own) or guilds (their `name` is the founder's choice).
const HERO_MARKERS = ['user_id', 'xp', 'is_admin', 'seen_at', 'guild_tag', 'treasury', 'members'];

/** v0.40.2: what the server writes where the name of a deleted hero stood (gone_name, 0309): the one "name" that is translated. */
const GONE = 'a hero who left';

function walk(v: unknown, dict: Dict, depth: number): unknown {
  if (depth > 40 || !v || typeof v !== 'object') return v;
  if (Array.isArray(v)) {
    // Plain strings in arrays are left alone: they are often tags the game compares (skills.tags).
    for (let i = 0; i < v.length; i++) if (v[i] && typeof v[i] === 'object') walk(v[i], dict, depth + 1);
    return v;
  }
  const o = v as Record<string, unknown>;
  if ('r' in o && 's' in o && 'x' in o) return o;   // a line of the ring (pvp_say): ringtext.ts takes it apart, and needs it in English
  const hero = HERO_MARKERS.some((k) => k in o);
  // A chat line's body is what a player typed, unless the game posted it (journal lines have no author).
  const typed = 'author' in o && o.kind !== 'system';
  for (const k in o) {
    const x = o[k];
    if (typeof x === 'string') {
      if (x === GONE || (x === 'Companion' && o.id === 'companion')) { o[k] = UI?.[x] || x; continue; }   // v0.42.0: + a companion without a name of its own (hero_pets)
      if (PLAYER_KEYS.has(k) || (hero && k === 'name') || (typed && k === 'body') || x.length < 2 || x.length > 2000) continue;
      // Lowercase one-word values are ids the game compares (class 'warden', rarity 'epic'), whatever the field.
      if (/^[a-z0-9_.:-]+$/.test(x) && !TEXT_KEYS.has(k)) continue;
      const tr = dict[x];
      if (tr && k === 'name' && 'slot' in o && 'min_level' in o) o.name_en = x;   // v0.39.0: a piece of gear is drawn by the words of its English name (gearlook.ts)
      if (tr) { o[k] = tr; continue; }
      // A sentence the server wrote (notices, journal lines, fight lines without a code...). Only text with a space:
      // one-word values are often ids the game compares ('active', 'win').
      if (x.includes(' ') && /[A-Za-z]{2}/.test(x)) o[k] = trServer(x);
    } else if (x && typeof x === 'object') walk(x, dict, depth + 1);
  }
  return o;
}

/** Puts the chosen language's names and descriptions into a server answer (JSON), in place. */
export function translateData<T>(data: T): T {
  if (!CONTENT || !UI) return data;
  if (typeof data === 'string') return trServer(data) as T;
  return walk(data, CONTENT, 0) as T;
}

// ---- Sentences the server still builds as plain English (v0.19.3) ----------------------------------------
// serverphrases.json lists them as templates ("{0} joined the party."). A template with a translation becomes a
// pattern; text from the server that matches it is shown translated, with its values translated in turn.
interface Pattern { re: RegExp; tr: string }
let PATTERNS = new Map<string, Pattern[]>(); // by the first 3 letters of the template ('' when it starts with a value)
const serverCache = new Map<string, string>();
/** Where one sentence ends and the next begins. */
const SENTENCES = /[.!?]\s+(?=[A-Z0-9"«])/, SENTENCE_GAP = /((?<=[.!?])\s+(?=[A-Z0-9"«]))/;
const esc = (s: string) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

/** Every server template with a value slot, the one with the most fixed text first ("You defeated a {0}" before
 *  "You defeated {0}"). "{0} {1}" and the like are left out: they would match anything. */
function serverTemplates(): string[] {
  const list = PHRASES.map((p) => p[0]);
  const codes = (catalog as { codes: Record<string, { text: string }> }).codes;
  for (const c of Object.values(codes)) list.push(c.text);
  // v0.36.0: these fit almost any line of a fight; ringtext.ts and textcodes.ts take such lines apart themselves.
  const loose = new Set(['{0} {1} for {2}{3}{4}.', '{0} for {1} turns', '{0} win{1}!{2}', '{0} {1} ({2} {3} apart).']);
  const fixed = (t: string) => t.replace(/\{\d+\}/g, '').length;
  return list
    .filter((t) => !loose.has(t) && /\{\d+\}/.test(t) && t.replace(/\{\d+\}/g, '').replace(/[^A-Za-z]/g, '').length >= 3)
    .sort((a, b) => fixed(b) - fixed(a));
}
const templateRe = (tpl: string) =>
  // v0.36.0: '{0}{1} every turn' is a number and its element ("90 frost"): the number does not go into the second one.
  new RegExp('^' + tpl.split(/(\{\d+\})/).map((x, i, all) => (/^\{\d+\}$/.test(x)
    ? (all[i + 1] === '' && all[i + 2] ? '(\\d+(?!\\d)|[\\s\\S]*?)' : '([\\s\\S]*?)') : esc(x))).join('') + '$');

let CHAT_TEMPLATES: [RegExp, string][] | null = null;
/** v0.22.14: the template a System channel announcement was built from ("Bardensen reached level 5!" ->
 *  "{0} reached level {1}!"), translated or not; null when none fits (an admin's own announcement). The admin
 *  Localization tab lists the template instead of each message. */
export function announcementTemplate(s: string): string | null {
  if (!CHAT_TEMPLATES) {
    const chat = new Set(PHRASES.filter((p) => p[2] === 'chat').map((p) => p[0]));
    CHAT_TEMPLATES = serverTemplates().filter((t) => chat.has(t)).map((t) => [templateRe(t), t]);
  }
  for (const [re, t] of CHAT_TEMPLATES) if (re.test(s)) return t;
  return null;
}

function buildMatcher(ui: Dict) {
  PATTERNS = new Map();
  serverCache.clear();
  for (const tpl of serverTemplates()) {
    const tr = ui[tpl];
    if (!tr) continue;
    const re = templateRe(tpl);
    const start = tpl.slice(0, 3);
    const key = start.includes('{') ? '' : start; // v0.36.0: '+{0}% attack' was filed under '+{0' and never found
    const arr = PATTERNS.get(key) ?? [];
    arr.push({ re, tr: tr + '\u0000' + tpl });
    PATTERNS.set(key, arr);
  }
}

/** A sentence from the server in the player's language (exact text, then the templates); unknown text stays. */
const ITEM_NAME = /^(Thornblessed )?((?:Crude|Fine|Superior|Masterwork) )?(.+?)( \+\d+)?$/;
// v0.36.4: a tempered piece has the nature before its name ("Fine Pure Iron Sword"); temper_word() on the server. Some plain names start like that
// too ("Heavy Crossbow"), so the whole name is looked up first.
const TEMPERED = /^(Lively|Honest|Pure|Heavy|True|Angry|Barbed|Hungry|Swift|Living|Light|Stout|Springy|Patient|Stubborn|Warm|Wild|Pale|Deep|Kind|Patched|Nimble|Weathered|Padded|Scaly|Hot|Bristly|Sated|Towering|Faithful|Merciless|Moonlit|Radiant|Proud|Steadfast|Primal|Shrouded|Titanic|Crisp|Dreaming|Bright|Noble|Thorny|Hollow|Glowing|Final|Shaggy|Stealthy|Soaring|Massive|Fiery|Tidal|Ghostly|Unbroken|Homely|Airy|Snug|Smooth|Restful|Starry|Stately|Chilly|Dusky|Silent|Lofty|Sunny|Devoted|Kingly|Ancient|Flowing|Shaded|Endless|Clear|Golden|Lucky|Crimson|Calm|Dreamy|Keen|Icy|Bottomless|Twilit|Stormy|Blazing|Beating|Regal|Flawless|Soothing|Eclipsed|Everlasting) (.+)$/;

// v0.42.0: the words before a name ("Fine Iron Sword") have one form in the dictionary, and in a language with genders it fits only some of the names. Where there
// is a row for the make itself, it comes behind the name as tempers do: "... · добротна якість"; else the word stays in front, as before.
const MAKE: Record<string, () => string> = {
  Thornblessed: () => glue('Thornblessed make'), Crude: () => glue('Crude make'), Fine: () => glue('Fine make'), Superior: () => glue('Superior make'), Masterwork: () => glue('Masterwork make'),
};

// v0.37.6: a piece with a heart has it after its name ("Iron Sword of Rime", "Crown of Thorns and Rime"); heart_word() on the server.
const HEARTED = /^(.+) (?:of|and) (Embers|Rime|Thunder|Rot|Night|Prisms)$/;

// v0.38.7: a brew or a dish with an extra herb has it after its name ("Healing Cordial with Frostleaf"); brew_numbers() and pot_dish() on the server.
const HERBED = new RegExp(`^(.+) with (${HERBS.map((h) => h.name).join('|')})$`);
/** A name with its herb: "Healing Cordial with Frostleaf", and in a language with cases only "... · frostleaf". */
export function herbed(name: string, herb: string): string {
  const w = CONTENT?.[herb];
  return w ? `${name} · ${w[0].toLowerCase()}${w.slice(1)}` : `${name} with ${herb}`;
}

/** The first template that fits, with its values translated. `whole`: none of them may run over the end of a sentence, unless the dictionary knows it as it is. */
function fit(s: string, depth: number, whole = false): string | null {
  for (const p of [...(PATTERNS.get(s.slice(0, 3)) ?? []), ...(PATTERNS.get('') ?? [])]) {
    const m = p.re.exec(s);
    if (!m || (whole && m.slice(1).some((v) => SENTENCES.test(v) && !CONTENT?.[v] && !UI?.[v]))) continue;
    const [tr, tpl] = p.tr.split('\u0000');
    // Which {n} each capture group is: the template's own order.
    const order = [...tpl.matchAll(/\{(\d+)\}/g)].map((x) => Number(x[1]));
    const vals: string[] = [];
    order.forEach((n, i) => (vals[n] = trServer(m[i + 1], depth + 1)));
    return tr.replace(/\{(\d+)\}/g, (x, i) => vals[Number(i)] ?? x);
  }
  return null;
}

/** Several sentences: the longest run of them that is one text of the dictionary or one template ("You gathered {0}. Attempts: {1}, with a find: {2}."),
 *  then the next; what stands alone is read alone. Null when nothing of it is known. */
function trSentences(s: string, depth: number): string | null {
  const bits = s.split(SENTENCE_GAP), n = bits.length;   // a sentence, the gap, a sentence, ...
  let out = '', known = false;
  for (let i = 0; i < n; ) {
    let j = n, t: string | null = null;
    for (; j > i + 1 && t === null; j -= 2) {
      const run = bits.slice(i, j).join('');
      if (run !== s) t = CONTENT?.[run] || UI?.[run] || fit(run, depth + 1, true);
      if (t !== null) break;
    }
    if (t === null) { j = i + 1; t = trServer(bits[i], depth + 1); }
    known ||= t !== bits.slice(i, j).join('');
    out += t + (bits[j] ?? '');
    i = j + 1;
  }
  return known ? out : null;
}

export function trServer(s: string, depth = 0): string {
  if (!UI || !s || depth > 6) return s;
  const hit = CONTENT?.[s] || UI[s];
  if (hit) return hit;
  // ' shadow' behind a number (dmg_word): a language with cases can put the word in brackets.
  const kind = /^ (fire|frost|lightning|poison|shadow|arcane)$/.exec(s);
  if (kind) return glue(' {0}').replace('{0}', trServer(kind[1], depth + 1));
  // ' shadow' (a value with its own space): translate the word, keep the spaces.
  const pad = /^(\s+)(.*?)(\s*)$|^(.*?)(\s+)$/.exec(s);
  if (pad) { const [a, w, b] = pad[2] !== undefined ? [pad[1], pad[2], pad[3]] : ['', pad[4], pad[5]]; if (w) return a + trServer(w, depth + 1) + b; }
  // 'shadow' shown in lowercase where the dictionary has 'Shadow'.
  if (/^[a-z][a-z]+$/.test(s)) {
    const cap = s[0].toUpperCase() + s.slice(1);
    const t = CONTENT?.[cap] || UI[cap];
    if (t) return t[0].toLowerCase() + t.slice(1);
  }
  // 'The Whispering Shade' / 'the Whispering Shade' (mthe on the server): the name, with the language's article.
  const art = /^(The|the) (.+)$/.exec(s);
  const named = art && (CONTENT?.[art[2]] || CONTENT?.['The ' + art[2]]);
  if (art && named) {
    const own = UI['the {0}'];
    const t = own ? own.replace('{0}', named) : named;
    return art[1] === 'The' ? t[0].toUpperCase() + t.slice(1) : t;
  }
  const herb = HERBED.exec(s);
  if (herb && CONTENT?.[herb[1]] && CONTENT[herb[2]]) return herbed(CONTENT[herb[1]], herb[2]);
  const own = trOwn(s, depth);
  if (own) return own;
  if (!/[A-Za-z]{2}/.test(s)) return s;
  const cached = serverCache.get(s);
  if (cached !== undefined) return cached;
  // v0.45.3: "The dark takes the last of your strength while you work. You gathered 3 × Oak Log.": two sentences, and "{0} takes {1}." took them for one.
  // So of several sentences a template first gets those it fits without swallowing the end of one; one that does is the last resort.
  const many = SENTENCES.test(s);
  let out = fit(s, depth, many) ?? (many ? trSentences(s, depth) ?? fit(s, depth) : null) ?? s;
  // An item's full name from the server (inv_name): "Thornblessed Fine Rusty Sword +3".
  const item = out === s ? ITEM_NAME.exec(s) : null;
  const heart = item && !CONTENT?.[item[3]] ? HEARTED.exec(item[3]) : null;
  const body = heart ? heart[1] : item?.[3];
  const nature = body && !CONTENT?.[body] ? TEMPERED.exec(body) : null;
  const plain = nature ? nature[2] : body;
  if (item && plain && (item[1] || item[2] || item[4] || nature || heart) && CONTENT?.[plain]) {
    const front: string[] = [], behind: string[] = [];
    for (const x of [item[1], item[2]]) {
      if (!x) continue;
      const k = x.trim(), make = MAKE[k]();
      if (make === `${k} make`) front.push(UI[k] || k); else behind.push(` · ${make}`);
    }
    out = [...front, CONTENT[plain], item[4]?.trim() ?? ''].filter(Boolean).join(' ') + behind.join('');
    if (nature) { const n = UI[`${nature[1]} temper`] || UI[`${nature[1]} stone`] || nature[1]; out += ` · ${n[0].toLowerCase()}${n.slice(1)}`; }
    if (heart) { const n = UI[`Heart of ${heart[2]}`] || heart[2]; out += ` · ${n[0].toLowerCase()}${n.slice(1)}`; }
  }
  if (out === s) out = trPieces(s, depth);
  if (serverCache.size > 5000) serverCache.clear();
  serverCache.set(s, out);
  return out;
}

// v0.36.0: names the server puts together in fight lines, with a word of its own in the dictionary.
const glue = (k: string) => UI?.[k] || k;
function trOwn(s: string, depth: number): string | null {
  // "Your Young Wolf" / "your Bolt Turret" (pet_label): a language may leave the "your" out.
  const pet = /^[Yy]our (.+)$/.exec(s);
  if (pet) {
    const n = CONTENT?.[pet[1]] || UI?.[pet[1]];   // some of them are words of the interface ("Young Wolf", "Companion")
    if (n) return glue('your {0}').replace('{0}', n);
  }
  // v0.42.0: "Tobin the Wandering Monk": a companion's own name, and what they are (tavern_state).
  const who = /^([A-Z]\S*) the (.+)$/.exec(s), what = who && CONTENT?.[who[2]];
  if (who && what) return glue('{0} the {1}').replace('{0}', who[1]).replace('{1}', what[0].toLowerCase() + what.slice(1));
  // v0.42.0: "It takes 217 fire every turn for 3 turns.": a sentence of its own; else "{0} takes {1}." has it, with "It" as a name.
  const dot = /^(?:It|(.+), it) (takes \d+(?: [a-z]+)? every turn for \d+ turns?)(\.?)$/.exec(s);
  if (dot) { const x = trServer(`it ${dot[2]}`, depth + 1); if (x !== `it ${dot[2]}`) return (dot[1] ? `${trServer(dot[1], depth + 1)}, ${x}` : x[0].toUpperCase() + x.slice(1)) + dot[3]; }
  // "Heavy Blow hits": the label of a skill's blow.
  const blow = /^(.+) (?:hits|strikes)$/.exec(s);
  if (blow && CONTENT?.[blow[1]]) return glue('{0} strikes').replace('{0}', CONTENT[blow[1]]);
  // "The Lesser Quarry Slime": one half of a monster that split.
  const half = /^(?:[Tt]he )?Lesser (.+)$/.exec(s);
  if (half) { const the = `The ${half[1]}`, n = trServer(the, depth + 1); if (n !== the) return glue('Lesser {0}').replace('{0}', n); }
  // "You drink a Primal Draught (+0 HP, +96 mana)."
  const used = /^You (?:use|drink|throw) an? (.+?)(?: \((.+)\))?\.$/.exec(s);
  const thing = used && (CONTENT?.[used[1]] || (HERBED.test(used[1]) && trServer(used[1], depth + 1)));
  if (used && thing) return glue('You use {0}.').replace('{0}', thing + (used[2] ? ` (${trServer(used[2], depth + 1)})` : ''));
  // "You recover 329 HP, you recover 36 mana.": what a skill did, piece by piece (battle_use_skill_core), before a template takes two of them for one.
  const did = /^[^.]+\.$/.test(s) ? s.slice(0, -1).split(', ') : [];
  if (did.length > 1 && did.every((b) => /^([Yy]ou (recover|drain|defend)|[Aa] shield of|[Ii]t (takes|is \d|will miss)|.+ (rises? to fight|is built))\b/.test(b))) {
    const t = did.map((b) => trServer(/^(You|It|A) /.test(b) ? b[0].toLowerCase() + b.slice(1) : b, depth + 1)).join(', ');
    return t[0].toUpperCase() + t.slice(1) + '.';
  }
  // "Auto-dismantled Old Boots (Grey): 2 Leather.": the name of the rule is the player's own.
  const apart = /^Auto-dismantled (.+?) \((.+)\): (.+)\.$/.exec(s);
  if (apart) return [trServer(apart[1], depth + 1), trServer(apart[2], depth + 1), trServer(apart[3], depth + 1)].reduce((t, v, i) => t.replace(`{${i}}`, v), glue('Auto-dismantled {0} ({1}): {2}.'));
  // "+34 HP, +12 mana": a list of gains, before a template such as "+{0} mana" takes the whole of it.
  if (/^\+\d+%? [^,]+(?:, \+\d+%? [^,]+)+$/.test(s)) return s.split(', ').map((b) => trServer(b, depth + 1)).join(', ');
  // "+34 HP": what a potion gives; "Grave Knight rises to fight for 7 turns (812 HP)": the name may have several words.
  const gain = /^\+(\d+) (HP|mana)$/.exec(s);
  if (gain) return glue(gain[2] === 'HP' ? '+{0} HP' : '+{0} mana').replace('{0}', gain[1]);
  const rise = /^(.+) (rises?) to fight for (\d+) turns \((\d+) HP\)(\.?)$/.exec(s);
  if (rise) return [trServer(rise[1], depth + 1), glue(rise[2]), rise[3], rise[4]].reduce((t, v, i) => t.replace(`{${i}}`, v), glue('{0} {1} to fight for {2} turns ({3} HP)')) + rise[5];
  // "Blight (3)": a name with its count.
  const count = /^([^()]+) (\(\d+\))$/.exec(s);
  if (count) { const n = trServer(count[1], depth + 1); if (n !== count[1]) return `${n} ${count[2]}`; }
  return null;
}

// v0.19.5: text the server glues from smaller pieces. Each piece is looked up on its own; unknown pieces stay.
//   "3 × Copper Ore"                  a count and a name
//   "a Moss Beetle" / "an Ember Imp"  an English article before a name (languages without one drop it)
//   "Copper Ore, Oak Log"             a list
function trPieces(s: string, depth: number): string {
  const count = /^(\d[\d,.\s]*) × (.+)$/.exec(s);
  if (count) return `${count[1]} × ${trServer(count[2], depth + 1)}`;
  const a = /^(a|an|A|An) (.+)$/.exec(s);
  const one = a && (CONTENT?.[a[2]] || (/^[A-Z]/.test(a[2]) && UI?.[a[2]]));   // v0.42.0: "a Druid": the classes are words of the interface
  if (one) {
    const own = UI?.['a {0}'];
    return own ? own.replace('{0}', one) : one;
  }
  const parts = (re: RegExp) => {
    const bits = s.split(re);
    if (bits.length < 2) return null;
    const tr = bits.map((b, i) => (i % 2 ? b : b && trServer(b, depth + 1)));
    return tr.some((t, i) => t !== bits[i]) ? tr.join('') : null;
  };
  // Sentences were read before (trSentences), so here are the items of a list.
  const split = parts(/(, )/);
  if (split || !s.includes(' ')) return split ?? s;
  // v0.36.0: "It is 20% weaker for 2 turns.": a piece the server also puts in the middle of a sentence, here with a
  // capital letter and a full stop of its own.
  if (/[^.]\.$/.test(s)) { const t = trServer(s.slice(0, -1), depth + 1); if (t !== s.slice(0, -1)) return t + '.'; }
  if (/^[A-Z][a-z]* [a-z\d]/.test(s)) {
    const low = s[0].toLowerCase() + s.slice(1), t = trServer(low, depth + 1);
    if (t !== low) return t[0].toUpperCase() + t.slice(1);
  }
  return s;
}

const proxies = new WeakMap<object, object>();
const ID_FIELDS = new Set(['id', 'key', 'kind', 'slot', 'type', 'stat', 'icon', 'prof', 'cls', 'class', 'group', 'family',
  'tone', 'station', 'k', 'ref', 'code', 'skill', 'item', 'zone', 'region', 'tag', 'tags', 'attr', 'primary', 'start', 'mode',
  // v0.26.2: links between table rows (townsfolk topics `after` / `quest`, `spot`, `npc`). `after: 'name'`
  // came back as the Ukrainian word for "name", the topic it points to was not found, and the People tab crashed.
  'after', 'quest', 'spot', 'npc', 'city', 'district', 'requires', 'needs', 'parent', 'next', 'prev', 'unlock', 'unlocks']);
/**
 * Wraps a constant table of display text (labels, names, blurbs) so every string read from it is
 * translated at the moment it is read: CLASSES.warden.name is "Страж" in Russian.
 */
export function trObj<T extends object>(o: T): T {
  const hit = proxies.get(o);
  if (hit) return hit as T;
  const p = new Proxy(o, {
    get(target, key, recv) {
      const v = Reflect.get(target, key, recv);
      if (typeof v === 'string') {
        // A lowercase word in an id field or a list ({ id: 'dodge' }, keys: ['dodge', 'block']) is an id, not a label.
        if (/^[a-z0-9_.-]+$/.test(v) && (typeof key !== 'string' || /^\d+$/.test(key) || ID_FIELDS.has(key))) return v;
        return __t(v);
      }
      if (v && typeof v === 'object') return trObj(v as object);
      return v;
    },
  });
  proxies.set(o, p);
  return p as T;
}
