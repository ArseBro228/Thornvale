// v0.9.1: chat channels. Global/System come from chat_messages (game.chat), Guild from guild_chat
// (guild.chat), Party from party_chat and the two admin channels from admin_chat (loaded here).
import type { RealtimeChannel } from '@supabase/supabase-js';
import { errText } from './logtext.svelte';
import { supabase } from './supabase';
import { toast } from './game.svelte';
import type { ChatMessage } from './types';

export type Channel = 'global' | 'guild' | 'guildsys' | 'party' | 'system' | 'admin' | 'adminsys';

export const CHANNELS: { id: Channel; label: string; short: string; icon: string; color: string; admin?: boolean }[] = [
  { id: 'global', label: 'Global', short: 'Global', icon: '🌍', color: '#d8d2c4' },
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
  admin: [] as ChatMessage[],
  adminsys: [] as ChatMessage[],
  /** Unread lines in all channels (set by Chat.svelte), for the button that reopens a hidden chat. */
  unreadTotal: 0,
});

export function openChannel(c: Channel) {
  chat.channel = c;
  localStorage.setItem('tv-chat-channel', c);
}

const SEL = 'id, author, kind, body, created_at';

let partyFor: number | null = null;
let partyCh: RealtimeChannel | null = null;
export async function watchParty(pid: number | null) {
  if (pid === partyFor) return;
  partyFor = pid;
  chat.party = [];
  if (partyCh) void supabase.removeChannel(partyCh);
  partyCh = null;
  if (!pid) return;
  const { data, error } = await supabase.from('party_chat').select(SEL).eq('party_id', pid).order('id', { ascending: false }).limit(80);
  if (error) return; // older database without party chat
  chat.party = ((data ?? []) as ChatMessage[]).reverse();
  partyCh = supabase
    .channel(`party-${pid}`)
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'party_chat', filter: `party_id=eq.${pid}` }, (p) => {
      chat.party = [...chat.party.slice(-149), p.new as ChatMessage];
    })
    .subscribe();
}

let adminOn = false;
let adminCh: RealtimeChannel | null = null;
export async function watchAdmin(on: boolean) {
  if (on === adminOn) return;
  adminOn = on;
  if (adminCh) void supabase.removeChannel(adminCh);
  adminCh = null;
  chat.admin = [];
  chat.adminsys = [];
  if (!on) return;
  const [a, s] = await Promise.all([
    supabase.from('admin_chat').select(SEL).eq('kind', 'player').order('id', { ascending: false }).limit(80),
    supabase.from('admin_chat').select(SEL).eq('kind', 'system').order('id', { ascending: false }).limit(80),
  ]);
  if (a.error) return;
  chat.admin = ((a.data ?? []) as ChatMessage[]).reverse();
  chat.adminsys = ((s.data ?? []) as ChatMessage[]).reverse();
  adminCh = supabase
    .channel('admin-chat')
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'admin_chat' }, (p) => {
      const m = p.new as ChatMessage;
      if (m.kind === 'system') {
        chat.adminsys = [...chat.adminsys.slice(-149), m];
      } else {
        chat.admin = [...chat.admin.slice(-149), m];
      }
    })
    .subscribe();
}

async function say(fn: string, body: string) {
  const { error } = await supabase.rpc(fn, { p_body: body });
  if (error) {
    toast(errText(error), 'error');
    return false;
  }
  return true;
}
export const partySay = (b: string) => say('party_say', b);
export const adminSay = async (b: string) => {
  const ok = await say('admin_say', b);
  // No realtime on some setups: reload so your own line shows.
  if (ok && !adminCh) await watchAdmin(true);
  return ok;
};
