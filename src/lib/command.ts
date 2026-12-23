// v0.35.4: the Marshal on the client: what an order costs and who hears it, how long a banner has stood, and how a plan is going.
// The rules live on the server (0264_marshal.sql, tests/db/marshal.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import type { Skill } from './types';

type Cm = ClassMech | null | undefined;
type Sk = Pick<Skill, 'fx'>;
export type Order = 'strike' | 'shields' | 'focus';
export type Step = 'a' | 's' | 'g';
/** A banner in the ground: the turn it was planted, who carries it (a hero in a fight with monsters, a place in the ring), the most turns that count, and what each is worth. */
export interface Banner { t: number; by: string; m: number; d: number; g: number }
/** The mark of Focus!: until which turn, what a hand is worth, and which hands have struck. */
export interface Focus { t: number; x: number; by: string[] }

export const COMMAND_MAX = 5, FOCUS_MAX = 5, PLAN_LEN = 3, VOID_COST = 3;
export const ORDER_LEVEL: Record<Order, number> = { strike: 1, shields: 4, focus: 8 };
const COST_ME = 3, COST_ONE = 2, COST_ALL = 4, SHIELD = 0.05, FOCUS = 0.08, DMG = 0.04, GUARD = 0.03, STEP = 0.2, BLOW = 1, MANA = 0.08, COVER = 0.12, HEAL = 0.06;
const x = (cm: Cm, k: string) => Number(cm?.x?.[k] ?? 0);
const pct = (n: number) => Math.round(100 * n);

export const hasCommand = (cm: Cm) => cm?.c === 'marshal';
export const isBanner = (cm: Cm) => cm?.k === 'banner';
export const isPlan = (cm: Cm) => cm?.k === 'plan';
const has = (s: Sk, k: string) => !!s.fx && k in s.fx;
export const isPlant = (s: Sk) => has(s, 'plant');
export const isCharge = (s: Sk) => has(s, 'charge');
export const isVoid = (s: Sk) => has(s, 'void');

/** The turns a banner has stood. Mirrors banner_n(). */
export const bannerTurns = (ba: Banner | null | undefined, turn: number) => (ba ? Math.max(0, Math.min(ba.m, turn - ba.t)) : 0);
/** What a banner adds to the damage and takes off a blow, in percent, after so many turns. */
export const bannerDmg = (ba: Banner | null | undefined, n: number) => pct((ba?.d ?? DMG) * n);
export const bannerGuard = (ba: Banner | null | undefined, n: number) => pct((ba?.g ?? GUARD) * n);
/** The blow of a charge, in percent of attack. */
export const chargeBlow = (cm: Cm, s: Sk, n: number) => pct(Number(s.fx?.charge ?? 0) * n * (1 + x(cm, 'banner:charge')));

/** The price of an order. tg: me, pet, all or a:<hero>. Mirrors order_cost(). */
export const orderCost = (o: Order, tg: string) => (o !== 'strike' ? 1 : tg === 'all' ? COST_ALL : tg === 'me' ? COST_ME : COST_ONE);
/** Why an order cannot be given now, null when it can. `mine`: your own banner stands here; `pets`: somebody follows you. */
export function orderRefuse(cm: Cm, o: Order, tg: string, turn: number, level: number, mine: boolean, pets: boolean): 'level' | 'once' | 'banner' | 'nobody' | 'command' | null {
  if (level < ORDER_LEVEL[o]) return 'level';
  if (cm?.og === turn) return 'once';
  if (o === 'strike' && tg === 'all' && !mine) return 'banner';
  if (o === 'strike' && tg === 'pet' && !pets) return 'nobody';
  return (cm?.n ?? 0) < orderCost(o, tg) ? 'command' : null;
}
/** The shield of Shields up!, in percent of the health. */
export const shieldPct = (cm: Cm) => Math.round(1000 * (SHIELD + x(cm, 'order:shield'))) / 10;
/** Damage that Strike! adds to the action, in percent. */
export const strikePct = (cm: Cm) => pct(x(cm, 'order:strike'));
export const freePct = (cm: Cm) => pct(x(cm, 'order:free'));
/** What every new hand adds under Focus!, in percent. */
export const focusPct = (cm: Cm) => pct(FOCUS + x(cm, 'order:focus'));
/** How many hands are on the foe, and what they add up to in percent; null when nobody has pointed at it. */
export function focusNow(fo: Focus | null | undefined, turn: number): { hands: number; pct: number; left: number } | null {
  if (!fo || fo.t < turn) return null;
  return { hands: fo.by.length, pct: pct(fo.x * fo.by.length), left: fo.t - turn + 1 };
}

