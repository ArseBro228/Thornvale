// v0.34.5: skill combos on the client. Mirrors combo_opens() and combo_plan() of migration 0255 (tests/db/combos.test.mjs
// compares the two), so the skill cards can say what a skill opens or cashes in without asking the server. Texts: combotext.ts.
// Free of Svelte so tests can import it.
import type { DmgType } from './types';

export type ComboState = 'burning' | 'chilled' | 'bleeding' | 'poisoned' | 'cursed' | 'offbalance' | 'marked';
/** The fields of a skill that decide its combos (after Sigils: use effSkill()). */
export interface ComboSkill {
  kind?: string | null; mult?: number | string | null; stun?: boolean | null; dot_turns?: number | null; summon?: string | null; weak_turns?: number | null;
  dmg_type?: string | null; fx?: Record<string, unknown> | null;
}

export const STATES: { id: ComboState; icon: string; color: string }[] = [
  { id: 'burning', icon: '🔥', color: '#ff8a4c' }, { id: 'chilled', icon: '❄', color: '#7cc8ff' }, { id: 'bleeding', icon: '🩸', color: '#e86a6a' },
  { id: 'poisoned', icon: '☣', color: '#9fd05a' }, { id: 'cursed', icon: '👁', color: '#b48cff' }, { id: 'offbalance', icon: '💫', color: '#f0c860' },
  { id: 'marked', icon: '✦', color: '#e6a8f0' },
];

export const TYPES: DmgType[] = ['physical', 'fire', 'frost', 'lightning', 'poison', 'shadow', 'arcane'];

export const stateLook = (id: string) => STATES.find((s) => s.id === id) ?? STATES[0];

const OF_TYPE: Record<string, ComboState> = { fire: 'burning', frost: 'chilled', poison: 'poisoned', shadow: 'cursed', arcane: 'marked', lightning: 'offbalance' };

/** The state that belongs to a damage type. */
export const stateOf = (dt: string | null | undefined): ComboState => OF_TYPE[dt ?? ''] ?? 'bleeding';

/** The state this skill opens on a foe, or null. */
export function opens(s: ComboSkill): ComboState | null {
  const fx = s.fx ?? {};
  if ('opens' in fx) return ((fx.opens as string) || null) as ComboState | null;
  if (s.stun) return 'offbalance';
  if ('blight' in fx) return 'poisoned';
  if ((s.dot_turns ?? 0) > 0 && !s.summon) return OF_TYPE[s.dmg_type ?? ''] ?? 'bleeding';
  if ((s.weak_turns ?? 0) > 0) return OF_TYPE[s.dmg_type ?? ''] ?? 'offbalance';
  return null;
}

/** v0.35.9: the one state that a written skill cashes in ('*': whatever is there), or null. */
export const reads = (s: ComboSkill): ComboState | '*' | null => ((s.fx?.reads as string | undefined) || null) as ComboState | '*' | null;

/** A skill that only hits: it cashes in whatever is open. A blessing that also strikes (kind 'support') leaves it open. */
export const cashes = (s: ComboSkill) => Number(s.mult ?? 0) > 0 && s.kind !== 'support' && (reads(s) === '*' || (opens(s) === null && !reads(s)));

export type OpenStates = Partial<Record<ComboState, { t: number; by?: string }>>;

/** What this skill would cash in now, or null. */
export function closes(cs: OpenStates | null | undefined, s: ComboSkill, turn: number): ComboState | null {
  if (!cs || Number(s.mult ?? 0) <= 0 || s.kind === 'support') return null;
  // v0.35.9: a skill of the Unwritten says which state it reads ('*': any), whatever it leaves behind.
  const rd = reads(s), op = rd === '*' ? null : rd ?? opens(s);
  if (op) return (cs[op]?.t ?? -1) >= turn ? op : null;
  const list = openStates(cs, turn);
  return list.length ? list[0].id : null;
}

/** The states open on a foe this turn, the one that runs out first in front. */
export function openStates(cs: OpenStates | null | undefined, turn: number): { id: ComboState; left: number; by?: string }[] {
  return (Object.entries(cs ?? {}) as [ComboState, { t: number; by?: string }][])
    .filter(([, v]) => v.t >= turn)
    .sort((a, b) => a[1].t - b[1].t || (a[0] < b[0] ? -1 : 1))
    .map(([id, v]) => ({ id, left: v.t - turn + 1, by: v.by }));
}

/** What a combo does (see combo_plan() on the server for the keys). */
export interface ComboPlan {
  b: number; crack: number; pen?: boolean; splash?: number; surge?: boolean; heal?: number; mana?: number; cds?: number;
  weak?: [number, number]; swings?: number; seep?: [number, number]; leave?: string;
}

const r3 = (x: number) => Math.round(x * 1000) / 1000;

export function plan(st: ComboState, dt: string | null | undefined, o: { hp?: number; alone?: boolean; venom?: boolean; chain?: number; duet?: boolean; mastery?: number } = {}): ComboPlan {
  const p: ComboPlan = { b: 0, crack: 1 };
  let b = 0.25, heal = 0;
  const alone = o.alone ?? true;
  if (st === 'burning') { b = alone ? 0.45 : 0.25; if (!alone) p.splash = 0.4; }
  else if (st === 'chilled') b = 0.5;
  else if (st === 'bleeding') heal = 0.08;
  else if (st === 'poisoned') { b = o.venom ? 0.15 : 0.4; if (o.venom) p.surge = true; }
  else if (st === 'cursed') b = 0.2 + 0.6 * (1 - Math.max(0, Math.min(1, o.hp ?? 1)));
  else if (st === 'offbalance') { b = 0.2; p.pen = true; }
  else p.cds = 1;
  switch (dt ?? 'physical') {
    case 'fire': if (st !== 'burning') p.leave = 'burning'; break;
    case 'frost': p.weak = [0.2, 2]; break;
    case 'lightning': p.swings = 1; break;
    case 'poison': p.seep = [0.25, 3]; break;
    case 'shadow': heal += 0.05; break;
    case 'arcane': p.mana = 0.08; break;
    default: p.crack = 2;
  }
  if (o.duet) p.crack += 1;
  if (heal > 0) p.heal = r3(heal);
  const links = 0.1 * Math.max(0, (o.chain ?? 1) - 1);
  const chain = links <= 0.3 ? links : 0.3 + 0.3 * Math.log(1 + (links - 0.3) / 0.3);
  p.b = r3(b * (1 + chain) * (o.duet ? 1.3 : 1) + (o.mastery ?? 0));
  return p;
}

/** A foe's Poise: how many cracks it still holds. Mirrors poise_max(). */
export interface Poise { m?: number; n?: number; b?: number; k?: number }
export function poise(po: Poise | null | undefined, kind: string | null | undefined, heroes = 1): { left: number; max: number } {
  const max = po?.m ?? (kind === 'boss' ? 5 : kind === 'guard' ? 4 : 3) + Math.max(0, heroes - 1);
  return { left: po?.n ?? max, max };
}
export const isBroken = (po: Poise | null | undefined, turn: number) => (po?.b ?? -1) >= turn;
