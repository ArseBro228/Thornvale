// v0.40.1: /parts.json, by which the service worker (pwa/sw.js) makes files of a new release out of the ones it has.
//
// A file names the files it loads, and a name changes with the content behind it. So one changed line in lib/types.ts gives almost
// every file of the game another name and another content, although only names inside them differ. parts.json
// tells for every script: its shape (the text without those names), the names in order, and a checksum of the whole.
// The worker takes the old file of the same shape, writes the new names into it, and uses it when the checksum is right.
import { createHash } from 'node:crypto';

/** A name with a fingerprint, as it stands in a script ("./core-Ab12Cd34.js"). The same line is in pwa/sw.js. */
export const NAMED = /[\w.-]+-[\w-]{8}\.\w+/g;
export const sum = (text) => createHash('sha256').update(text).digest('hex').slice(0, 20);

/** @param {Record<string, string | null>} files the names in /assets/ and the text of the scripts (null for the others) */
export function partsOf(version, files) {
  const names = Object.keys(files).sort(), at = new Map(names.map((n, i) => [n, i]));
  const parts = [];
  for (const n of names) {
    const text = files[n];
    if (text === null) continue;
    const refs = [];
    const shape = text.replace(NAMED, (m) => (at.has(m) ? (refs.push(at.get(m)), '\0') : m));
    if (refs.length) parts.push([at.get(n), sum(shape), sum(text), refs]);
  }
  return { v: version, names, parts };
}
