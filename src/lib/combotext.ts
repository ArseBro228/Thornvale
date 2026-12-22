// v0.34.5: the words for skill combos (rules: combos.ts).
import { __t, trObj } from './i18n/index.svelte';
import type { ComboPlan, ComboState } from './combos';
import type { DmgType } from './types';

/** name, what opens it, what cashing it in wins. */
export const STATE_TEXT: Record<ComboState, { name: string; blurb: string; text: string }> = trObj({
  burning: { name: 'Burning', blurb: 'Fire that lingers or weakens', text: '+45% damage. When other foes stand near: +25%, and the fire leaps to each of them for 40% of the blow and leaves them Burning too.' },
  chilled: { name: 'Chilled', blurb: 'Frost that slows and weakens', text: '+50% damage.' },
  bleeding: { name: 'Bleeding', blurb: 'Wounds that keep bleeding', text: '+25% damage, and you recover 8% of your health.' },
  poisoned: { name: 'Poisoned', blurb: 'Poison and blight', text: '+15% damage, and all the poison left in the foe strikes at once. With no poison left to strike: +40% damage.' },
  cursed: { name: 'Cursed', blurb: 'Shadow that lingers or weakens', text: '+20% damage, growing to +80% as the foe comes close to death.' },
  offbalance: { name: 'Off balance', blurb: 'Stuns, lightning and crippling blows', text: '+20% damage, and the blow goes through armor and resistances.' },
  marked: { name: 'Marked', blurb: 'Arcane light and song that lingers or weakens', text: '+25% damage, and your other skills are ready one turn sooner.' },
});

/** What the damage type of the closing skill adds. */
export const TWIST_TEXT: Record<DmgType, { text: string }> = trObj({
  physical: { text: 'cracks two points of Poise instead of one' },
  fire: { text: 'leaves the foe Burning, open for the next combo' },
  frost: { text: 'the foe hits 20% weaker for 2 turns' },
  lightning: { text: 'you get one more attack this turn' },
  poison: { text: 'poison seeps in for 3 turns' },
  shadow: { text: 'you recover 5% of your health' },
  arcane: { text: 'you recover 8% of your mana' },
});

const pc = (x: number) => Math.round(x * 100);

/** A combo's effects in a few words, for the skill list in a fight. */
export function planWords(p: ComboPlan): string {
  const out = [__t('+{0}% damage', [pc(p.b)])];
  if (p.pen) out.push(__t('ignores armor'));
  if (p.splash) out.push(__t('leaps to the others'));
  if (p.surge) out.push(__t('all the poison strikes'));
  if (p.heal) out.push(__t('+{0}% health', [pc(p.heal)]));
  if (p.mana) out.push(__t('+{0}% mana', [pc(p.mana)]));
  if (p.cds) out.push(__t('skills ready sooner'));
  if (p.swings) out.push(__t('one more attack'));
  if (p.weak) out.push(__t('it hits {0}% weaker', [pc(p.weak[0])]));
  if (p.seep) out.push(__t('leaves poison'));
  if (p.leave) out.push(__t('leaves it Burning'));
  return out.join(', ');
}
