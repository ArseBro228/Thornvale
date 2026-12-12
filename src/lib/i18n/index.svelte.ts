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
// The chosen language's dictionary is cached in localStorage and refreshed in the background.
import { supabase, setResponseHook } from '../supabase';
import catalog from '../textcodes.json';

export type Lang = string;
export interface LangInfo { code: string; name: string; native: string; published: boolean; rev: number }

type Dict = Record<string, string>;
interface Cached { rev: number; ui: Dict; content: Dict; code: Record<string, [string, string | null]> }

const ENGLISH: LangInfo = { code: 'en', name: 'English', native: 'English', published: true, rev: 0 };
const LS_LANG = 'tv-lang';
const LS_LANGS = 'tv-langs';
const lsDict = (l: string) => `tv-dict-${l}`;

function readJson<T>(key: string): T | null {
  try {
    const s = localStorage.getItem(key);
    return s ? (JSON.parse(s) as T) : null;
  } catch {
    return null;
  }
}

/** Languages a player can pick (English first). Admins also get hidden ones, to preview them. */
export const LANGS = $state<LangInfo[]>([ENGLISH, ...(readJson<LangInfo[]>(LS_LANGS) ?? []).filter((l) => l.code !== 'en')]);

export const i18n = $state<{ lang: Lang; rev: number; loading: boolean }>({
  lang: (typeof localStorage !== 'undefined' && localStorage.getItem(LS_LANG)) || 'en',
  rev: 0,
  loading: false,
});
if (typeof document !== 'undefined') document.documentElement.lang = i18n.lang;

let UI: Dict | null = null;
let CONTENT: Dict | null = null;

const placeholders = (s: string) => (s.match(/\{\d+\}/g) ?? []).sort().join();

/** Makes the dictionary active. Code translations become ui entries for today's English templates. */
function apply(d: Cached) {
  const ui: Dict = { ...d.ui };
  const codes = (catalog as { codes: Record<string, { text: string }> }).codes;
  for (const [k, [text, src]] of Object.entries(d.code ?? {})) {
    const tpl = codes[k]?.text;
    if (!tpl || ui[tpl]) continue;
    // A translation of an older template is still used while it has the same {0} slots.
    if (src === tpl || placeholders(text) === placeholders(tpl)) ui[tpl] = text;
  }
  UI = ui;
  CONTENT = d.content ?? {};
  i18n.rev = d.rev;
  setResponseHook(Object.keys(CONTENT).length ? translateData : null);
}

async function fetchDict(lang: string, rev: number | null): Promise<Cached | 'same' | null> {
  const { data, error } = await supabase.rpc('tr_dict', { p_lang: lang, p_rev: rev });
  if (error || !data) return null;
  if ((data as { same?: boolean }).same) return 'same';
  return data as Cached;
}

async function refreshLangs() {
  const { data, error } = await supabase.rpc('tr_languages');
  if (error || !Array.isArray(data)) return;
  const list = (data as LangInfo[]).filter((l) => l.code !== 'en');
  LANGS.splice(0, LANGS.length, ENGLISH, ...list);
  try { localStorage.setItem(LS_LANGS, JSON.stringify(list)); } catch { /* full storage */ }
}

/**
 * Call once before the app mounts. Uses the cached dictionary at once (and refreshes it in the background),
 * or waits up to 5 s for the first download; on failure the game runs in English.
 */
export async function initLang(): Promise<void> {
  void refreshLangs();
  const lang = i18n.lang;
  if (lang === 'en') return;
  const cached = readJson<Cached>(lsDict(lang));
  if (cached) apply(cached);
  const load = fetchDict(lang, cached?.rev ?? null).then((d) => {
    if (d && d !== 'same') {
      try { localStorage.setItem(lsDict(lang), JSON.stringify(d)); } catch { /* full storage: still used now */ }
      // Text already on screen stays as it is until the next start; new text uses the new words.
      apply(d);
    }
    return d;
  });
  if (!cached) {
    i18n.loading = true;
    await Promise.race([load.catch(() => null), new Promise((r) => setTimeout(r, 5000))]);
    i18n.loading = false;
  }
}

export function setLang(l: Lang) {
  i18n.lang = l;
  localStorage.setItem(LS_LANG, l);
  // Admins editing a language want to see their newest words: drop the cached copy.
  localStorage.removeItem(lsDict(l));
  // Some text is read once when a screen is built, so a reload puts every label in the new language.
  location.reload();
}

/** Translate an English text; {0}, {1}… are filled from args. */
export function __t(key: string, args?: unknown[]): string {
  let s = (UI && UI[key]) || key;
  if (args) s = s.replace(/\{(\d+)\}/g, (m, i) => (Number(i) < args.length ? String(args[Number(i)] ?? '') : m));
  return s;
}
export const t = __t;

/** Locale for dates and numbers: the chosen language's (English keeps the browser's own). */
export const dateLocale = (): string | undefined => (i18n.lang === 'en' ? undefined : i18n.lang);

const PLURAL_ORDER = ['zero', 'one', 'two', 'few', 'many', 'other'];
/** The plural categories of a language, in the order their forms are written: "one|few|many" for Russian. */
export function pluralCategories(lang: string): string[] {
  try {
    const have = new Intl.PluralRules(lang).resolvedOptions().pluralCategories as string[];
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
    idx = pluralCategories(i18n.lang).indexOf(new Intl.PluralRules(i18n.lang).select(n));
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

// Fields of server answers that hold names and descriptions from the game's data. A value is only replaced
// when the dictionary has that exact English text, so heroes' and guilds' own names stay as they are.
const DATA_KEYS = new Set(['name', 'title', 'flavor', 'blurb', 'description', 'intro', 'monster_name', 'location_name',
  'region_name', 'zone_name', 'place_name', 'land_name', 'item_name', 'skill_name', 'potion_name', 'belt_name',
  'res_name', 'resource_name', 'quest_title', 'ruler_name', 'ruler_note', 'owner_name', 'owner_note', 'boss_name',
  'mount_name', 'node_name', 'perk_name', 'spot_name', 'city_name', 'label', 'note', 'kind_name', 'type_name']);
// Objects that are heroes (their `name` is the player's own) are left alone.
const HERO_MARKERS = ['user_id', 'xp', 'is_admin', 'seen_at', 'guild_tag'];

function walk(v: unknown, dict: Dict, depth: number): unknown {
  if (depth > 40 || !v || typeof v !== 'object') return v;
  if (Array.isArray(v)) {
    for (let i = 0; i < v.length; i++) if (v[i] && typeof v[i] === 'object') walk(v[i], dict, depth + 1);
    return v;
  }
  const o = v as Record<string, unknown>;
  const hero = HERO_MARKERS.some((k) => k in o);
  for (const k in o) {
    const x = o[k];
    if (typeof x === 'string') {
      if (DATA_KEYS.has(k) && !(hero && k === 'name')) {
        const tr = dict[x];
        if (tr) o[k] = tr;
      }
    } else if (x && typeof x === 'object') walk(x, dict, depth + 1);
  }
  return o;
}

/** Puts the chosen language's names and descriptions into a server answer (JSON), in place. */
export function translateData<T>(data: T): T {
  if (!CONTENT) return data;
  return walk(data, CONTENT, 0) as T;
}

const proxies = new WeakMap<object, object>();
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
      if (typeof v === 'string') return __t(v);
      if (v && typeof v === 'object') return trObj(v as object);
      return v;
    },
  });
  proxies.set(o, p);
  return p as T;
}
