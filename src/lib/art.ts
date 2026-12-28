// v0.28.1: painted pictures ("art slots"). Each slot has a fixed file name: src/assets/art/<slot>.webp.
// A slot shows its picture only when that file exists; otherwise nothing is drawn, so slots can be wired in
// ahead of the art. Slot names: login, race-picker, side-picker, city-<city>, district-<id>, place-<place>,
// land-<land>, terrain-<terrain>, npc-<townsperson id>. The full list with prompts and sizes is the art list doc:
// https://claude.ai/artifact/JdLWN8J9ZunBfcHq3xPuZo
// Every file is named by its content and listed for the client by scripts/lib/pictures.mjs, fetched only when shown, and kept on the device by the service worker.
import ART from 'virtual:pictures/art';
import { englishOf } from './i18n/index.svelte';
import { slugOf } from './i18n/english';

/** The picture of a slot, or null while it has no file. */
export const artUrl = (slot: string): string | null => ART[slot] ?? null;
/** "Hearthmoor Isle" -> "hearthmoor-isle", for slots named after places and people. v0.40.3: in every language of the game (cities had no picture in the others). */
export const artSlug = (shown: string): string => slugOf(englishOf(shown));

/** The paintings of a dungeon, best first: by its kind (crypt, forge, ice, mine, ruin, sunken, warren), else the one for all. */
export const dungeonArt = (kind: string | undefined): string[] => [`scene-dungeon-${kind}`, 'scene-dungeon'];

/**
 * v0.29.5: the hero portrait hero-<race>-<class>-<look> (look m / f), else hero-any-<class>, the one with a hidden face for every race and look; null while there is neither.
 * v0.42.4: `hidden` = the hero wears something over the face (faceHidden() in gearslots.ts), so the one with the hidden face goes first. The first eight classes have none.
 */
export const heroArt = (race: string | null | undefined, cls: string | null | undefined, look: string | null | undefined, hidden = false): string | null => {
  if (!race || !cls) return null;
  const own = look ? artUrl(`hero-${race}-${cls}-${look}`) : null, any = artUrl(`hero-any-${cls}`);
  return hidden ? any ?? own : own ?? any;
};

/** v0.42.4: the picture of somebody who fights beside a hero: a hired companion, the wolf of a ranger, a thornling. '' for summons and machines: they keep their sign. */
export const petArt = (p: { id?: string | null; merc?: string | null }): string => (p.merc ? `companion-${p.merc}` : p.id === 'wolf' || p.id === 'thornling' ? `mob-${p.id}` : '');
