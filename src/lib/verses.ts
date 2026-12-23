// v0.35.9: the Unwritten on the client: the sentence and its Words, what a skill on the foe can read, a rhyme, the Corrections, and when the foe can be rewritten.
// The rules live on the server (0269_unwritten.sql, tests/db/unwritten.test.mjs compares the two). Free of Svelte so tests can import it.
import type { ClassMech } from './classmech';
import { STATES, openStates, type ComboState, type OpenStates } from './combos.ts';
import type { Skill } from './types';

type Cm = ClassMech | null | undefined;
type Part = Pick<Skill, 'dmg_type' | 'mult' | 'fx'>;

const WORD = 0.05, WORDS = 5, GREAT = 0.12, AGAIN = 3, RHYME = 0.25, REFRAIN = 0.6, REDS = 6, RED = 0.03, SOFT = 0.02, STRIKE = 0.35, NEED = 3;
const x = (cm: Cm, k: string) => Number(cm?.x?.[k] ?? 0);
const pct = (n: number) => Math.round(Math.round(n * 1e6) / 1e4);
const pct1 = (n: number) => Math.round(Math.round(n * 1e6) / 1e3) / 10;
const has = (s: Pick<Skill, 'fx'>, k: string) => !!s.fx && k in s.fx;

export const hasDesk = (cm: Cm) => cm?.c === 'unwritten';
export const isRhymester = (cm: Cm) => cm?.k === 'verse';
export const isProofreader = (cm: Cm) => cm?.k === 'proof';
/** A skill on a page of the Unwritten (`isBlank`: nothing is written there yet), a Great Work, an ink, and the two skills that take no turn. */
export const isPage = (s: Pick<Skill, 'fx'>) => has(s, 'page');
export const isBlank = (s: Part) => isPage(s) && !has(s, 'reads');
export const isGreat = (s: Pick<Skill, 'fx'>) => has(s, 'great');
export const isInk = (s: Pick<Skill, 'fx'>) => has(s, 'ink');
export const isRefrain = (s: Pick<Skill, 'fx'>) => has(s, 'refrain');
export const isStrike = (s: Pick<Skill, 'fx'>) => has(s, 'strikes');
/** The state a written skill reads ('*': whatever is there), or null. */
export const readsOf = (s: Pick<Skill, 'fx'>) => ((s.fx?.reads as string | undefined) ?? null) as ComboState | '*' | null;

export const words = (cm: Cm) => cm?.n ?? 0;
export const wordTop = (cm: Cm) => WORDS + x(cm, 'words:max');
/** Percent of damage for each Word: in a written skill, and in a Great Work. */
export const wordPct = (cm: Cm) => pct1(WORD + x(cm, 'words:dmg'));
export const greatPct = (cm: Cm) => pct1(GREAT + x(cm, 'great:dmg'));

/** The element that would rhyme now. */
export const rhymeOf = (cm: Cm) => (isRhymester(cm) ? (cm?.ut ?? null) : null);
export const rhymePct = (cm: Cm) => pct(RHYME + x(cm, 'rhyme:dmg'));
export const rhymes = (cm: Cm, s: Part) => isRhymester(cm) && isPage(s) && (has(s, 'rhymes') || rhymeOf(cm) === (s.dmg_type ?? 'physical'));
export const refrainPct = (cm: Cm) => pct(REFRAIN + x(cm, 'refrain:dmg'));

/** Proofreader: the Corrections on the foe, and what they do. */
export const reds = (cm: Cm) => cm?.um ?? 0;
export const redTop = (cm: Cm) => REDS + x(cm, 'red:max');
export const redPct = (cm: Cm, n = reds(cm)) => pct1((RED + x(cm, 'red:dmg')) * n);
export const softPct = (cm: Cm, n = reds(cm)) => pct1(Math.min(0.5, (SOFT + x(cm, 'red:soft')) * n));
export const strikePct = (cm: Cm, n = reds(cm)) => pct((STRIKE + x(cm, 'strike:dmg')) * n);
export const strikeNeed = NEED;

/** Turns until the foe can be rewritten again; 0: now. */
export const rewriteIn = (cm: Cm, turn: number) => (cm?.ur === undefined ? 0 : Math.max(0, cm.ur + Math.max(1, AGAIN - x(cm, 'rewrite:soon')) - turn));
/** Why the foe cannot be rewritten now. */
export function rewriteRefuse(cm: Cm, cs: OpenStates | null | undefined, to: string, turn: number): 'none' | 'wet' | 'empty' | 'same' | null {
  if (cm?.uw === undefined || !STATES.some((s) => s.id === to)) return 'none';
  if (rewriteIn(cm, turn) > 0) return 'wet';
  if (!openStates(cs, turn).length) return 'empty';
  return (cs?.[to as ComboState]?.t ?? -1) >= turn ? 'same' : null;
}

/** How much harder a written skill hits: `words`, `rhyme` and the whole of it in percent. `read`: it finds what it reads. null: nothing to say. */
export function verseNote(cm: Cm, s: Part, read: boolean): { words: number; rhyme: number; all: number; great: boolean } | null {
  if (cm?.uw === undefined || !isPage(s) || Number(s.mult ?? 0) <= 0) return null;
  const n = words(cm), great = isGreat(s);
  const w = (1 + (n * (great ? greatPct(cm) : wordPct(cm))) / 100) * (1 + Number(s.fx?.held ?? 0) * n);
  const r = rhymes(cm, s) ? rhymePct(cm) : 0;
  const all = w * (1 + r / 100) * (1 + x(cm, read ? 'read:dmg' : 'blank:dmg'));
  return all > 1.0001 ? { words: pct(w - 1), rhyme: r, all: pct(all - 1), great } : null;
}

/** What could be written over the state on the foe: the states that your skills read (`s`: one that does), the ones you can use this turn in front. */
export function rewrites<S extends Part>(cs: OpenStates | null | undefined, turn: number, mine: S[], ready: (s: S) => boolean): { st: ComboState; s: S; ok: boolean }[] {
  const on = openStates(cs, turn)[0]?.id, out: { st: ComboState; s: S; ok: boolean }[] = [];
  if (!on) return out;
  for (const s of mine) {
    const st = readsOf(s);
    if (!st || st === '*' || st === on) continue;
    const was = out.find((o) => o.st === st), ok = ready(s);
    if (!was) out.push({ st, s, ok });
    else if (ok && !was.ok) { was.s = s; was.ok = true; }
  }
  return out.sort((a, b) => Number(b.ok) - Number(a.ok));
}
/** Why Refrain or Strike It Out has to wait, apart from its cooldown. */
export const kitRefuse = (cm: Cm, s: Pick<Skill, 'fx'>): 'none' | 'few' | null => (isRefrain(s) ? (cm?.us ? null : 'none') : isStrike(s) && reds(cm) < NEED ? 'few' : null);
