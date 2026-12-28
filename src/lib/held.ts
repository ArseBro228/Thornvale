// v0.43.0: what holds a hero right now, in words, for the line under a button that is off (`Why`): what goes on and what ends it. null: nothing does.
import { __t } from './i18n/index.svelte';
import { game } from './game.svelte';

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
