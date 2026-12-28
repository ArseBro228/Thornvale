// v0.9.1: chat channels. Global/System come from chat_messages (game.chat), Guild from guild_chat
// (guild.chat), Party from party_chat and the two admin channels from admin_chat (loaded here).
// v0.31.6: Location (place_chat): heard only by the heroes who stand in the same place.
import { store } from './store';
import type { RealtimeChannel } from '@supabase/supabase-js';
import { errText } from './logtext.svelte';
import { __t } from './i18n/index.svelte';
import { supabase } from './supabase';
import { game, loadChatStatus, toast, serverNow } from './game.svelte';
import { listen, unlisten } from './realtime';
import { supportNews } from './support.svelte';
import { errorCode } from './textcodes';
import type { ChatMessage } from './types';

export type Channel = 'global' | 'place' | 'guild' | 'guildsys' | 'party' | 'system' | 'admin' | 'adminsys';

export const CHANNELS: { id: Channel; label: string; short: string; icon: string; color: string; admin?: boolean }[] = [
  { id: 'global', label: 'Global', short: 'Global', icon: '🌍', color: '#d8d2c4' },
  { id: 'place', label: 'Location', short: 'Location', icon: '📍', color: '#e0a96d' },
  { id: 'guild', label: 'Guild', short: 'Guild', icon: '🛡', color: '#7fb069' },
  { id: 'guildsys', label: 'Guild System Messages', short: 'Guild sys', icon: '🏰', color: '#a3c48a' },
  { id: 'party', label: 'Party', short: 'Party', icon: '⚔', color: '#5b9bd5' },
  { id: 'system', label: 'System', short: 'System', icon: '📣', color: '#c9a14a' },
  { id: 'admin', label: 'Admin', short: 'Admin', icon: '🔑', color: '#ef5a5a', admin: true },
  { id: 'adminsys', label: 'Admin System', short: 'Adm. sys', icon: '⚙', color: '#e8973a', admin: true },
];

export const chat = $state({
  channel: (store.get('tv-chat-channel') as Channel) || 'global',
  party: [] as ChatMessage[],
  /** Location chat: the lines of the place the hero stands in, and whether they have been loaded. */
  place: [] as ChatMessage[],
  placeReady: false,
  admin: [] as ChatMessage[],
  adminsys: [] as ChatMessage[],
  /** Unread lines in all channels (set by Chat.svelte), for the button that reopens a hidden chat. */
  unreadTotal: 0,
});

export function openChannel(c: Channel) {
  chat.channel = c;
  store.set('tv-chat-channel', c);
}

const SEL = 'id, author, kind, body, created_at, character_id', SEL_SHOWN = 'id, author, kind, body, created_at, character_id, shown';

/** Adds a broadcast line to a list unless it is there already (a reload can race the broadcast). */
export function pushLine(list: ChatMessage[], m: ChatMessage, keep = 150): ChatMessage[] {
  return list.some((x) => x.id === m.id) ? list : [...list.slice(-(keep - 1)), m];
}
/** v0.42.0: a line in the System channel that only this hero sees, until the page is loaded anew: what went by without an answer
    (an invitation). `body` is in the player's language already. */
let ownId = 0;
export function ownLine(body: string) {
  game.chat = pushLine(game.chat, { id: --ownId, author: '', kind: 'system', body, created_at: new Date(serverNow()).toISOString(), character_id: null });
}
const dropIds = (list: ChatMessage[], p: Record<string, unknown>) => {
  const ids = new Set((p.ids as number[]) ?? []);
  return list.filter((x) => !ids.has(x.id));
};

let partyFor: number | null = null;
let partyCh: RealtimeChannel | null = null;
/** Asks once more after a while when an answer did not come. */
async function twice(load: () => Promise<unknown>) {
  if ((await load()) === false) setTimeout(() => void load(), 4000);
}
async function loadParty(pid: number) {
  const { data, error } = await supabase.from('party_chat').select(SEL_SHOWN).eq('party_id', pid).order('id', { ascending: false }).limit(80);
  if (partyFor !== pid) return;
  if (error) return false;
  chat.party = ((data ?? []) as ChatMessage[]).reverse();
}
export async function watchParty(pid: number | null) {
  if (pid === partyFor) return;
  partyFor = pid;
  chat.party = [];
  unlisten(partyCh);
  partyCh = null;
  if (!pid) return;
  // v0.20.1: Broadcast (see realtime.ts). v0.39.8: listened to whether or not the history came, and asked for a second time
  // when it did not: one lost answer used to silence the channel for the whole visit.
  await twice(() => loadParty(pid));
  if (partyFor !== pid || partyCh) return;
  partyCh = listen(`tv:party:${pid}`, {
    chat: (m) => (chat.party = pushLine(chat.party, m as unknown as ChatMessage)),
    chat_del: (m) => (chat.party = dropIds(chat.party, m)),
  }, () => void loadParty(pid));
}