/** Which step an action is, null when it does not count. Mirrors plan_letter(). */
export const planLetter = (act: string, near: boolean): Step | null =>
  act === 'attack' && near ? 'a' : act === 'guard' || act === 'defend' ? 'g'
    : act.startsWith('skill:') && !['skill:plant_the_banner', 'skill:charge_with_it', 'skill:countermand'].includes(act) ? 's' : null;
/** The step that the first action of this turn should be, null when nothing is judged now. */
export const planNext = (cm: Cm, turn: number): Step | null => (isPlan(cm) && cm?.pl && cm.pl !== '???' && cm.la !== turn ? ((cm.pl[cm.ps ?? 0] as Step) ?? null) : null);
/** Would this action keep to the plan? null: it is not judged. */
export function planFits(cm: Cm, act: string, near: boolean, s: Sk | null, turn: number): boolean | null {
  const want = planNext(cm, turn), l = planLetter(act, near);
  return want === null || l === null ? null : want === l || (l === 's' && !!s && has(s, 'fits'));
}
/** How many different steps are in it. */
export const planKinds = (pl: string) => new Set(pl).size;
/** What a finished plan is worth: more for every different step. Mirrors plan_worth(). */
export const planWorth = (cm: Cm, pl: string) => [0, 0.6, 1, 1.5][planKinds(pl)] * (1 + x(cm, 'plan:end'));
export const stepPct = (cm: Cm) => pct(STEP + x(cm, 'plan:step'));
/** The end of a plan, by its last step: a blow (percent of attack), mana and cooldowns, or a shield and health. */
export function planEnd(cm: Cm, pl: string): { k: Step; n: number; m: number; command: number } {
  const w = planWorth(cm, pl), k = pl[pl.length - 1] as Step, command = 1 + x(cm, 'plan:command');
  return k === 'a' ? { k, n: pct(BLOW * w), m: 0, command } : k === 's' ? { k, n: pct(MANA * w), m: planKinds(pl), command } : { k, n: pct(COVER * w), m: pct(HEAL * w), command };
}

/** Why one of the skills a Marshal always carries cannot be used now, null when it can. `cd`: turns until it is ready; `mine`: the banner here is your own. */
export function kitRefuse(cm: Cm, s: Sk, cd: number, ba: Banner | null | undefined, turn: number, mine: boolean): 'cd' | 'one' | 'none' | 'young' | 'command' | null {
  const n = cm?.n ?? 0;
  if (isCharge(s)) return !ba || !mine ? 'none' : bannerTurns(ba, turn) < 1 ? 'young' : null;
  if (cd > 0) return 'cd';
  if (isPlant(s)) return ba ? 'one' : n < 1 ? 'command' : null;
  return n < VOID_COST ? 'command' : null;
}
/** What Command or the banner adds to a skill right now, in percent of attack. */
export function commandNote(cm: Cm, fx: Record<string, unknown> | null | undefined, stood: number): { k: 'held' | 'flag'; n: number } | null {
  if (!hasCommand(cm) || !fx) return null;
  if ('held' in fx && (cm?.n ?? 0) > 0) return { k: 'held', n: pct(Number(fx.held) * (cm?.n ?? 0)) };
  if ('flag' in fx && stood > 0) return { k: 'flag', n: pct(Number(fx.flag) * stood) };
  return null;
}
