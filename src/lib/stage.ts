// v0.39.4: the scene of a fight (BattleStage.svelte). The monsters stand in front of the painted land: their portraits
// (assets/art/mob-*.webp) cut out of their background, saved as assets/stage/<family>.webp by scripts/art/cutouts.py.
import CUT from 'virtual:pictures/stage';
import { mobCut } from './areas';
import { artSlug, artUrl, dungeonArt } from './art';
import { figureArt, figureBox, type Figure, type Outfit } from './dollart';
import { artHere } from './gearart.svelte';
import type { Region, Zone } from './types';

/** v0.39.5: the painted sea (scripts/art/seas.py): `day` or `night` with the sky over it, and `water`, a strip that can be repeated. */
export const seaArt = (part: 'day' | 'night' | 'water'): string => CUT[`sea-${part}`] ?? '';

/** How much of the scene's height a beast of this family takes (1 = all of it), whether it hangs in the air, and which
 *  pictures look away from the hero and are turned around. */
const TALL: Record<string, number> = {
  rat: 0.5, beetle: 0.44, crab: 0.56, scorpion: 0.66, reptile: 0.58, spider: 0.62, fish: 0.46, moth: 0.56, bat: 0.58, swarm: 0.66, cat: 0.62,
  boar: 0.7, bird: 0.74, plant: 0.72, ooze: 0.7, fungus: 0.76, serpent: 0.84, wolf: 0.68, undead: 0.9, demon: 0.82, beast: 1, bandit: 0.84,
  giant: 1, construct: 0.98, ice: 1, bear: 1, stag: 1, crystal: 0.92, storm: 1, elemental: 1, horror: 0.92,
  'thorn-rabbit': 0.56,
  // the families and bosses painted after v0.41.6. A boss is drawn 1.14 times as tall as its number.
  wurm: 1, snake: 0.6, eel: 0.78, wyvern: 1, turtle: 0.5, lizard: 0.56, ram: 0.74, seal: 0.6, mammoth: 1.08, mole: 0.5, kobold: 0.62, yeti: 1.02, owlbear: 0.7, bogle: 0.5,
  gryphon: 0.96, harpy: 0.84, hawk: 0.66, gull: 0.5, hound: 0.66, jackal: 0.62, centipede: 0.5, leech: 0.46, treant: 1.08, thornling: 0.56, thornknight: 0.92, ghoul: 0.72, king: 0.98,
  wisp: 0.42, djinn: 1, siren: 0.7, sphinx: 0.94, jotun: 1.12, kraken: 1, dwarf: 0.66, reaver: 0.92,
  banshee: 0.9, corsair: 0.86, cultist: 0.86, draugr: 0.9, drowned: 0.86, legion: 0.9, mummy: 0.86, nomad: 0.86, 'the-sun-eaten-prince': 0.86,
  'plough-horror': 0.7, 'old-mother-bramble': 0.92, 'the-briarsworn-assassin': 0.82, 'the-root-coil': 0.84, 'quarry-colossus': 1, 'morwen-the-fen-hag': 0.84, 'the-toad-king': 0.78, 'nan-threepence': 0.74,
  'the-tide-mother': 0.96, 'the-thornwarden': 0.94, 'the-briar-stag': 0.96, 'the-molten-matriarch': 0.92, 'the-charred-khan': 0.92, 'the-white-silence': 0.96, 'the-thornfather': 1,
};
const FLIES = new Set(['bat', 'moth', 'swarm', 'ghost', 'fish', 'fae', 'wisp', 'banshee', 'gull', 'hawk', 'harpy', 'djinn', 'the-millers-ghast', 'the-white-silence']);
const TURN = new Set(['bandit', 'bird', 'cat', 'crystal', 'fish', 'ghost', 'giant', 'horror', 'rat', 'swarm']);
const GROWN: Record<string, number> = { small: 0.82, large: 1.1, huge: 1.2 };
/** v0.43.0: as tall as a figure can be with its head still in the picture: it stands 14% above the lower edge, 1 is 82% of the scene (BattleStage.svelte), and who hangs in the air rises by another 5%. */
const ROOM = { ground: 1.04, air: 0.99 };

export interface Beast { url: string; tall: number; flies: boolean; turn: boolean }
/** The standing figure of a monster by the name on the screen. */
export function beast(name: string, size?: string | null, boss = false): Beast | null {
  const art = mobCut(name, (k) => k in CUT) ?? 'horror';
  const url = CUT[art];
  if (!url) return null;
  const flies = FLIES.has(art);
  return { url, tall: Math.min(flies ? ROOM.air : ROOM.ground, (TALL[art] ?? 0.88) * (boss ? 1.14 : GROWN[size ?? ''] ?? 1)), flies, turn: TURN.has(art) };
}

/** The painting behind a fight: of the place, else of its land, else of its kind of land. */
export function sceneOf(zone: Zone | undefined, land: Region | undefined, /** of the dungeon */ kind?: string): string {
  return [zone ? `place-${artSlug(zone.name)}` : '', ...(zone?.dungeon ? dungeonArt(kind) : []), land ? `land-${artSlug(land.name)}` : ''].find((k) => k && artUrl(k)) ?? `terrain-${land?.terrain ?? (zone?.id.startsWith('sea_') ? 'coast' : 'meadow')}`;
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
    if (artHere()) drawn.set(id, url);   // (without the drawings the hero stands there without gear, for a moment)
  }
  return url;
}

/** Who stands where, in % of the scene's width. The two of you stay in the middle of the picture; every step between you opens the gap. */
const gap = (step: number): number => (step <= 0 ? 15 : 17 + Math.min(step, 8) * 6);
export const heroX = (dist: number | null): number => (dist === null ? 27 : 47 - gap(dist) / 2);
export const stepX = (step: number, dist: number | null): number => heroX(dist) + (dist === null ? 48 : gap(step));
