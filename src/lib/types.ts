export type ClassId = 'warden' | 'arcanist' | 'ranger';
export type Slot = 'weapon' | 'armor' | 'trinket' | 'backpack' | 'tome';
export const SLOTS: Slot[] = ['weapon', 'armor', 'trinket', 'backpack'];
export type Rarity = 'trash' | 'common' | 'uncommon' | 'rare' | 'epic' | 'legendary' | 'mythical';
export type StatId = 'str' | 'agi' | 'intellect' | 'vit';

export interface Character {
  id: string;
  name: string;
  class: ClassId;
  level: number;
  xp: number;
  gold: number;
  str: number;
  agi: number;
  intellect: number;
  vit: number;
  stat_points: number;
  action: 'hunt' | 'fight' | 'travel' | null;
  action_zone: string | null;
  action_ends_at: string | null;
  action_started_at: string | null;
  location: string;
  discovered: string[];
  last_boss_hit: string | null;
  kills: number;
  subclass: string | null;
  auto_monster: string | null;
}

export interface Stats {
  str: number;
  agi: number;
  intellect: number;
  vit: number;
  atk: number;
  def: number;
  max_hp: number;
  crit: number;
  dodge: number;
  /** Attacks per turn on average (1.0 = one). */
  speed: number;
  /** Chance that a basic attack hits twice. */
  double: number;
  gear_lifesteal: number;
}

export interface ItemTemplate {
  id: string;
  name: string;
  slot: Slot;
  rarity: Rarity;
  min_level: number;
  atk: number;
  def: number;
  str: number;
  agi: number;
  intellect: number;
  vit: number;
  value: number;
  speed: number;
  /** Extra bag slots (backpacks only). */
  capacity?: number;
  flavor: string | null;
}

export type Quality = 'crude' | 'normal' | 'fine' | 'superior' | 'masterwork';
export type BonusKey =
  | 'str' | 'agi' | 'intellect' | 'vit' | 'atk' | 'def' | 'hp_pct' | 'crit' | 'dodge' | 'speed' | 'double' | 'lifesteal';

/** One rolled copy of an item. */
export interface InventoryEntry {
  id: number;
  equipped: boolean;
  item: ItemTemplate;
  name: string;
  quality: Quality;
  quality_mult: number;
  rarity: Rarity;
  bonus: Partial<Record<BonusKey, number>>;
  durability: number | null;
  max_durability: number | null;
  enchanted: boolean;
  locked?: boolean;
  acquired_at?: string;
  value: number;
  repair_cost: number;
}

export function describeBonus(k: BonusKey, v: number): string {
  const p = (x: number) => `${Math.round(x * 1000) / 10}%`;
  switch (k) {
    case 'str': return `+${v} Strength`;
    case 'agi': return `+${v} Agility`;
    case 'intellect': return `+${v} Intellect`;
    case 'vit': return `+${v} Vitality`;
    case 'atk': return `+${v} attack`;
    case 'def': return `+${v} armor`;
    case 'hp_pct': return `+${p(v)} max HP`;
    case 'crit': return `+${p(v)} critical hit chance`;
    case 'dodge': return `+${p(v)} dodge`;
    case 'speed': return `+${v} attack speed`;
    case 'double': return `+${p(v)} double strike chance`;
    case 'lifesteal': return `heal ${p(v)} of damage dealt`;
  }
}

export interface LogEntry {
  id: number;
  kind: 'info' | 'win' | 'loss' | 'loot' | 'level' | 'boss';
  body: string;
  created_at: string;
}

export interface MyState {
  character: Character;
  stats: Stats;
  hp: number;
  xp_to_next: number;
  perk_points: number;
  perks: Record<string, number>;
  perk_effects: Record<string, number>;
  battle: Battle | null;
  records: Record<string, MonsterRecord>;
  server_time: string;
  inventory: InventoryEntry[];
  /** Bag space; missing on databases older than v0.2.0. */
  bag?: { used: number; capacity: number; from_str: number };
  /** Skills; missing on databases older than v0.2.1. */
  max_mana?: number;
  magic_power?: number;
  skill_slots?: number;
  /** Learned skills: id -> equipped. */
  my_skills?: Record<string, boolean>;
  log: LogEntry[];
}

