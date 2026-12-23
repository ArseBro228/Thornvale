// "Robbery at Sea": the ships of other players that the lookout sees, asked for every quarter of a minute while the sea chart is open.
import { supabase } from './supabase';
import { __t, trObj } from './i18n/index.svelte';
import { serverNow } from './game.svelte';
import { atSea, myShip, shipAt, type Ship } from './ships.svelte';

/** Why it may not be attacked (sea_rob_no on the server). */
export type RobNo = 'busy' | 'empty' | 'guild' | 'party' | 'calm' | 'again' | 'low' | 'asleep';
export interface Sail extends Pick<Ship, 'id' | 'name' | 'hull' | 'build' | 'parts' | 'state' | 'water' | 'to_water' | 'from' | 'started_at' | 'arrives_at'> {
  /** in which water it is now */ at: number; captain: string; captain_id: string; level: number; class: string | null; guild: string | null; aboard: number; awake: number;
  wanted: boolean; bounty: number; /** at war with the hero's guild */ war: boolean; /** how strong the own ship is beside it (1 = equal) */ worth: number | null;
  no: RobNo | null; /** an attack makes the captain Wanted */ crime: boolean; /** far below the hero: nothing to win */ gank: boolean;
}
let raw = $state.raw<Sail[]>([]);
export const sails = { get all(): Sail[] { return raw; } };

let asking = false;
export async function loadSails() {
  if (asking) return;
  if (!atSea() && !myShip()) { raw = []; return; }
  asking = true;
  try {
    const { data, error } = await supabase.rpc('sea_ships');
    if (!error) raw = (data ?? []) as Sail[];
  } finally { asking = false; }
}
let watching = 0, timer: ReturnType<typeof setInterval> | undefined;
/** Keeps the list fresh for as long as somebody looks at the sea; call what it returns when they stop. */
export function watchSails(): () => void {
  if (++watching === 1) { void loadSails(); timer = setInterval(() => { if (!document.hidden) void loadSails(); }, 15000); }
  return () => { if (--watching === 0) clearInterval(timer); };
}
/** Where it is on the chart, in miles. */
export const sailAt = (s: Sail, now = serverNow()) => shipAt(s as unknown as Ship, now);

export const ROB_NO: Record<RobNo, string> = trObj({
  busy: 'It is in a battle already.', empty: 'Nobody is aboard. An empty ship is left alone.', guild: 'The captain is in your guild.', party: 'The captain is in your party.',
  calm: 'It was beaten a short while ago and is left alone.', again: 'You have attacked it within the last hour.', low: 'The watch protects captains so far below your level in home waters.',
  asleep: 'The crew is asleep, and in home waters the watch protects them.',
});
/** What the captain should know before the first shot; null when there is nothing to think about. */
export function robWarning(s: Sail): string | null {
  const out: string[] = [];
  if (s.crime) out.push(__t('Robbery in home waters is a crime: you will be Wanted for 6 hours, a bounty goes on your head, and no harbour will let you in.'));
  if (s.gank) out.push(__t('{0} is far below you: there is nothing to win, and a bounty goes on your head.', [s.captain]));
  if ((s.worth ?? 1) < 0.65) out.push(__t('{0} is much stronger than your ship. If you are beaten, the ship is towed to a port and a part of the cargo is gone.', [s.name]));
  return out.length ? `${out.join(' ')} ${__t('Attack all the same?')}` : null;
}
