// v0.40.4: "While you were away", the summary of an Auto-Battle run and the patch notes open by themselves. A fight has a clock and
// may have begun first (a corsair on the voyage, a hero on the road), so they wait until it is over and put away.
import type { Battle } from './types';

export interface Fights {
  /** the fight with a monster, and the last one, whose result stays on the screen until it is closed */
  battle: Battle | null | undefined; last: Pick<Battle, 'mode'> | null;
  /** the duel on the screen, my own or one I watch */
  duel: unknown;
  /** the battle at sea: known to be on, or its end is not looked at yet */
  sea: boolean;
}
export const fighting = (f: Fights): boolean => !!f.battle || f.last?.mode === 'manual' || !!f.duel || f.sea;

/** `run`: the Auto-Battle run to show. One that still goes on is on the screen because the player asked for it: that never waits. */
export const mustWait = (notesOpen: boolean, run: { ended_at: string | null } | null, inFight: boolean): boolean =>
  notesOpen || (inFight && !(run && !run.ended_at));
