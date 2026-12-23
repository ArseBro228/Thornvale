// What a giant can do, in words (v0.38.2; the numbers are in giants.ts).
import type { Trick } from './giants';
import { trObj } from './i18n/index.svelte';

export const TRICKS: Record<Trick, { name: string; text: string }> = trObj({
  grip: { name: 'The grip', text: 'It takes one hero in its hand for two turns. The held hero can only Defend and use the belt. The others tear them loose by taking 3% of its health in one turn.' },
  blow: { name: 'The great blow', text: 'One turn before it falls, it shows whom it will hit. The blow is worth more than two heroes\' health, but everybody who Defends in that turn stands under it too and takes a share.' },
  sweep: { name: 'The sweep', text: 'It strikes everybody at once for half of their health. Defend to halve it.' },
  snuff: { name: 'The long breath', text: 'It draws every flame towards itself. If one hero of every five Defends in that turn, the light holds. If too few do, the whole party strikes at shadows for two turns: 35% less damage.' },
  stare: { name: 'The hungry eye', text: 'At the end of the turn it strikes whoever has hurt it the most in it. The bigger their share of the damage, the harder it strikes: strike it evenly, or let the strongest of you Defend.' },
});
