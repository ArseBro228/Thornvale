// v0.39.4: the scene of a fight (BattleStage.svelte). The monsters stand in front of the painted land: their portraits
// (assets/art/mob-*.webp) cut out of their background, saved as assets/stage/<family>.webp by scripts/art/cutouts.py.
import { mobArt } from './areas';
import { artSlug, artUrl } from './art';
import { figureArt, figureBox, type Figure, type Outfit } from './dollart';
import type { Region, Zone } from './types';

const files = import.meta.glob('../assets/stage/*.webp', { eager: true, query: '?url', import: 'default' }) as Record<string, string>;
const CUT: Record<string, string> = {};
for (const [path, url] of Object.entries(files)) CUT[path.slice(path.lastIndexOf('/') + 1, -'.webp'.length)] = url;

/** v0.39.5: the painted sea (scripts/art/seas.py): `day` or `night` with the sky over it, and `water`, a strip that can be repeated. */
export const seaArt = (part: 'day' | 'night' | 'water'): string => CUT[`sea-${part}`] ?? '';

/** How much of the scene's height a beast of this family takes (1 = all of it), whether it hangs in the air, and which
 *  pictures look away from the hero and are turned around. */
const TALL: Record<string, number> = {
  rat: 0.5, beetle: 0.44, crab: 0.56, scorpion: 0.66, reptile: 0.58, spider: 0.62, fish: 0.46, moth: 0.56, bat: 0.58, swarm: 0.66, cat: 0.62,
  boar: 0.7, bird: 0.74, plant: 0.72, ooze: 0.7, fungus: 0.76, serpent: 0.84, wolf: 0.8, undead: 0.8, demon: 0.8, beast: 0.8, bandit: 0.84,
  giant: 1, construct: 0.98, ice: 1, bear: 1, stag: 1, crystal: 0.92, storm: 1, elemental: 1, horror: 0.92,
  'thorn-rabbit': 0.56,
};
const FLIES = new Set(['bat', 'moth', 'swarm', 'ghost', 'fish', 'fae']);
const TURN = new Set(['bandit', 'bird', 'cat', 'crystal', 'fish', 'ghost', 'giant', 'horror', 'rat', 'stag', 'swarm', 'wolf']);
const GROWN: Record<string, number> = { small: 0.82, large: 1.1, huge: 1.2 };

export interface Beast { url: string; tall: number; flies: boolean; turn: boolean }
/** The standing figure of a monster by the name on the screen. */
export function beast(name: string, size?: string | null, boss = false): Beast | null {
  const art = mobArt(name)?.slice(4) ?? 'horror';
  const url = CUT[art];
  if (!url) return null;
  return { url, tall: Math.min(1.12, (TALL[art] ?? 0.88) * (boss ? 1.14 : GROWN[size ?? ''] ?? 1)), flies: FLIES.has(art), turn: TURN.has(art) };
}

/** The painting behind a fight: of the place, else of its land, else of its kind of land. */
export function sceneOf(zone: Zone | undefined, land: Region | undefined): string {
  return [zone ? `place-${artSlug(zone.name)}` : '', zone?.dungeon ? 'scene-dungeon' : '', land ? `land-${artSlug(land.name)}` : ''].find((k) => k && artUrl(k)) ?? `terrain-${land?.terrain ?? (zone?.id.startsWith('sea_') ? 'coast' : 'meadow')}`;
}

const drawn = new Map<string, string>();
/** A dressed hero as a picture, worked out once for every look. */
export function heroUrl(who: Figure, worn: Outfit): string {
  const id = JSON.stringify([who.race, who.look, worn]);
  let url = drawn.get(id);
  if (!url) {
    const box = figureBox(worn), [, , w, h] = box.split(' ');
    url = `data:image/svg+xml,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="${box}" width="${w}" height="${h}">${figureArt(who, worn, 's')}</svg>`)}`;
    if (drawn.size > 40) drawn.clear();
    drawn.set(id, url);
  }
  return url;
}

/** Who stands where, in % of the scene's width. The two of you stay in the middle of the picture; every step between you opens the gap. */
const gap = (step: number): number => (step <= 0 ? 15 : 17 + Math.min(step, 8) * 6);
export const heroX = (dist: number | null): number => (dist === null ? 27 : 47 - gap(dist) / 2);
export const stepX = (step: number, dist: number | null): number => heroX(dist) + (dist === null ? 48 : gap(step));
