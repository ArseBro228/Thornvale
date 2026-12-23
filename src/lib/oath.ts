// v0.35.2: the Oathsworn on the client: what an oath forbids, what its Weight is worth, and why one cannot be sworn right now.
// The rules live on the server (0262_oathsworn.sql, tests/db/oathsworn.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Skill } from './types';

/** What breaks an oath. Numbers: `under` a share of health, `by` a count of turns. */
export type Ban = 'back' | 'guard' | 'item' | 'heal' | 'shield' | 'wait' | 'repeat' | 'alt' | 'under' | 'by';
export interface Oath { id: string; class: string; sort: number; name: string; words: string; rule: string; breaks: Partial<Record<Ban, number>>; seals: number; min_level: number; subclass: string | null; perk: string | null }
/** The oath book of a hero: fights won with it, broken on purpose, broken. */
export type OathBook = Record<string, { k?: number; s?: number; b?: number }>;

type Cm = ClassMech | null | undefined;
export const OATHS_READY = 3;
export const WEIGHT_TOP = 10;
export const WORD_MIN = 5;
export const SNAP_MIN = 3;
const STARS = [10, 50, 200];

export const hasOaths = (cm: Cm) => !!cm?.kn;
export const isSworn = (cm: Cm) => !!cm?.o?.length;
export const isWord = (s: Pick<Skill, 'fx'>) => !!s.fx && 'sworn' in s.fx;
export const isSnap = (s: Pick<Skill, 'fx'>) => !!s.fx && 'snap' in s.fx;
/** The Weight a skill of the oath still asks for, 0 when it can be used. */
export function needsWeight(cm: Cm, s: Pick<Skill, 'fx'>): number {
  const min = isWord(s) ? WORD_MIN : isSnap(s) ? SNAP_MIN : 0;
  return min && (!isSworn(cm) || (cm?.n ?? 0) < min) ? min : 0;
}

export const oathCount = (book: OathBook | null | undefined, id: string) => (book?.[id]?.k ?? 0) + (book?.[id]?.s ?? 0);
export const oathStars = (book: OathBook | null | undefined, id: string) => STARS.filter((n) => oathCount(book, id) >= n).length;
/** How many more it takes to the next star, null when there is none. */
export const nextStar = (book: OathBook | null | undefined, id: string) => { const n = STARS.find((x) => oathCount(book, id) < x); return n === undefined ? null : n; };

/** Damage that one Weight adds, in percent, for an oath with so many seals and stars. */
export const weightPct = (seals: number, stars = 0, pow = 0) => (2 + seals) * (1 + 0.05 * stars) * (1 + pow);
/** Damage the oath adds right now, in percent. */
export const oathDamage = (cm: Cm) => (isSworn(cm) ? Math.round(100 * (cm?.ow ?? 0) * (cm?.n ?? 0) * (cm?.sw ? 2 : 1)) : 0);
/** Damage the oath takes off a blow, in percent: only for one who keeps it. */
export const oathCalm = (cm: Cm) => (isSworn(cm) && cm?.k === 'vow' ? Math.round(100 * Math.min(0.5, (0.01 + (cm?.x?.['oath:calm'] ?? 0)) * (cm?.n ?? 0) * (cm?.sw ? 2 : 1))) : 0);
/** Health a break would cost now, in percent of the maximum. */
export const oathPain = (cm: Cm) => Math.round(1000 * 0.025 * (cm?.n ?? 0) * (cm?.k === 'breaker' ? 0.5 : 1) * Math.max(0, 1 - (cm?.x?.['oath:pain'] ?? 0))) / 10;
/** Turns until an oath with a time runs out, null when it has none. */
export const oathLeft = (cm: Cm) => (cm?.ob?.by ? Math.max(0, cm.ob.by - (cm.ot ?? 0)) : null);

