// v0.25.3: Specialist Charters: one per gathering or crafting profession, unlocked at the Royal Court,
// perks raised at that profession's Master.
import { supabase } from './supabase';
import { act, toast } from './game.svelte';
import { errText } from './logtext.svelte';

export type CharterBranch = 'mastery' | 'guild' | 'workshop' | 'capstone';
export interface CharterCost {
  level: number;
  gold: number;
  relic: string;
  relic_n: number;
  tier: number;
  n: number;
  /** Materials of that tier or higher the hero has. */
  have: number;
}
export interface CharterNode {
  id: string;
  branch: CharterBranch;
  slot: number;
  name: string;
  blurb: string;
  per_rank: number;
  max_rank: number;
  /** 3 = arrives with the guild update. */
  stage: number;
  rank: number;
  cost: CharterCost | null;
}
export interface Charter {
  prof: string;
  name: string;
  title: string;
  kind: 'craft' | 'gather';
  mat_kind: string;
  trial: 'item' | 'mat';
  trial_n: number;
  level: number;
  unlocked: boolean;
  capstone: string | null;
  trial_item: { id: number; name: string; rarity: string; quality: string } | null;
  trial_have: number | null;
  nodes: CharterNode[];
}
export interface CharterState {
  gold: number;
  side: string | null;
  rep: number;
  owned: number;
  next_gold: number;
  next_rep: number;
  unlock_level: number;
  cap_level: number;
  cap_gold: number;
  cap_rep: number;
  cap_codex: number;
  swap_gold: number;
  at_court: boolean;
  at_master: string | null;
  relics: Record<string, number>;
  charters: Charter[];
}

export const charters = $state<{ state: CharterState | null }>({ state: null });

export const BRANCH_LABEL: Record<CharterBranch, string> = {
  mastery: 'Mastery',
  guild: 'Guild service',
  workshop: 'Workshop',
  capstone: 'Capstones',
};

export const MAT_LABEL: Record<string, string> = {
  ingot: 'ingots', plank: 'planks', leather: 'leather', herb: 'herbs', cutgem: 'cut gems', essence: 'essence',
  food: 'fish and ingredients', ore: 'ore', wood: 'logs', hide: 'hides',
};

export async function loadCharters() {
  const { data, error } = await supabase.rpc('charter_state');
  if (error) {
    toast(errText(error), 'error');
    return;
  }
  charters.state = data as CharterState;
}
async function run(fn: string, args: Record<string, unknown>, done?: string) {
  const s = await act<CharterState>(fn, args, true);
  if (s) {
    charters.state = s;
    if (done) toast(done);
  }
}
export const unlockCharter = (prof: string) => run('charter_unlock', { p_prof: prof }, 'The Crown seals your charter.');
export const rankUp = (node: string) => run('charter_rank_up', { p_node: node });
export const takeCapstone = (node: string) => run('charter_capstone', { p_node: node });
