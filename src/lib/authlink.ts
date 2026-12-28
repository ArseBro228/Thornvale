// v0.39.8: who this device is logged in as, read from what is kept on it, and whether an e-mail link is for somebody else.
// The login kept on the device gives way to another account only after the player said yes. Free of the Supabase client, so
// tests can import it.

export interface Kept { id: string; guest: boolean; /** what is still missing to log in elsewhere */ step: SaveStep; /** ms; the login token is good until then */ until: number }

/** How far a guest hero is saved: nothing yet, a letter to open, the password to set, done. */
export type SaveStep = 'guest' | 'letter' | 'password' | 'saved';
type User = { id?: string; is_anonymous?: boolean; new_email?: string; user_metadata?: Record<string, unknown> };
/** The account itself remembers that it has no password yet (no_password, see saveGuest), so it is known on every device. */
export const saveStep = (u: User | null | undefined): SaveStep =>
  !u ? 'saved' : u.is_anonymous ? (u.new_email ? 'letter' : 'guest') : u.user_metadata?.no_password ? 'password' : 'saved';

/** Which "Save your hero" card is due (SaveCard.svelte): 0 none, 3 (iPhone: Safari forgets a guest after a week away), 5 and 10 for the levels, 11 for a password that is still missing. */
export const saveDue = (step: SaveStep, level: number, ios = false): number => step === 'saved' ? 0 : step === 'password' ? 11 : level >= 10 ? 10 : level >= 5 ? 5 : ios && level >= 3 ? 3 : 0;

/** The account in the text the Supabase client keeps on the device, or null when there is none. */
export function keptUser(text: string | null): Kept | null {
  try {
    const s = JSON.parse(text ?? 'null') as { refresh_token?: string; access_token?: string; expires_at?: number; user?: User } | null;
    if (!s?.refresh_token) return null;
    const c = claims(s.access_token);
    const id = s.user?.id ?? c?.sub;
    const guest = (s.user?.is_anonymous ?? c?.is_anonymous) === true;
    return id ? { id, guest, step: guest ? saveStep({ ...s.user, is_anonymous: true }) : saveStep(s.user), until: (s.expires_at ?? 0) * 1000 } : null;
  } catch {
    return null;
  }
}

function claims(jwt: string | undefined): { sub?: string; is_anonymous?: boolean } | null {
  try {
    const part = jwt!.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
    return JSON.parse(atob(part)) as { sub?: string; is_anonymous?: boolean };
  } catch {
    return null;
  }
}

/**
 * v0.42.6: the game has moved to another project of Supabase (docs/RELEASES.md, "Backups"; `from`: the reference of the old one). A device keeps its login
 * under the name of the project, so it takes the new name, once. The new project knows it from the backup; the token is renewed at its first use.
 */
export function bringLogin(store: { get(k: string): string | null; set(k: string, v: string): void; del(k: string): void }, from: string | undefined, key: string) {
  const old = `sb-${from}-auth-token`, text = from && old !== key ? store.get(old) : null;
  if (!text) return;
  try {
    if (!store.get(key)) store.set(key, JSON.stringify({ ...(JSON.parse(text) as object), expires_at: 1 }));
  } catch { /* no login in it */ }
  store.del(old);
}

/** Whether a link with this token may log the device in by itself: nobody is logged in here, or it is the same account (a guest confirming an e-mail). */
export const linkIsOurs = (token: string, kept: Kept | null): boolean => !kept || claims(token)?.sub === kept.id;

/** v0.40.7: what the login server says, in terms of this device. When a login runs out is written in the server's time, and on a
 *  device whose clock is ahead every login looked spent: here it runs from now, by the clock that will be read later. And "too
 *  many requests" for a renewal means "not now", not "never": as a 503 the client tries again later and keeps the login. */
export async function loginAnswer(url: string, res: Response): Promise<Response> {
  if (!/\/auth\/v1\/(token|signup)\b/.test(url)) return res;
  if (res.status === 429 && url.includes('grant_type=refresh_token')) return new Response('{"message":"Too many requests"}', { status: 503, headers: { 'content-type': 'application/json' } });
  if (!res.ok) return res;
  const text = await res.text();
  const headers = new Headers(res.headers);
  headers.delete('content-length');
  headers.delete('content-encoding');
  let out = text;
  try {
    const s = JSON.parse(text) as { expires_in?: number; expires_at?: number };
    if (s.expires_in) out = JSON.stringify({ ...s, expires_at: Math.floor(Date.now() / 1000) + s.expires_in });
  } catch { /* no login in it */ }
  return new Response(out, { status: res.status, statusText: res.statusText, headers });
}
