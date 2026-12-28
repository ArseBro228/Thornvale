// v0.35.8: the Tidecaller on the client: the tide and when it turns, the Swell, what lies on the beach, the Moon, and what a skill gets out of all that.
// The rules live on the server (0268_tidecaller.sql, tests/db/tidecaller.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Skill } from './types';

type Cm = ClassMech | null | undefined;
type Part = Pick<Skill, 'kind' | 'mult' | 'hits' | 'fx'> & Partial<Pick<Skill, 'heal_pct' | 'shield_pct' | 'buff_k'>>;
/** What the sea may leave on the beach. */
export type Find = 'anchor' | 'barrel' | 'bell' | 'net' | 'chest' | 'boot' | 'bottle' | 'powder';

const LOW = 0.2, HIGH = 0.2, HEAL = 0.3, CALM = 0.1, LEN = 4, LEN_RING = 2, CALL = 4, SWELL = 5, WAVE = 0.25, MEND = 0.035, POCKET = 0.03, POCKETS = 5, MOON = 6, MOON_RING = 3, MOONLIGHT = 0.02, SPRING = 3, SURGE = 0.4;
const TAKE: Record<Find, number> = { anchor: 1.2, barrel: 0.15, bell: 0, net: 0.3, chest: 0.25, boot: 0.5, bottle: 0, powder: 0.4 };
const x = (cm: Cm, k: string) => Number(cm?.x?.[k] ?? 0);
const pct = (n: number) => Math.round(Math.round(n * 1e6) / 1e4);
const pct1 = (n: number) => Math.round(Math.round(n * 1e6) / 1e3) / 10;
const val = (fx: Skill['fx'], k: string) => Number((fx as Record<string, unknown> | null | undefined)?.[k] ?? 0);

export const hasTide = (cm: Cm) => cm?.c === 'tidecaller';
export const isWalker = (cm: Cm) => cm?.k === 'beach';
export const isHerd = (cm: Cm) => cm?.k === 'moon';
export const isShoal = (s: Pick<Skill, 'fx'>) => !!s.fx && 'shoal' in s.fx;
export const isSpring = (s: Pick<Skill, 'fx'>) => !!s.fx && 'spring' in s.fx;

/** Spring Tide: the turns that are left of it, 0 when there is none. While it lasts it is low tide and high tide at once. */
export const spring = (cm: Cm) => cm?.st ?? 0;
export const lowTide = (cm: Cm) => spring(cm) > 0 || cm?.wa === 'l';
export const highTide = (cm: Cm) => spring(cm) > 0 || cm?.wa === 'h';
export const tideLen = (cm: Cm) => (cm?.rg ? LEN_RING : LEN) + x(cm, 'tide:long');
/** Turns until the water is on the other side, this one included. */
export const turnIn = (cm: Cm) => spring(cm) || (cm?.wl ?? tideLen(cm));

export const swell = (cm: Cm) => cm?.n ?? 0;
export const swellTop = (cm: Cm) => SWELL + x(cm, 'swell:cap');
/** Percent of damage that the tide adds to what fits it, of healing at high tide, and how much softer the foe hits then. */
export const lowPct = (cm: Cm) => pct(LOW + x(cm, 'tide:low'));
export const highPct = (cm: Cm) => pct(HIGH + x(cm, 'tide:high'));
export const healPct = (cm: Cm) => pct(HEAL + x(cm, 'tide:high'));
export const calmPct = (cm: Cm) => pct(Math.min(0.5, CALM + x(cm, 'tide:calm')));
/** What the Swell does when the water comes in (percent of attack) and when it goes out (percent of health, before healing power). */
export const wavePct = (cm: Cm, n = swell(cm)) => pct(WAVE * (1 + x(cm, 'wave:dmg')) * n);
export const ebbPct = (cm: Cm, n = swell(cm)) => pct1((MEND + x(cm, 'ebb:heal')) * n);

/** Turns until the tide can be called again; 0: now. */
export const callIn = (cm: Cm, turn: number) => (cm?.wc === undefined ? 0 : Math.max(0, cm.wc + Math.max(1, CALL - x(cm, 'tide:call')) - turn));
/** Why the tide cannot be called now. */
export function callRefuse(cm: Cm, turn: number): 'none' | 'spring' | 'early' | null {
  if (!cm || cm.wa === undefined) return 'none';
  if (spring(cm)) return 'spring';
  return callIn(cm, turn) > 0 ? 'early' : null;
}

/** Shorewalker: what lies on the beach and how much of it may be taken; the damage of everything that has been taken in this fight. */
export const finds = (cm: Cm) => (isWalker(cm) ? ((cm?.bc ?? []) as Find[]) : []);
export const takes = (cm: Cm) => (isWalker(cm) ? (cm?.bt ?? 0) : 0);
export const pockets = (cm: Cm) => cm?.pk ?? 0;
export const pocketTop = (cm: Cm) => POCKETS + x(cm, 'pocket:max');
export const pocketPct = (cm: Cm, n = pockets(cm)) => pct((POCKET + x(cm, 'pocket:dmg')) * n);
/** The number that belongs to a find: percent of attack, of health, of mana, or how much softer the foe hits. */
export const findPct = (cm: Cm, id: Find) => pct(TAKE[id] * (id === 'anchor' || id === 'boot' || id === 'powder' ? 1 + x(cm, 'beach:dmg') : 1) + (id === 'barrel' ? x(cm, 'beach:heal') : 0));
/** Percent of health that everything from the beach gives besides. */
export const findHeal = (cm: Cm) => pct1(x(cm, 'beach:heal'));

/** Moonherd: the Moon, when it is full, and the damage it adds. */
export const moon = (cm: Cm) => cm?.mo ?? 0;
export const moonTop = (cm: Cm) => (cm?.rg ? MOON_RING : MOON);
export const moonPct = (cm: Cm, n = moon(cm)) => pct1((MOONLIGHT + x(cm, 'moon:dmg')) * n);
export const springLen = (cm: Cm) => SPRING + x(cm, 'moon:long');
export const surgePct = (cm: Cm) => pct(SURGE * (1 + x(cm, 'wave:dmg')));

/** Does it fit the tide? What does hits harder and gathers Swell. null is an attack. */
export function fitsTide(cm: Cm, s: Part | null): boolean {
  if (!cm || cm.wa === undefined) return false;
  if (!s) return lowTide(cm);
  if (Number(s.mult ?? 0) > 0 && s.kind !== 'support') return s.kind === 'magic' ? highTide(cm) : lowTide(cm);
  return highTide(cm) && (Number(s.heal_pct ?? 0) > 0 || Number(s.shield_pct ?? 0) > 0 || !!s.buff_k);
}
/** What the water does to a skill now: `fit`: it fits (`dmg`: percent more damage), `n`: percent of attack that its own rule adds, `all`: all the Swell goes into it. */
export function tideNote(cm: Cm, s: Part): { fit: boolean; dmg: number; n: number; all: boolean } | null {
  if (!cm || cm.wa === undefined) return null;
  const fit = fitsTide(cm, s), hit = Number(s.mult ?? 0) > 0 && s.kind !== 'support';
  const n = !hit ? 0 : (lowTide(cm) ? val(s.fx, 'low') : 0) + (highTide(cm) ? val(s.fx, 'high') : 0) + (val(s.fx, 'pour') + val(s.fx, 'held')) * swell(cm);
  return fit || n > 0 ? { fit, dmg: fit && hit ? (s.kind === 'magic' ? highPct(cm) : lowPct(cm)) : 0, n: pct(n), all: hit && val(s.fx, 'pour') > 0 && swell(cm) > 0 } : null;
}
