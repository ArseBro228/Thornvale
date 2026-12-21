// v0.9.1: chat channels. Global/System come from chat_messages (game.chat), Guild from guild_chat
// (guild.chat), Party from party_chat and the two admin channels from admin_chat (loaded here).
// v0.31.6: Location (place_chat): heard only by the heroes who stand in the same place.
import type { RealtimeChannel } from '@supabase/supabase-js';
import { errText } from './logtext.svelte';
import { __t } from './i18n/index.svelte';
import { supabase } from './supabase';
import { loadChatStatus, toast } from './game.svelte';
import { listen, unlisten } from './realtime';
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
  channel: (localStorage.getItem('tv-chat-channel') as Channel) || 'global',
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
  localStorage.setItem('tv-chat-channel', c);
}

const SEL = 'id, author, kind, body, created_at, character_id';

/** Adds a broadcast line to a list unless it is there already (a reload can race the broadcast). */
export function pushLine(list: ChatMessage[], m: ChatMessage, keep = 150): ChatMessage[] {
  return list.some((x) => x.id === m.id) ? list : [...list.slice(-(keep - 1)), m];
}
const dropIds = (list: ChatMessage[], p: Record<string, unknown>) => {
  const ids = new Set((p.ids as number[]) ?? []);
  return list.filter((x) => !ids.has(x.id));
};

let partyFor: number | null = null;
let partyCh: RealtimeChannel | null = null;
async function loadParty(pid: number) {
  const { data, error } = await supabase.from('party_chat').select(SEL).eq('party_id', pid).order('id', { ascending: false }).limit(80);
  if (error || partyFor !== pid) return false; // older database without party chat
  chat.party = ((data ?? []) as ChatMessage[]).reverse();
  return true;
}
export async function watchParty(pid: number | null) {
  if (pid === partyFor) return;
  partyFor = pid;
  chat.party = [];
  unlisten(partyCh);
  partyCh = null;
  if (!pid) return;
  if (!(await loadParty(pid))) return;
  // v0.20.1: Broadcast (see realtime.ts).
  partyCh = listen(`tv:party:${pid}`, {
    chat: (m) => (chat.party = pushLine(chat.party, m as unknown as ChatMessage)),
    chat_del: (m) => (chat.party = dropIds(chat.party, m)),
  }, () => void loadParty(pid));
}

// v0.31.6: Location chat. The channel follows the hero: a new place, a new room.
let placeFor: string | null = null;
let placeCh: RealtimeChannel | null = null;
let placeMissing = false;
async function loadPlace(zone: string) {
  // Lines of the last two hours: what was said here before you came, but not yesterday's talk.
  const since = new Date(Date.now() - 2 * 3600 * 1000).toISOString();
  const { data, error } = await supabase.from('place_chat').select(SEL).eq('zone', zone).gte('created_at', since).order('id', { ascending: false }).limit(80);
  if (error) { placeMissing = true; return false; } // older database without Location chat
  if (placeFor !== zone) return false;
  chat.place = ((data ?? []) as ChatMessage[]).reverse();
  chat.placeReady = true;
  return true;
}
export async function watchPlace(zone: string | null) {
  if (zone === placeFor || placeMissing) return;
  placeFor = zone;
  chat.place = [];
  chat.placeReady = false;
  unlisten(placeCh);
  placeCh = null;
  if (!zone) return;
  if (!(await loadPlace(zone))) return;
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
  if (a.error) return false;
  chat.admin = ((a.data ?? []) as ChatMessage[]).reverse();
  chat.adminsys = ((s.data ?? []) as ChatMessage[]).reverse();
  return true;
}
export async function watchAdmin(on: boolean) {
  if (on === adminOn) return;
  adminOn = on;
  unlisten(adminCh);
  adminCh = null;
  chat.admin = [];
  chat.adminsys = [];
  if (!on) return;
  if (!(await loadAdmin())) return;
  adminCh = listen('tv:admin', {
    chat: (p) => {
      const m = p as unknown as ChatMessage;
      if (m.kind === 'system') chat.adminsys = pushLine(chat.adminsys, m);
      else chat.admin = pushLine(chat.admin, m);
    },
  }, () => void loadAdmin());
}

async function say(fn: string, body: string) {
  const { error } = await supabase.rpc(fn, { p_body: body });
  if (error) {
    toast(errText(error), 'error');
    if (errorCode(error)?.startsWith('e_muted')) void loadChatStatus();
    return false;
  }
  return true;
}
export const partySay = (b: string) => say('party_say', b);
export const placeSay = (b: string) => say('place_say', b);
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