export interface Zone {
  id: string;
  name: string;
  description: string;
  min_level: number;
  hunt_seconds: number;
  sort: number;
}

export interface Monster {
  id: string;
  zone_id: string;
  name: string;
  level: number;
  hp: number;
  atk: number;
  kind: 'normal' | 'aggressive' | 'boss';
  heavy_every: number | null;
  flavor: string | null;
}

export interface ZonePath {
  a: string;
  b: string;
  seconds: number;
}

export interface BattleLine {
  t: number;
  w: 'hero' | 'monster' | 'pet' | 'info';
  x: string;
}

export interface Battle {
  id: number;
  monster_id: string;
  monster_name: string;
  monster_level: number;
  mode: 'manual' | 'auto';
  kind: Monster['kind'];
  ambush: boolean;
  monster_heavy: number | null;
  status: 'active' | 'won' | 'lost' | 'fled';
  turn: number;
  hero_hp: number;
  hero_max_hp: number;
  monster_hp: number;
  monster_max_hp: number;
  swings_left: number;
  swings_total: number;
  skill_cd: number;
  skill_cds: Record<string, number>;
  m_weak_turns: number;
  m_weak_pct: number;
  mana?: number;
  max_mana?: number;
  shield?: number;
  dot_dmg?: number;
  dot_turns?: number;
  bandages: number;
  stunned: boolean;
  hero: Record<string, number | string>;
  log: BattleLine[];
  hits: number;
  crits: number;
  dmg_dealt: number;
  dmg_taken: number;
  best_hit: number;
  xp: number;
  gold: number;
  loot_item: string | null;
  started_at: string;
  ended_at: string | null;
}

export interface AutoStyle {
  skill: boolean;
  heal_below: number;
  flee_below: number;
  rest_at: number;
  keep_going: boolean;
}

export interface MonsterRecord {
  fights: number;
  kills: number;
  deaths: number;
  fled: number;
  dmg_dealt: number;
  dmg_taken: number;
  crits: number;
  best_hit: number;
  last_win_at: string | null;
  auto_style: AutoStyle;
}

export type FightAction = 'attack' | 'skill' | 'guard' | 'skip' | 'bandage' | 'flee' | `skill:${string}`;

export interface Skill {
  id: string;
  scope: 'universal' | 'class' | 'subclass';
  class: ClassId | null;
  subclass: string | null;
  kind: 'physical' | 'magic' | 'support';
  name: string;
  description: string;
  min_level: number;
  cooldown: number;
  mana: number;
  unlock_gold: number;
  /** Skill points needed to learn (1 every 2 levels). */
  skill_points?: number;
  /** Needs an Ancient Tome to learn. */
  tome: boolean;
  sort: number;
}

export interface ChatMessage {
  id: number;
  author: string;
  kind: 'player' | 'system';
  body: string;
  created_at: string;
}

export interface WorldBoss {
  name: string;
  level: number;
  hp: number;
  max_hp: number;
  generation: number;
}

export interface BossDamage {
  generation: number;
  character_id: string;
  name: string;
  damage: number;
  hits: number;
}

export const CLASSES: Record<ClassId, { name: string; blurb: string; primary: StatId }> = {
  warden: {
    name: 'Warden',
    blurb: 'Shield of the village. Strength hits harder and hardens armor. Most health.',
    primary: 'str',
  },
  arcanist: {
    name: 'Arcanist',
    blurb: 'Hedge-mage of ash and ember. Intellect fuels the strongest attacks, but you are fragile.',
    primary: 'intellect',
  },
  ranger: {
    name: 'Ranger',
    blurb: 'Hunter of the thorn-woods. Agility lands critical hits and dodges blows.',
    primary: 'agi',
  },
};

