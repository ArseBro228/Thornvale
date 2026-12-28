import { trObj } from './i18n/index.svelte';
import { errText } from './logtext.svelte';
// Heroes here, guild invites and PvP (v0.7.2).
import { supabase } from './supabase';
import { onBeat, setHot } from './pulse';
import { screen } from './screen.svelte';
import { game, refresh, refreshParty, toast, serverNow } from './game.svelte';
import { loadGuild } from './guild.svelte';
import { acceptLive, attackLive, pvpPollNow } from './pvp.svelte';

export interface HeroHere {
  id: string;
  name: string;
  /** v0342: the title they wear. */
  title?: string | null;
  level: number;
  class: string | null;
  subclass: string | null;
  action: string | null;
  spot: string | null;
  guild: string | null;
  guild_name: string | null;
  guild_id: string | null;
  guild_color: string | null;
  party: boolean;
  same_party: boolean;
  pvp_wins: number;
  pvp_losses: number;
  /** v0.20.5: open-world PvP. */
  side?: string | null;
  bounty?: number;
  safe_until?: string | null;
  hit_again?: string | null;
  /** v0.26.9: Wanted for robbery, hauling trade goods, riding with an escort. */
  wanted?: boolean;
  /** v0.32.9: their guild is at war with mine (open war): kingdom rules do not protect them. */
  war?: boolean;
  loaded?: boolean;
  escort?: boolean;
}

/** v0.20.5: open-world PvP where you stand. none = safe place, kingdom = enemies only, open = everyone (neutral lands). */
export type PvpArea = 'none' | 'kingdom' | 'open';
export interface PvpHere {
  area: PvpArea;
  ranked: boolean;
  side: string | null;
  safe_until: string | null;
  bounty: number;
  /** v0.26.9: until when you are Wanted for robbery. */
  wanted_until?: string | null;
  level_gap: number;
  gank_gap: number;
}

export type PvpKind = '1v1' | 'party_v_one' | 'party_v_party' | 'siege';

export interface PvpFight {
  id: number;
  kind: PvpKind;
  stake: number;
  status: 'pending' | 'active' | 'done' | 'declined' | 'cancelled' | 'expired';
  /** v0.15.0: fought live, turn by turn (its log is shown in the ring, not here). */
  live?: boolean;
  winner: 'a' | 'b' | 'draw' | null;
  rounds: number | null;
  challenger: string;
  target: string;
  side_a: string;
  side_b: string;
  log: string[];
  result: { name: string; side: 'a' | 'b'; hp: number; max: number }[] | null;
  created_at: string;
  ended_at: string | null;
  expires_at: string;
  mine?: boolean;
}

export interface GuildInvite {
  guild_id: string;
  name: string;
  tag: string;
  by: string;
  at: string;
}

export interface Nearby {
  here: HeroHere[];
  /** v0.39.7: how many stand here in all; `here` holds the first sixty (party and guild first, then by level). */
  here_n?: number;
  guild_invites: GuildInvite[];
  can_invite_guild: boolean;
  challenges: PvpFight[];
  recent: PvpFight[];
  /** v0.15.0: live fights going on where you stand (yours included), and your duel rating. */
  live?: { id: number; side_a: string; side_b: string; round: number; stake: number; mine: boolean }[];
  rating?: number;
  /** v0.12.8: calls for help from fights in this area. */
  help?: HelpCall[];
  pvp?: PvpHere;
}

export interface HelpCall {
  id: number;
  monster: string;
  monster_id: string;
  level: number;
  kind: string;
  hp: number;
  max_hp: number;
  turn: number;
  by: string | null;
  heroes: string[];
  mine: boolean;
}

export const social = $state({
  data: null as Nearby | null,
  /** A finished fight to show in the log window. */
  viewing: null as PvpFight | null,
});

export const KIND_TEXT: Record<PvpKind, string> = trObj({
  '1v1': 'Duel',
  party_v_one: 'Party vs one',
  party_v_party: 'Party vs party',
  siege: 'Battle for the land',
});


let seenDone = new Set<number>();
let nearbyAt = 0;
export async function loadNearby() {
  if (!game.me) return;
  nearbyAt = Date.now();
  const { data, error } = await supabase.rpc('nearby');
  if (error) return;
  const d = data as Nearby;
  // A challenge we sent was answered: show its log once.
  if (social.data) {
    for (const f of d.recent) {
      if (seenDone.has(f.id)) continue;
      seenDone.add(f.id);
      const wasMine = social.data.challenges.some((c) => c.id === f.id && c.mine);
      if (wasMine && !f.live) {
        social.viewing = f;
        void refresh();
      }
    }
  } else {
    seenDone = new Set(d.recent.map((f) => f.id));
  }
  social.data = d;
  heat();
}

let timer: (() => void) | null = null;
let users = 0;
const heat = () => setHot('nearby', timer && screen.map && (social.data?.here_n ?? 0) > 0 ? 15 : 0);
/**
 * Keeps "who is here" fresh while a "Heroes here" panel is on screen. v0.31.1: instead of a timer of its own
 * (a request every 15 s) the question rides in the heartbeat's request, which then comes every 15 s: while somebody else is
 * here and the panel in view. Alone, or behind another tab, the calm heartbeat brings it.
 */
