// v0.43.0: what holds a hero right now, in words, for the line under a button that is off (`Why`): what goes on and what ends it. null: nothing does.
import { __t } from './i18n/index.svelte';
import { game } from './game.svelte';
import { num } from './num';

export function heldBy(): string | null {
  const me = game.me, c = me?.character;
  if (!me || !c) return null;
  if (me.battle) return __t('You are in a fight: finish it first.');
  if (c.auto_monster) return __t('Auto-Battle is running: stop it first.');
  switch (c.action) {
    case null: case undefined: return null;
    case 'travel': case 'walk': return __t('You are on the move.');
    case 'gather': return __t('You are gathering: stop that first.');
    case 'group': return __t('Your group is on Auto-Battle: leave the run first.');
    case 'craft': return __t('You are at a workbench until the piece is done.');
    case 'sail': return __t('You are at sea.');
    default: return __t('You are in the middle of something else.');
  }
}

/** What is missing for a price, or null when there is enough. */
export function goldShort(price: number | null | undefined): string | null {
  const less = (price ?? 0) - (game.me?.character.gold ?? 0);
  return less > 0 ? __t('You are {0} gold short.', [num(less)]) : null;
}
