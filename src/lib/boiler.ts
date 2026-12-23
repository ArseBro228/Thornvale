// v0.35.1: the Artificer on the client: Pressure and its red zone, the parts of machines, the four reagents and what two of them make.
// The rules live on the server (0261_artificer.sql, tests/db/artificer.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Pet, Skill } from './types';

export interface Reagent { id: 'e' | 'h' | 'b' | 'q'; name: string; color: string }
/** In the order the belt holds them (a mixture is named after its two letters in this order). */
export const REAGENTS: Reagent[] = [
  { id: 'e', name: 'Ember Salt', color: '#e2763f' },
  { id: 'h', name: 'Hoar Glass', color: '#7fb8d8' },
  { id: 'b', name: 'Bogwater', color: '#7f9c4a' },
  { id: 'q', name: 'Quicksilver', color: '#b9bccb' },
];
export const reagent = (id: string) => REAGENTS.find((r) => r.id === id)!;

type Cm = ClassMech | null | undefined;
/** Does this hero carry a boiler (every Artificer does)? */
export const hasBoiler = (cm: Cm) => cm?.k === 'steam' || cm?.k === 'flask';
export const PRESS_MIN = 3;
export const pressTop = (cm: Cm) => 10 + (cm?.x?.['press:cap'] ?? 0);
export const vialTop = (cm: Cm) => 3 + (cm?.x?.['vial:cap'] ?? 0);
export const partTop = (cm: Cm) => 3 + (cm?.x?.['mach:parts'] ?? 0);
export const roomTop = (cm: Cm) => 2 + (cm?.x?.['mach:count'] ?? 0);
/** 'cold' below the vent, 'warm', 'hot' in the last three, 'burst' when the next turn bursts it. */
export function pressZone(cm: Cm): 'cold' | 'warm' | 'hot' | 'burst' {
  const n = cm?.n ?? 0, top = pressTop(cm);
  return n + 1 >= top ? 'burst' : n >= top - 3 ? 'hot' : n >= PRESS_MIN ? 'warm' : 'cold';
}
/** The key of the mixture of two reagents, whichever was taken first. */
export function mixKey(a: string, b: string): string {
  const at = (x: string) => REAGENTS.findIndex((r) => r.id === x);
  return at(a) <= at(b) ? a + b : b + a;
}
export const mixOf = (s: Pick<Skill, 'fx'>): string | null => (s.fx?.mix as string | undefined) ?? null;
export const isVent = (s: Pick<Skill, 'fx'>) => !!s.fx && 'vent' in s.fx;
export const isMachine = (s: Pick<Skill, 'fx'>) => !!s.fx && 'machine' in s.fx;
/** Are both reagents there? Mirrors vial_has(). */
export function mixReady(cm: Cm, mix: string): boolean {
  const v = cm?.v, a = mix[0] as Reagent['id'], b = mix[1] as Reagent['id'];
  if (!v) return false;
  return a === b ? (v[a] ?? 0) >= 2 : (v[a] ?? 0) >= 1 && (v[b] ?? 0) >= 1;
}
/** The parts of the machine a skill builds, 0 while it does not stand. */
export const machParts = (pets: Pet[] | null | undefined, skill: string) => pets?.find((p) => p.id === `summon_${skill}` && (p.hp ?? 1) > 0)?.part ?? 0;
