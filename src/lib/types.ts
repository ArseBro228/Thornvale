export type ClassId = 'warden' | 'arcanist' | 'ranger';
export type Slot = 'weapon' | 'armor' | 'trinket';
export type Rarity = 'common' | 'uncommon' | 'rare' | 'epic';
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
  action: 'hunt' | null;
  action_zone: string | null;
  action_ends_at: string | null;
  last_boss_hit: string | null;
  kills: number;
  subclass: string | null;
  auto_zone: string | null;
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
  flavor: string | null;
}

export interface InventoryEntry {
  id: number;
  equipped: boolean;
  item: ItemTemplate;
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
  server_time: string;
  inventory: InventoryEntry[];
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
  subclass_id: string;
  tier: number;
  sort: number;
  name: string;
  flavor: string | null;
  effect: PerkEffect;
  per_rank: number;
  max_rank: number;
}

/** Level and points-in-tree needed per perk tier. Mirrors learn_perk() on the server. */
export const TIER_RULES: Record<number, { level: number; points: number }> = {
  1: { level: 5, points: 0 },
  2: { level: 10, points: 3 },
  3: { level: 15, points: 6 },
  4: { level: 20, points: 10 },
};

export const AUTO_BATTLE_KILLS = 50;
export const AUTO_BATTLE_MIN_HP = 0.35;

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
    case 'double_strike': return `${pct(v)} chance to strike twice`;
    case 'thorns': return `reflect ${pct(v)} of the damage you take`;
    case 'weaken': return `enemies deal ${pct(v)} less damage`;
    case 'pet': return `a companion hits for ${pct(v)} of your attack every round`;
    case 'xp_pct': return `+${pct(v)} XP from hunts`;
    case 'gold_pct': return `+${pct(v)} gold from hunts`;
    case 'loot_pct': return `+${pct(v)} chance to find gear`;
    case 'boss_pct': return `+${pct(v)} damage to the world boss`;
    case 'hunt_speed': return `hunts finish ${pct(v)} faster`;
  }
}
