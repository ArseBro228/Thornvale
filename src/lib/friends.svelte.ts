// v0.19.7: friends and the block list. The server keeps both lists (friends_state); online status comes from
// the list of who is online (game.online) and, for heroes not on it, from when the server last saw them.
import { store } from './store';
import { supabase } from './supabase';
import { game, toast, refreshParty } from './game.svelte';
import { errText } from './logtext.svelte';
import { __t } from './i18n/index.svelte';

export interface FriendCard {
  id: string;
  name: string;
  level: number;
  class: string | null;
  race: string | null;
  online: boolean;
  seen_at: string | null;
  zone: string | null;
  zone_name: string | null;
  land: string | null;
  guild: string | null;
  guild_name: string | null;
  guild_color: string | null;
  since?: string;
  at?: string;
}

export const friends = $state({
  loaded: false,
  list: [] as FriendCard[],
  incoming: [] as FriendCard[],
  outgoing: [] as FriendCard[],
  blocked: [] as { id: string; name: string; at: string }[],
  max: 100,
  /** Show a notice when a friend comes online (Settings). */
  notices: store.get('tv-friend-notices') !== 'off',
});

export function setFriendNotices(on: boolean) {
  friends.notices = on;
  store.set('tv-friend-notices', on ? 'on' : 'off');
}

export async function loadFriends() {
  if (!game.me) return;
  const { data, error } = await supabase.rpc('friends_state');
  if (error || !data) return false;
  friends.list = data.friends ?? [];
  friends.incoming = data.incoming ?? [];
  friends.outgoing = data.outgoing ?? [];
  friends.blocked = data.blocked ?? [];
  friends.max = data.max ?? 100;
  friends.loaded = true;
}

async function call<T>(fn: string, args: Record<string, unknown>, ok?: string): Promise<T | null> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    if (ok) toast(ok);
    await loadFriends();
    return (data ?? true) as T;
  } finally {
    game.busy = false;
  }
}

export async function addFriend(name: string) {
  const n = name.trim();
  if (!n) return false;
  const r = await call<string>('friend_add', { p_name: n });
  if (r === 'friends') toast(__t('{0} is now your friend.', [n]));
  else if (r) toast(__t('Friend request sent to {0}.', [n]));
  return !!r;
}
export const answerFriend = (f: FriendCard, accept: boolean) =>
  call('friend_answer', { p_from: f.id, p_accept: accept }, accept ? __t('{0} is now your friend.', [f.name]) : undefined);
export const cancelFriend = (f: FriendCard) => call('friend_cancel', { p_to: f.id });
export const removeFriend = (f: FriendCard) => call('friend_remove', { p_friend: f.id }, __t('{0} is no longer your friend.', [f.name]));
export const blockHero = (name: string) => call('block_hero', { p_name: name.trim() }, __t('{0} is blocked.', [name.trim()]));
export const unblockHero = (id: string, name: string) => call('unblock_hero', { p_id: id }, __t('{0} is no longer blocked.', [name]));

export async function inviteFriend(f: FriendCard) {
  if (await call('party_invite', { p_name: f.name }, __t('Party invite sent to {0}.', [f.name]))) await refreshParty();
}

export const isOnline = (f: FriendCard) => game.online.includes(f.name) || f.online;
export const isFriend = (id: string) => friends.list.some((f) => f.id === id);
export const isBlockedName = (name: string | null | undefined) => !!name && friends.blocked.some((b) => b.name === name);

// Friends coming online: compare the list with the last one we saw. (An empty one was not loaded yet: you are on it yourself.)
let seenOnline: Set<string> | null = null;
export function noticeOnline(names: string[]) {
  if (!names.length) return;
  const now = new Set(names);
  if (seenOnline && friends.notices && friends.loaded) {
    for (const f of friends.list) if (now.has(f.name) && !seenOnline.has(f.name)) toast(__t('{0} is online.', [f.name]));
  }
  if (friends.loaded) seenOnline = now;
}
