// v0.35.3: the Twinsoul on the client: who is out, what each of the two is worth, and what happens when they change places.
// The rules live on the server (0263_twinsoul.sql, tests/db/twinsoul.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Skill } from './types';

type Cm = ClassMech | null | undefined;
type Sk = Pick<Skill, 'fx'>;
/** 'd': the Day, 'n': the Night. */
export type Soul = 'd' | 'n';

const DAY = 0.1, NIGHT = 0.1, FRESH = 0.1, ALONE = 0.15, SIDE = 0.4, REST = 0.03, REST_KINDRED = 0.01, GRUDGE = 0.18, BURST = 1.5, GIFT_SHIELD = 0.06, GIFT_MANA = 0.05;
const x = (cm: Cm, k: string) => Number(cm?.x?.[k] ?? 0);
const pct = (n: number) => Math.round(100 * n);

export const hasSouls = (cm: Cm) => cm?.oh !== undefined;
/** The other one has fallen. */
export const isAlone = (cm: Cm) => (cm?.al ?? 0) > 0;
/** Side by Side: both of them are out. */
export const isBoth = (cm: Cm) => (cm?.sd ?? 0) > 0;
export const isRiven = (cm: Cm) => cm?.k === 'riven';
export const isSide = (s: Sk) => !!s.fx && 'side' in s.fx;
export const isProvoke = (s: Sk) => !!s.fx && 'provoke' in s.fx;
/** How much Rest or Grudge the one inside can hold. */
export const soulTop = (cm: Cm) => (isRiven(cm) ? 6 : 5);
export const otherSoul = (s: Soul | undefined): Soul => (s === 'd' ? 'n' : 'd');
/** Whose skill it is, null when both of them can do it. */
export const soulOf = (s: Sk): Soul | null => { const v = s.fx?.soul; return v === 'd' || v === 'n' ? v : null; };

/** Why they cannot change places now, null when they can. Mirrors soul_refuse(). */
export function soulRefuse(cm: Cm, turn: number): 'none' | 'alone' | 'done' | null {
  if (!cm || !hasSouls(cm)) return 'none';
  if (isAlone(cm) || (cm.oh ?? 0) <= 0) return 'alone';
  return cm.cg === turn ? 'done' : null;
}
/** Is this skill a thing that only the one inside can do? Mirrors soul_other(). */
export const soulOther = (cm: Cm, s: Sk) => hasSouls(cm) && !!soulOf(s) && soulOf(s) !== cm?.a && !isBoth(cm);
/** A skill of the one inside is out of the question: they cannot change places for it. */
export const soulLocked = (cm: Cm, s: Sk, turn: number) => soulOther(cm, s) && soulRefuse(cm, turn) !== null;

/** What the Day adds to the damage and what the Night takes off a blow, in percent. */
export const dayPct = (cm: Cm) => pct(DAY * (cm?.tm === 'd' ? 2 : 1) + x(cm, 'soul:day'));
export const nightPct = (cm: Cm) => Math.min(50, pct(NIGHT * (cm?.tm === 'n' ? 2 : 1) + x(cm, 'soul:night')));
/** Damage that a rested soul adds to its first blow, in percent, with so much Rest. */
export const freshPct = (cm: Cm, n: number) => pct(FRESH * n * (1 + x(cm, 'soul:fresh')));
/** Damage of the last one standing, in percent. */
export const alonePct = (cm: Cm) => pct(ALONE + x(cm, 'soul:alone'));
/** Health the one inside gets back every turn, in percent. */
export const restPct = (cm: Cm) => Math.round(1000 * (REST + (cm?.k === 'kindred' ? REST_KINDRED : 0) + x(cm, 'soul:rest'))) / 10;
/** The blow of a Riven soul that comes out, in percent of attack. Mirrors soul_blow(). */
export const grudgeBlow = (cm: Cm, force = false) => pct(GRUDGE * (cm?.n ?? 0) * (1 + x(cm, 'soul:grudge')) * (force ? BURST : 1));
/** What a Kindred soul leaves behind: the Day a shield (of the health), the Night mana, in percent. */
export const giftPct = (cm: Cm) => pct((cm?.a === 'd' ? GIFT_SHIELD : GIFT_MANA) * (1 + x(cm, 'soul:gift')));
/** The blow of the other one while both are out, in percent of attack. */
export const sideBlow = (cm: Cm, m = SIDE) => pct(m * (1 + x(cm, 'soul:twin')));

/** What a skill does with the other soul right now. */
export function soulNote(cm: Cm, fx: Record<string, unknown> | null | undefined): { k: 'chorus' | 'twin' | 'change'; n: number } | null {
  if (!hasSouls(cm) || !fx || isAlone(cm)) return null;
  if ('chorus' in fx && (cm?.n ?? 0) > 0) return { k: 'chorus', n: pct(Number(fx.chorus) * (cm?.n ?? 0)) };
  if ('twin' in fx) return { k: 'twin', n: sideBlow(cm, Number(fx.twin)) };
  if ('change' in fx) return { k: 'change', n: 0 };
  return null;
}
