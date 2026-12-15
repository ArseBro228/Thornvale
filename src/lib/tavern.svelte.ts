import { trObj } from './i18n/index.svelte';
import { errText } from './logtext.svelte';
// v0.8.1: companions hired at taverns. They fight beside the hero as separate units (battles.pets).
import { supabase } from './supabase';
import { keptQuery } from './contentcache';
import { game, refresh, toast } from './game.svelte';

export type MercRole = 'fighter' | 'archer' | 'mage' | 'healer' | 'guardian';
export type CompRarity = 'common' | 'uncommon' | 'rare' | 'epic' | 'legendary' | 'mythical';
export interface Merc {
  id: string;
  cls: string;
  name: string;
  icon: string;
  role: MercRole;
  dmg_type: string;
  hp_share: number;
  atk_share: number;
  def_share: number;
  heal_pct: number;
  taunt: boolean;
  min_level: number;
  blurb: string;
  cost: number;
}
export interface Companion {
  id: number;
  cls: string;
  rarity: CompRarity;
  cap: number;
  mult: number;
  xp: number;
  xp_next: number;
  tree: Record<string, number>;
  points: number;
  reset_cost: number;
  train_to: number;
  merc_id: string;
  name: string;
  title: string;
  icon: string;
  role: MercRole;
  dmg_type: string;
  level: number;
  active: boolean;
  wins: number;
  factor: number;
  hp_share: number;
  atk_share: number;
  def_share: number;
  heal_pct: number;
  taunt: boolean;
  train_cost: number;
}
/** v0.22.26: a recruit on the tavern board (rolled rarity and name). */
export interface Recruit {
  slot: number;
  merc_id: string;
  name: string;
  title: string;
  icon: string;
  role: MercRole;
  cls: string;
  dmg_type: string;
  rarity: CompRarity;
  cap: number;
  mult: number;
  level: number;
  hp_share: number;
  atk_share: number;
  def_share: number;
  heal_pct: number;
  taunt: boolean;
  blurb: string;
  taken: boolean;
  cost: number;
}
export interface TavernState {
  roster_max: number;
  active_max: number;
  reroll_cost: number;
  board_next: string;
  mats: Record<string, number>;
  board: Recruit[];
  mercs: Merc[];
  mine: Companion[];
}
export interface CompRarityRow {
  id: CompRarity;
  name: string;
  sort: number;
  cap: number;
  mult: number;
  branches: string[];
  depth: number;
  odds: number;
  asc_gold: number | null;
  asc_mats: Record<string, number> | null;
}
export interface CompNode {
  id: string;
  branch: string;
  cls: string | null;
  depth: number;
  name: string;
  descr: string;
  max_rank: number;
  kind: 'minor' | 'notable' | 'skill' | 'key';
}
export interface CompData {
  rarities: CompRarityRow[];
  nodes: CompNode[];
  branches: { cls: string; branch: string; title: string }[];
  mats: Record<string, string>;
}

export const ROLE_NAMES: Record<MercRole, string> = trObj({
  fighter: 'Fighter',
  archer: 'Archer',
  mage: 'Mage',
  healer: 'Healer',
  guardian: 'Guardian',
});

export const tavern = $state<{ state: TavernState | null; data: CompData | null }>({ state: null, data: null });

/** Companion rarities, tree nodes and Oath material names (content, loaded once). */
export async function loadCompData() {
  if (tavern.data) return;
  const [r, n, b, m] = await Promise.all([
    // v0.25.9: kept on the device while unchanged (see contentcache.ts).
    keptQuery<CompRarityRow>('companion_rarities', 'companion_rarities', () => supabase.from('companion_rarities').select('id,name,sort,cap,mult,branches,depth,odds,asc_gold,asc_mats').order('sort')),
    keptQuery<CompNode>('companion_nodes', 'companion_nodes', () => supabase.from('companion_nodes').select('id,branch,cls,depth,name,descr,max_rank,kind').order('id')),
    keptQuery<CompData['branches'][number]>('companion_branches', 'companion_branches', () => supabase.from('companion_branches').select('cls,branch,title').order('cls').order('branch')),
    keptQuery<{ id: string; name: string }>('oath_mats', 'resources', () => supabase.from('resources').select('id,name').eq('kind', 'oath').order('id')),
  ]);
  if (!r || !n || !b || !m) return;
  tavern.data = {
    rarities: r,
    nodes: n,
    branches: b,
    mats: Object.fromEntries(m.map((x) => [x.id, x.name])),
  };
}

