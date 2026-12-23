// v0.35.6: the Augur on the client: the cards in the hand, what a card is worth as an omen, what a row of three pays and how a coin falls.
// The rules live on the server (0266_augur.sql, tests/db/augur.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Skill } from './types';

type Cm = ClassMech | null | undefined;
type Sk = Pick<Skill, 'fx'>;
/** What an omen says the foe is going to do: a plain blow, a special move (in the ring: a skill), or neither. */
export type Guess = 'a' | 's' | 'n';
/** Cups help, Blades cut, Suns burn, Moons are the rest. */
export type Suit = 'c' | 'b' | 's' | 'm';
/** A card that waits face down: how many turns until it is held against the foe (1: this turn), and what it brings (m: attacks; h, d, a: health, shield and mana as a part of the most). A rival is told only when. */
export interface Omen { s?: string; w?: Guess; l: number; m?: number; h?: number; d?: number; a?: number; dt?: string; cr?: boolean; to?: number }

export const GUESSES: Guess[] = ['a', 's', 'n'];
export const OMEN_LEVEL = 4, FAR_LEVEL = 8;
const T = [0.6, 1, 1.5], FOE: Record<Guess, number> = { a: 1, s: 1.4, n: 1.5 }, RIVAL: Record<Guess, number> = { a: 1.4, s: 1, n: 1.8 };
const WRITTEN = 0.7, SURE = 0.04, DOOM = 0.04, ROW = { pair: 0.25, mix: 0.4, same: 0.75 }, ODDS = 0.5, ODDS_SURE = 0.06, TOSS = 2;
const x = (cm: Cm, k: string) => Number(cm?.x?.[k] ?? 0);
const pct = (n: number) => Math.round(100 * n);
const r4 = (n: number) => Math.round(n * 1e4) / 1e4;
const has = (s: Sk, k: string) => !!s.fx && k in s.fx;

export const hasHand = (cm: Cm) => cm?.c === 'augur';
export const isDoom = (cm: Cm) => cm?.k === 'doom';
export const isLuck = (cm: Cm) => cm?.k === 'luck';
export const isWritten = (s: Sk) => has(s, 'written');
export const isToss = (s: Sk) => has(s, 'toss');
export const isRedeal = (s: Sk) => has(s, 'redeal');

// --- Certainty -------------------------------------------------------------------------------
export const sureTop = (cm: Cm) => 5 + x(cm, 'sure:cap');
/** What the Certainty adds to the damage, in percent; `n`: with that much. */
export const surePct = (cm: Cm, n = cm?.n ?? 0) => Math.round(1000 * (SURE + (isDoom(cm) ? DOOM : 0) + x(cm, 'sure:dmg')) * n) / 10;

// --- The hand --------------------------------------------------------------------------------
export const handTop = (cm: Cm) => 3 + x(cm, 'hand:size');
export const inHand = (cm: Cm, id: string) => !!cm?.hd?.includes(id);
/** Cards still in the deck: neither in the hand, nor on the table, nor in the discard. */
export const deckLeft = (cm: Cm) => Math.max(0, (cm?.dk?.length ?? 0) - (cm?.hd?.length ?? 0) - (cm?.aw?.length ?? 0) - (cm?.dc?.length ?? 0));
export function suitOf(s: Pick<Skill, 'mult' | 'dmg_type'>): Suit {
  if (!(Number(s.mult) > 0)) return 'c';
  const t = s.dmg_type ?? 'physical';
  return t === 'physical' ? 'b' : t === 'fire' || t === 'lightning' ? 's' : 'm';
}

