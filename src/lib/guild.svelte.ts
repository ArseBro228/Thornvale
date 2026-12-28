import { trObj } from './i18n/index.svelte';
import { errText } from './logtext.svelte';
// Guilds (v0.4.4): founded at a city's Guild hall; asking, joining, roster, requests and guild chat work from anywhere.
import type { RealtimeChannel } from '@supabase/supabase-js';
import { supabase } from './supabase';
import { loadInto } from './loading.svelte';
import { listen, unlisten } from './realtime';
import { game, refresh, toast } from './game.svelte';
import type { ChatMessage } from './types';

/** v0.33.8: the open tab of the Guild page (kept while the game is open). */
export type GuildTab = 'guild' | 'stores' | 'diplomacy' | 'hall';
export const guildView = $state({ tab: 'guild' as GuildTab });

export type GuildRank = 'leader' | 'officer' | 'member';

export interface Guild {
  id: string;
  name: string;
  tag: string;
  motto: string;
  color: string;
  open: boolean;
  founded_in: string | null;
  created_at: string;
  /** Gold for buildings and garrisons (v0.4.6). */
  treasury?: number;
  /** v0.20.0: the kingdom it serves, or independent. */
  side?: string | null;
  independent?: boolean;
  side_changed_at?: string | null;
  free_independence_until?: string | null;
}

export interface GuildListing {
  id: string;
  name: string;
  tag: string;
  motto: string;
  color: string;
  open: boolean;
  members: number;
  max_members: number;
  leader: string | null;
  leader_name?: string | null;
  avg_level: number | null;
  lands: string[];
  created_at: string;
  side?: string | null;
  independent?: boolean;
  /** v0.43.0: the day somebody of it was here last ("2026-12-28"). */
  seen?: string | null;
}

export interface GuildMember {
  id: string;
  name: string;
  level: number;
  class: string | null;
  rank: GuildRank;
  joined_at: string;
  side?: string | null;
  /** v0.43.0: the day this hero was here last. */
  seen_at?: string | null;
}

export interface GuildRequest {
  id: string;
  name: string;
  hero_name?: string;
  level: number;
  class: string | null;
  created_at: string;
}

/** v0.40.6: guilds that invite this hero. They come with the guild, wherever the hero stands. */
export interface InviteToGuild { guild_id: string; name: string; tag: string; color: string; motto: string; members: number; by: string; /** v0.43.0: the same hero; under this key the name stays as the player chose it, whatever the language */ hero_name?: string; at: string }

export interface MyGuild {
  guild: Guild | null;
  rank?: GuildRank;
  found_cost: number;
  found_level: number;
  max_members: number;
  members?: GuildMember[];
  requests?: GuildRequest[];
  lands?: { id: string; name: string; since: string | null }[];
  my_requests: { guild_id: string; name: string; tag: string; created_at: string; /** v0.43.0: then it falls away */ until?: string }[];
  invites?: InviteToGuild[];
  /** v0.20.0: what breaking away costs now (0 while free), and when an independent guild may swear to a kingdom. */
  independence_cost?: number;
  rejoin_at?: string | null;
}

export const guild = $state({
  /** null until loaded */
  mine: null as MyGuild | null,
  list: [] as GuildListing[],
  /** The list came at least once: an empty one means that there are no guilds. */
  listed: false,
  chat: [] as ChatMessage[],
  /** Which chat the side panel shows. */
  chatView: 'world' as 'world' | 'guild',
  unread: 0,
});


let chatFor: string | null = null;
let channel: RealtimeChannel | null = null;

export async function loadGuild() {
  await loadInto<MyGuild | null>('my_guild', async (d) => {
    guild.mine = d ?? null;
    const gid = guild.mine?.guild?.id ?? null;
    if (gid !== chatFor) await watchChat(gid);
  });
}

export async function loadGuildList(search = '') {
  const { data, error } = await supabase.rpc('guild_list', { p_search: search });
  if (!error) { guild.list = (data ?? []) as GuildListing[]; guild.listed = true; }
}

