// v0.17.7: the server sends only the new lines of a fight log. These helpers glue them onto the
// lines the client already has. Kept free of Svelte and Supabase so they are easy to test.
import type { Battle, BattleLine, PartyFight, PartyState } from './types';

type WithLog = { id: number; log: BattleLine[]; log_from?: number };

/**
 * The full log for `next`, given the version of the same fight the client had before.
 * Returns null when `next` holds only new lines but `prev` cannot supply the older ones
 * (a different fight, or fewer lines than the server assumed): the caller should then ask again in full.
 */
export function joinLog(prev: WithLog | null | undefined, next: WithLog): BattleLine[] | null {
  if (next.log_from == null) return next.log;
  if (!prev || prev.id !== next.id || prev.log.length < next.log_from) return null;
  return prev.log.slice(0, next.log_from).concat(next.log);
}

/** `next` with its full log, or null when it cannot be rebuilt (see joinLog). */
export function withFullLog<T extends WithLog>(prev: WithLog | null | undefined, next: T): T | null {
  const log = joinLog(prev, next);
  if (!log) return null;
  const out = { ...next, log };
  delete out.log_from;
  return out;
}

/**
 * The party fight from a poll with full logs on it and on `mine`. `prevMine` is the client's own
 * battle row for this fight. Returns null when the poll has to be repeated in full.
 */
export function joinPartyFight(prev: PartyFight | null | undefined, next: PartyFight, prevMine: Battle | null | undefined): PartyFight | null {
  const fight = withFullLog(prev, next);
  if (!fight) return null;
  const m = next.mine;
  if (m && (m.log_omitted || m.log_shared)) {
    const log = m.log_shared ? fight.log : prevMine && prevMine.id === m.id ? prevMine.log : [];
    const mine = { ...m, log };
    delete mine.log_omitted;
    delete mine.log_shared;
    fight.mine = mine;
  }
  return fight;
}

/** How many log lines the client has for a fight, to send as p_since. */
export const logLength = (x: { log?: BattleLine[] } | null | undefined) => x?.log?.length ?? 0;

/**
 * v0.38.4: while a fight is on the server leaves the members of the party out ("keep") when nobody joined or left.
 * They are the ones we had, with the health they have in the fight. Null when we do not have them.
 */
export function joinParty(prev: PartyState['party'] | undefined, next: PartyState): PartyState['party'] | null {
  const p = next.party;
  if (!p?.keep) return p;
  if (!prev || prev.id !== p.id) return null;
  const at = new Map((next.fight?.heroes ?? []).filter((h) => h.status === 'active').map((h) => [h.character_id, h]));
  return { ...prev, members: prev.members.map((m) => (at.has(m.id) ? { ...m, hp: at.get(m.id)!.hp, max_hp: at.get(m.id)!.max_hp } : m)) };
}
