// v0.34.8: grand enchantments and rune words. An item carries them in its bonuses as "grand:<id>" and "word:<id>"; what
// they do is in the tables grand_enchants and rune_words. Mirrors gear_magic() and word_x() of migration 0258.
import { __t } from './i18n/index.svelte';
import { describeEffect, type PerkEffect } from './types';

export type MagicKind = 'weapon' | 'armor' | 'jewelry';
export interface Grand {
  id: string; sort: number; kind: MagicKind; /** Enchanting level */ need: number; name: string; line: string;
  fx: Record<string, number>; /** It gets stronger with every fight you win while you wear it. */ grow: { goal: number; steps: number } | null;
}
export interface RuneWord {
  id: string; sort: number; kind: MagicKind; secret: boolean; name: string; line: string;
  /** Only a secret one has a riddle, and its runes are never sent. */
  riddle: string | null; runes: string[] | null;
  fx: Record<string, number>; /** Whole-number powers that wake at rank III. */ fix: Record<string, number>;
}

let grands: Record<string, Grand> = {};
let words: Record<string, RuneWord> = {};
/** The content loader hands both lists over (an item card needs them wherever it is drawn). */
export function setMagic(g: Grand[], w: RuneWord[]) {
  grands = Object.fromEntries(g.map((x) => [x.id, x]));
  words = Object.fromEntries(w.map((x) => [x.id, x]));
}

export const isGrand = (k: string) => k.startsWith('grand:');
export const isWord = (k: string) => k.startsWith('word:');
export const isMagic = (k: string) => isGrand(k) || isWord(k);

/** Which kind of magic an item can hold. */
export function magicKind(slot: string): MagicKind | null {
  if (slot === 'weapon') return 'weapon';
  if (['shield', 'chest', 'head', 'legs', 'feet', 'hands', 'shoulders'].includes(slot)) return 'armor';
  return ['ring', 'necklace', 'artifact', 'belt'].includes(slot) ? 'jewelry' : null;
}

export const ROMAN = ['', 'I', 'II', 'III', 'IV', 'V', 'VI', 'VII', 'VIII', 'IX', 'X'];
/** How strong a rune word is at the rank of its weakest rune (0.5 at I, 0.8 at II, 1.1 at III ...). */
export const wordX = (rank: number) => 0.2 + 0.3 * Math.max(1, rank);
/** How far a growing enchantment has come, 0 to 1 (n - 1 = fights it has been fed with). */
export const grandPart = (g: Grand, n: number) => (g.grow ? Math.floor(Math.min(1, Math.max(0, n - 1) / g.grow.goal) * g.grow.steps) / g.grow.steps : 1);

const say = (fx: Record<string, number>, x = 1) => Object.entries(fx).filter(([, v]) => Number(v)).map(([k, v]) => describeEffect(k as PerkEffect, Number(v) * x));
export const grandText = (g: Grand, n = 0) => say(g.fx, g.grow ? (n ? grandPart(g, n) : 1) : 1);
export const wordText = (w: RuneWord, rank: number) => [...say(w.fx, wordX(rank)), ...(rank >= 3 ? say(w.fix) : [])];

/** The line on an item card for "grand:<id>" and "word:<id>". */
export function describeMagic(k: string, v: number): string {
  if (isGrand(k)) {
    const g = grands[k.slice(6)];
    if (!g) return __t('A grand enchantment');
    const fed = Math.min(v - 1, g.grow?.goal ?? 0);
    const does = g.grow && grandPart(g, v) === 0 ? __t('nothing yet') : grandText(g, v).join(', ');
    return `★ ${g.name}: ${does}${g.grow && fed < g.grow.goal ? ` (${__t('{0} of {1} fights won', [fed, g.grow.goal])})` : ''}`;
  }
  const w = words[k.slice(5)];
  return w ? `ᛟ ${w.name} ${ROMAN[v] ?? v}: ${wordText(w, v).join(', ')}` : __t('A rune word');
}
