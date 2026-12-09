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
