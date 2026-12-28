// v0.43.0: the choices at a workbench on a PC (BenchDesk.svelte): one is open at a time.
export interface BenchStep {
  id: string;
  /** What it is about: "Shape". */
  label: string;
  /** What is picked, and what that gives. */
  value: string;
  sub?: string;
  /** At the end of the line: how much of it you have. */
  right?: string;
  tone?: '' | 'good' | 'bad';
  /** Somebody chose it once, so it is not only what the bench began with. */
  done?: boolean;
  /** Only to read: it has no number and nothing leads to it. */
  quiet?: boolean;
}

/**
 * Which choice is open after one was made at `id`. The first time through the bench it is the next one that nobody has made yet, so the choices lead from the piece to its heart.
 * Later a choice stays open: whoever changes the metal again wants to compare. `was`: this one had been made before.
 */
export function stepAfter(steps: BenchStep[], id: string, was: boolean): string {
  if (was) return id;
  const i = steps.findIndex((s) => s.id === id);
  return steps.slice(i + 1).find((s) => !s.done && !s.quiet)?.id ?? id;
}