// v0.31.6: Location chat. The channel follows the hero: a new place, a new room.
let placeFor: string | null = null;
let placeCh: RealtimeChannel | null = null;
async function loadPlace(zone: string) {
  // Lines of the last two hours: what was said here before you came, but not yesterday's talk.
  const since = new Date(serverNow() - 2 * 3600 * 1000).toISOString();
  const { data, error } = await supabase.from('place_chat').select(SEL_SHOWN).eq('zone', zone).gte('created_at', since).order('id', { ascending: false }).limit(80);
  if (placeFor !== zone) return;
  if (error) return false;
  chat.place = ((data ?? []) as ChatMessage[]).reverse();
  chat.placeReady = true;
}
export async function watchPlace(zone: string | null) {
  if (zone === placeFor) return;
  placeFor = zone;
  chat.place = [];
  chat.placeReady = false;
  unlisten(placeCh);
  placeCh = null;
  if (!zone) return;
  await twice(() => loadPlace(zone));
  if (placeFor !== zone || placeCh) return;
  placeCh = listen(`tv:place:${zone}`, {
    chat: (m) => (chat.place = pushLine(chat.place, m as unknown as ChatMessage)),
    chat_del: (m) => (chat.place = dropIds(chat.place, m)),
  }, () => void loadPlace(zone));
}

let adminOn = false;
let adminCh: RealtimeChannel | null = null;
async function loadAdmin() {
  const [a, s] = await Promise.all([
    supabase.from('admin_chat').select(SEL).eq('kind', 'player').order('id', { ascending: false }).limit(80),
    supabase.from('admin_chat').select(SEL).eq('kind', 'system').order('id', { ascending: false }).limit(80),
  ]);
  if (a.error || s.error) return false;
  if (!adminOn) return;
  chat.admin = ((a.data ?? []) as ChatMessage[]).reverse();
  chat.adminsys = ((s.data ?? []) as ChatMessage[]).reverse();
}
export async function watchAdmin(on: boolean) {
  if (on === adminOn) return;
  adminOn = on;
  unlisten(adminCh);
  adminCh = null;
  chat.admin = [];
  chat.adminsys = [];
  if (!on) return;
  supportNews();   // v0.41.1: how many wait for an answer; the news of it comes on the same topic
  await twice(loadAdmin);
  if (!adminOn || adminCh) return;
  adminCh = listen('tv:admin', {
    chat: (p) => {
      const m = p as unknown as ChatMessage;
      if (m.kind === 'system') chat.adminsys = pushLine(chat.adminsys, m);
      else chat.admin = pushLine(chat.admin, m);
    },
    support: supportNews,
  }, () => { void loadAdmin(); supportNews(); });
}

async function say(fn: string, body: string, item?: number) {
  const { error } = await supabase.rpc(fn, { p_body: body, ...(item ? { p_item: item } : {}) });
  if (error) {
    toast(errText(error), 'error');
    if (errorCode(error)?.startsWith('e_muted')) void loadChatStatus();
    return false;
  }
  return true;
}
export const partySay = (b: string, item?: number) => say('party_say', b, item);
export const placeSay = (b: string, item?: number) => say('place_say', b, item);
export const adminSay = (b: string) => say('admin_say', b);

// ---------------------------------------------------------------------------
// v0.20.1: reports and moderation from the chat panel
// ---------------------------------------------------------------------------

/** Channels whose lines can be reported and moderated, and the server's name for them. */
export const MOD_CHANNEL: Partial<Record<Channel, 'global' | 'guild' | 'party' | 'place'>> = { global: 'global', guild: 'guild', party: 'party', place: 'place' };

async function rpc(fn: string, args: Record<string, unknown>, ok?: string) {
  const { data, error } = await supabase.rpc(fn, args);
  if (error) {
    toast(errText(error), 'error');
    return { ok: false, data: null };
  }
  if (ok) toast(ok);
  return { ok: true, data };
}

export const reportLine = (channel: string, id: number, reason: string) =>
  rpc('report_chat', { p_channel: channel, p_id: id, p_reason: reason }, __t('Thanks. The admins will look at it.'));

export const modDelete = (channel: string, id: number) => rpc('admin_mod_delete', { p_channel: channel, p_id: id }, __t('Message deleted.'));

export async function modSanction(heroId: string, name: string, kind: 'warn' | 'mute' | 'ban', minutes: number | null, reason: string, purge = false) {
  const done = kind === 'warn' ? __t('{0} was warned.', [name]) : kind === 'mute' ? __t('{0} is muted.', [name]) : __t('{0} is banned.', [name]);
  return rpc('admin_mod_sanction', { p_char: heroId, p_kind: kind, p_minutes: minutes, p_reason: reason, p_purge: purge }, done);
}

/** Marks your moderation notices as seen. */
export async function noticesSeen() {
  await supabase.rpc('chat_notices_seen');
  await loadChatStatus();
}
