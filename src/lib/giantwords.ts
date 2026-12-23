// What a giant can do, in words (v0.38.2; the numbers are in giants.ts).
import type { Trick } from './giants';
import { trObj } from './i18n/index.svelte';

export const TRICKS: Record<Trick, { name: string; text: string }> = trObj({
  grip: { name: 'The grip', text: 'It takes one hero in its hand for two turns. The held hero can only Defend and use the belt. The others tear them loose by taking 3% of its health in one turn.' },
  blow: { name: 'The great blow', text: 'One turn before it falls, it shows whom it will hit. The blow is worth more than two heroes\' health, but everybody who Defends in that turn stands under it too and takes a share.' },
  sweep: { name: 'The sweep', text: 'It strikes everybody at once for half of their health. Defend to halve it.' },
});
