import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { net, rulesFromLastVisit } from './net';
import { bringLogin, keptUser, linkIsOurs, loginAnswer } from './authlink';
import { report } from './report';
import { store } from './store';
import { innerTrouble } from './textcodes';

export const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;

export const configured = Boolean(url && key);

// v0.19.2: a hook that may rewrite every JSON answer of the database API before the game reads it (the
// chosen language's names and descriptions, see i18n translateData). Null = answers pass through untouched.
// v0.42.0: it may give a promise: on the first visit the words can come later than an answer (`text` is the answer as it was written).
type Hook = (data: unknown, text: string) => unknown;
let responseHook: Hook | null = null;
export function setResponseHook(h: Hook | null) {
  responseHook = h;
}

/** v0.40.1: a query with this header gets its answer as it is, in English (contentcache.ts). It never leaves the page. */
export const ENGLISH = 'x-tv-english';

/** v0.39.8: the page is being left on purpose (logging out), so that nothing else reloads it. v0.42.5: until the new page is there nothing more is asked: the timers still run, and would ask as nobody. */
export const leaving = { yes: false };

async function hookedFetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
  let asItIs = false;
  if (init?.headers) {
    const h = new Headers(init.headers);
    if (h.has(ENGLISH)) { asItIs = true; h.delete(ENGLISH); init = { ...init, headers: h }; }
  }
  // v0.31.1: calls made close together travel as one request (see net.ts). Each still gets its own answer here.
  const u = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
  if (leaving.yes && u.includes('/rest/v1/')) return new Promise(() => {});
  const res = await loginAnswer(u, await net.fetch(input, init));
  const fn = res.status >= 400 && /\/rest\/v1\/rpc\/(\w+)$/.exec(u)?.[1];
  if (fn) void res.clone().json().then((e) => { const message = innerTrouble(e); if (message) report('server', { message }, fn); }, () => {});
  const hook = responseHook;
  if (asItIs || !hook || !res.ok || res.status === 204) return res;
  // Dictionaries and the admin Localization tab must see the English as it is, and so must the Free Forge: a name read in Ukrainian would be saved as the design's own.
  if (!u.includes('/rest/v1/') || /\/rpc\/(admin_forge_|(admin_)?tr_)/.test(u) || !(res.headers.get('content-type') ?? '').includes('json')) return res;
  const text = await res.text();
  const headers = new Headers(res.headers);
  headers.delete('content-length');
  headers.delete('content-encoding');
  let out = text;
  try {
    if (text) out = JSON.stringify(await hook(JSON.parse(text), text));
  } catch {
    out = text; // never lose an answer over a translation
  }
  return new Response(out, { status: res.status, statusText: res.statusText, headers });
}

// v0.30.8: what an email link brought (confirm, reset, or an expired link). Read before the client
// below takes the tokens out of the address.
function linkParams(): URLSearchParams {
  const loc = globalThis.location;
  const p = new URLSearchParams(loc?.search ?? '');
  new URLSearchParams((loc?.hash ?? '').replace(/^#/, '')).forEach((v, k) => p.set(k, v));
  return p;
}
const lp = linkParams();
export const emailLink = { type: lp.get('type'), errorCode: lp.get('error_code') ?? lp.get('error'), half: /other email/i.test(lp.get('message') ?? '') };

/** Where the client keeps the login (the name it would choose by itself). */
const AUTH_KEY = `sb-${new URL(url || 'http://localhost').hostname.split('.')[0]}-auth-token`;
bringLogin(store, import.meta.env.VITE_SUPABASE_MOVED_FROM as string | undefined, AUTH_KEY);
/** v0.39.8: the account this device is logged in as, also while its login cannot be renewed (no connection). */
export const kept = () => keptUser(store.get(AUTH_KEY));
/** Takes the login off this device. */
export const forgetLogin = () => store.del(AUTH_KEY);
/** v0.39.8: an e-mail link for another account than the one on this device. The player is asked first (initAuth). */
export const otherLink = lp.get('access_token') && !linkIsOurs(lp.get('access_token')!, kept())
  ? { access_token: lp.get('access_token')!, refresh_token: lp.get('refresh_token') ?? '' } : null;

/** v0.39.8: whether the server answers at all. */
export const reachable = () => net.fetch(`${url}/auth/v1/health`, { headers: { apikey: key ?? '' } }).then((r) => r.status < 500, () => false);

rulesFromLastVisit();

// When the env vars are missing we still export a client object so imports
// work; the app shows a setup screen instead of using it.
export const supabase: SupabaseClient = createClient(
  url || 'http://localhost:54321',
  key || 'missing-anon-key',
  {
    auth: {
      persistSession: true, autoRefreshToken: true, storageKey: AUTH_KEY,
      // v0.40.7: a full browser storage: the client would forget the login it can still read there.
      storage: { getItem: store.get, setItem: store.set, removeItem: store.del },
      detectSessionInUrl: (_url, p) => !otherLink && Boolean(p.access_token || p.error || p.error_description || p.error_code),
    },
    global: { fetch: hookedFetch },
  },
);

// v0.39.8: a device whose clock is slow does not see that its login ran out; the server says so (see net.ts).
net.setRenew(async (sent) => {
  const now = (await supabase.auth.getSession()).data.session?.access_token;
  if (now && now !== sent) return now;            // renewed meanwhile
  return now ? ((await supabase.auth.refreshSession()).data.session?.access_token ?? null) : null;
});
