import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { net, rulesFromLastVisit } from './net';

export const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined;

export const configured = Boolean(url && key);

// v0.19.2: a hook that may rewrite every JSON answer of the database API before the game reads it (the
// chosen language's names and descriptions, see i18n translateData). Null = answers pass through untouched.
let responseHook: ((data: unknown) => unknown) | null = null;
export function setResponseHook(h: ((data: unknown) => unknown) | null) {
  responseHook = h;
}

async function hookedFetch(input: RequestInfo | URL, init?: RequestInit): Promise<Response> {
  // v0.31.1: calls made close together travel as one request (see net.ts). Each still gets its own answer here.
  const res = await net.fetch(input, init);
  const hook = responseHook;
  if (!hook || !res.ok || res.status === 204) return res;
  const u = typeof input === 'string' ? input : input instanceof URL ? input.href : input.url;
  // Dictionaries and the admin Localization tab must see the English as it is.
  if (!u.includes('/rest/v1/') || /\/rpc\/(admin_)?tr_/.test(u) || !(res.headers.get('content-type') ?? '').includes('json')) return res;
  const text = await res.text();
  const headers = new Headers(res.headers);
  headers.delete('content-length');
  headers.delete('content-encoding');
  let out = text;
  try {
    if (text) out = JSON.stringify(hook(JSON.parse(text)));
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
export const emailLink = { type: lp.get('type'), errorCode: lp.get('error_code') ?? lp.get('error') };

rulesFromLastVisit();

// When the env vars are missing we still export a client object so imports
// work; the app shows a setup screen instead of using it.
export const supabase: SupabaseClient = createClient(
  url || 'http://localhost:54321',
  key || 'missing-anon-key',
  { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }, global: { fetch: hookedFetch } },
);