// --- Omens -----------------------------------------------------------------------------------
/** How many omens may wait at once. */
export const omenTop = (cm: Cm, level: number) => (level < OMEN_LEVEL ? 0 : (level < FAR_LEVEL ? 1 : 2) + x(cm, 'omen:count'));
/** How far ahead an Augur of that level sees: 1 is this turn. */
export const omenFar = (level: number) => (level < OMEN_LEVEL ? 0 : level < FAR_LEVEL ? 2 : 3);
export const omenWorth = (cm: Cm, ahead: number, w: Guess, ring = false) => (T[ahead - 1] ?? 0) * (1 + (ahead >= 3 ? x(cm, 'omen:far') : 0)) * (ring ? RIVAL : FOE)[w];
/** What a card brings when it comes true: damage in percent of attack, health, shield and mana in percent. null: it says nothing about tomorrow. */
export function omenOf(cm: Cm, s: Skill, ahead: number, w: Guess, ring = false): { dmg: number; heal: number; shield: number; mana: number } | null {
  if (s.summon) return null;
  const u = omenWorth(cm, ahead, w, ring), mult = Number(s.mult ?? 0), dice = (s.fx?.dice0 ?? s.fx?.dice) as number[] | undefined;
  let m = mult * Math.max(1, Number(s.hits ?? 1)) + Number(s.dot_pct ?? 0) * Number(s.dot_turns ?? 0) * 0.6 + Number(s.fx?.held ?? 0) * (cm?.n ?? 0);
  if (dice && mult > 0) m = (m * (dice[0] + dice[1])) / 2 * (1 + x(cm, 'dice:dmg'));
  const heal = Number(s.heal_pct ?? 0), shield = Number(s.shield_pct ?? 0), mana = Number(s.mana_pct ?? 0);
  if (m <= 0 && heal <= 0 && shield <= 0 && mana <= 0) return null;
  return { dmg: pct(r4(m * u * (1 + x(cm, 'omen:dmg') + Number(s.fx?.omen ?? 0)))), heal: pct(r4(heal * u)), shield: pct(r4(shield * u)), mana: pct(r4(mana * u)) };
}
/** The same for a card that waits already; `written`: read out before its time. */
export function omenPays(o: Omen, written = false): { dmg: number; heal: number; shield: number; mana: number } {
  const k = written ? WRITTEN : 1;
  return { dmg: pct((o.m ?? 0) * k), heal: pct((o.h ?? 0) * k), shield: pct((o.d ?? 0) * k), mana: pct((o.a ?? 0) * k) };
}
/** Why this card cannot be laid down now, null when it can. */
export function omenRefuse(cm: Cm, s: Skill, turn: number, level: number, mana: number): 'level' | 'once' | 'full' | 'mute' | 'mana' | null {
  if (level < OMEN_LEVEL) return 'level';
  if (!omenOf(cm, s, 1, 'a')) return 'mute';
  if (cm?.ot === turn) return 'once';
  if ((cm?.aw?.length ?? 0) >= omenTop(cm, level)) return 'full';
  return mana < Number(s.mana ?? 0) ? 'mana' : null;
}

// --- The row and the coin ---------------------------------------------------------------------
export function rowPay(cm: Cm, row: string): { k: 'pair' | 'mix' | 'same'; pct: number } | null {
  if (row.length < 3) return null;
  const n = new Set(row.slice(0, 3)).size, k = n === 1 ? 'same' : n === 3 ? 'mix' : 'pair';
  return { k, pct: pct(r4(ROW[k] + x(cm, 'row:dmg') + x(cm, `row:${k}`))) };
}
/** What closing the row with this suit would pay. */
export const rowWith = (cm: Cm, s: Suit) => (isLuck(cm) && (cm?.rw?.length ?? 0) === 2 ? rowPay(cm, (cm!.rw ?? '') + s) : null);
/** The odds of a won toss, in percent. */
export const tossOdds = (cm: Cm) => pct(Math.min(0.95, ODDS + ODDS_SURE * (cm?.n ?? 0) + x(cm, 'toss:odds')));
export const tossMult = (cm: Cm) => TOSS + x(cm, 'toss:dmg');

/** What Certainty or the waiting omens add to a skill right now, in percent of attack. */
export function omenNote(cm: Cm, fx: Record<string, unknown> | null | undefined): { k: 'held' | 'pour' | 'await'; n: number } | null {
  if (!hasHand(cm) || !fx) return null;
  const n = cm?.n ?? 0, w = cm?.aw?.length ?? 0;
  if ('pour' in fx && n > 0) return { k: 'pour', n: pct(Number(fx.pour) * n) };
  if ('held' in fx && n > 0) return { k: 'held', n: pct(Number(fx.held) * n) };
  if ('await' in fx && w > 0) return { k: 'await', n: pct(Number(fx.await) * w) };
  return null;
}
