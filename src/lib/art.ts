// v0.28.1: painted pictures ("art slots"). Each slot has a fixed file name: src/assets/art/<slot>.webp.
// A slot shows its picture only when that file exists; otherwise nothing is drawn, so slots can be wired in
// ahead of the art. Slot names: login, race-picker, side-picker, city-<city>, district-<id>, place-<place>,
// land-<land>, terrain-<terrain>, npc-<townsperson id>. The full list with prompts and sizes is the art list doc:
// https://claude.ai/artifact/JdLWN8J9ZunBfcHq3xPuZo
// Files are fingerprinted by Vite, fetched only when shown, and kept on the device by the service worker.
const files = import.meta.glob('../assets/art/*.webp', { eager: true, query: '?url', import: 'default' }) as Record<string, string>;
const ART: Record<string, string> = {};
for (const [path, url] of Object.entries(files)) ART[path.slice(path.lastIndexOf('/') + 1, -'.webp'.length)] = url;

/** The picture of a slot, or null while it has no file. */
export const artUrl = (slot: string): string | null => ART[slot] ?? null;
/** "Hearthmoor Isle" -> "hearthmoor-isle", for slots named after places and people. */
export const artSlug = (s: string): string =>
  s.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');

/** v0.29.5: the hero portrait hero-<race>-<class>-<look> (look m / f), or null while it has no picture. */
export const heroArt = (race: string | null | undefined, cls: string | null | undefined, look: string | null | undefined): string | null =>
  race && cls && look ? artUrl(`hero-${race}-${cls}-${look}`) : null;
