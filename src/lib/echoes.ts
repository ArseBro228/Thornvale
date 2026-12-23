// v0.35.0: the Mimic's Echoes on the client: how many may be worn, what the foe is about to do, and which of your skills would meet it.
// The rules live on the server (0260_mimic.sql, tests/db/mimic.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Battle, MState, Skill } from './types';

/** Slots for common Echoes, for the great one and for hides, by hero level. */
export const echoSlots = (level: number) => 1 + [6, 14, 26].filter((x) => level >= x).length;
export const echoGreatSlots = (level: number) => (level >= 10 ? 1 : 0);
export const hideSlots = (level: number) => [10, 30].filter((x) => level >= x).length;
export const ECHO_SLOT_AT = [1, 6, 14, 26];
export const HIDE_SLOT_AT = [10, 30];

export const isEcho = (s: Pick<Skill, 'scope'>) => s.scope === 'echo';
/** "Echo: Flurry" without its first word, for places that say Echo already. Works on the translated name too. */
export const plainEcho = (name: string) => name.replace(/^[^:]{2,12}:\s*/, '');
/** A great Echo: the move of the last guardian of a dungeon. */
export const isGreat = (s: Pick<Skill, 'fx'>) => !!s.fx && 'of' in s.fx;
/** The special move this skill is an Echo of, or null. */
export const echoOf = (s: Pick<Skill, 'fx'>): string | null => (s.fx?.echo as string | undefined) ?? null;
/** The dungeon whose last guardian teaches this great Echo (its fx.of is `dg_<dungeon>_<floors>_g`). */
export const echoDungeon = (s: Pick<Skill, 'fx'>): string | null => /^dg_(.+)_\d+_g$/.exec(String(s.fx?.of ?? ''))?.[1] ?? null;

/** The special move the foe is about to make this turn, or null. A wind-up and the blow after it are one move. Mirrors foe_move(). */
export function foeMove(b: Pick<Battle, 'turn' | 'monster_heavy'>, ms: MState): string | null {
  if (ms.rising || ms.cl === b.turn || ms.po?.k === b.turn) return null;
  if (!ms.next && b.monster_heavy && b.turn > 0 && b.turn % b.monster_heavy === 0 && (ms.seal ?? 0) < b.turn) return 'heavy';
  return ms.next === 'unleash' ? 'windup' : ms.next ?? null;
}

/** Full Likeness: the next Echo is a perfect copy. */
export const fullLikeness = (cm: ClassMech | null | undefined) => cm?.k === 'likeness' && (cm.n ?? 0) >= 5 - (cm.x?.['likeness:need'] ?? 0);

/** Would this skill clash with the foe's move now? */
export function wouldClash(s: Pick<Skill, 'fx'>, move: string | null, stunned: boolean, cm: ClassMech | null | undefined): boolean {
  if (!move || stunned) return false;
  if (s.fx && 'borrow' in s.fx) return true;
  const e = echoOf(s);
  return !!e && (e === move || fullLikeness(cm));
}
