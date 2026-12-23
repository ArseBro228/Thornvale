// v0.35.7: the Deathless on the client: candles, the body that stays behind, Breath and scars, Coins, and what a skill gets out of all that.
// The rules live on the server (0267_deathless.sql, tests/db/deathless.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Skill } from './types';

type Cm = ClassMech | null | undefined;
type Fx = Skill['fx'];

const OUT = 0.2, AIR = 0.002, SCAR = 0.12, SCARS = 3, COIN = 0.05, TOLL = 0.4, MEND = 0.04, COINS = 4, RELIGHT = 4, KILL = 0.35, BREATH = 0.4, TEAR = [0.4, 1.6];
/** Breath for an attack and for a skill that lands from outside; how often in a fight it lifts the body. */
export const BREATH_HIT = 15, BREATH_SKILL = 25, RISES = 3;
const x = (cm: Cm, k: string) => Number(cm?.x?.[k] ?? 0);
const pct = (n: number) => Math.round(Math.round(n * 1e6) / 1e4);
const val = (fx: Fx, k: string) => Number((fx as Record<string, unknown> | null | undefined)?.[k] ?? 0);

export const hasGhost = (cm: Cm) => cm?.c === 'deathless';
export const isRevenant = (cm: Cm) => cm?.k === 'breath';
export const isFerryman = (cm: Cm) => cm?.k === 'coins';
export const isTear = (s: Pick<Skill, 'fx'>) => !!s.fx && 'tear' in s.fx;
export const isCross = (s: Pick<Skill, 'fx'>) => !!s.fx && 'cross' in s.fx;

/** Out of the body; and: the body lies on the ground. */
export const outside = (cm: Cm) => !!cm?.gh;
export const bodyDown = (cm: Cm) => !!cm?.bo;
/** The health of the body, wherever the hero is. In a fight with monsters it waits in `bh` while they are outside; in the ring it stays where it was. */
export const bodyHp = (cm: Cm, hp: number) => (cm?.bo ? 0 : cm?.gh && cm.bh !== undefined ? cm.bh : hp);
/** What part of its health the body has lost. */
export const bodyGone = (cm: Cm, hp: number, max: number) => (cm?.bo ? 1 : Math.max(0, Math.min(1, 1 - bodyHp(cm, hp) / Math.max(1, max))));

export const candles = (cm: Cm) => cm?.wk ?? 0;
export const candleTop = (cm: Cm) => cm?.wm ?? 3;
/** Turns until the next candle lights again by itself; null when nothing is on its way. */
export const relightIn = (cm: Cm) => (outside(cm) || cm?.rg || candles(cm) >= candleTop(cm) ? null : Math.max(1, Math.max(1, RELIGHT - x(cm, 'ghost:light')) - (cm?.wt ?? 0)));
/** Turns that are left outside, this one included. */
export const turnsOut = (cm: Cm) => candles(cm) + (cm?.bn ? 1 : 0) + (bodyDown(cm) && isFerryman(cm) ? (cm?.n ?? 0) : 0);

/** Why the step out of the body or back into it is not possible now. */
export function stepRefuse(cm: Cm, turn: number): 'none' | 'down' | 'done' | 'dark' | null {
  if (!cm || cm.wk === undefined) return 'none';
  if (cm.bo) return 'down';
  if (cm.gs === turn) return 'done';
  return !cm.gh && candles(cm) <= 0 ? 'dark' : null;
}

/** With so many collected Coins a candle lights again (not in the ring). */
export const COINS_LIGHT = 2;
/** Percent of damage: for being outside, for the scars, for the Coins on the foe. */
export const outPct = (cm: Cm) => pct(OUT + x(cm, 'ghost:dmg'));
/** Every point of Breath makes a Revenant hit harder while they keep it. */
export const breathPct = (cm: Cm, n = cm?.n ?? 0) => Math.round(1000 * AIR * n) / 10;
export const scars = (cm: Cm) => Math.min(cm?.sc ?? 0, SCARS + x(cm, 'scar:max'));
export const scarPct = (cm: Cm, n = scars(cm)) => pct((SCAR + x(cm, 'scar:dmg')) * n);
export const coinTop = (cm: Cm) => COINS + x(cm, 'coin:cap');
export const coinPct = (cm: Cm, n = cm?.n ?? 0) => pct((COIN + x(cm, 'coin:dmg')) * n);
/** What stepping back into the body collects: damage in percent of attack and health in percent (before healing power). */
export const toll = (cm: Cm, n = cm?.n ?? 0) => ({ dmg: pct(TOLL * (1 + x(cm, 'coin:toll')) * n), heal: pct((MEND + x(cm, 'coin:heal')) * n) });
/** Tear Loose: percent of attack, now. */
export const tearPct = (cm: Cm, hp: number, max: number) => pct((TEAR[0] + TEAR[1] * bodyGone(cm, hp, max)) * (1 + x(cm, 'tear:dmg')));
/** With how much health the body gets up: after a kill, and at 100 Breath. */
export const riseHp = (cm: Cm) => ({ kill: pct(KILL + x(cm, 'ghost:rise')), breath: pct(BREATH + x(cm, 'ghost:rise')) });
export const risesLeft = (cm: Cm) => Math.max(0, RISES - (cm?.ru ?? 0));

/** What the body, the candles and the Coins add to a skill right now, in percent of attack. */
export function ghostNote(cm: Cm, fx: Fx, hp: number, max: number): { k: 'out' | 'gone' | 'toll' | 'snuff'; n: number } | null {
  if (!cm || cm.wk === undefined || !fx) return null;
  if (val(fx, 'out')) return outside(cm) ? { k: 'out', n: pct(val(fx, 'out')) } : null;
  if (val(fx, 'gone')) { const n = pct(val(fx, 'gone') * bodyGone(cm, hp, max)); return n > 0 ? { k: 'gone', n } : null; }
  if (val(fx, 'toll')) return isFerryman(cm) && (cm.n ?? 0) > 0 ? { k: 'toll', n: pct(val(fx, 'toll') * (cm.n ?? 0)) } : null;
  if (val(fx, 'snuff')) return candles(cm) > 1 ? { k: 'snuff', n: pct(val(fx, 'snuff')) } : null;
  return null;
}
