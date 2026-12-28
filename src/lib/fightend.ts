// The end of a fight (migration 0333): what came of it and what is wise now, out of what the client has already. No question to the server.
import type { LogEntry } from './types';

/** The lines the server wrote into the journal in the same moment in which the fight ended, the first one first. */
export function linesOf<T extends Pick<LogEntry, 'id' | 'created_at'>>(log: T[], ended: string | null): T[] {
  const at = ended ? Date.parse(ended) : NaN;
  return log.filter((l) => Date.parse(l.created_at) === at).sort((a, b) => a.id - b.id);
}

/**
 * "You gather 3 Thick hide from the Grey Hulk": which material, and how much. The line has come in the language of the player, so the
 * name is looked for right behind the number: of two that fit ("Iron", "Iron ore") the longer one. Null: a line of another kind.
 */
export function gatheredIn(body: string, names: Iterable<readonly [id: string, name: string]>): { id: string; n: number } | null {
  const m = /^\D*(\d+) (.+)$/.exec(body);
  if (!m) return null;
  let best: { id: string; n: number } | null = null, long = 0;
  for (const [id, name] of names) if (name.length > long && m[2].startsWith(name)) { best = { id, n: Number(m[1]) }; long = name.length; }
  return best;
}

/** Below 60% of the health, and another fight like this one would cost more than what is left (after a defeat: always). */
export const tooHurt = (hp: number, max: number, taken: number, lost: boolean): boolean => max > 0 && hp < max * 0.6 && (lost || hp < taken);

/** Which button is the gold one: the way that the fight interrupted, the wounds of a hurt hero, a quest to hand in, else the next fight. */
export type Lead = 'trail' | 'tend' | 'step' | 'again' | 'back';
export const leadOf = (x: { trail: boolean; hurt: boolean; /** the next step is a quest that is done */ ready: boolean; again: boolean; step: boolean }): Lead =>
  x.trail ? 'trail' : x.hurt ? 'tend' : x.ready ? 'step' : x.again ? 'again' : x.step ? 'step' : 'back';
/** A step of nextstep.svelte.ts that only needs handing in. */
export const isReady = (key: string | undefined): boolean => !!key && (/^(in|letter):/.test(key) || (key.startsWith('court:') && key !== 'court:take'));