export function watchNearby(): () => void {
  users++;
  // Two panels show this list; the second one to open does not ask again for what just arrived.
  if (Date.now() - nearbyAt > 3000) void loadNearby();
  if (!timer) {
    timer = onBeat(() => void loadNearby());
    heat();
  }
  return () => {
    users--;
    if (users <= 0 && timer) {
      timer();
      timer = null;
      heat();
    }
  };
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
    await loadNearby();
    return (data ?? true) as T;
  } finally {
    game.busy = false;
  }
}

export async function inviteParty(h: HeroHere) {
  if (await call('party_invite_id', { p_char: h.id }, `Party invite sent to ${h.name}.`)) await refreshParty();
}
export const inviteGuild = (h: HeroHere) => call('guild_invite', { p_char: h.id }, `Guild invite sent to ${h.name}.`);
export async function answerGuild(g: GuildInvite, accept: boolean) {
  if (await call('guild_invite_answer', { p_guild: g.guild_id, p_accept: accept }, accept ? `Welcome to ${g.name}!` : undefined)) {
    await Promise.all([loadGuild(), refresh()]);
  }
}
export async function challenge(h: HeroHere, stake: number) {
  const r = await call<number>('pvp_challenge', { p_target: h.id, p_stake: stake }, `Challenge sent to ${h.name}. They have 3 minutes to answer.`);
  void pvpPollNow();
  return r;
}
/** v0.20.5: why I can't attack this hero here (null = I can). Mirrors pvp_attack_check on the server. */
export function attackBlock(h: HeroHere, me: { id: string; level: number; side: string | null }, guildId: string | null, now = serverNow()): string | null {
  const p = social.data?.pvp;
  if (!p || p.area === 'none') return 'Nobody may fight here: this is a safe place';
  if (p.area === 'kingdom' && !h.wanted && !h.war) {
    if (!me.side || !h.side) return 'Heroes who have not chosen a side can only fight in the neutral lands';
    if (me.side === h.side) return `${h.name} serves your own side`;
    if (guildId && h.guild_id === guildId) return `${h.name} is in your guild`;
    if (h.level <= me.level - p.level_gap) return `${h.name} is too far below your level to attack outside the neutral lands`;
  }
  if (h.safe_until && new Date(h.safe_until).getTime() > now) return `${h.name} was beaten a moment ago and cannot be attacked yet`;
  if (h.hit_again && new Date(h.hit_again).getTime() > now) return `You attacked ${h.name} less than 30 minutes ago`;
  return null;
}
export async function attack(h: HeroHere) {
  const ok = await attackLive(h.id);
  await loadNearby();
  return ok;
}
/** v0.26.9: why you cannot rob this hero's caravan right now (null = you can). Mirrors pvp_rob(). */
export function robBlock(h: HeroHere, me: { id: string; level: number }, guildId: string | null, villageHere: boolean, now = serverNow()): string | null {
  const p = social.data?.pvp;
  if (!p || p.area === 'none') return 'Nobody may fight here: this is a safe place';
  if (!h.loaded) return `${h.name} carries no load worth robbing`;
  if (villageHere) return `The village watch is looking. Wait until ${h.name} is out on the road`;
  if (guildId && h.guild_id === guildId) return `${h.name} is in your guild`;
  if (h.level <= me.level - p.level_gap) return `${h.name} is too far below your level to rob`;
  if (h.safe_until && new Date(h.safe_until).getTime() > now) return `${h.name} was beaten a moment ago and cannot be attacked yet`;
  if (h.hit_again && new Date(h.hit_again).getTime() > now) return `You attacked ${h.name} less than 30 minutes ago`;
  return null;
}
export async function rob(h: HeroHere) {
  const ok = await attackLive(h.id, 'pvp_rob');
  await loadNearby();
  return ok;
}
export async function cancelChallenge(id: number) {
  await call('pvp_cancel', { p_id: id });
  void pvpPollNow();
}
export async function declineChallenge(id: number) {
  await call('pvp_decline', { p_id: id });
  void pvpPollNow();
}
/** v0.15.0: accepting opens the live fight in the ring. */
export async function acceptChallenge(id: number) {
  await acceptLive(id);
  await loadNearby();
}

/** v0.12.8: ask everyone in this area to join my fight. */
export async function callForHelp() {
  const r = await call('call_for_help', {}, 'You call for help. Your party, your guild and your friends hear it, and heroes in this area can join you.');
  if (r) await Promise.all([refresh(), refreshParty()]);
  return !!r;
}

/** v0.40.0: a call for help from my party, my guild or a friend, wherever it is. Joining still means standing there. */
export interface FarCall { id: number; by: string; monster: string; level: number; kind: string; zone: string; here: boolean; n: number }
export const helpCalls = $state<{ list: FarCall[]; hidden: number[] }>({ list: [], hidden: [] });
export async function loadHelp() {
  const { data, error } = await supabase.rpc('help_far');   // an older server does not know it: no card
  if (!error) helpCalls.list = (data ?? []) as FarCall[];
}

/** v0.12.8: join a fight someone in this area called help for. */
export async function joinFight(id: number) {
  const r = await call('join_fight', { p_fight: id });
  if (r) await Promise.all([refresh(), refreshParty()]);
  return !!r;
}
