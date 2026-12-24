// v0.40.8: the others of a party in a fight (PartyTiles, and the ranks in the picture). Only what is shown is decided here.
import type { PartyHero } from './types';

type H = Pick<PartyHero, 'character_id' | 'hp' | 'max_hp' | 'status' | 'done' | 'guarding' | 'gh' | 'away'>;

/** So many others are shown one by one on a phone; of more the ones worst off, and a tile that opens the rest. */
export const SHOWN = 6;
/** At this part of their health, or below, a hero is in need. */
export const LOW = 0.35;

export const hpPart = (h: Pick<H, 'hp' | 'max_hp' | 'status'>) => (h.status !== 'active' ? 0 : Math.max(0, Math.min(1, h.hp / Math.max(1, h.max_hp))));
export const isLow = (h: Pick<H, 'hp' | 'max_hp' | 'status'>) => h.status === 'active' && hpPart(h) <= LOW;
export const isReady = (h: Pick<H, 'status' | 'done'>) => h.status === 'active' && h.done;

export type Doing = 'fallen' | 'left' | 'ghost' | 'away' | 'guard' | 'ready' | 'thinking';
export const doing = (h: H): Doing =>
  h.status === 'lost' ? 'fallen' : h.status !== 'active' ? 'left' : h.away ? 'away' : h.gh ? 'ghost' : h.guarding ? 'guard' : h.done ? 'ready' : 'thinking';
export const SIGN: Record<Doing, string> = { fallen: '✖', left: '↩', ghost: '👻', away: '💤', guard: '🛡', ready: '✓', thinking: '⋯' };

/** How many tiles stand side by side on a phone: a name should never be cut. */
export const columns = (n: number) => (n <= 1 ? 1 : n === 2 || n === 4 ? 2 : 3);
/** The same on a wide screen, where everybody is shown. */
export const wideColumns = (n: number) => (n <= 4 ? Math.max(1, n) : n <= 6 ? 3 : n <= 10 ? 5 : n <= 12 ? 6 : 7);

/** Long names are set a little smaller: 0, 1 or 2 steps. */
export const nameStep = (name: string) => (name.length > 13 ? 2 : name.length > 10 ? 1 : 0);

/**
 * Whom the short list shows, by id: the ones worst off first, the fallen last. It is asked only when a new turn begins, so that
 * a tile never moves away under a thumb; whoever has not been in the list yet comes at the end.
 */
export const worstFirst = (all: H[]): string[] =>
  [...all].map((h, i) => ({ id: h.character_id, i, p: h.status === 'active' ? hpPart(h) : 2 })).sort((a, b) => a.p - b.p || a.i - b.i).map((x) => x.id);

/** The tiles of the short list: the hero you help stands first, then the order of this turn. */
export function shortList<T extends H>(all: T[], order: string[], aim: string | null, n = SHOWN - 1): T[] {
  const at = (h: T) => { const i = order.indexOf(h.character_id); return h.character_id === aim ? -1 : i < 0 ? order.length : i; };
  return [...all].sort((a, b) => at(a) - at(b)).slice(0, n);
}

export interface Rank { left: number; bottom: number; tall: number; row: number }
/**
 * Where the heroes behind the first four stand in the picture (in % of it): eight in a row, every row further back.
 * `hx` is where your own hero stands. A few stand in the gaps between the ones in front, not behind their backs.
 */
export function ranks(n: number, hx: number): Rank[] {
  const GAPS = [14, -13, 4.5, -4.5, 19.5, -21.5, 25, 9.5];
  return Array.from({ length: n }, (_, i) => {
    const row = Math.floor(i / 8), k = i % 8;
    return { left: Math.max(3, hx + GAPS[k] + (row % 2) * 2.4), bottom: 27 + row * 8, tall: 0.62 - row * 0.05, row };
  });
}
