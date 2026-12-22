// v0.34.7: effects that need a moment. Their keys have two halves, "condition:effect" (night:dmg, combo:mana ...), and they
// stand beside the plain effects of a node, a full circle, a curse or an item. The server adds them up in when_map().
import { __t } from './i18n/index.svelte';

export type WhenEffect = `${string}:${string}`;
export const isWhen = (k: string): k is WhenEffect => k.includes(':');

const pct = (v: number) => `${Math.round(v * 1000) / 10}%`;

/** When your blows are stronger. */
function dealt(c: string): string {
  switch (c) {
    case 'hi': return __t('to foes above 70% health');
    case 'lo': return __t('to foes under 30% health');
    case 'night': return __t('at night');
    case 'day': return __t('by day');
    case 'solo': return __t('while you fight alone');
    case 'ally': return __t('for each ally beside you, up to 4');
    case 'hurt': return __t('while you are under 35% health');
    case 'full': return __t('while you are above 95% health');
    case 'broke': return __t('to foes whose Poise is broken');
    case 'state': return __t('to foes that carry a combo state');
    case 'early': return __t('in the first 2 turns of a fight');
    case 'late': return __t('from turn 8 of a fight on');
    case 'far': return __t('from 3 steps away or more');
    case 'near': return __t('to foes right in front of you');
    case 'weak': return __t('to weakened foes');
    case 'shield': return __t('while a shield covers you');
    case 'dot': return __t('to foes that bleed, burn or are poisoned');
    case 'plain': return __t('with everything that is not a combo');
    case 'fifth': return __t('with every fifth hit');
    default: return '';
  }
}
/** When you are hit more or less hard. */
function taken(c: string): string {
  switch (c) {
    case 'hi': return __t('from foes above 70% health');
    case 'lo': return __t('from foes under 30% health');
    case 'broke': return __t('from foes whose Poise is broken');
    case 'state': return __t('from foes that carry a combo state');
    case 'far': return __t('from 3 steps away or more');
    case 'near': return __t('from foes right in front of you');
    case 'weak': return __t('from weakened foes');
    case 'dot': return __t('from foes that bleed, burn or are poisoned');
    case 'first': return __t('from the first blow that lands on you');
    default: return dealt(c);
  }
}

/** "+15% damage to foes above 70% health" for hi:dmg 0.15. */
export function describeWhen(key: string, v: number): string {
  const [c, e] = key.split(':');
  const n = pct(Math.abs(v));
  if (key === 'combo:dmg') return v < 0 ? __t('−{0} combo damage', [n]) : __t('+{0} combo damage', [n]);
  if (e === 'dmg') {
    if (c === 'any') return v < 0 ? __t('−{0} damage of every kind', [n]) : __t('+{0} damage of every kind', [n]);
    return v < 0 ? __t('−{0} damage {1}', [n, dealt(c)]) : __t('+{0} damage {1}', [n, dealt(c)]);
  }
  if (e === 'taken') {
    if (c === 'any') return v < 0 ? __t('you take {0} less damage', [n]) : __t('you take {0} more damage', [n]);
    return v < 0 ? __t('you take {0} less damage {1}', [n, taken(c)]) : __t('you take {0} more damage {1}', [n, taken(c)]);
  }
  switch (key) {
    case 'start:shield': return __t('you start every fight behind a shield of {0} of your max HP', [n]);
    case 'start:mana': return __t('you start every fight with {0} more of your mana', [n]);
    case 'start:mark': return __t('your foe starts every fight Off balance, ready for a combo');
    case 'combo:heal': return __t('every combo heals you for {0} of your max HP', [n]);
    case 'combo:mana': return __t('every combo gives back {0} of your mana', [n]);
    case 'combo:shield': return __t('every combo shields you for {0} of your max HP', [n]);
    case 'combo:crack': return __t('every combo takes {0} more Poise from the foe', [Math.round(v)]);
    case 'combo:keep': return __t('the first combo of a fight leaves its state on the foe, so you can cash it in again');
    case 'state:turns': return __t('states you open last {0} turn longer', [Math.round(v)]);
    case 'broke:turns': return __t('foes with broken Poise stay broken {0} turn longer', [Math.round(v)]);
    case 'broke:heal': return __t('when you break a foe\'s Poise, you heal {0} of your max HP', [n]);
    case 'broke:mana': return __t('when you break a foe\'s Poise, you get back {0} of your mana', [n]);
    case 'broke:cds': return __t('when you break a foe\'s Poise, your skills are ready again {0} turns sooner', [Math.round(v)]);
    case 'save:once': return __t('once a fight, a killing blow leaves you standing with {0} of your max HP', [n]);
    case 'ans:shield': return __t('your answer also shields you for {0} of your max HP', [n]);
    case 'ans:pow': return v < 0 ? __t('your answer is {0} weaker', [n]) : __t('your answer is {0} stronger', [n]);
    case 'ans:rest': return __t('your answer is ready again {0} turn sooner', [Math.round(v)]);
    case 'ans:two': return __t('your answer can fire twice before it has to rest');
    case 'skill:hp': return __t('every skill also costs {0} of your max HP', [n]);
    case 'kill:heal': return __t('every foe you kill heals you for {0} of your max HP', [n]);
    case 'kill:mana': return __t('every foe you kill gives back {0} of your mana', [n]);
    default: return key;
  }
}

/** Is it a drawback? (More damage taken is bad, less is good; a health price is always bad.) */
export const whenBad = (key: string, v: number): boolean => key === 'skill:hp' || (key.endsWith(':taken') ? v > 0 : v < 0);

const GLYPH: Record<string, string> = { night: '☾', day: '☀', combo: '∞', plain: '✧', ans: '⛨', start: '➶', kill: '☠', broke: '✸', state: '◌', skill: '♥', ally: '✿', solo: '♙', fifth: '♪', first: '⛨', save: '✚' };
export const whenGlyph = (key: string): string => GLYPH[key.split(':')[0]] ?? (key.endsWith(':taken') ? '⛨' : '⚔');
