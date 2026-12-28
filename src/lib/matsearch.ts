// v0.42.3: looking for a material by its name. The server knows the English names only, so in another language the names that fit what was typed go
// along with it, with | between them (name_marks in migration 0343). A pure function: the names come from the page, the way back from the dictionary.
/** What the server is asked for, or null for everything. `shown` = every name as the player reads it, `english` = the way back to the English one. */
export function matSearch(typed: string, shown: string[], english: (name: string) => string): string | null {
  const q = typed.replaceAll('|', ' ').trim(), low = q.toLowerCase();
  if (!q) return null;
  const names = shown.filter((n) => n.toLowerCase().includes(low)).map(english).filter((n) => !n.toLowerCase().includes(low));
  return [q, ...new Set(names)].join('|');
}
