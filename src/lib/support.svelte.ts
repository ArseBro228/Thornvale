// v0.41.1: the private line to the administration (migration 0318). A player has one, and it works for a muted or banned hero
// too; admins see all of them in the admin panel, tab Support. "An answer came" and "somebody wrote" are only nudges:
// the words are always asked for.
import { supabase } from './supabase';
import { game, toast } from './game.svelte';
import { errText } from './logtext.svelte';
import { dismiss, notify } from './notify.svelte';
import { __t } from './i18n/index.svelte';

export interface SupportMessage { id: number; /** from the administration */ admin: boolean; /** which admin (admins only) */ by?: string | null; body: string; at: string }
interface Line { messages: SupportMessage[]; new: number; closed: boolean; more: boolean }

export const support = $state({
  open: false,
  loaded: false,
  messages: [] as SupportMessage[],
  closed: false,
  more: false,
  /** What is written and not sent yet: closing the window does not lose it. */
  draft: '',
  /** Answers not seen yet. */
  new: 0,
  /** For admins: how many players wait for an answer, and a number that grows with every piece of news. */
  waiting: 0,
  news: 0,
});

/** What just came goes under what is there; earlier pages that were opened stay. */
export function joinLines(have: SupportMessage[], got: SupportMessage[]): SupportMessage[] {
  if (!got.length) return have;
  // A gap (more than a page came meanwhile): begin again with the newest page.
  if (have.length && have[have.length - 1].id < got[0].id) return got;
  return [...have.filter((m) => m.id < got[0].id), ...got];
}

let told = 0, whose = '', notice = 0;
/** The line of whoever is logged in. Says false when the answer did not come (pulse.ts asks again). */
export async function loadSupport(): Promise<boolean> {
  const user = game.session?.user.id ?? '';
  const { data, error } = await supabase.rpc('support_state');
  if (error || user !== (game.session?.user.id ?? '')) return false;
  const l = data as Line;
  if (user !== whose) { whose = user; told = 0; support.messages = []; support.draft = ''; }
  const fresh = support.messages.length === 0;
  support.messages = joinLines(support.messages, l.messages);
  if (fresh || support.messages.length === l.messages.length) support.more = l.more;
  support.closed = l.closed;
  support.new = l.new;
  support.loaded = true;
  // Somebody else's login has nothing to do with it, and neither has an answer that is being read.
  if (l.new > told && !support.open && game.me) notice = notify('🛟', __t('The administration has answered you. Open Support to read it.'), 'ok', 12_000);
  told = l.new;
  return true;
}

export async function earlierSupport() {
  const first = support.messages[0]?.id;
  if (!first) return;
  const { data, error } = await supabase.rpc('support_state', { p_before: first });
  if (error) return void toast(errText(error), 'error');
  support.messages = [...(data as Line).messages, ...support.messages];
  support.more = (data as Line).more;
}

/** The player looks at the line: its answers are no longer new. */
export async function seenSupport() {
  const last = support.messages[support.messages.length - 1]?.id;
  if (!support.new || !last) return;
  support.new = told = 0;
  dismiss(notice); // on a phone it would lie over the head of the window
  await supabase.rpc('support_seen', { p_id: last });
}

export async function writeSupport(body: string): Promise<boolean> {
  const { error } = await supabase.rpc('support_say', { p_body: body });
  if (error) { toast(errText(error), 'error'); return false; }
  await loadSupport();
  return true;
}

/** For admins: how many players wait for an answer. */
export async function countWaiting() {
  const { data, error } = await supabase.rpc('admin_support_waiting');
  if (!error) support.waiting = Number(data) || 0;
}
/** News on the admins' topic (chat.svelte.ts listens to it): a player wrote, or another admin answered. No payload = something may have been missed. */
export function supportNews(p?: Record<string, unknown>) {
  support.news++;
  void countWaiting();
  if (p?.fresh && p.hero !== game.me?.character.id) notify('🛟', __t('{0} wrote to support.', [String(p.name ?? '')]), 'ok', 12_000);
}
