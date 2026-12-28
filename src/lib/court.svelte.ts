// v0.25.2: the Royal Court in every capital, and the Envoys' halls over the sea: tasks for the crown, Royal Reputation and charter relics.
import { loadInto } from './loading.svelte';
import { act, serverNow, toast } from './game.svelte';

export type CourtPeriod = 'daily' | 'hard' | 'weekly';
export interface CourtReward {
  gold: number;
  xp: number;
  rep: number;
  /** Chance of an item for your level (1 = always). */
  item: number;
  /** Charter relics by resource id. */
  relics?: Record<string, number>;
  /** Chance of a Founders' Codex on top. */
  codex?: number;
}
export interface CourtTask {
  id: string;
  period: CourtPeriod;
  title: string;
  intro: string;
  act: string;
  need: number;
  progress: number;
  /** null = offered, not taken yet. */
  status: 'active' | 'ready' | 'claimed' | null;
  reward: CourtReward;
}
export interface CourtState {
  side: string | null;
  court: string | null;
  city: string | null;
  city_name: string | null;
  here: boolean;
  rep: number;
  reps: Record<string, number>;
  day_ends: string;
  week_ends: string;
  tasks: CourtTask[];
  relics: Record<string, number>;
}

export const court = $state<{ state: CourtState | null; /** The card's button leads to the list of tasks: the page of the building scrolls there once. */ look: boolean }>({ state: null, look: false });

/** From this level on kills in lands without a crown count for the court too. Mirrors ct('court_free_from'). */
export const COURT_FREE_FROM = 41;

/**
 * v0.42.1: which fights a task counts for a hero of this level, so that the card can say it in numbers: from which level on, and whether the land matters.
 * Mirrors court_kills(): fights in the lands of the own side (from COURT_FREE_FROM on also where no crown rules) up to 5 levels below the hero, bosses out in the world up to 8 below.
 */
export function countsFor(act: string, level: number): { from: number; lands: boolean; free: boolean } | null {
  if (act === 'hunt_home') return { from: Math.max(1, level - 5), lands: true, free: level >= COURT_FREE_FROM };
  if (act === 'boss') return { from: Math.max(1, level - 8), lands: false, free: true };
  return null;
}

/** The first sentence of a task tells why, the rest what to do: [tale, goal]. One sentence alone is the goal. */
export function splitIntro(intro: string): [string, string] {
  const at = intro.search(/[.!?…]\s/);
  return at < 0 ? ['', intro] : [intro.slice(0, at + 1), intro.slice(at + 2).trim()];
}

export const PERIOD_LABEL: Record<CourtPeriod, string> = { daily: 'Daily tasks', hard: 'Hard task of the day', weekly: 'Weekly tasks' };

let asked = 0;
/** v0.40.9: for the "Next step" card: asked for once, when the day of the tasks is over, and once a minute at most while a task runs. */
export function keepCourt(side: string) {
  const st = court.state;
  const old = !st || st.side !== side || serverNow() > new Date(st.day_ends).getTime();
  if (Date.now() - asked > (old ? 5_000 : 60_000) && (old || st.tasks.some((t) => t.status === 'active'))) void loadCourt();
}
export async function loadCourt() {
  asked = Date.now();
  await loadInto<CourtState>('court_state', (d) => { court.state = d; });
}
async function run(fn: string, task: string, done?: string) {
  const s = await act<CourtState>(fn, { p_task: task }, fn === 'court_claim');
  if (s) {
    court.state = s;
    if (done) toast(done);
  }
}
export const takeTask = (id: string) => run('court_take', id, 'Task taken. Hand it in here when it is done, or in any other hall that serves you.');
export const dropTask = (id: string) => run('court_drop', id);
export const claimTask = (id: string) => run('court_claim', id, 'Your service is written into the ledger. The rewards are in your journal.');
