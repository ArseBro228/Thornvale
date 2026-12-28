// v0.43.0: in which order the quest log lists what a hero has to do: what can be handed in (right here first), then the story, then whatever lies nearest.
export interface QuestOrder {
  ready: boolean;
  story: boolean;
  /** Seconds to the place where it goes on, 0 = right here; null: no way is known. */
  secs: number | null;
  level: number;
}
const far = (s: number | null) => s ?? Number.MAX_SAFE_INTEGER;
export function questOrder<Q>(all: Q[], of: (q: Q) => QuestOrder): Q[] {
  return all.map((q) => ({ q, o: of(q) })).sort((a, b) =>
    +b.o.ready - +a.o.ready
    || (a.o.ready ? +(b.o.secs === 0) - +(a.o.secs === 0) : 0)
    || +b.o.story - +a.o.story
    || far(a.o.secs) - far(b.o.secs)
    || a.o.level - b.o.level).map((x) => x.q);
}
/** A part of the main story: the one of a banner, or the thread of the isle. */
export const inStory = (id: string, isle: Record<string, { main?: boolean }>): boolean => id.startsWith('first_') || !!isle[id]?.main;

/** The row a key leads to from this one: arrows, Home and End; the same row at both ends. */
export function stepRow(key: string, at: number, n: number): number | null {
  if (!n) return null;
  if (key === 'ArrowDown') return Math.min(n - 1, at + 1);
  if (key === 'ArrowUp') return Math.max(0, at - 1);
  if (key === 'Home') return 0;
  return key === 'End' ? n - 1 : null;
}
