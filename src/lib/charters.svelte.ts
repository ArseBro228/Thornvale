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

// v0.25.5: siege engines in the guild armoury, built by specialists at their Master.
export type EngineKind = 'ram' | 'ballista' | 'trebuchet' | 'fire_pot';
export interface EngineCost {
  prof: string;
  gold: number;
  mats: { label: string; n: number; have: number }[];
  /** The hero has the perk that builds it. */
  can: boolean;
}
export interface EngineState {
  guild: boolean;
  armoury: Partial<Record<EngineKind, number>>;
  costs: Record<EngineKind, EngineCost>;
}
export const ENGINES: EngineKind[] = ['ram', 'ballista', 'trebuchet', 'fire_pot'];
export const ENGINE_LABEL: Record<EngineKind, string> = {
  ram: 'Battering Ram', ballista: 'Ballista', trebuchet: 'Trebuchet', fire_pot: 'Fire Pot',
};
export const ENGINE_ICON: Record<EngineKind, string> = { ram: '🪵', ballista: '🏹', trebuchet: '🪨', fire_pot: '🔥' };
export const ENGINE_BLURB: Record<EngineKind, string> = {
  ram: 'Adds 3% of the garrison to one assault strike.',
  ballista: 'Up to 3 join each battle for the land as companies. Those still standing come back to the armoury.',
  trebuchet: 'Strikes 8% off a garrison from a neighbouring land, once per siege.',
  fire_pot: 'Makes one assault strike 50% stronger.',
};
export const engines = $state<{ state: EngineState | null }>({ state: null });

export async function loadEngines() {
  const { data, error } = await supabase.rpc('engine_state');
  if (!error) engines.state = data as EngineState;
}
export async function buildEngine(kind: EngineKind, n: number) {
  const s = await act<EngineState>('engine_build', { p_kind: kind, p_n: n }, true);
  if (s) {
    engines.state = s;
    toast('Built and sent to the guild armoury.');
  }
}
