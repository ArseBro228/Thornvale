// The way back from a shown name to the game's own word. Server answers arrive translated (translateData), so a name from the game's
// data is English only in English: pictures, ids and rules that go by a name ask here first. No imports: the unit tests read this file.

/** A look-up from the translated name to the English one, for a dictionary of English -> translated. The first English name wins. */
export function wayBack(content: Record<string, string>): (shown: string) => string {
  const map = new Map<string, string>();
  for (const en in content) if (en.length < 60 && !map.has(content[en])) map.set(content[en], en);
  return (shown) => map.get(shown) ?? shown;
}

/** "Hearthmoor Isle" -> "hearthmoor-isle": what files are called that are named after places and creatures. */
export const slugOf = (english: string): string =>
  english.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
