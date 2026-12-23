// v0.38.2: giants, the monsters of the far lands that are fought by a party. The rules are giant_plan, giant_act and giant_free in
// supabase/migrations/0288_whalefall.sql (docs/DEVELOPMENT.md "Giants"); here is only what the fight window
// needs to know; its words are in giantwords.ts.
export type Trick = 'grip' | 'blow' | 'sweep' | /** v0.38.6, the Sunless Coast */ 'snuff' | 'stare' | /** v0.38.8, Worldsend */ 'chain' | 'ledge';
/** Mirrors combat_tune giant_* (tests/db/whalefall.test.mjs compares them). */
export const GIANT = { min: 3, free: 0.03, crush: 0.12, blow: 2.2, sweep: 0.5, up: 0.15, pay: 2.5, dark: 0.35, stare: 1.3, chain: 0.45, ledge: 0.5 };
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
  /** The turn it swallows the light unless somebody shelters it. */
  sn?: number;
  /** The turn its eye strikes whoever hurt it the most in it. */
  st?: number;
  /** The turn of the chain, and who is chained to whom. */
  cn?: number;
  ch?: [string, string][];
  /** The turn the ground breaks unless half of the heroes hold it. */
  lg?: number;
  up?: boolean;
}

export interface GiantView {
  /** Someone is in its grip: who, and how much the others have done of what tears them loose. */
  held: { id: string; done: number; need: number; last: boolean } | null;
  /** The great blow is announced (falls next turn) or falls at the end of this one. */
  blow: { id: string; now: boolean } | null;
  sweep: boolean;
  /** It draws the light in this turn: so many heroes must Defend, so many already do. */
  snuff: { need: number } | null;
  /** The hungry eye is open: who has hurt it the most in this turn, and that hero's share of all damage. */
  stare: { id: string | null; share: number; hurt: number } | null;
  /** Heroes who are chained together: of each pair exactly one has to Defend. */
  chains: [string, string][];
  /** The ground cracks: so many heroes must Defend. */
  ledge: { need: number } | null;
  /** It is nearly down, and must be struck by two heroes in the turn it falls. */
  two: boolean;
}
export function giantView(g: GiantState | null | undefined, turn: number, hp: number, max: number, last: boolean, heroes = 1): GiantView {
  const hits = g?.t === turn ? Object.entries(g.h ?? {}).reduce((a, [id, n]) => a + (id === g.hold ? 0 : Number(n)), 0) : 0;
  const eyed = g?.st === turn && g.t === turn ? Object.entries(g.h ?? {}).map(([id, n]) => [id, Number(n)] as const).filter(([, n]) => n > 0).sort((a, b) => b[1] - a[1]) : [];
  const all = eyed.reduce((a, [, n]) => a + n, 0), share = all ? eyed[0][1] / all : 0;
  return {
    snuff: g?.sn === turn ? { need: flamesNeed(heroes) } : null,
    stare: g?.st === turn ? { id: eyed[0]?.[0] ?? null, share, hurt: starePart(share, heroes) } : null,
    held: g?.hold ? { id: g.hold, done: Math.round(hits), need: Math.ceil(max * GIANT.free), last: (g.hu ?? 0) <= turn } : null,
    blow: g?.blow && (g.bt ?? 0) >= turn ? { id: g.blow, now: g.bt === turn } : null,
    sweep: g?.sw === turn,
    chains: g?.cn === turn ? g.ch ?? [] : [],
    ledge: g?.lg === turn ? { need: Math.floor(heroes / 2) } : null,
    two: !!g && !g.up && last && hp <= max * 0.2,
  };
}
/** How many of n heroes have to shelter the light (server: gi_flame). */
export const flamesNeed = (n: number) => Math.max(1, Math.ceil(n / 5));
/** What the eye takes from the hero it finds, as a share of their health: `share` is what that hero did of the turn's damage. Defend halves it. */
export const starePart = (share: number, n: number) => GIANT.stare * share * Math.max(1, n / 4);
/** What the great blow costs each of n heroes who stand under it, in percent of their health (Defend halves it). */
export const blowShare = (n: number) => Math.round((GIANT.blow / Math.max(1, n)) * 100);
