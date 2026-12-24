// v0.40.1: the patch notes are written in src/lib/patchnotes.ts, all of them, newest first. The build makes two files of
// that list, because all notes there ever were (136 kB compressed) went to every player with every release:
//   virtual:patchnotes         the newest notes, and the version numbers of the rest
//   virtual:patchnotes-older   the rest, fetched by "Show older updates"
import { statSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

/** What's new begins with three notes; with fewer than this here, it would need the other file at once. */
export const LEAST = 4;

/**
 * Whole minor versions (0.39.x) from the newest on until there are enough: so the older notes stay the same file, release after release.
 * @template {{ version: string }} N
 * @param {N[]} notes newest first
 */
export function splitNotes(notes) {
  const minor = (n) => n.version.split('.').slice(0, 2).join('.');
  let i = 0;
  while (i < notes.length && (i < LEAST || minor(notes[i]) === minor(notes[i - 1]))) i++;
  return { recent: notes.slice(0, i), older: notes.slice(i) };
}

/** @returns {import('vite').Plugin} */
export function patchNotes(file) {
  const ids = ['virtual:patchnotes', 'virtual:patchnotes-older'];
  return {
    name: 'thornvale-patch-notes',
    resolveId: (id) => (ids.includes(id) ? `\0${id}` : undefined),
    async load(id) {
      if (!ids.includes(id.slice(1)) || id[0] !== '\0') return;
      this.addWatchFile(file);
      const { PATCH_NOTES } = await import(`${pathToFileURL(file).href}?t=${statSync(file).mtimeMs}`);
      const { recent, older } = splitNotes(PATCH_NOTES);
      return id.endsWith('-older') ? `export const OLDER_NOTES = ${JSON.stringify(older)};`
        : `export const PATCH_NOTES = ${JSON.stringify(recent)};\nexport const OLDER = ${JSON.stringify(older.map((n) => n.version))};`;
    },
  };
}
