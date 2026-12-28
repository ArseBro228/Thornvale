// What grows on the world map: which little drawings (trees, reeds, hills, dead trees, peaks) each kind of country has, and its landmark.
// The drawings themselves are in MapSymbols.svelte; where each one stands is worked out in mapplace.ts.
import type { Region, Terrain } from './types';

/** What the map's country is made from: a land, or a point of the open sea. */
export type Ground = Pick<Region, 'id' | 'x' | 'y' | 'terrain' | 'water' | 'parent'>;
export const terrainOf = (r: Pick<Region, 'terrain'>): Terrain => r.terrain ?? 'meadow';

export const KINDS: Record<Terrain, [string, number][]> = {
  meadow: [['trees', 7], ['field', 2], ['tree', 4]],
  fen: [['reeds', 5], ['pool', 3], ['tree', 1]],
  highland: [['hill', 5], ['thorn', 3], ['trees', 1]],
  ash: [['dune', 5], ['stump', 3]],
  wither: [['dead', 6], ['crack', 2]],
  mountain: [['peak', 8], ['snowpeak', 3]],
  fog: [['fog', 6], ['peak', 1]],
  fungal: [['mushroom', 5], ['darktree', 5], ['web', 1]],
  coast: [['wave', 8], ['rock', 2], ['ship', 1]],
  volcano: [['vent', 3], ['lavacrack', 4], ['smoke', 2], ['blackrock', 3]],
  desert: [['sanddune', 7], ['pillar', 1], ['bones', 1], ['palm', 1]],
  ice: [['icepeak', 4], ['snowpine', 4], ['icecrack', 2]],
  cavern: [['cave', 2], ['boulder', 5], ['stalag', 3]],
  storm: [['darkpeak', 5], ['stormcloud', 3]],
  crystal: [['crystal', 7], ['shard', 3]],
};
// One big landmark per land, so each one reads at a glance.
export const LANDMARK: Partial<Record<Terrain, string>> = {
  volcano: 'volcano', desert: 'temple', ice: 'glacier', cavern: 'cavemouth', storm: 'thunderpeak', crystal: 'spire',
  fungal: 'bigshroom', coast: 'lighthouse',
};
/** Every kind of drawing that can appear on the map. */
export const SYM_KINDS = [...new Set(['peak', 'snowpeak', ...Object.values(KINDS).flatMap((l) => l.map(([k]) => k)), ...Object.values(LANDMARK)])] as string[];