async function watchChat(gid: string | null) {
  chatFor = gid;
  guild.chat = [];
  guild.unread = 0;
  unlisten(channel);
  channel = null;
  if (!gid) {
    guild.chatView = 'world';
    return;
  }
  // v0.10.3: talk and guild system messages are loaded apart, so neither crowds out the other.
  const load = async () => {
    const q = (sys: boolean) => {
      const b = supabase.from('guild_chat').select('id, author, kind, body, created_at, character_id').eq('guild_id', gid);
      return (sys ? b.eq('kind', 'system') : b.neq('kind', 'system')).order('id', { ascending: false }).limit(80);
    };
    const [talk, sys] = await Promise.all([q(false), q(true)]);
    if (chatFor !== gid || talk.error || sys.error) return;   // v0.39.8: a lost answer does not empty the chat
    guild.chat = [...((talk.data ?? []) as ChatMessage[]), ...((sys.data ?? []) as ChatMessage[])].sort((a, b) => a.id - b.id);
  };
  await load();
  // v0.20.1: Broadcast (see realtime.ts).
  channel = listen(`tv:guild:${gid}`, {
    chat: (p) => {
      const m = p as unknown as ChatMessage;
      if (guild.chat.some((x) => x.id === m.id)) return;
      guild.chat = [...guild.chat.slice(-299), m];
      if (guild.chatView !== 'guild') guild.unread++;
      // Someone joined, left or changed rank: the roster may have changed.
      if (m.kind === 'system') void loadGuild();
    },
    chat_del: (p) => {
      const ids = new Set((p.ids as number[]) ?? []);
      guild.chat = guild.chat.filter((x) => !ids.has(x.id));
    },
  }, () => void load());
}

export function stopGuild() {
  unlisten(channel);
  channel = null;
  chatFor = null;
  guild.mine = null;
  guild.chat = [];
}

async function call<T>(fn: string, args: Record<string, unknown> = {}, ok?: string): Promise<T | null> {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    if (ok) toast(ok);
    await Promise.all([loadGuild(), refresh()]);
    return (data ?? true) as T;
  } finally {
    game.busy = false;
  }
}

export const foundGuild = (name: string, tag: string, motto: string) =>
  call<string>('guild_found', { p_name: name, p_tag: tag, p_motto: motto }, `You founded ${name}.`);
export async function askToJoin(g: GuildListing) {
  const r = await call<string>('guild_request', { p_guild: g.id });
  if (r === 'joined') toast(`You joined ${g.name}.`);
  else if (r) toast(`You asked to join ${g.name}. An officer will answer.`);
  void loadGuildList();
}
export const withdrawRequest = (id: string) => call('guild_withdraw', { p_guild: id }, 'Request withdrawn.');
export const answerRequest = (id: string, accept: boolean) => call('guild_answer', { p_char: id, p_accept: accept });
export const leaveGuild = () => call('guild_leave', {}, 'You left the guild.');
export const kickMember = (id: string) => call('guild_kick', { p_char: id });
export const setRank = (id: string, rank: GuildRank) => call('guild_set_rank', { p_char: id, p_rank: rank });
export const disbandGuild = () => call('guild_disband', {}, 'The guild is disbanded.');
export const declareIndependence = () => call('guild_declare_independence', {}, 'Your guild is independent.');
export const joinKingdom = () => call('guild_join_kingdom', {}, 'Your guild serves the crown again.');
export const guildSettings = (motto: string | null, open: boolean | null, color: string | null) =>
  call('guild_settings', { p_motto: motto, p_open: open, p_color: color }, 'Saved.');

export async function guildSay(body: string): Promise<boolean> {
  const { error } = await supabase.rpc('guild_say', { p_body: body });
  if (error) {
    toast(errText(error), 'error');
    return false;
  }
  return true;
}

export const RANK_NAMES: Record<GuildRank, string> = trObj({ leader: 'Leader', officer: 'Officer', member: 'Member' });
