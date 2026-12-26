// v0.41.4: which of the monsters at the flank struck in the round that has just ended, for the fight's picture: each of
// them leaps at the hero, not only the one in front. Read from the log, so old and new servers look the same.
import type { BattleLine } from './types';

/** What a monster at the flank does in its round (battle_pack_strike): one line each, in the order they stand in. */
const ACTS = new Set(['l_flanks_for', 'l_lunges_from_flank_dodge', 'l_ghost_through']);

/** For each name in `flank` the round it struck in (`round`), or 0. Two of a kind take the lines in turn. */
export function flankStrikes(lines: readonly BattleLine[], flank: readonly string[], round: number): number[] {
  const left = new Map<string, number>();
  for (let i = lines.length - 1; i >= 0 && lines[i].t >= round; i--) {
    const l = lines[i];
    if (l.t !== round || !l.k || !ACTS.has(l.k)) continue;
    const who = String(l.p?.[0] ?? '').replace(/^The /, '');
    left.set(who, (left.get(who) ?? 0) + 1);
  }
  return flank.map((name) => {
    const who = name.replace(/^The /, ''), n = left.get(who) ?? 0;
    if (n > 0) left.set(who, n - 1);
    return n > 0 ? round : 0;
  });
}