export async function loadTavern() {
  const [{ data, error }] = await Promise.all([supabase.rpc('tavern_state'), loadCompData()]);
  tavern.state = error ? null : (data as TavernState);
}

/** Branch title: class branches by class, the rest by name. */
export const BRANCH_NAMES: Record<string, string> = trObj({
  might: 'Might', guard: 'Guard', bond: 'Bond', instinct: 'Instinct', ascendant: 'Ascendant',
});
export const BRANCH_NOTES: Record<string, string> = trObj({
  might: 'damage', guard: 'survival', bond: 'helps you', instinct: 'speed and luck', ascendant: 'mythic',
  class: 'class branch', class2: 'second class branch',
});
export const NODE_KIND: Record<string, string> = trObj({ minor: 'Bonus', notable: 'Notable', skill: 'Companion skill', key: 'Keystone' });

export function branchTitle(cls: string, branch: string): string {
  if (branch === 'class' || branch === 'class2') return tavern.data?.branches.find((b) => b.cls === cls && b.branch === branch)?.title ?? branch;
  return BRANCH_NAMES[branch] ?? branch;
}

/** The branches and nodes a companion's rarity opens, in display order. */
export function treeOf(c: { cls: string; rarity: CompRarity }) {
  const d = tavern.data;
  if (!d) return [];
  const r = d.rarities.find((x) => x.id === c.rarity);
  if (!r) return [];
  const order = ['class', 'class2', 'might', 'guard', 'bond', 'instinct', 'ascendant'].filter((b) => r.branches.includes(b));
  return order.map((b) => ({
    branch: b,
    title: branchTitle(c.cls, b),
    note: BRANCH_NOTES[b] ?? '',
    nodes: d.nodes
      .filter((n) => n.branch === b && (n.cls === null || n.cls === c.cls) && n.depth < r.depth)
      .sort((x, y) => x.depth - y.depth),
  }));
}
export const rarityRow = (id: string) => tavern.data?.rarities.find((r) => r.id === id) ?? null;
export const nextRarity = (id: string) => {
  const r = rarityRow(id);
  return r ? (tavern.data?.rarities.find((x) => x.sort === r.sort + 1) ?? null) : null;
};

async function call(fn: string, args: Record<string, unknown>, ok: string) {
  game.busy = true;
  try {
    const { data, error } = await supabase.rpc(fn, args);
    if (error) {
      toast(errText(error), 'error');
      return null;
    }
    toast(typeof data === 'string' ? ok.replace('{}', data) : ok);
    await Promise.all([refresh(), loadTavern()]);
    return data ?? true;
  } finally {
    game.busy = false;
  }
}

export const hire = (id: string) => call('tavern_hire', { p_merc: id }, '{} joins you.');
export const trainCompanion = (c: Companion) => call('companion_train', { p_id: c.id }, `${c.name} trained.`);
export const setActive = (c: Companion, on: boolean) =>
  call('companion_set_active', { p_id: c.id, p_active: on }, on ? `${c.name} fights beside you.` : `${c.name} waits at the tavern.`);
export const dismiss = (c: Companion) => call('companion_dismiss', { p_id: c.id }, `${c.name} leaves.`);
export const hireRecruit = (r: Recruit) => call('tavern_hire_recruit', { p_slot: r.slot }, '{} joins you.');
export const rerollBoard = () => call('tavern_reroll', {}, 'New faces at the tavern.');
export const resetTree = (c: Companion) => call('companion_tree_reset', { p_id: c.id }, `${c.name}'s points are free again.`);
export const ascend = (c: Companion) => call('companion_ascend', { p_id: c.id }, `${c.name} ascends!`);

/** Spends a point without the busy spinner or a toast: the tree updates in place. */
export async function learnNode(c: Companion, node: string): Promise<boolean> {
  const { data, error } = await supabase.rpc('companion_learn', { p_id: c.id, p_node: node });
  if (error) {
    toast(errText(error), 'error');
    return false;
  }
  c.tree = data as Record<string, number>;
  c.points = Math.max(0, c.points - 1);
  return true;
}

/** Share of the hero's stat this companion has now, as a whole percent. */
export const share = (v: number, factor = 1) => Math.round(Number(v) * Number(factor) * 100);
