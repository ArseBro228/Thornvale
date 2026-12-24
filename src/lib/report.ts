// v0.39.8: crashes in the players' browsers are told to the server (report_error, migration 0306), so the admins see them
// in the admin panel (Errors). Until now a crash was a line in a console nobody reads.
//
// Sent: the kind of trouble, the error's own words and where in the code it happened, the game's version, the screen, the
// browser's name and the language. Never: what somebody typed or said, an e-mail address, a token, an address with its
// parameters (see scrub). Each trouble goes out once per page and five at most, past the game's own client, so a crash in
// that client is told too. Nothing here ever throws or waits. Nothing here is shown to a player: i18n:skip
import { store } from './store.ts';

type Say = { kind: string; message: string; stack: string; place: string; version: string; ua: string; lang: string };

const MOST = 5;
const told = new Set<string>();
let token: string | null = null;
/** Who is playing: the server notes the last hero who met the trouble. Only ever sent as the login of the call itself. */
export const reportAs = (t: string | null) => { token = t; };

/** Trouble that is not the game's: no connection, a browser extension, a harmless notice of the browser. */
const FOREIGN = /failed to fetch|networkerror|network request failed|load failed|the network connection was lost|internet connection|err_network|aborterror|the operation was aborted|signal is aborted|timed? ?out|no-answer-in-time|resizeobserver loop|^script error\.?$/i;
const EXTENSION = /(chrome|moz|safari|safari-web|ms-browser)-extension:\/\//i;

/** Takes out everything that could belong to a person: addresses, tokens, ids, quoted data, the parameters of a link. */
export function scrub(s: string): string {
  return s
    .replace(/eyJ[\w-]+(\.[\w-]+)*/g, '<token>')
    .replace(/[\w.+-]+@[\w-]+(\.[\w-]+)+/g, '<email>')
    .replace(/\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b/gi, '<id>')
    .replace(/((?:https?|blob):[^\s?#)"']*)[?#][^\s)"':]*/g, '$1')
    .replace(/"[^]*"(\.{3})? is not valid JSON/, '"…" is not valid JSON')
    .replace(/(["'`])(?:(?!\1)[^\n]){40,}\1/g, '$1…$1')
    .replace(/\b[\w-]{40,}\b/g, '<long>');
}

/** "Chrome 131 on Android": enough to find the trouble, not enough to tell people apart. */
export function browserOf(ua: string): string {
  const os = /iphone|ipad|ipod/i.test(ua) ? 'iOS' : /android/i.test(ua) ? 'Android' : /windows/i.test(ua) ? 'Windows' : /mac os/i.test(ua) ? 'macOS' : /linux|cros/i.test(ua) ? 'Linux' : '?';
  const b = /(Edg|OPR|SamsungBrowser|Firefox|FxiOS|CriOS|Chrome)\/(\d+)/.exec(ua) ?? /(Version)\/(\d+)[\d.]* (?:Mobile\/\S+ )?Safari/.exec(ua);
  const name: Record<string, string> = { Edg: 'Edge', OPR: 'Opera', SamsungBrowser: 'Samsung', FxiOS: 'Firefox', CriOS: 'Chrome', Version: 'Safari' };
  // Edge and Opera call themselves Chrome first.
  const own = /(Edg|OPR|SamsungBrowser)\/(\d+)/.exec(ua) ?? b;
  return `${own ? `${name[own[1]] ?? own[1]} ${own[2]}` : '?'} on ${os}`;
}

/** What would be sent, or null when it is not the game's trouble. */
export function sayOf(kind: string, error: unknown, place = ''): Say | null {
  const e = error as { message?: unknown; stack?: unknown; code?: unknown } | null;
  const message = String(e && typeof e === 'object' ? (e.message ?? '') : (error ?? ''));
  const stack = e && typeof e === 'object' && typeof e.stack === 'string' ? e.stack : '';
  if (!message && !stack) return null;
  if ((FOREIGN.test(message) && kind !== 'file') || EXTENSION.test(stack) || EXTENSION.test(message)) return null;
  return {
    kind: kind.slice(0, 40),
    message: scrub(message).slice(0, 300),
    stack: scrub(stack).slice(0, 2000),
    place: scrub(place).slice(0, 120),
    version: __APP_VERSION__,
    ua: browserOf(globalThis.navigator?.userAgent ?? ''),
    lang: (store.get('tv-lang') ?? 'en').slice(0, 12),
  };
}

/** Tells the server about a crash. `place`: the part of the game it happened in, in English. */
export function report(kind: string, error: unknown, place = '') {
  try {
    console.error(`[Thornvale] ${kind}${place ? ` (${place})` : ''}:`, error);
    const say = sayOf(kind, error, place);
    if (!say || !import.meta.env.PROD) return;
    const id = `${say.kind}|${say.message.replace(/\d+/g, '#')}|${say.stack.split('\n').find((l) => /:\d+:\d+/.test(l)) ?? ''}`;
    if (told.has(id) || told.size >= MOST) return;
    told.add(id);
    const url = import.meta.env.VITE_SUPABASE_URL as string | undefined, key = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;
    if (!url || !key) return;
    void fetch(`${url}/rest/v1/rpc/report_error`, {
      method: 'POST', keepalive: true,
      headers: { 'content-type': 'application/json', apikey: key, authorization: `Bearer ${token ?? key}` },
      body: JSON.stringify({ p: say }),
    }).catch(() => {});
  } catch { /* telling about trouble must never make more of it */ }
}

/** Errors nobody caught. Called first thing by main.ts. */
export function watchErrors() {
  addEventListener('error', (e) => { if (e.error || e.message) report('error', e.error ?? e.message, e.error ? '' : `${e.filename}:${e.lineno}`); });
  addEventListener('unhandledrejection', (e) => report('promise', e.reason));
  // v0.39.9: something the site's own rules (public/_headers) stopped, or would have: which rule, and what kind of thing. Twice at
  // most, so that it leaves room for crashes. What browser extensions put into the page is not ours to tell.
  let stopped = 0;
  addEventListener('securitypolicyviolation', (e) => {
    const what = `${e.effectiveDirective} ${/^https?:/.test(e.blockedURI) ? new URL(e.blockedURI).host : e.blockedURI.split(':')[0]}`;
    if (EXTENSION.test(`${e.sourceFile} ${e.blockedURI}//`) || /-extension$/.test(what) || ++stopped > 2) return;
    report('policy', what, e.sourceFile ? `${e.sourceFile}:${e.lineNumber}` : '');
  });
}
