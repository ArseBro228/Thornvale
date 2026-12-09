// v0.8.3: interface language. English is the source text; other languages are dictionaries keyed by
// the English text (see scripts/i18n-preprocess.js, which wraps component text in __t()).
import ru from './ru.json';

export type Lang = 'en' | 'ru';
export const LANGS: { id: Lang; name: string }[] = [
  { id: 'en', name: 'English' },
  { id: 'ru', name: 'Русский' },
];
const DICTS: Record<Lang, Record<string, string> | null> = { en: null, ru: ru as Record<string, string> };

function initial(): Lang {
  const saved = localStorage.getItem('tv-lang');
  if (saved === 'en' || saved === 'ru') return saved;
  return navigator.language?.toLowerCase().startsWith('ru') ? 'ru' : 'en';
}

export const i18n = $state<{ lang: Lang }>({ lang: initial() });
if (typeof document !== 'undefined') document.documentElement.lang = i18n.lang;

export function setLang(l: Lang) {
  i18n.lang = l;
  localStorage.setItem('tv-lang', l);
  document.documentElement.lang = l;
  // Some text is read once when a screen is built, so a reload puts every label in the new language.
  location.reload();
}

/** Translate an English text; {0}, {1}… are filled from args. */
export function __t(key: string, args?: unknown[]): string {
  const dict = DICTS[i18n.lang];
  let s = (dict && dict[key]) || key;
  if (args) s = s.replace(/\{(\d+)\}/g, (m, i) => (Number(i) < args.length ? String(args[Number(i)] ?? '') : m));
  return s;
}
export const t = __t;

/** Locale for dates and times: Russian UI shows 24-hour times and Russian month names. */
export const dateLocale = (): string | undefined => (i18n.lang === 'ru' ? 'ru-RU' : undefined);

/**
 * "3 steps" in the player's language. Russian forms live in ru.json under "one|other" as "a|b|c"
 * (1 шаг, 2 шага, 5 шагов).
 */
export function plural(n: number, one: string, other: string): string {
  const forms = DICTS[i18n.lang]?.[`${one}|${other}`];
  if (!forms) return `${n} ${n === 1 ? one : other}`;
  const [a, b, c] = forms.split('|');
  const m10 = n % 10, m100 = n % 100;
  return `${n} ${m10 === 1 && m100 !== 11 ? a : m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14) ? b : c}`;
}

const RU_UNIT = { d: 'д', h: 'ч', m: 'мин', s: 'с' } as const;
/** A number with a short time unit in the player's language: 5m / 5 мин. */
export function U(n: number, unit: 'd' | 'h' | 'm' | 's'): string {
  return i18n.lang === 'ru' ? `${n} ${RU_UNIT[unit]}` : `${n}${unit}`;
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
  if (!s) return s;
  const dict = DICTS[i18n.lang];
  if (!dict) return s;
  return ((ctx && dict[`${ctx}: ${s}`]) || dict[s] || s) as T;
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
