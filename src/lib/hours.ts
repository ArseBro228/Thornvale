// v0.35.5: the Hourkeeper on the client: what taking turns back is worth and costs, how long until an owed turn is wanted, and what is still to land.
// The rules live on the server (0265_hourkeeper.sql, tests/db/hourkeeper.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Skill } from './types';

type Cm = ClassMech | null | undefined;
type Sk = Pick<Skill, 'fx'>;
/** A turn that is over: which one, the health at its start, the shield the foe had then, the damage dealt in it, and the blows that missed in it (in attacks). */
export interface Memory { t: number; h: number; s: number; d: number; m: number }

export const STOP_COST = 4;
const SHARE = 0.6, ECHO = 0.4, DEBT_DMG = 0.08, DEBT_MAX = 2, DEBT_LATE = 4, DEBT_YOUNG = 2, DEBT_COST = 3, DEBT_RING = 3;
const x = (cm: Cm, k: string) => Number(cm?.x?.[k] ?? 0);
const pct = (n: number) => Math.round(100 * n);
const has = (s: Sk, k: string) => !!s.fx && k in s.fx;

export const hasHours = (cm: Cm) => cm?.c === 'hourkeeper';
export const isPast = (cm: Cm) => cm?.k === 'past';
export const isFuture = (cm: Cm) => cm?.k === 'future';
export const isStop = (s: Sk) => has(s, 'stop');
export const isLend = (s: Sk) => has(s, 'lend');
export const isRepay = (s: Sk) => has(s, 'repay');

export const sandTop = (cm: Cm) => 6 + x(cm, 'sand:cap');
/** Damage of the Sand in hand, in percent. */
export const sandPct = (cm: Cm) => Math.round(1000 * x(cm, 'sand:held') * (cm?.n ?? 0)) / 10;

// --- Back ------------------------------------------------------------------------------------
export const backTop = (cm: Cm) => 3 + x(cm, 'back:turns');
export const backCost = (k: number) => k + 1;
export const backLevel = (k: number) => (k <= 1 ? 1 : k === 2 ? 4 : 8);
/** Why so many turns cannot be taken back now, null when they can. */
export function backRefuse(cm: Cm, k: number, level: number): 'level' | 'memory' | 'sand' | null {
  if (level < backLevel(k)) return 'level';
  if (k > (cm?.mem?.length ?? 0)) return 'memory';
  return (cm?.n ?? 0) < backCost(k) ? 'sand' : null;
}
/** What taking back k turns brings: health, the damage that lands again, the blows that land after all (in percent of attack), a shield of your own (percent of health), and the shield the foe had. */
export function backGives(cm: Cm, k: number, hp: number, max: number, healPow = 0): { hp: number; echo: number; land: number; shield: number; party: number; foe: number } | null {
  const mem = cm?.mem ?? [], at = mem[mem.length - k];
  if (k < 1 || !at) return null;
  const last = mem.slice(-k), lost = Math.max(0, Math.min(max, at.h) - hp);
  return {
    hp: Math.min(lost, Math.round(lost * (SHARE + x(cm, 'back:heal')) * (1 + healPow))),
    echo: isPast(cm) ? Math.round(last.reduce((n, e) => n + e.d, 0) * (ECHO + x(cm, 'back:dmg'))) : 0,
    land: pct(last.reduce((n, e) => n + e.m, 0)), shield: pct(x(cm, 'back:shield') * k), party: pct(x(cm, 'back:party') * k), foe: at.s,
  };
}

// --- Ahead -----------------------------------------------------------------------------------
export const owed = (cm: Cm) => cm?.db?.length ?? 0;
export const debtTop = (cm: Cm) => DEBT_MAX + x(cm, 'debt:max');
export const debtPrice = (cm: Cm) => Math.max(1, DEBT_COST - x(cm, 'debt:cheap'));
/** What the owed turns add to the damage, in percent; `n`: with that many. */
export const debtPct = (cm: Cm, n = owed(cm)) => pct((DEBT_DMG + x(cm, 'debt:dmg')) * n);
/** The turns until each owed turn is wanted at the latest, the oldest first (0: now), and until it may be, once you are under half health. In the ring the rival may want it at any time. */
export const debtsLeft = (cm: Cm, turn: number, ring = false): { late: number; soon: number }[] =>
  (cm?.db ?? []).map((t) => ({ late: Math.max(0, t + (ring ? DEBT_RING : DEBT_LATE) + x(cm, 'debt:late') - turn), soon: ring ? 0 : Math.max(0, t + DEBT_YOUNG - turn) }));
export const borrowRefuse = (cm: Cm, turn: number): 'once' | 'full' | null => (cm?.bt === turn ? 'once' : owed(cm) >= debtTop(cm) ? 'full' : null);
export const payRefuse = (cm: Cm): 'none' | 'sand' | null => (!owed(cm) ? 'none' : (cm?.n ?? 0) < debtPrice(cm) ? 'sand' : null);
export const stopRefuse = (cm: Cm, cd: number): 'cd' | 'sand' | null => (cd > 0 ? 'cd' : (cm?.n ?? 0) < STOP_COST ? 'sand' : null);
/** The blows that are on their way: how many turns from now each lands (0: at the end of this one), and how hard, in percent of attack. */
export const onTheWay = (cm: Cm): { left: number; pct: number; dt: string }[] => (cm?.lt ?? []).map((e) => ({ left: e.t - 1, pct: pct(e.m * (1 + x(cm, 'later:dmg'))), dt: e.dt }));

/** What Sand, owed turns or the last turn add to a skill right now. held, pour, owe: percent of attack; again: damage. */
export function hourNote(cm: Cm, fx: Record<string, unknown> | null | undefined): { k: 'held' | 'pour' | 'owe' | 'again'; n: number } | null {
  if (!hasHours(cm) || !fx) return null;
  const n = cm?.n ?? 0;
  if ('pour' in fx && n > 0) return { k: 'pour', n: pct(Number(fx.pour) * n) };
  if ('held' in fx && n > 0) return { k: 'held', n: pct(Number(fx.held) * n) };
  if ('owe' in fx && owed(cm) > 0) return { k: 'owe', n: pct(Number(fx.owe) * owed(cm)) };
  const d = cm?.mem?.[cm.mem.length - 1]?.d ?? 0;
  if ('again' in fx && d > 0) return { k: 'again', n: Math.round(d * Number(fx.again)) };
  return null;
}
