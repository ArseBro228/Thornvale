// What an Auto-Battle run found, in the order a player cares for it (AutoReport.svelte): first what is better than what they wear now, then the rest.
import type { InventoryEntry } from './types';

export interface Found { id: string; name: string; rarity: string | null; slot: string; salvaged?: boolean; fate?: 'kept' | 'dismantled' | 'left'; why?: string | null; rule?: string | null }
export type Fate = 'kept' | 'dismantled' | 'left';
export const fateOf = (it: Pick<Found, 'fate' | 'salvaged'>): Fate => it.fate ?? (it.salvaged ? 'dismantled' : 'kept');
export const RANK: Record<string, number> = { mythical: 7, legendary: 6, epic: 5, rare: 4, uncommon: 3, common: 2, trash: 1 };
export const rank = (r: string | null | undefined) => RANK[r ?? ''] ?? 0;

type Piece = Pick<InventoryEntry, 'id' | 'equipped' | 'rarity' | 'acquired_at'> & { item: { id: string } };
/**
 * The finds that beat what the hero wears now, best first, each with its piece in the bag. The run marked them when they fell ('better', 'empty slot'),
 * but since then a better one may have been put on, or the piece sold: `beats` asks again. One piece answers for one find.
 */
export function betterFinds<P extends Piece>(items: Found[], bag: P[], beats: (p: P) => boolean): { it: Found; piece: P }[] {
  const free = bag.filter((p) => !p.equipped).sort((a, b) => Date.parse(b.acquired_at ?? '') - Date.parse(a.acquired_at ?? '')), out: { it: Found; piece: P }[] = [];
  for (const it of items) {
    if (fateOf(it) !== 'kept' || (it.why !== 'better' && it.why !== 'empty slot')) continue;
    const at = free.findIndex((p) => p.item.id === it.id && (p.rarity ?? null) === (it.rarity ?? null));
    if (at < 0) continue;
    const [piece] = free.splice(at, 1);
    if (beats(piece)) out.push({ it, piece });
  }
  return out.sort((a, b) => rank(b.it.rarity) - rank(a.it.rarity));
}
/** Of a time away the server plays the last 12 hours (offline_cap): how many milliseconds of a run fell before them. A group has a limit of its own. */
export function lostTime(run: { started_at: string; ended_at: string | null; group_run?: unknown }, gap: { since: string; back: string } | null): number {
  if (!gap || run.group_run) return 0;
  return Math.max(0, Math.min(run.ended_at ? Date.parse(run.ended_at) : Infinity, Date.parse(gap.back) - 12 * 3600_000) - Math.max(Date.parse(run.started_at), Date.parse(gap.since)));
}
/** Minutes until the last piece a full bag left behind is gone: it lies for 30, and none fell after the end of the run. 0: gone. */
export const groundLeft = (ended: string | null, now: number) => (ended ? Math.max(0, Math.ceil((Date.parse(ended) + 1800_000 - now) / 60_000)) : 30);
