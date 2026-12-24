// v0.40.2: what a player can do with the account itself (Settings, "Your account and data"; migration 0309): take the data along,
// change the e-mail address, delete everything.
import { alert, confirm, prompt } from './ask.svelte';
import { authErrText, game, signOut, toast } from './game.svelte';
import { forgetLogin, supabase } from './supabase';
import { errText } from './logtext.svelte';
import { errorCode, noFunction } from './textcodes';

const old = 'The server has not been updated for this version yet. Try again in a few minutes.';

/** Saves everything stored about the player as a file. */
export async function takeData() {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc('export_my_data');
    if (error) return toast(noFunction(error) ? old : errText(error), 'error');
    const at = URL.createObjectURL(new Blob([JSON.stringify(data, null, 2)], { type: 'application/json' }));
    const a = document.createElement('a');
    a.href = at;
    a.download = `thornvale-${game.me?.character.name ?? 'account'}-${new Date().toISOString().slice(0, 10)}.json`;
    a.click();
    setTimeout(() => URL.revokeObjectURL(at), 60_000);
    toast('Your file is ready. Look in your downloads.');
  } finally {
    game.busy = false;
  }
}

/** Deletes the account after the name of the hero was typed (without a hero: after a Yes). */
export async function deleteAccount() {
  const name = game.me?.character.name ?? (game.banned ? '?' : null);
  let typed: string | null = null;
  if (name) {
    typed = await prompt('Your hero, everything they own and your account are deleted at once and for good. Nobody can bring them back. Type the name of your hero to go on.', '', true);
    if (!typed?.trim()) return;
  } else if (!(await confirm('Your account is deleted at once and for good. Go on?', { yes: 'Delete', danger: true }))) return;
  game.busy = true;
  const { error } = await supabase.rpc('delete_my_account', { p_name: typed });
  game.busy = false;
  // "Not signed in": an earlier try went through and its answer was lost on the way.
  if (error && errorCode(error) !== 'e_not_signed_in') return toast(noFunction(error) ? old : errText(error), 'error');
  forgetLogin();
  await alert('Your account is deleted. Farewell, and thank you for playing.');
  await signOut();
}

/**
 * Asks for another e-mail address. The login service answers with the address it has now, and with the one that waits for its
 * letter. A saved account always gets letters, also where new players need none; to both addresses, unless the project says otherwise.
 */
export async function changeEmail(email: string): Promise<boolean> {
  email = email.trim();
  if (email.toLowerCase() === game.session?.user.email?.toLowerCase()) {
    toast('That is your address already.', 'error');
    return false;
  }
  game.busy = true;
  try {
    const { data, error } = await supabase.auth.updateUser({ email }, { emailRedirectTo: window.location.origin });
    if (error) throw error;
    if (data.user?.email?.toLowerCase() === email.toLowerCase()) {
      await supabase.auth.refreshSession();
      toast('Your new address is saved.');
    } else toast('Letters are on their way. Your old address holds until you open the links in them.');
    return true;
  } catch (e) {
    toast(authErrText(e), 'error');
    return false;
  } finally {
    game.busy = false;
  }
}

/** Asks whether the letters were opened: that may have been on another device. */
export async function checkEmail() {
  game.busy = true;
  const { data, error } = await supabase.auth.refreshSession();
  game.busy = false;
  if (error) toast(authErrText(error), 'error');
  else if (data.user?.new_email) toast('A link was not opened yet. Look in both mailboxes; a letter can take a few minutes.');
  else toast('Your new address is saved.');
}