/** Why an oath cannot be sworn now, null when it can. Mirrors oath_refuse(). */
export function oathRefuse(cm: Cm, id: string): 'none' | 'on' | 'one' | 'shame' | 'broken' | null {
  const kn = cm?.kn ?? [], on = cm?.o ?? [], br = cm?.br ?? [];
  if (!kn.some((k) => k.i === id)) return 'none';
  if (on.includes(id)) return 'on';
  if (on.length >= 1 + (cm?.x?.['oath:two'] ?? 0)) return 'one';
  if ((cm?.sh ?? 0) > 0) return 'shame';
  if (br.includes(id) && kn.some((k) => !br.includes(k.i) && !on.includes(k.i))) return 'broken';
  return null;
}
/** What of the oath this deed would break, null when it is kept. Mirrors oath_would(). `heals`: the thing from the belt heals. */
export function oathWould(cm: Cm, act: string, sk?: Pick<Skill, 'fx' | 'guard' | 'heal_pct' | 'shield_pct'> | null, heals = false): Ban | null {
  const b = cm?.ob, skill = act.startsWith('skill:'), fx = sk?.fx ?? {};
  if (!b || (cm?.sw ?? 0) > 0 || (skill && ('breaks' in fx || 'sworn' in fx))) return null;
  if (b.back && act === 'retreat') return 'back';
  if (b.guard && (act === 'guard' || act === 'defend' || (skill && sk?.guard))) return 'guard';
  if (b.item && (act === 'bandage' || act === 'potion' || act.startsWith('use:'))) return 'item';
  if (b.heal && (heals || act === 'bandage' || (skill && (Number(sk?.heal_pct ?? 0) > 0 || 'hot' in fx)))) return 'heal';
  if (b.shield && skill && Number(sk?.shield_pct ?? 0) > 0) return 'shield';
  if (b.wait && act === 'skip') return 'wait';
  if (b.repeat && act !== 'advance' && act === cm?.a0) return 'repeat';
  if (b.alt && skill && cm?.a0?.startsWith('skill:')) return 'alt';
  return null;
}

/** The oaths a hero carries into a fight: the chosen ones in their order, then a great oath, then the ones that are easy to keep. Mirrors oaths_ready(). */
const FUSSY: Ban[] = ['by', 'alt', 'repeat', 'under', 'heal'];
export const oathKnown = (o: Oath, level: number, perks: Record<string, number>) => o.min_level <= level && (!o.perk || (perks[o.perk] ?? 0) > 0);
export function oathsReady(all: Oath[], level: number, perks: Record<string, number>, chosen: string[] | null | undefined): Oath[] {
  const rank = (o: Oath) => { const at = (chosen ?? []).indexOf(o.id); return [at < 0 ? 99 : at, o.perk ? 0 : 1, FUSSY.some((b) => b in o.breaks) ? 1 : 0, -o.seals, -o.min_level]; };
  return all.filter((o) => oathKnown(o, level, perks)).sort((a, b) => { const x = rank(a), y = rank(b), i = x.findIndex((v, k) => v !== y[k]); return i < 0 ? 0 : x[i] - y[i]; }).slice(0, OATHS_READY);
}

/** What a break on purpose adds to a blow now, in percent of attack: `per` is what the skill gives for each Weight. */
export const oathBlow = (cm: Cm, per: number) => Math.round(100 * per * (cm?.n ?? 0) * (1 + 0.1 * Math.max(0, (cm?.os ?? 0) - 1)) * (1 + (cm?.x?.['oath:break'] ?? 0)));
/** What a skill does with the Weight of the oath right now. */
export function oathNote(cm: Cm, fx: Record<string, unknown> | null | undefined): { k: 'breaks' | 'heavy' | 'swears'; n: number } | null {
  if (!hasOaths(cm) || !fx) return null;
  if ('breaks' in fx) return isSworn(cm) ? { k: 'breaks', n: oathBlow(cm, Number(fx.breaks)) } : null;
  if ('heavy' in fx) return isSworn(cm) && (cm?.n ?? 0) > 0 ? { k: 'heavy', n: Math.round(100 * Number(fx.heavy) * (cm?.n ?? 0) * (cm?.sw ? 2 : 1)) } : null;
  if ('swears' in fx) return { k: 'swears', n: Number(fx.swears) };
  return null;
}