export const STAT_NAMES: Record<StatId, string> = {
  str: 'Strength',
  agi: 'Agility',
  intellect: 'Intellect',
  vit: 'Vitality',
};

export interface Subclass {
  id: string;
  class: ClassId;
  name: string;
  description: string;
  sort: number;
}

export type PerkEffect =
  | 'atk_pct' | 'def_pct' | 'hp_pct' | 'crit' | 'dodge' | 'crit_dmg' | 'lifesteal' | 'first_strike'
  | 'double_strike' | 'thorns' | 'weaken' | 'pet' | 'xp_pct' | 'gold_pct' | 'loot_pct' | 'boss_pct'
  | 'hunt_speed';

export interface Perk {
  id: string;
  class: ClassId;
  /** Path branch this node belongs to (null for the root and general branches). */
  subclass_id: string | null;
  /** General branch name (null on path branches). */
  branch: string | null;
  tier: number;
  sort: number;
  kind: 'root' | 'minor' | 'notable' | 'keystone';
  name: string;
  flavor: string | null;
  effect: PerkEffect;
  per_rank: number;
  max_rank: number;
  /** Position in steps from the root; y grows downward. */
  x: number;
  y: number;
  /** Neighbours toward the root. A node can be learned when it touches an owned node. */
  links: string[];
  req_subclass: string | null;
  req_level: number;
}

export interface SkillPoints {
  total: number;
  left: number;
}

/** Wins against a monster needed to unlock auto-combat for it. Mirrors auto_unlock_kills(). */
export const AUTO_COMBAT_KILLS = 20;
export const DEFAULT_AUTO_STYLE: AutoStyle = { skill: true, heal_below: 40, flee_below: 0, rest_at: 50, keep_going: false };
/** Mirrors boss_cooldown() and offline_cap() on the server. */
export const BOSS_COOLDOWN_MIN = 30;
export const OFFLINE_HOURS = 12;
export const BANDAGES_PER_FIGHT = 2;
const pct = (v: number) => `${Math.round(v * 1000) / 10}%`;
export function describeEffect(effect: PerkEffect, v: number): string {
  switch (effect) {
    case 'atk_pct': return `+${pct(v)} attack`;
    case 'def_pct': return `+${pct(v)} armor`;
    case 'hp_pct': return `+${pct(v)} max HP`;
    case 'crit': return `+${pct(v)} critical hit chance`;
    case 'dodge': return `+${pct(v)} dodge chance`;
    case 'crit_dmg': return `critical hits deal +${pct(v)} more damage`;
    case 'lifesteal': return `heal ${pct(v)} of the damage you deal`;
    case 'first_strike': return `your first hit in each fight deals +${pct(v)} damage`;
    case 'double_strike': return `+${Math.round(v * 100) / 100} attack speed`;
    case 'thorns': return `reflect ${pct(v)} of the damage you take`;
    case 'weaken': return `enemies deal ${pct(v)} less damage`;
    case 'pet': return `a companion hits for ${pct(v)} of your attack every turn`;
    case 'xp_pct': return `+${pct(v)} XP from fights`;
    case 'gold_pct': return `+${pct(v)} gold from fights`;
    case 'loot_pct': return `+${pct(v)} chance to find gear`;
    case 'boss_pct': return `+${pct(v)} damage to the world boss`;
    case 'hunt_speed': return `auto-combat searches and travel are ${pct(v)} faster`;
  }
}

/** XP multiplier from the level gap, same as the server's xp_gap(). */
export function xpGap(heroLevel: number, monsterLevel: number): number {
  const d = heroLevel - monsterLevel;
  if (d > 2) return Math.max(0.1, 1 - 0.15 * (d - 2));
  if (monsterLevel > heroLevel) return Math.min(1.4, 1 + 0.08 * (monsterLevel - heroLevel));
  return 1;
}
