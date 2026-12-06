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
