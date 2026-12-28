// v0.42.0: the way in: a guest hero, log in, a new account, a forgotten password, and the short messages at the edge of the screen. Apart
// from the game's state, because the start page (src/Gate.svelte) needs this and nothing else of the game: so whoever comes for the first time
// downloads a quarter of it before the first words stand there.
import { confirm } from './ask.svelte';
import { setBusy } from './busy.svelte';
import { errText } from './errtext';
import { __t } from './i18n/index.svelte';
import { kept, supabase } from './supabase';

export const door = $state({
  /** v0.40.3: why the form was not accepted; it stands in the form until it is sent again or another one is opened. */
  error: null as string | null,
  /** v0.30.8: an email that still has to be confirmed (after signing up or a refused login). */
  unconfirmed: null as string | null,
  /** v0.42.8: what a player has to know before going on: it stands over the form until another one is opened or sent. */
  note: null as string | null,
  toast: null as { text: string; kind: 'error' | 'ok' } | null,
});

export function toast(text: string, kind: 'error' | 'ok' = 'ok') {
  door.toast = { text, kind };
}
/** v0.42.3: the one clock of these messages, whoever wrote them (`game.toast = {…}` too): 3.5 seconds, an error 6. An effect of Toasts.svelte. */
export function toastClock() {
  const t = door.toast;
  if (!t) return;
  const gone = setTimeout(() => { if (door.toast === t) door.toast = null; }, t.kind === 'error' ? 6000 : 3500);
  return () => clearTimeout(gone);
}

let again: () => unknown = () => location.reload();
/** What happens when somebody wants a new hero while this device has a login already: it is tried again. */
export const onKept = (f: () => unknown) => { again = f; };

export async function playAsGuest() {
  // v0.39.8: never a new guest over a hero that is only out of reach.
  if (kept()) return again();
  setBusy(true);
  const { error } = await supabase.auth.signInAnonymously();
  setBusy(false);
  if (error) toast(errText(error), 'error');
}

/** Passwords: 8 to 72 characters (72 is the most bcrypt uses). */
export function passwordProblem(pw: string): string | null {
  if (pw.length < 8) return 'Use at least 8 characters for your password.';
  if (pw.length > 72) return 'Use at most 72 characters for your password.';
  return null;
}

export function authErrText(e: unknown): string {
  // The login service says this with status 500, which errText takes for a busy server.
  if (/error sending|not authorized/i.test(String((e as { message?: unknown } | null)?.message ?? ''))) return 'The letter could not be sent, so nothing was changed. Try again later, or ask us on Discord.';
  const msg = errText(e);
  if (/invalid login credentials/i.test(msg)) return 'Wrong name or password.';
  if (/already (been )?registered|already exists/i.test(msg)) return 'That email already has an account. Log in instead.';
  if (/email not confirmed/i.test(msg)) return 'Confirm your email first: open the link we sent you.';
  if (/rate limit|too many|for security purposes/i.test(msg)) return 'Too many tries. Wait a few minutes and try again.';
  return msg;
}

/** v0.39.8: asks before another login takes the place of a guest hero that is still on this device. */
const mayReplace = async () => !kept()?.guest || await confirm('A guest hero that is not saved is still on this device. If you log in to another account you cannot get back to it. Go on?', { yes: 'Log in', danger: true });

/** Logs in with a hero name or an email, plus a password. Returns true on success. */
export async function logIn(login: string, password: string): Promise<boolean> {
  login = login.trim();
  let email = login;
  if (!(await mayReplace())) return false;
  door.error = door.note = null;
  setBusy(true);
  try {
    if (!login.includes('@')) {
      const { data, error } = await supabase.rpc('login_email', { p_name: login, p_password: password });
      if (error) throw error;
      const r = data as { email?: string; error?: string };
      if (!r.email) {
        door.error = r.error ?? __t('Wrong name or password.');
        return false;
      }
      email = r.email;
    }
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) {
      if (/email not confirmed/i.test(errText(error))) door.unconfirmed = email;
      throw error;
    }
    door.unconfirmed = null;
    return true;
  } catch (e) {
    door.error = authErrText(e);
    return false;
  } finally {
    setBusy(false);
  }
}

/** Makes a new account with an email and password. Your hero name is chosen next. */
export async function signUp(email: string, password: string): Promise<boolean> {
  const bad = passwordProblem(password);
  if (bad) {
    door.error = bad;
    return false;
  }
  if (!(await mayReplace())) return false;
  door.error = door.note = null;
  setBusy(true);
  try {
    const { data, error } = await supabase.auth.signUp({
      email: email.trim(),
      password,
      options: { emailRedirectTo: window.location.origin },
    });
    if (error) throw error;
    if (!data.session) {
      // v0.42.8: with "Confirm email" on, the login service answers a taken address as if the account were new, only
      // with no identities, and sends nothing. Players waited for a letter that was never written.
      if (data.user?.identities?.length === 0) door.note = 'That email already has an account, so no letter was sent. Log in, or press “Forgot your password?”.';
      else door.unconfirmed = email.trim();
      return false;
    }
    return true;
  } catch (e) {
    door.error = authErrText(e);
    return false;
  } finally {
    setBusy(false);
  }
}

/** v0.30.8: sends the confirm-your-email letter again. */
export async function resendConfirmation(email: string) {
  setBusy(true);
  const { error } = await supabase.auth.resend({ type: 'signup', email: email.trim(), options: { emailRedirectTo: window.location.origin } });
  setBusy(false);
  if (error) toast(authErrText(error), 'error');
  else toast('Sent. Check your inbox and your spam folder.');
}

/** Emails a link to set a new password. */
export async function sendPasswordReset(email: string) {
  door.error = null;
  setBusy(true);
  const { error } = await supabase.auth.resetPasswordForEmail(email.trim(), { redirectTo: window.location.origin });
  setBusy(false);
  if (error) door.error = authErrText(error);
  else toast('If that email has an account, a link to set a new password is on its way. Check your spam folder too.');
}
