// v0.40.0: a piece nobody should sell by a slip of the finger: rare or better, or with work in it.
import type { InventoryEntry } from './types';

const GOOD = new Set(['rare', 'epic', 'legendary', 'mythical', 'secret']);
type Piece = Pick<InventoryEntry, 'name' | 'enchanted'> & Partial<Pick<InventoryEntry, 'rarity' | 'upgrade' | 'temper' | 'heart' | 'reforged'>>;
export const precious = (e: Piece): boolean =>
  GOOD.has(e.rarity ?? '') || e.enchanted || (e.upgrade ?? 0) > 0 || / \+\d+(?= ·|$)/.test(e.name) || !!e.temper || !!e.heart || !!e.reforged;
