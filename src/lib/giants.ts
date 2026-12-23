// v0.38.1: giants, the monsters of the far lands that are fought by a party. The rules are giant_plan, giant_act and giant_free in
// supabase/migrations/0288_whalefall.sql (docs/DEVELOPMENT.md "Giants"); here is only what the fight window
// needs to know; its words are in giantwords.ts.
export type Trick = 'grip' | 'blow' | 'sweep';
/** Mirrors combat_tune giant_* (tests/db/whalefall.test.mjs compares them). */
export const GIANT = { min: 3, free: 0.03, crush: 0.12, blow: 2.2, sweep: 0.5, up: 0.15, pay: 2.5 };
export const isGiant = (m: { tricks?: string[] | null } | null | undefined) => (m?.tricks?.length ?? 0) > 0;

/** monster state "gi": see the comment above m_state_new in the migration. */
export interface GiantState {
  tr: Trick[];
  t?: number;
  h?: Record<string, number>;
  /** The hero it holds, and the last turn of the grip. */
  hold?: string;
  hu?: number;
  /** Over whom it stands, and the turn the great blow falls. */
  blow?: string;
  bt?: number;
  /** The turn it sweeps the field. */
  sw?: number;
  up?: boolean;
}

export interface GiantView {
  /** Someone is in its grip: who, and how much the others have done of what tears them loose. */
  held: { id: string; done: number; need: number; last: boolean } | null;
  /** The great blow is announced (falls next turn) or falls at the end of this one. */
  blow: { id: string; now: boolean } | null;
  sweep: boolean;
  /** It is nearly down, and must be struck by two heroes in the turn it falls. */
  two: boolean;
}
export function giantView(g: GiantState | null | undefined, turn: number, hp: number, max: number, last: boolean): GiantView {
  const hits = g?.t === turn ? Object.entries(g.h ?? {}).reduce((a, [id, n]) => a + (id === g.hold ? 0 : Number(n)), 0) : 0;
  return {
    held: g?.hold ? { id: g.hold, done: Math.round(hits), need: Math.ceil(max * GIANT.free), last: (g.hu ?? 0) <= turn } : null,
    blow: g?.blow && (g.bt ?? 0) >= turn ? { id: g.blow, now: g.bt === turn } : null,
    sweep: g?.sw === turn,
    two: !!g && !g.up && last && hp <= max * 0.2,
  };
}
/** What the great blow costs each of n heroes who stand under it, in percent of their health (Defend halves it). */
export const blowShare = (n: number) => Math.round((GIANT.blow / Math.max(1, n)) * 100);
