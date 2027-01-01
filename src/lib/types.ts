import { num } from './num';
import { ISLE_REGIONS } from './farlands';
import { ammoKind, type AmmoKind } from './ammo';
import { softLog, softUp } from './softcap';
import { __t, trObj } from './i18n/index.svelte';
import { opens, stateOf } from './combos';
import { describeMagic, isMagic } from './magic';
import { describeWhen, isWhen, whenBad, whenGlyph, type WhenEffect } from './whenfx';
export type ClassId = 'warden' | 'arcanist' | 'ranger' | 'priest' | 'monk' | 'necromancer' | 'druid' | 'bard' | 'mimic' | 'artificer' | 'oathsworn' | 'twinsoul' | 'marshal' | 'hourkeeper' | 'augur' | 'deathless' | 'tidecaller' | 'unwritten';
export type Slot =
  | 'weapon' | 'shield' | 'arrows'
  | 'head' | 'shoulders' | 'chest' | 'hands' | 'legs' | 'feet'
  | 'ring' | 'necklace' | 'artifact'
  | 'backpack' | 'belt' | 'mount' | 'tome' | 'tool' | 'camp' | 'holder';
/** Template slots in display order (v0.5.6: armor split by body part, trinkets became accessories). */
export const SLOTS: Slot[] = ['weapon', 'shield', 'arrows', 'head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'ring', 'necklace', 'artifact', 'belt', 'backpack', 'mount', 'holder'];
/** Where an item is worn on the paper doll (inventory.equip_slot, v0.5.6). */
export type EquipSlot =
  | 'head' | 'shoulders' | 'chest' | 'hands' | 'legs' | 'feet'
  | 'ring1' | 'ring2' | 'necklace' | 'artifact'
  | 'hand1' | 'hand2' | 'belt' | 'backpack' | 'mount'
  | 'tool_pick' | 'tool_axe' | 'tool_sickle' | 'tool_skinknife' | 'tool_hammer' | 'tool_saw' | 'tool_knife'
  | 'tool_needle' | 'tool_mortar' | 'tool_chisel' | 'tool_rod' | 'tool_fishrod' | 'tool_cookpot'
  | 'camp_bedroll' | 'camp_tent' | 'camp_spit' | 'camp_cauldron' | 'camp_oven' | 'camp_wards' | 'camp_hearth'
  | 'holder';   // one storage for ammunition at a time: a quiver, a bolt pouch or a shot bag
/** v0.12.2: one slot per tool kind (0080). */
export const TOOL_KINDS = ['pick', 'axe', 'sickle', 'skinknife', 'hammer', 'saw', 'knife', 'needle', 'mortar', 'chisel', 'rod', 'fishrod', 'cookpot'] as const;
export const TOOL_INFO: Record<string, { name: string; prof: string; does: string }> = {
  pick: { name: 'Pickaxe', prof: 'Mining', does: __t('mining') },
  axe: { name: 'Woodaxe', prof: 'Woodcutting', does: 'cutting logs' },
  sickle: { name: 'Sickle', prof: 'Herbalism', does: 'picking herbs' },
  skinknife: { name: 'Skinning knife', prof: 'Skinning', does: '+2% hide chance per tier' },
  hammer: { name: 'Smithing hammer', prof: 'Smithing', does: 'Smithing patterns' },
  saw: { name: 'Carpenter\'s saw', prof: 'Woodworking', does: 'Woodworking patterns' },
  knife: { name: 'Tanner\'s knife', prof: 'Leatherworking', does: 'Leatherworking patterns' },
  needle: { name: 'Tailor\'s needle', prof: 'Tailoring', does: 'Tailoring patterns' },
  mortar: { name: 'Mortar and pestle', prof: 'Alchemy', does: 'Alchemy brews' },
  chisel: { name: 'Gem chisel', prof: 'Gemcutting', does: 'Gemcutting patterns' },
  rod: { name: 'Enchanter\'s rod', prof: 'Enchanting', does: 'Enchanting patterns' },
  fishrod: { name: 'Fishing rod', prof: 'Fishing', does: __t('fishing') },
  cookpot: { name: 'Chef\'s pot', prof: 'Cooking', does: __t('cooking') },
};
const r1 = (v: number) => Math.round(v * 10) / 10;
/** v0.32.6: camp gear, packed in the Camp kit (equip slot camp_<kind>); tier = tool_tier. Mirrors 0234. */
export const CAMP_KINDS = ['bedroll', 'tent', 'spit', 'cauldron', 'oven', 'wards', 'hearth'] as const;
export type CampKind = (typeof CAMP_KINDS)[number];
export const CAMP_INFO: Record<CampKind, { name: string; icon: string; /** k: what the shape of the piece leaves of it (v0.38.5). */ does: (tier: number, k?: number) => string }> = {
  bedroll: { name: 'Bedroll', icon: '🛏', does: (t, k = 1) => __t('Healing at your camp ×{0}.', [(1 + (0.5 + 0.055 * (Math.max(1, tierPow(t)) - 1)) * k).toFixed(2)]) },
  tent: { name: 'Tent', icon: '⛺', does: (t, k = 1) => __t('Weather adds no gloom at your camp; the night there takes {0}% less.', [r1(3 * tierPow(t) * k)]) },
  spit: { name: 'Roasting spit', icon: '🍖', does: (t, k = 1) => __t('Roast and fry at your camp like in a Kitchen ({0}% of its quality bonus).', [r1(Math.min(100, 50 + 5 * tierPow(t)) * k)]) },
  cauldron: { name: 'Camp cauldron', icon: '🍲', does: (t, k = 1) => __t('Boil, stew and brew at your camp like in a Kitchen ({0}% of its quality bonus).', [r1(Math.min(100, 50 + 5 * tierPow(t)) * k)]) },
  oven: { name: 'Clay oven', icon: '🍞', does: (t, k = 1) => __t('Bake at your camp like in a Kitchen ({0}% of its quality bonus).', [r1(Math.min(100, 50 + 5 * tierPow(t)) * k)]) },
  wards: { name: 'Ward stakes', icon: '🪧', does: (t, k = 1) => __t('The dark finds you at your camp {0}% less often.', [r1(Math.min(75, 7.5 * tierPow(t) * k))]) },
  hearth: { name: 'Hearth-Stone', icon: '🪨', does: () => __t('No gloom at all at your camp.') },
};
/** Which places a template slot may go in. Mirrors equip_slots_for() in 0039. */
export function equipPlaces(s: Slot): EquipSlot[] {
  switch (s) {
    case 'weapon': return ['hand1', 'hand2'];
    case 'shield': return ['hand2', 'hand1'];
    case 'arrows': return [];
    case 'ring': return ['ring1', 'ring2'];
    case 'tome': return [];
    case 'tool': return [];
    case 'camp': return [];
    default: return [s as EquipSlot];
  }
}
export const SLOT_LABEL: Record<Slot, string> = trObj({
  weapon: 'Weapon', shield: 'Shield', arrows: 'Ammunition', head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands',
  legs: 'Legs', feet: 'Feet', ring: 'Ring', necklace: 'Necklace', artifact: 'Artifact', backpack: 'Backpack',
  belt: 'Belt', mount: 'Mount', tome: 'Tome', tool: 'Tool', camp: 'Camp gear', holder: 'Ammunition storage',
});
/** v0.45.2: `secret` stands above mythical and is only given by hand (the Free Forge): nothing drops, makes or sells it. */
export type Rarity = 'trash' | 'common' | 'uncommon' | 'rare' | 'epic' | 'legendary' | 'mythical' | 'secret';
/** v0.10.1: tier names (the lowest tier's id stays 'trash'; players see Junk). */
export const RARITY_LABEL: Record<string, string> = {
  trash: 'Junk', common: 'Common', uncommon: 'Uncommon', rare: 'Rare', epic: 'Epic', legendary: 'Legendary', mythical: 'Mythical', secret: 'Secret',
};
export const rarityName = (r: string | null | undefined) => (r ? (RARITY_LABEL[r] ?? r) : '');
export type StatId = 'str' | 'dex' | 'agi' | 'intellect' | 'spirit' | 'vit' | 'resolve';

export interface Character {
  /** v0.43.6: the bolts and the shot picked from the ammunition slot (the pick of arrows comes as arrow_pick). */
  bolt_pick?: string | null;
  shot_pick?: string | null;
  /** v0.27.7: when a skill ('item' for the pouch) is ready again outside a fight; the gloom takes nothing until ward_until. */
  field_cd?: Record<string, string>;
  ward_until?: string | null;
  /** v0342: the title worn under the name (a feat brings it, src/lib/feats.svelte.ts). */
  title?: string | null;
  id: string;
  name: string;
  /** null until a trainer in the class hall initiates the hero. */
  class: ClassId | null;
  /** v0.19.6: the hero's race (null until chosen once). */
  race?: string | null;
  /** v0.29.5: the look of the hero portrait (m / f), null until picked. */
  portrait?: 'm' | 'f' | null;
  /** v0.20.0: kingdom or 'ashcross' (null until chosen), and when it was last changed. */
  side?: string | null;
  side_since?: string | null;
  level: number;
  xp: number;
  gold: number;
  str: number;
  agi: number;
  intellect: number;
  vit: number;
  /** v0.13.6 (0 on an older server). */
  dex: number;
  spirit: number;
  resolve: number;
  stat_points: number;
  action: 'hunt' | 'fight' | 'travel' | 'walk' | 'gather' | 'pvp' | 'craft' | 'group' | 'sail' | null;
  /** v0.16.7: the Group Auto-Battle run this hero is on. */
  group_auto?: number | null;
  /** v0.6.2: gathering attempts still to go after this one. */
  gather_left?: number | null;
  /** v0.14.5: Auto-Gather is on, and the totals of the running (or last) gathering run. */
  gather_auto?: boolean;
  gather_run?: GatherRun | null;
  /** v0.16.0: the job at the bench, and how the last one came out. */
  craft_job?: { recipe?: string; name: string; n: number; secs: number; prof: string | null; spot?: string; aim?: string | null; /** v0.36.4 */ temper?: string | null; /** v0.37.6 */ heart?: string | null; /** v0.36.5: the grade of the hero's own workshop it is made in */ shop?: number;
    /** v0.43.1: the XP the whole job will give when it ends; `xp_sure`: nothing about it is left to luck. */ xp_due?: number; xp_sure?: boolean;
    /** v0.31.9: a cooking job: the pot, and the dish name in parts for other languages. */
    cook?: { items: Record<string, number>; method: string; kitchen?: boolean }; name_parts?: { adj: string; ing: string; noun: string } } | null;
  craft_last?: { recipe?: string; cook?: import('./cooking.svelte').CookResult; name_parts?: { adj: string; ing: string; noun: string }; name: string; n: number; ok?: number; failed?: number; junk?: number; exc?: number; saved?: number; units?: number; prof?: string | null; error?: string; at: string; aim?: string | null; up?: number; temper?: string | null; heart?: string | null; /** v0.40.7: the pieces, by the id they have in the bag (at most twenty) */ made?: number[]; /** v0.43.1: how much of it waits for room */ waiting?: number } | null;
  action_zone: string | null;
  action_ends_at: string | null;
  action_started_at: string | null;
  location: string;
  discovered: string[];
  /** v0.6.0: lands still to go on a planned route. */
  route?: string[];
  /** v0.17.0: places inside the land still to walk to after the current one. */
  walk_route?: string[];
  last_boss_hit: string | null;
  /** v0.13.4: skills recovering on the world boss: skill id -> ISO time it is ready again. */
  boss_cds?: Record<string, string> | null;
  kills: number;
  subclass: string | null;
  /** v0.8.8: second specialization (from level 25). */
  subclass2?: string | null;
  /** v0.13.8: the subclass (level 10). */
  role?: string | null;
  auto_monster: string | null;
  /** Where the hero stands inside a city (null outside cities, or before v0.3.5). */
  city_spot?: string | null;
  /** Where the hero is walking to inside the city. */
  walk_to?: string | null;
  /** v0.35.1: the mixtures a Flaskmaster has found: 'ee', 'eh' ... */
  mixes?: string[] | null;
  /** v0.36.5: a sleep at home: more XP until then, and how much (0.1 = +10%). */
  rested_until?: string | null;
  rested_pct?: number | null;
  /** v0.36.9: what a Study adds for work and the trophies for fights */
  rested_work?: number | null;
  rested_fight?: number | null;
  /** v0.35.2: the oaths an Oathsworn has readied, in order, and what the oath book says about each. */
  oaths?: string[] | null;
  oath_book?: import('./oath').OathBook | null;
  /** v0.35.7: the classes on no list that this hero has found. */
  secrets?: string[];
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
  /** Resistance per damage type as a fraction (0.25 = 25%). Missing before v0.2.5. */
  res?: Resists;
  /** v0.13.6: the wider sheet (all missing on an older server). */
  dex?: number;
  spirit?: number;
  resolve?: number;
  /** Spell attack: what magic skills strike with. */
  matk?: number;
  max_mana?: number;
  /** The attribute your weapon uses for attack. */
  scale?: 'str' | 'dex' | 'int' | 'agi' | 'resolve' | 'spirit';
  /** Above this an attribute counts at half value. */
  cap?: number;
  acc?: number;
  pen?: number;
  spen?: number;
  block?: number;
  tenacity?: number;
  regen?: number;
  mregen?: number;
  heal_pow?: number;
}

export interface ItemTemplate {
  id: string;
  name: string;
  /** v0.39.0: the English name, where the game is shown in another language (i18n: walk()). */
  name_en?: string;
  /** v0.6.3: the proficiency it needs, and how much. */
  prof?: string | null;
  prof_level?: number;
  slot: Slot;
  rarity: Rarity;
  min_level: number;
  atk: number;
  def: number;
  str: number;
  agi: number;
  intellect: number;
  vit: number;
  dex?: number;
  spirit?: number;
  resolve?: number;
  req_dex?: number;
  value: number;
  /** v0.36.4: what the Junk Dealer pays for a usual one that a hero made (0: heroes do not make it). */
  made_value?: number;
  speed: number;
  /** Extra bag slots (backpacks and horses). */
  capacity?: number;
  /** v0.14.6: extra Resource Bag room (backpacks and horses). */
  res_capacity?: number;
  /** v0.5.7: weapon category (weapon_types.id), armor category, attribute requirements. */
  wtype?: string | null;
  armor_type?: ArmorType | null;
  req_str?: number;
  req_agi?: number;
  req_int?: number;
  /** Spell damage bonus as a fraction (wands, staves, grimoires). */
  spell_power?: number;
  /** v0.17.6: fixed modifiers (summon and companion stats), e.g. { summon_dmg: 0.12 }. */
  mods?: Record<string, number>;
  /** Damage type of arrows (null = physical). */
  atk_type?: string | null;
  /** Arrows in a new quiver. */
  ammo?: number;
  /** v0.43.6: what a piece of ammunition is (arrow, bolt or shot). */
  ammo_kind?: AmmoKind | null;
  /** v0.44.1: quivers, bolt pouches and shot bags: how many of their kind the hero can carry, and the bonus while it is shot. */
  holds?: number | null;
  perk?: number | null;
  /** Horses only: travel speed bonus (since v0.6.7; 4 = +400%). */
  mount_speed?: number;
  /** Tools only (v0.6.2): pick, axe or sickle. */
  tool_kind?: string | null;
  camp_kind?: string | null;
  tool_tier?: number | null;
  /** v0.9.7: shields only, share of damage taken reflected back (Spikes). */
  spikes?: number;
  /** Belts only: consumables usable per fight, and how many of each the pouch holds. */
  belt_uses?: number;
  belt_carry?: number;
  flavor: string | null;
  /** v0.38.0: the shape it is made in (shapes.ts). */
  shape?: string | null;
  /** The piece it is a copy of, where it is one of its own (a shape, a design of the Free Forge). */
  base_id?: string | null;
  /** v0.44.3: a design of the Free Forge (the admins' own, given to heroes): how it looks and whether it stays with its hero. */
  forge?: ForgeLook | null;
}

/** v0.44.3: item_templates.forge. `look` is a drawing's key (gearlook.ts), the colors are #rrggbb. */
export interface ForgeLook {
  bound?: boolean; look?: string; color?: string; trim?: string; glow?: string;
  /** v0.44.4: the make of its copies (normal when not said), the numbers an admin typed and the lines the game's rules gave. */
  quality?: Quality; typed?: string[]; rolled?: string[];
  /** v0.44.5: the workshop's own choices: a shape of the kind, a temper and a heart (both lie on each copy too). */
  shape?: string; temper?: string; heart?: string;
  /** v0.45.7: may a workshop reforge it (not, unless said), may the smith upgrade it (yes, unless said no). `of` names the design a reforged one came from. */
  reforge?: boolean; upgrade?: boolean; of?: string;
}

export type Quality = 'crude' | 'normal' | 'fine' | 'superior' | 'masterwork';
export type BonusKey =
  | 'str' | 'agi' | 'intellect' | 'vit' | 'dex' | 'spirit' | 'resolve' | 'atk' | 'def' | 'hp_pct' | 'crit' | 'dodge' | 'speed' | 'double' | 'lifesteal' | 'spikes'
  // v0.14.0: more enchantment lines
  | 'mana' | 'acc' | 'pen' | 'spen' | 'block' | 'tenacity' | 'regen' | 'mregen' | 'heal_pow' | 'crit_dmg' | 'first_strike' | 'thorns'
  | 'boss_pct' | 'xp_pct' | 'gold_pct' | 'loot_pct' | 'pet'
  // v0.17.6: summons and companions
  | 'summon_dmg' | 'summon_hp' | 'summon_def' | 'summon_leech' | 'summon_taunt' | 'ally_dmg' | 'ally_hp'
  // v0.31.8: work lines (tools, and the wide ones on jewelry). They help a profession, never a fight.
  | 'w_speed' | 'w_yield' | 'w_finesse' | 'w_steady' | 'w_thrift' | 'w_learn'
  | 'wg_speed' | 'wg_yield' | 'wg_finesse' | 'wg_steady' | 'wg_learn'
  | 'wc_speed' | 'wc_yield' | 'wc_finesse' | 'wc_steady' | 'wc_thrift' | 'wc_learn'
  | 'wa_speed' | 'wa_yield' | 'wa_finesse' | 'wa_steady' | 'wa_learn'
  | 'res_fire' | 'res_frost' | 'res_lightning' | 'res_poison' | 'res_shadow' | 'res_arcane' | 'res_magic'
  // v0.34.8: living lines, which work at their moment (keys and words of whenfx.ts)
  | 'combo:dmg' | 'hi:dmg' | 'lo:dmg' | 'broke:dmg' | 'night:dmg' | 'state:dmg' | 'day:taken' | 'hurt:taken' | 'full:taken'
  | 'start:shield' | 'ans:pow' | 'combo:mana' | 'kill:heal' | 'broke:heal'
  // v0.36.4: lines only a temper gives (temper.ts)
  | 'def_pct' | 'mana_pct' | 'living' | 'res_physical' | 'undead:dmg' | 'hurt:dmg' | 'first:taken' | 'combo:crack'
  // v0.36.8: the natures of the eight new tiers
  | 'lo:taken' | 'night:taken' | 'late:dmg' | 'late:taken' | 'stun:dmg' | 'ramp:dmg' | 'near:taken' | 'far:dmg' | 'far:taken'
  // v0.37.6: what a heart gives (hearts.ts): a weapon strikes with it, armor feeds it
  | `strike:${'fire' | 'frost' | 'lightning' | 'poison' | 'shadow' | 'arcane'}` | `dmg_${'fire' | 'frost' | 'lightning' | 'poison' | 'shadow' | 'arcane'}`;

export type BonusGroup = 'Attributes' | 'Offence' | 'Defence' | 'Magic' | 'Living' | 'Resistances' | 'Fortune' | 'Summons' | 'Work';
/** Every line gear can carry (rolled, enchanted or from runes): short label, group, and the full sentence for item cards.
 *  `int` = whole numbers, `flat` = a plain decimal (attack speed); everything else is a share shown as a percent. */
export const BONUS_INFO: Record<BonusKey, { label: string; group: BonusGroup; text: string; int?: boolean; flat?: boolean }> = {
  str: { label: 'Strength', group: 'Attributes', text: '+{0} Strength', int: true },
  dex: { label: 'Dexterity', group: 'Attributes', text: '+{0} Dexterity', int: true },
  agi: { label: 'Agility', group: 'Attributes', text: '+{0} Agility', int: true },
  intellect: { label: 'Intellect', group: 'Attributes', text: '+{0} Intellect', int: true },
  spirit: { label: 'Spirit', group: 'Attributes', text: '+{0} Spirit', int: true },
  vit: { label: 'Vitality', group: 'Attributes', text: '+{0} Vitality', int: true },
  resolve: { label: 'Resolve', group: 'Attributes', text: '+{0} Resolve', int: true },
  atk: { label: 'Attack', group: 'Offence', text: '+{0} attack', int: true },
  crit: { label: 'Crit chance', group: 'Offence', text: '+{0} critical hit chance' },
  crit_dmg: { label: 'Crit damage', group: 'Offence', text: '+{0} critical hit damage' },
  speed: { label: 'Attack speed', group: 'Offence', text: '+{0} attack speed', flat: true },
  double: { label: 'Double strike', group: 'Offence', text: '+{0} double strike chance' },
  acc: { label: 'Accuracy', group: 'Offence', text: '+{0} accuracy (evasive monsters slip fewer of your blows)' },
  pen: { label: 'Armor penetration', group: 'Offence', text: 'ignore {0} more of a monster\'s physical resistance' },
  spen: { label: 'Spell penetration', group: 'Offence', text: 'ignore {0} more of a monster\'s magic resistances' },
  first_strike: { label: 'First strike', group: 'Offence', text: '+{0} damage on your first hit of a fight' },
  living: { label: 'Attack that grows', group: 'Offence', text: '+{0} attack for every ten levels you have' },
  lifesteal: { label: 'Lifesteal', group: 'Offence', text: 'heal {0} of damage dealt' },
  boss_pct: { label: 'World boss damage', group: 'Offence', text: '+{0} damage to the world boss' },
  def: { label: 'Armor', group: 'Defence', text: '+{0} armor', int: true },
  def_pct: { label: 'Armor (share)', group: 'Defence', text: '+{0} armor' },
  hp_pct: { label: 'Max HP', group: 'Defence', text: '+{0} max HP' },
  dodge: { label: 'Dodge', group: 'Defence', text: '+{0} dodge' },
  block: { label: 'Block', group: 'Defence', text: '+{0} block chance with a shield' },
  tenacity: { label: 'Tenacity', group: 'Defence', text: '+{0} tenacity (weaker bleeds, burns and poisons; seals and dazes shaken off)' },
  regen: { label: 'Health recovery', group: 'Defence', text: 'recover {0} of max HP every turn in a fight' },
  thorns: { label: 'Thorns', group: 'Defence', text: 'reflect {0} of damage taken' },
  spikes: { label: 'Spikes', group: 'Defence', text: 'Spikes: reflect +{0} of damage taken' },
  mana: { label: 'Max mana', group: 'Magic', text: '+{0} max mana', int: true },
  mana_pct: { label: 'Max mana (share)', group: 'Magic', text: '+{0} max mana' },
  mregen: { label: 'Mana recovery', group: 'Magic', text: 'recover {0} more of your mana every turn in a fight' },
  heal_pow: { label: 'Healing power', group: 'Magic', text: '+{0} to your healing and shield skills' },
  // Their full sentences come from describeWhen().
  'combo:dmg': { label: 'Combo damage', group: 'Living', text: '' },
  'hi:dmg': { label: 'Damage to healthy foes', group: 'Living', text: '' },
  'lo:dmg': { label: 'Damage to dying foes', group: 'Living', text: '' },
  'broke:dmg': { label: 'Damage to broken foes', group: 'Living', text: '' },
  'state:dmg': { label: 'Damage to foes with a state', group: 'Living', text: '' },
  'night:dmg': { label: 'Damage at night', group: 'Living', text: '' },
  'day:taken': { label: 'Damage taken by day', group: 'Living', text: '' },
  'hurt:taken': { label: 'Damage taken when hurt', group: 'Living', text: '' },
  'full:taken': { label: 'Damage taken at full health', group: 'Living', text: '' },
  'start:shield': { label: 'Shield at the start', group: 'Living', text: '' },
  'ans:pow': { label: 'Answer power', group: 'Living', text: '' },
  'combo:mana': { label: 'Mana for every combo', group: 'Living', text: '' },
  'kill:heal': { label: 'Health for every kill', group: 'Living', text: '' },
  'broke:heal': { label: 'Health for a broken Poise', group: 'Living', text: '' },
  'undead:dmg': { label: 'Damage to undead', group: 'Living', text: '' },
  'lo:taken': { label: 'Damage from nearly beaten foes', group: 'Living', text: '' },
  'night:taken': { label: 'Damage taken at night', group: 'Living', text: '' },
  'late:dmg': { label: 'Damage late in a fight', group: 'Living', text: '' },
  'late:taken': { label: 'Damage taken late in a fight', group: 'Living', text: '' },
  'stun:dmg': { label: 'Damage to stunned foes', group: 'Living', text: '' },
  'ramp:dmg': { label: 'Damage that grows every turn', group: 'Living', text: '' },
  'near:taken': { label: 'Damage taken up close', group: 'Living', text: '' },
  'far:dmg': { label: 'Damage from afar', group: 'Living', text: '' },
  'far:taken': { label: 'Damage taken from afar', group: 'Living', text: '' },
  'hurt:dmg': { label: 'Damage when hurt', group: 'Living', text: '' },
  'first:taken': { label: 'Damage of the first blow', group: 'Living', text: '' },
  'combo:crack': { label: 'Poise cracked by combos', group: 'Living', text: '' },
  'strike:fire': { label: 'Strikes of fire', group: 'Living', text: '' },
  'strike:frost': { label: 'Strikes of frost', group: 'Living', text: '' },
  'strike:lightning': { label: 'Strikes of lightning', group: 'Living', text: '' },
  'strike:poison': { label: 'Strikes of poison', group: 'Living', text: '' },
  'strike:shadow': { label: 'Strikes of shadow', group: 'Living', text: '' },
  'strike:arcane': { label: 'Strikes of arcane', group: 'Living', text: '' },
  dmg_fire: { label: 'Fire damage', group: 'Offence', text: '+{0} fire damage' },
  dmg_frost: { label: 'Frost damage', group: 'Offence', text: '+{0} frost damage' },
  dmg_lightning: { label: 'Lightning damage', group: 'Offence', text: '+{0} lightning damage' },
  dmg_poison: { label: 'Poison damage', group: 'Offence', text: '+{0} poison damage' },
  dmg_shadow: { label: 'Shadow damage', group: 'Offence', text: '+{0} shadow damage' },
  dmg_arcane: { label: 'Arcane damage', group: 'Offence', text: '+{0} arcane damage' },
  res_physical: { label: 'Physical res', group: 'Resistances', text: '+{0} physical resistance' },
  res_fire: { label: 'Fire res', group: 'Resistances', text: '+{0} fire resistance' },
  res_frost: { label: 'Frost res', group: 'Resistances', text: '+{0} frost resistance' },
  res_lightning: { label: 'Lightning res', group: 'Resistances', text: '+{0} lightning resistance' },
  res_poison: { label: 'Poison res', group: 'Resistances', text: '+{0} poison resistance' },
  res_shadow: { label: 'Shadow res', group: 'Resistances', text: '+{0} shadow resistance' },
  res_arcane: { label: 'Arcane res', group: 'Resistances', text: '+{0} arcane resistance' },
  res_magic: { label: 'Magic res', group: 'Resistances', text: '+{0} to every magic resistance' },
  xp_pct: { label: 'Experience', group: 'Fortune', text: '+{0} experience from fights' },
  gold_pct: { label: 'Gold', group: 'Fortune', text: '+{0} gold from fights' },
  loot_pct: { label: 'Loot', group: 'Fortune', text: '+{0} chance of loot' },
  pet: { label: 'Companion power', group: 'Fortune', text: 'your companion hits for +{0} of your attack' },
  summon_dmg: { label: 'Summon damage', group: 'Summons', text: '+{0} damage dealt by your summons' },
  summon_hp: { label: 'Summon health', group: 'Summons', text: '+{0} health for your summons' },
  summon_def: { label: 'Summon armor', group: 'Summons', text: '+{0} armor for your summons' },
  summon_leech: { label: 'Summon drain', group: 'Summons', text: 'you heal {0} of the damage your summons deal' },
  summon_taunt: { label: 'Summon taunt', group: 'Summons', text: '+{0} chance foes strike your summons instead of you' },
  ally_dmg: { label: 'Companion damage', group: 'Summons', text: '+{0} damage dealt by all your companions and summons' },
  ally_hp: { label: 'Companion health', group: 'Summons', text: '+{0} health for all your companions and summons' },
  w_speed: { label: 'Work speed', group: 'Work', text: '+{0} work speed in this tool\'s profession' },
  w_yield: { label: 'Work yield', group: 'Work', text: '+{0} chance of one more unit or piece in this tool\'s profession' },
  w_finesse: { label: 'Finesse', group: 'Work', text: '+{0} finesse (rarer finds, better crafting quality)' },
  w_steady: { label: 'Steady hand', group: 'Work', text: '+{0} steady hand (fewer ambushes at wild sites, fewer failed crafts)' },
  w_thrift: { label: 'Thrift', group: 'Work', text: '+{0} chance to keep the materials of a piece' },
  w_learn: { label: 'Learning', group: 'Work', text: '+{0} experience in this tool\'s profession' },
  wg_speed: { label: 'Work speed (gathering)', group: 'Work', text: '+{0} work speed in every gathering profession' },
  wg_yield: { label: 'Yield (gathering)', group: 'Work', text: '+{0} chance of one more unit or piece in every gathering profession' },
  wg_finesse: { label: 'Finesse (gathering)', group: 'Work', text: '+{0} finesse in every gathering profession' },
  wg_steady: { label: 'Steady hand (gathering)', group: 'Work', text: '+{0} steady hand in every gathering profession' },
  wg_learn: { label: 'Learning (gathering)', group: 'Work', text: '+{0} profession experience in every gathering profession' },
  wc_speed: { label: 'Work speed (crafting)', group: 'Work', text: '+{0} work speed in every crafting profession' },
  wc_yield: { label: 'Yield (crafting)', group: 'Work', text: '+{0} chance of one more unit or piece in every crafting profession' },
  wc_finesse: { label: 'Finesse (crafting)', group: 'Work', text: '+{0} finesse in every crafting profession' },
  wc_steady: { label: 'Steady hand (crafting)', group: 'Work', text: '+{0} steady hand in every crafting profession' },
  wc_thrift: { label: 'Thrift (crafting)', group: 'Work', text: '+{0} chance to keep the materials of a piece in every crafting profession' },
  wc_learn: { label: 'Learning (crafting)', group: 'Work', text: '+{0} profession experience in every crafting profession' },
  wa_speed: { label: 'Work speed (all trades)', group: 'Work', text: '+{0} work speed in every profession' },
  wa_yield: { label: 'Yield (all trades)', group: 'Work', text: '+{0} chance of one more unit or piece in every profession' },
  wa_finesse: { label: 'Finesse (all trades)', group: 'Work', text: '+{0} finesse in every profession' },
  wa_steady: { label: 'Steady hand (all trades)', group: 'Work', text: '+{0} steady hand in every profession' },
  wa_learn: { label: 'Learning (all trades)', group: 'Work', text: '+{0} profession experience in every profession' },
};
/** The name of a group as the player reads it (the group itself is an id). */
export const groupLabel = (g: BonusGroup): string => ({
  Attributes: __t('Attributes'), Offence: __t('Offence'), Defence: __t('Defence'), Magic: __t('Magic'), Living: __t('Living'),
  Resistances: __t('Resistances'), Fortune: __t('Fortune'), Summons: __t('Summons'), Work: __t('Work'),
})[g];
export const BONUS_GROUPS: BonusGroup[] = ['Attributes', 'Offence', 'Defence', 'Magic', 'Living', 'Resistances', 'Fortune', 'Summons', 'Work'];
/** v0.31.8: a tool's power, mirrors tool_work() in 0227: quality x (1 + 2% per upgrade level to 10, 1% after). */
export const QUALITY_POWER: Record<string, number> = { crude: 0.85, normal: 1, fine: 1.1, superior: 1.2, masterwork: 1.3 };
export function toolUpBonus(up = 0): number { return 0.02 * Math.min(Math.max(up, 0), 10) + 0.01 * Math.max(up - 10, 0); }
export function toolPower(quality: string | null | undefined, up = 0): number { return (QUALITY_POWER[quality ?? 'normal'] ?? 1) * (1 + toolUpBonus(up)); }
/** v0.31.8: the work lines. */
export const WORK_KEYS = ['w_speed', 'w_yield', 'w_finesse', 'w_steady', 'w_thrift', 'w_learn'] as const;
/** "+12% summon damage, +15% summon health" for an item template's fixed modifiers, scaled by quality. */
export function modsText(mods: Record<string, number> | null | undefined, q = 1): string[] {
  return Object.entries(mods ?? {}).filter(([, v]) => Number(v)).map(([k, v]) => {
    const info = BONUS_INFO[k as BonusKey];
    const x = Number(v) * (k.startsWith('c_') || (Number(v) < 0 && k.startsWith('w_')) ? 1 : q);   // v0.38.5: camp gear has no quality, and a good tool takes no more than a bad one
    const val = `${Math.round(x * 1000) / 10}%`;
    return info?.text && Number(v) > 0 ? info.text.replace('{0}', val) : describeBonus(k as BonusKey, Math.round(x * 10000) / 10000).replace('+-', '−');   // v0.38.0: a shape can give any line
  });
}

/** One rolled copy of an item. */
export interface InventoryEntry {
  id: number;
  equipped: boolean;
  /** Where it is worn (v0.5.6+); null in the bag. Older servers leave it out. */
  equip_slot?: EquipSlot | null;
  item: ItemTemplate;
  name: string;
  quality: Quality;
  quality_mult: number;
  rarity: Rarity;
  bonus: Partial<Record<BonusKey, number>>;
  /** v0.36.4: the material it is tempered with, and what of `bonus` comes from it. */
  temper?: string | null;
  temper_bonus?: Partial<Record<BonusKey, number>> | null;
  /** v0.37.6: the heart in it (hearts.ts), and what of `bonus` comes from it. */
  heart?: string | null;
  heart_bonus?: Partial<Record<BonusKey, number>> | null;
  /** v0.43.1: of `bonus`, the lines it was rolled with (no enchantment, rune, temper or heart); sent for epic and better. */
  rolled?: Record<string, number> | null;
  /** v0.37.8: what it was called before it was reforged for the first time. */
  reforged?: string | null;
  durability: number | null;
  max_durability: number | null;
  enchanted: boolean;
  locked?: boolean;
  acquired_at?: string;
  value: number;
  repair_cost: number;
  /** v0.10.0: a curse the hero has found out about (hidden ones are never sent), and the Smith's price to lift it. */
  curse?: { id: string; name: string; blurb: string; stats: Record<string, number>; fx: Record<string, number>; /** v0.34.8: it gives something too. */ bargain?: boolean } | null;
  curse_lift?: number;
  /** v0.25.3: the hero who crafted it. */
  maker?: string | null;
  /** v0.11.2: what dismantling it gives (bag items only; {} = cannot be dismantled). */
  salvage?: Record<string, number>;
  /** Smith upgrade level, when the server sends it (the name also ends in "+N"). */
  upgrade?: number;
}

const p0 = (v: number) => Math.round(Math.abs(v) * 1000) / 10;
/** v0.38.5: what the shape of a piece of camp gear does for the whole camp (never rolled, only in the shapes). */
const CAMP_LINE: Record<string, (p: number, less: boolean) => string> = {
  c_dark: (p, less) => (less ? __t('{0}% more gloom at your camp', [p]) : __t('{0}% less gloom at your camp', [p])),
  c_rest: (p, less) => (less ? __t('{0}% less healing at your camp', [p]) : __t('{0}% more healing at your camp', [p])),
  c_ward: (p, less) => (less ? __t('the dark finds you at your camp {0}% sooner', [p]) : __t('the dark finds you at your camp {0}% later', [p])),
  c_fire: (p, less) => (less ? __t('logs burn {0}% shorter', [p]) : __t('logs burn {0}% longer', [p])),
};
export function describeBonus(k: BonusKey, v: number): string {
  if (isMagic(k)) return describeMagic(k, v);
  if (isWhen(k)) return describeWhen(k, v);
  if (k in CAMP_LINE) return CAMP_LINE[k](p0(v), v < 0);
  if (v < 0 && k.startsWith('w_')) return `${BONUS_INFO[k].label} −${p0(v)}%`;   // v0.38.5: what the shape of a tool costs
  const p = (x: number) => `${Math.abs(x) < 0.01 ? Math.round(x * 10000) / 100 : Math.round(x * 1000) / 10}%`;
  switch (k) {
    case 'str': return __t('+{0} Strength', [v]);
    case 'agi': return __t('+{0} Agility', [v]);
    case 'intellect': return __t('+{0} Intellect', [v]);
    case 'vit': return __t('+{0} Vitality', [v]);
    case 'dex': return `+${v} Dexterity`;
    case 'spirit': return `+${v} Spirit`;
    case 'resolve': return `+${v} Resolve`;
    case 'atk': return __t('+{0} attack', [v]);
    case 'def': return __t('+{0} armor', [v]);
    case 'hp_pct': return __t('+{0} max HP', [p(v)]);
    case 'crit': return __t('+{0} critical hit chance', [p(v)]);
    case 'dodge': return __t('+{0} dodge', [p(v)]);
    case 'speed': return __t('+{0} attack speed', [v]);
    case 'double': return __t('+{0} double strike chance', [p(v)]);
    case 'lifesteal': return __t('heal {0} of damage dealt', [p(v)]);
    case 'spikes': return `Spikes: reflect +${p(v)} of damage taken`;
    default: {
      const info = BONUS_INFO[k];
      return info ? info.text.replace('{0}', info.int || info.flat ? String(v) : p(v)) : `${k} ${v}`;
    }
  }
}

export interface LogEntry {
  id: number;
  kind: 'info' | 'win' | 'loss' | 'loot' | 'level' | 'boss';
  body: string;
  created_at: string;
}

/** v0.21.5: a story keepsake. 'perk' gives Thornweb points, 'stat' attribute points. */
export interface Relic {
  id: string;
  name: string;
  flavor: string;
  kind: 'perk' | 'stat';
  amount: number;
  icon: string;
  got_at: string;
  used_at: string | null;
}

/** v0.43.1: one thing that did not fit: a piece (qty 1), materials or something for the pouch. */
export interface Waiting { id: number; kind: 'item' | 'resource' | 'consumable'; qty: number; name: string; rarity?: string | null }

/** v0.35.9: a skill of the Unwritten: its title, the two pages of the Combo book and the ink. */
export interface Written { name: string; a: string; b: string; ink: string | null }

export interface MyState {
  character: Character;
  /** v0.31.1: the server's state revision this answer belongs to (only when it came through play()). */
  _rev?: number;
  /** v0.11.0: sync() stopped early to stay under the time limit; call it again. */
  catching_up?: boolean;
  /** v0.41.6: others are being caught up right now: ask again in this many seconds. */
  catch_wait?: number;
  /** v0.41.6: how far the quests in hand are, and what is in the pouch (citykey.ts). */
  quests_now?: Record<string, ['active' | 'ready', number]>;
  pouch?: Record<string, number>;
  /** v0.41.6: what the running Auto-Battle brought so far (auto.svelte.ts). */
  tally?: import('./auto.svelte').AutoSession | null;
  /** The Day's Embers (embers.ts); null without a banner. */
  embers?: import('./embers').Embers | null;
  stats: Stats;
  hp: number;
  xp_to_next: number;
  /** v0.30.5: Royal Reputation by kingdom side (earned at each capital's Royal Court). */
  reps?: Record<string, number>;
  perk_points: number;
  /** v0.21.5: story keepsakes (one use each, cannot be traded or sold). */
  relics?: Relic[];
  /** v0.21.5: kingdom side -> when your border writ for it runs out. */
  border_writs?: Record<string, string>;
  /** v0.21.5: what a border writ costs at your level. */
  border_fee?: number;
  /** v0.18.6 (Thornweb): subclass branch points left / total, your web start, refund price, free week. */
  branch_points?: number;
  branch_total?: number;
  web_start?: string | null;
  /** v0.34.7: what the hero has done, for the growing nodes (wins, night, boss, party, blows, combos). */
  deeds?: Record<string, number>;
  /** v0.34.9: what the tree changes on the hero's skills (see lib/skilltune.ts). */
  tune?: Record<string, number> | null;
  /** v0.34.6: the readied answer (null below level 12, missing on an older server). */
  answer?: string | null;
  node_refund_cost?: number;
  free_respec_until?: string | null;
  /** v0.18.7: sockets every skill has at your level (1 at 10, 2 at 20, 3 at 35). */
  sockets?: number;
  /** v0.18.7: Sigils unlocked on the Thornweb's diamond nodes. */
  sigils_owned?: string[];
  /** v0.18.7: skill id -> the Sigils in its sockets, in order. */
  skill_sigils?: Record<string, string[]>;
  perks: Record<string, number>;
  perk_effects: Record<string, number>;
  /** v0.8.8: masteries worn, open mastery slots, second specialization level, trainer switch price. */
  masteries?: string[];
  mastery_slots?: number;
  second_spec_level?: number;
  /** v0.13.8: the ladder's levels (all missing on an older server). */
  role_level?: number;
  spec_level?: number;
  class_level?: number;
  switch_spec_cost?: number;
  /** v0.8.8: skill damage, spell damage and resistance bonuses from the tree and masteries. */
  amp?: { skill_pct: number; spell_pct: number; res_all: number };
  battle: Battle | null;
  records: Record<string, MonsterRecord>;
  server_time: string;
  inventory: InventoryEntry[];
  /** v0.9.8: arrows by kind, and the kind picked to shoot. */
  quiver?: { id: string; qty: number }[];
  arrow_pick?: string | null;
  /** Bag space; missing on databases older than v0.2.0. */
  bag?: { used: number; capacity: number; from_str: number; /** v0.43.1: slots the running job and the Junk Dealer lots in the lead will need */ reserved?: number; /** what did not fit: it arrives by itself when there is room */ waiting?: Waiting[] };
  /** The horse in the Mount slot (v0.5.4+), or null on foot. */
  mount?: {
    id: string;
    name: string;
    speed: number;
    bag: number;
    inventory_id: number;
    /** v0.5.9 Stables training on this horse, and the next level's price per track. */
    train?: Partial<Record<MountTrack, number>>;
    barding?: number;
    costs?: Record<MountTrack, number>;
  } | null;
  /** v0.6.2: the Resource Bag (resource id -> count), its size, and gathering where you stand. */
  resources?: Record<string, number>;
  res_cap?: number;
  /** v0.37.5: gold in the account and what a loan takes to pay back; null without either. */
  bank?: { gold: number; owed: number; due: string | null; late: boolean } | null;
  /** v0.14.6: where the Resource Bag's size comes from. */
  res_cap_parts?: { base: number; str: number; vit: number; pack: number; mount: number; charter?: number; total: number };
  /** v0.11.3: auto-dismantle rules. */
  auto_salvage?: AutoSalvage;
  /** v0.11.9: what weapon and armor proficiencies add now (fractions). */
  prof_combat?: { atk_pct: number; spell_pct: number; def_pct: number };
  /** v0.15.9 */
  sheet?: Sheet;
  trainings?: Record<string, number>;
  /** v0.6.3: proficiency XP by id. */
  profs?: Record<string, number>;
  gather?: {
    kind: GatherKind; tier: number; secs: number; chance: number; tool: { name: string; tier: number; right: boolean };
    /** v0.14.5 (missing on older servers) */
    base_secs?: number; prof_level?: number; speed_prof?: number; speed_tool?: number; yield_avg?: number;
    extra_chance?: number; gem_chance?: number | null; per_hour?: number; xp_find?: number; xp_cap?: number;
  } | null;
  /** Skills; missing on databases older than v0.2.1. */
  max_mana?: number;
  /** Current mana with out-of-fight regen (v0.4.0+; older databases: missing = full). */
  mana?: number;
  /** Seconds for mana to refill from empty outside fights. */
  mana_regen_secs?: number;
  /** v0.27.1: the sky over the hero: clock, season, weather, hearth-light and gloom (missing on older servers). */
  clime?: import('./clime.svelte').Clime;
  magic_power?: number;
  /** v0.5.7: what the hands and armor add up to. */
  gear?: GearInfo;
  skill_slots?: number;
  /** Learned skills: id -> equipped. */
  my_skills?: Record<string, boolean>;
  /** v0.35.9 Unwritten: what is written on which page, the skills that come of it, the pages of the Combo book that can be used (id: name), how many Great Works there is room for */
  written?: { pages: Record<string, Written>; rows: Skill[]; known: Record<string, string>; great: number } | null;
  /** v0.35.0: the hides a Mimic has: trait id -> worn. */
  hides?: Record<string, boolean> | null;
  log: LogEntry[];
}

export interface Zone {
  id: string;
  name: string;
  description: string;
  min_level: number;
  hunt_seconds: number;
  sort: number;
  /** Cities have no monsters; you walk between their services. */
  city?: boolean;
  /** The land (world map region) this place lies in. Missing before v0.4.1. */
  region?: string;
  /** v0.6.1: the settlement or strategic point this place is (guild-built), else null. */
  settlement?: number | null;
  /** v0.6.2: a gathering place (mine, timberwood, herb glade) and its resource tier. */
  gather?: GatherKind | null;
  gather_tier?: number | null;
  /** v0.21.7: the water at a fishing spot. */
  water?: 'sea' | 'lake' | 'river' | 'marsh' | 'ice' | null;
  /** v0.22.11: a gathering place is a resource site: wild (monsters lair there) or safe (kept by a town). */
  site?: 'wild' | 'safe' | null;
  /** v0.22.11: the hunting place whose ordinary monsters also roam this wild site. */
  roam?: string | null;
  /** v0.22.10: a floor of a dungeon (the dungeon's id) and how deep it is, from 1. */
  dungeon?: string | null;
  floor?: number | null;
  /** v0.26.6: a village with a trade post (its size). */
  trade?: 'hamlet' | 'village' | 'town' | null;
}

/** v0.29.9: a place's saved spot inside its land: an offset from the land's point, in map steps (lib/layout.ts). */
export interface PlaceSpot {
  /** The area key: a zone id, `<zone>:lair` or `dungeon:<id>` (a city's districts share the city's spot). */
  key: string;
  region: string;
  dx: number;
  dy: number;
  /** Placed by hand in the admin panel. */
  locked?: boolean;
}

// --- Dungeons (v0.22.10) ----------------------------------------------------------------------
export type DungeonKind = 'crypt' | 'mine' | 'ruin' | 'sunken' | 'warren' | 'forge' | 'ice';
export interface Dungeon {
  id: string;
  name: string;
  kind: DungeonKind;
  region: string;
  /** The hunting place its way in opens from. */
  entry: string;
  min_level: number;
  floors: number;
  description: string;
  floor_names: string[];
  /** The named piece only its last guardian gives. */
  relic?: string | null;
  sort: number;
}
export const DUNGEON_KIND: Record<DungeonKind, { icon: string; name: string }> = {
  crypt: { icon: '⚰️', name: 'Crypt' },
  mine: { icon: '🕳️', name: 'Abandoned mine' },
  ruin: { icon: '🏛️', name: 'Imperial ruin' },
  sunken: { icon: '🌊', name: 'Sea cave' },
  warren: { icon: '🕸️', name: 'Warren' },
  forge: { icon: '🔥', name: 'Old forge' },
  ice: { icon: '❄️', name: 'Ice cave' },
};
/** How much more a dungeon monster pays (XP, gold, drop chance) than the same one outside: +10% a floor. Mirrors dungeon_mult(). */
export const dungeonMult = (floor: number | null | undefined) => (floor ? 1 + 0.1 * floor : 1);

// --- Resources and crafting (v0.6.2) ---------------------------------------------------------
export type GatherKind = 'mine' | 'forest' | 'herbs' | 'water';
export interface GatherRun {
  zone: string; place: string; started: string; auto: boolean; tries: number; hits: number; xp: number;
  res: Record<string, number>; ended?: string; why?: 'done' | 'full' | 'stop' | 'ambush' | 'beaten' | 'dark';
  /** v0.22.11: ambushes fought during the run (wild sites), how many were won, and what a guild's works kept. */
  fights?: number; won?: number; tithe?: number;
}
export type ResourceKind = 'ore' | 'gem' | 'wood' | 'herb' | 'hide' | 'rag' | 'ingot' | 'cutgem' | 'plank' | 'leather' | 'cloth' | 'essence' | 'food' | 'oath' | 'charter' | 'heart';
/** v0.21.7: a cooking ingredient (a resource of kind food) and its numbers for the Cooking formula. */
export interface Ingredient {
  id: string; family: string; source: 'fishing' | 'monster' | 'herbs' | 'forest' | 'mine' | 'farm'; waters: string[] | null;
  virtues: Record<string, number>; tastes: Record<string, number>; nourish: number; hydrate: number; toxicity: number; spoil_hours: number;
}
export interface Resource { id: string; name: string; kind: ResourceKind; tier: number; value: number; sort: number }
export interface Recipe {
  id: string;
  name: string;
  kind: 'material' | 'tool' | 'medicine' | 'weapon' | 'armor' | 'ammo' | 'gear' | 'jewelry';
  out_kind: 'resource' | 'item' | 'consumable';
  out_id: string;
  out_qty: number;
  inputs: Record<string, number>;
  gold: number;
  tier: number;
  sort: number;
  prof?: string | null;
  prof_level?: number;
  /** v0.10.7: which workshop makes it. */
  station?: Station;
}
export type Station = 'general' | 'melee' | 'ranged' | 'arcane' | 'jewelry' | 'alchemy';

// --- Proficiencies (v0.6.3) ------------------------------------------------------------------
export type ProfKind = 'gathering' | 'crafting' | 'weapon' | 'armor';
/** v0.15.9: what a Master teaches (class trainers and the profession Masters share one catalog). */
export interface Training {
  id: string; master: string; kind: 'class' | 'prof'; name: string; blurb: string; effect: string;
  per_rank: number; max_rank: number; cost: number; req_level: number; req_step: number;
  role: string | null; mastery: string | null; sort: number;
}
/** Mirror craft_fail_chance(), craft_exc_chance() and craft_secs() in 0108. */
export const craftFail = (level: number, need: number, safe = 0) => (need <= level ? 0 : Math.min(0.95, 0.25 + 0.07 * (need - level)) * (1 - softUp(Math.max(0, safe), 0.4)));
export const craftExc = (level: number, need: number, exc = 0) => (need > level ? exc / 2 : softUp(0.02 + 0.01 * (level - need) + exc, 0.6));
/** Mirrors craft_aim_chance() in 0110: the chance that a piece aimed `steps` rarities up comes out at all. */
export const craftAim = (steps: number, above: number) => (steps <= 0 ? 1 : softUp(Math.pow(0.45, steps) * (1 + 0.02 * Math.max(0, above)), 0.85));
/** Mirrors craft_aim_cost() in 0111: materials and fee of an aimed piece, times this. */
export const craftAimCost = (steps: number) => 1 + 0.5 * Math.max(0, steps);
export const RARITY_ORDER = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical', 'secret'];
export const craftSecs = (kind: string, tier: number, level: number, speed = 0) =>
  Math.max(3, Math.round(((kind === 'material' ? 4 + 2 * tierPow(tier) : kind === 'medicine' || kind === 'ammo' ? 6 + 3 * tierPow(tier) : 12 + 8 * tierPow(tier)) / (1 + 0.01 * level + speed)) * 10) / 10);
/** Mirrors training_cost() in 0107. */
export const trainingCost = (base: number, rank: number) => Math.round(base * Math.pow(1.8, Math.max(0, rank - 1)));
const tp = (v: number) => `${Math.round(v * 1000) / 10}%`;
/** What a training gives at a rank, in words. */
export function trainingText(t: Training, rank: number): string {
  const v = t.per_rank * rank;
  switch (t.effect) {
    case 'mastery': return `all mastery bonuses +${tp(v)}`;
    case 'mastery_one': return `this mastery's bonuses +${tp(v)}`;
    case 'spell_dmg': return `spell damage +${tp(v)}`;
    case 'skill_dmg': case 'skill_pct': return `skill damage +${tp(v)}`;
    case 'atk_pct': return `attack +${tp(v)}`;
    case 'pet': return `damage of companions and machines +${tp(v)}`;
    case 'cdr': return `all cooldowns −${tp(v)}`;
    case 'cdr_magic': return `magic cooldowns −${tp(v)}`;
    case 'cdr_skill': return `skill cooldowns −${tp(v)}`;
    case 'crit_dmg': return `critical damage +${tp(v)}`;
    case 'hp_pct': return `max health +${tp(v)}`;
    case 'def_pct': return `armor +${tp(v)}`;
    case 'hunt_speed': return `Auto-Battle search and walking ${tp(v)} faster`;
    case 'gather_speed': return `gathering ${tp(v)} faster`;
    case 'gather_extra': return t.master === 'skinning' ? `+${tp(v)} chance of a hide` : `${tp(v)} chance of +1 unit per find`;
    case 'prof_xp': return `+${tp(v)} profession XP`;
    case 'craft_safe': return `failure chance cut by ${tp(v)}`;
    case 'craft_exc': return `+${tp(v)} chance of exceptional work`;
    case 'craft_save': return `${tp(v)} chance to keep the materials`;
    case 'craft_speed': return `crafting ${tp(v)} faster`;
    case 'craft_quality': return `item quality +${tp(v)}`;
    default: return `${t.effect} +${tp(v)}`;
  }
}
export const MASTER_NAME: Record<string, string> = {
  mining: 'Dorn Blackseam', woodcutting: 'Elka Ashbough', herbalism: 'Fennick Greenthumb', skinning: 'Hale Rawhide',
  smithing: 'Hedda Ironvow', woodworking: 'Tobin Fairgrain', leatherworking: 'Marta Stitchwell', tailoring: 'Ines Silkmere',
  gemcutting: 'Oswin Facet', enchanting: 'Velra Glimmerquill', alchemy: 'Piet Coppervat', runecrafting: 'Runa Stonescript',
  fishing: 'Brina Saltline', cooking: 'Rosamund Pepperell',
};
/** v0.15.9: the stats outside the classic sheet (absent on an older server). */
export interface Sheet { crit_mult: number; spell_dmg: number; skill_dmg: number; cdr: number; cdr_magic: number; cdr_skill: number; auto_speed: number }
export interface GatherSheet {
  kind: GatherKind; tier: number; secs: number; base_secs: number; chance: number; prof_level: number; speed_prof: number; speed_tool: number;
  yield_avg: number; extra_chance: number; gem_chance?: number | null; per_hour: number; xp_find: number; xp_cap: number;
  speed_master?: number; extra_master?: number; xp_master?: number; tool?: { name?: string; tier?: number } | null;
}
export interface ProfSheet { gather: Record<GatherKind, GatherSheet>; res_cap: number; res_used: number; skin_chance: number; spoils?: Record<string, number>; bonus: Record<string, Record<string, number>>; quality?: Record<string, QualityParts> }
/** v0.16.5: what a hero brings to a profession's item quality (craft_quality_parts() in 0112). */
export interface QualityParts { level: number; train: number; tool_tier: number; tool: number; upgrade_lv: number; upgrade: number; base: number }
export const QUALITIES = ['crude', 'normal', 'fine', 'superior', 'masterwork'] as const;
export const QUALITY_LABEL: Record<string, string> = trObj({ crude: 'Crude', normal: 'Normal', fine: 'Fine', superior: 'Superior', masterwork: 'Masterwork' });
export const QUALITY_MULT: Record<string, number> = { crude: 0.85, normal: 1, fine: 1.1, superior: 1.2, masterwork: 1.3 };
/** Mirrors quality_weights() in 0112: the five chances (crude .. masterwork) at a quality bonus q. */
export function qualityChances(q: number): number[] {
  const x = Math.min(1.5, Math.max(0, q || 0));
  const w = [Math.max(0, 15 * (1 - x)), Math.max(0, 50 * (1 - x / 2)), 25 * (1 + x), 9 * (1 + 2 * x), 1 + 4 * x];
  const t = w.reduce((a, c) => a + c, 0);
  return w.map((v) => v / t);
}
/** Mirrors craft_quality_bonus() in 0112: the bonus for a pattern that asks for profession level `need`. */
export const qualitySkill = (level: number, need: number) => softLog(0.01 * Math.max(0, level - need), 0.3);
export const craftQuality = (p: QualityParts | undefined, need: number) => (p ? softLog(p.base + qualitySkill(p.level, need), 1.5) : 0);
/** Average stat multiplier of a piece at a quality bonus. */
export const qualityAvg = (q: number) => qualityChances(q).reduce((a, c, i) => a + c * QUALITY_MULT[QUALITIES[i]], 0);
export interface Proficiency { id: string; name: string; kind: ProfKind; blurb: string; sort: number }
export const PROF_LABEL: Record<string, string> = trObj({
  mining: 'Mining', woodcutting: 'Woodcutting', herbalism: 'Herbalism', skinning: 'Skinning', fishing: 'Fishing', cooking: 'Cooking',
  smithing: 'Smithing', woodworking: 'Woodworking', leatherworking: 'Leatherworking', tailoring: 'Tailoring', alchemy: 'Alchemy', gemcutting: 'Gemcutting', enchanting: 'Enchanting', runecrafting: 'Runecrafting',
  blades: 'Blades', blunt: 'Blunt weapons', polearms: 'Polearms', bows: 'Bows', quarterstaves: 'Quarterstaves', magic_staves: 'Magic staves', wands: 'Wands', grimoires: 'Grimoires', unarmed: 'Unarmed combat',
  scythes: 'Scythes', totems: 'Totems', lutes: 'Lutes', chains: 'Chain blades', crossbows: 'Crossbows', vowblades: 'Vowblades', twinblades: 'Twinblades', bannerspears: 'Banner spears', clockhands: 'Clock hands', decks: 'Decks of cards', gravespades: 'Grave spades', tridents: 'Tridents', quills: 'Quills', firearms: 'Firearms',
  robes: 'Robes', light_armor: 'Light armor', medium_armor: 'Medium armor', heavy_armor: 'Heavy armor',
});
/** Mirrors prof_level_of() in 0045: 5 x level^2 XP, up to 100. */
export const profLevel = (xp: number | undefined) => Math.min(100, Math.floor(Math.sqrt(Math.max(0, xp ?? 0) / 5)));
export const profXpFor = (level: number) => 5 * level * level;
export const GATHER_PROF: Record<GatherKind, string> = { mine: 'mining', forest: 'woodcutting', herbs: 'herbalism', water: 'fishing' };
export const GATHER_INFO: Record<GatherKind, { name: string; icon: string; tool: string; gives: string }> = trObj({
  mine: { name: 'Mine', icon: '⛏', tool: 'pickaxe', gives: 'ore, sometimes gems' },
  forest: { name: 'Timberwood', icon: '🌲', tool: 'woodaxe', gives: 'logs' },
  herbs: { name: 'Herb glade', icon: '🌿', tool: 'sickle', gives: 'herbs' },
  water: { name: 'Fishing spot', icon: '🎣', tool: 'fishing rod', gives: 'fish, shellfish, roe and seaweed' },
});
export const RESOURCE_KIND: Record<ResourceKind, string> = trObj({
  ore: 'Ore', gem: 'Gems', wood: 'Wood', herb: 'Herbs', hide: 'Hides', rag: 'Rags', ingot: 'Ingots', cutgem: 'Cut gems', plank: 'Planks', leather: 'Leather', cloth: 'Cloth', essence: 'Essence', food: 'Ingredients', oath: 'Oath materials', charter: 'Charter relics', heart: 'Hearts',
});
/** v0.36.8: 18 tiers. One every five levels up to 70, then item levels 75, 80 and 90, which a hero of level 70 wears with skill 90, 95 and 100. */
export const TIERS = 18;
export const TIER_LEVEL = [1, 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 90];
export const TIER_LEVELS = ['1-4', '5-9', '10-14', '15-19', '20-24', '25-29', '30-34', '35-39', '40-44', '45-49', '50-54', '55-59', '60-64', '65-69', '70-74', '75-79', '80-89', '90+'];
const inTiers = (tier: number) => Math.min(TIERS, Math.max(1, Math.round(tier) || 1));
/** Every tier carries the name of its metal. Mirrors tier_name() in 0277. */
export const TIER_NAME: Record<number, string> = trObj({
  1: 'Copper', 2: 'Iron', 3: 'Silver', 4: 'Blackiron', 5: 'Starsilver', 6: 'Emberite', 7: 'Thornheart', 8: 'Rimesteel', 9: 'Duskiron', 10: 'Moonsteel', 11: 'Skyforge', 12: 'Sunbrass', 13: 'Heartstone',
  14: 'Kingsgold', 15: 'Vaelsteel', 16: 'Godmarrow', 17: 'Gloomsilver', 18: 'Worldsteel',
});
export const METAL_COLOR = ['#c97c49', '#9aa1a7', '#dbe3e8', '#565a68', '#a4c2ea', '#dc5430', '#6f9d59', '#a3e0e0', '#8a70bd', '#b3b2ea', '#67b4d6', '#dc9638', '#da4a6c', '#f3d259', '#35a98a', '#efe2c4', '#61729c', '#c462de'];
export const tierName = (tier: number) => TIER_NAME[inTiers(tier)];
/** The number at the end of a material's id: 8, 9 and 10 were taken before there were 18 tiers, so the ids do not climb in order. Mirrors mat_no() and no_tier() in 0277. */
const MAT_NO = [1, 2, 3, 4, 5, 6, 7, 11, 8, 12, 9, 13, 10, 14, 15, 16, 17, 18];
export const matNo = (tier: number) => MAT_NO[inTiers(tier) - 1];
export const matId = (kind: string, tier: number) => `${kind}_${matNo(tier)}`;
/** What the pot gets from a place of the tier: the food of the new tiers is that of the one below. Mirrors food_tier() in 0277. */
export const foodTier = (tier: number) => [1, 2, 3, 4, 5, 6, 7, 7, 9, 9, 11, 11, 13, 13, 13, 13, 13, 13][inTiers(tier) - 1];
/** How strong a tier is on the old scale of ten, for every formula that counts with tiers. Mirrors tier_pow() in 0277. */
export const TIER_POW = [1, 2, 3, 4, 5, 6, 7, 7.5, 8, 8.5, 9, 9.5, 10, 10.5, 11, 11.5, 12, 13];
export const tierPow = (tier: number) => (tier >= 1 && tier <= TIERS ? TIER_POW[Math.round(tier) - 1] : tier || 0);
/** The hero level a piece asks for: item level 75 and more asks for 70. Mirrors wear_level() in 0277. */
export const wearLevel = (minLevel: number) => Math.min(MAX_LEVEL, minLevel);
/** v0.15.4: how many turns a monster stays before it slinks away (two-bar bosses stay longer).
 *  Mirrors battle_begin_turn() and party_round() in 0089. */
export const turnLimit = (phases?: number | null, packN = 0, hoarder = false) => (hoarder ? 20 : (phases ?? 1) > 1 ? 120 : 80) + PACK_TURNS * packN;
/** v0.15.8 monster packs. Mirrors pack_turns(), pack_helper_hp(), pack_helper_pay() in 0106, pack_flank(), pack_flank_led() in 0319. */
export const PACK_TURNS = 10;
export const PACK = { flank: 0.3, flankLed: 0.5, hp: 0.6, pay: 0.6, minLevel: 4 };
export const PACK_NAME: Record<string, string> = trObj({ canine: 'hunting pack', vermin: 'swarm', outlaw: 'gang', undead: 'risen host', flock: 'flock', band: 'band' });
/** v0.15.4: the tier of anything by its level. Mirrors level_tier() in 0277. */
export const levelTier = (lv: number) => Math.max(1, TIER_LEVEL.filter((x) => lv >= x).length);
/** v0.21.1: the level cap. Mirrors max_level() in 0147. */
export const MAX_LEVEL = 70;
/** An item's tier comes from its level. Tools carry their own tier. */
/** v0.36.4: what the Junk Dealer pays for a plain one from a shop or a monster: half its value (junk_pay of 0274). */
export const plainValue = (t: { value?: number; rarity?: string | null; slot?: string }): number =>
  Math.max(1, Math.round((t.value ?? 0) * (t.rarity === 'trash' ? 0.5 : 1) * (['mount', 'tome', 'arrows'].includes(t.slot ?? '') ? 1 : 0.5)));
/** v0.36.4: how many bars, planks or hides a sword of the tier takes, and how many hides a beast of the tier leaves on average (tier_bulk, spoil_units of 0277). */
export const tierBulk = (tier: number): number => [2, 3, 3, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 18][inTiers(tier) - 1];
export const spoilUnits = (tier: number, kind?: string): number => Math.min(4, 1.6 + 0.4 * tierPow(tier)) * (kind === 'boss' ? 5 : kind === 'aggressive' ? 2 : 1);
export const itemTier = (t: { min_level?: number | null; tool_tier?: number | null }) => t.tool_tier ?? levelTier(Math.max(1, t.min_level ?? 1));
/** "Silver tier (lv 10-14)". */
export const tierFull = (tier: number) => `${tierName(tier)} tier (lv ${TIER_LEVELS[tier - 1] ?? '90+'})`;

/** A land on the world map (v0.4.1). Places inside it are Zones; long roads join lands. */
export interface Region {
  id: string;
  name: string;
  description: string;
  min_level: number;
  x: number;
  y: number;
  /** Where a journey here arrives. Null for sealed lands. */
  entry: string | null;
  /** Sealed lands are shown on the map but nobody can go there yet. */
  open: boolean;
  sort: number;
  /** v0.4.2: background painted inside the land's borders. */
  terrain?: Terrain;
  /** v0.4.2: who holds the land. Guilds and heroes can hold lands in a later update. */
  owner_kind?: 'none' | 'faction' | 'monster' | 'guild' | 'hero';
  owner_name?: string | null;
  /** Monster id for a monster ruler (later a guild or character id). */
  owner_ref?: string | null;
  owner_note?: string | null;
  owner_color?: string;
  owner_since?: string | null;
  /** True once the land can be fought over. */
  contestable?: boolean;
  /** v0.4.9: set for a province, the main land whose realm it belongs to in the lore. */
  parent?: string | null;
  /** v0.20.3: the kingdom (or 'ashcross') the land lies in; null for the Thornwild, the isle and the sea. */
  side?: string | null;
  /** v0.5.2: open water drawn on the map; not a land (no node, no roads, no ruler). */
  water?: boolean;
  /** v0.45.4: which side of the rivers a land of the mainland lies on; between two neighbours with different banks runs a river. */
  bank?: string | null;
  /** v0.21.4: the continent across the Open Sea the land lies on (varrowmere, kharzul, cradle); null in the round world. */
  continent?: string | null;
  /** v0.38.2: the number of a land on Whalefall; tells when its ground opens (lib/beat.ts). */
  beat?: number | null;
  /** v0.38.8: a land at the edge of the world, and where nothing lies: 0 to 7 as the wind (lib/chains.ts). */
  rim?: number | null;
  /** v0.27.1: lands beyond the nearest hearth barrier (0 = inside one), and that hearth's city (zone id). */
  gloom?: number;
  hearth?: string | null;
}

export type Terrain =
  | 'meadow' | 'fen' | 'highland' | 'ash' | 'wither' | 'mountain' | 'fog'
  // v0.4.8
  | 'fungal' | 'coast' | 'volcano' | 'desert' | 'ice' | 'cavern' | 'storm' | 'crystal';

export interface RegionRoad {
  a: string;
  b: string;
  seconds: number;
  /** v0.20.3: 'ship' for a sea lane from Hearthmoor Isle. */
  kind?: 'road' | 'ship';
  /** v0.21.4: gold paid to take this ship. */
  fare?: number;
  /** v0.45.4: how the road crosses a river (its seconds hold the delay already), and the name of a border's main bridge. */
  crossing?: 'bridge' | 'ford' | 'swim' | null;
  name?: string | null;
  /** v0.38.2: a road of Whalefall that closes and opens with the heart (lib/beat.ts); null = always open. */
  beat?: number | null;
  /** v0.38.8: a chain of Worldsend and the way it leads from a to b, 0 to 7 as the wind (lib/chains.ts); null = solid ground. */
  chain?: number | null;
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
  /** Missing before v0.2.5. */
  dmg_type?: DmgType;
  resist?: Resists;
  /** v0.13.5: standing traits, special attacks in rotation (one every move_every turns), second phase. */
  traits?: string[];
  moves?: string[];
  move_every?: number;
  phase2?: MonsterPhase2 | null;
  /** v0.15.8: pack family, how many may answer its call, and how often they do (0-1). */
  pack?: string | null;
  pack_max?: number;
  pack_chance?: number;
  /** v0.37.4: what it is, which says what it leaves (monster_kin() on the server). */
  kin?: Kin;
  /** v0.38.2: what a giant can do besides striking; anything here makes it a giant, which is fought by a party (lib/giants.ts). */
  tricks?: string[];
}
export type Kin = 'beast' | 'folk' | 'undead' | 'spirit' | 'horror' | 'stone' | 'plant';
/** One row of kin_spoils: how often a kind of monster leaves a material, and whose skill helps. kin 'magic' = any that strikes with an element or with magic. */
export interface KinSpoil { kin: Kin | 'magic'; ord: number; res_kind: ResourceKind; base: number; prof: string | null; mult: number }

/** v0.22.24: mx = full health of one you turned away from, main = the monster you attacked, st = its wounds. */
export interface PackMember { name: string; level: number; hp: number; mx?: number; atk: number; dtype?: DmgType; arrive?: number; in?: boolean; main?: boolean; st?: { stunned?: boolean; dt?: number; wt?: number } }
export interface MonsterTrait { id: string; name: string; blurb: string; sort: number }
export interface MonsterMove { id: string; name: string; blurb: string; warned: boolean; sort: number }
export interface MonsterPhase2 { hp?: number; atk?: number; every?: number; moves?: string[]; traits?: string[]; text?: string }
/** v0.13.5: what a monster is up to in a fight (shared by the whole party in a party fight). */
export interface MState {
  phase?: number;
  phases?: number;
  traits?: string[];
  moves?: string[];
  every?: number;
  /** The special attack planned for this turn. */
  next?: string;
  counter?: boolean;
  rising?: boolean;
  /** What the log says as the second bar begins. */
  text?: string;
  rage?: number;
  barrier?: number;
  adapt?: { t: string; n: number };
  /** v0.15.8: helpers still waiting (in = already at your flank), how many came in all, the one
   *  that stepped up, the monster you attacked, gold snatched so far. */
  pack?: PackMember[];
  pack_n?: number;
  /** v0.22.24: the turn the monster in front stepped up (v0.41.4: the others go on striking, but knock nobody out then); helpers that came running. */
  fresh?: number;
  /** The turn from which it can be stunned again, and whether it stays where it is. */
  stun_ok?: number;
  hold?: boolean;
  aid?: number;
  /** v0.22.29: every monster killed in this fight, by monster id (split halves are not counted). */
  slain?: Record<string, number>;
  cur?: { name: string; level: number; kind?: string };
  main?: { name: string; level: number };
  stolen?: number;
  atk?: number;
  p2?: MonsterPhase2;
  /** v0.34.5: combo states open on the foe in front, its Poise, and the chain of combos. */
  gi?: import('./giants').GiantState;
  cs?: import('./combos').OpenStates;
  po?: import('./combos').Poise;
  ch?: { n: number; t: number };
  /** v0.35.0: what a Mimic does to it: open to more damage (p, until turn u), its special moves sealed until this turn, the turn its
   *  move was met by an Echo, and the last special move it made. */
  mk?: { p: number; u: number };
  /** v0.35.2: special moves are forbidden: what one costs it, and until which turn. */
  /** v0.35.4: a banner in the ground, and the mark of Focus!. */
  ba?: import('./command').Banner | null;
  fo?: import('./command').Focus | null;
  fb?: { d: number; u: number };
  seal?: number;
  cl?: number;
  lm?: string;
}
/** v0.13.5: what the monster has done to you (turns left). */
export interface HState {
  bleed?: { d: number; t: number };
  burn?: { d: number; t: number };
  poison?: { d: number; t: number; n?: number };
  sunder?: number;
  enfeeble?: number;
  enfeeble_p?: number;
  silence?: number;
  daze?: number;
  /** v0.38.2: in the hand of a giant (comes with daze). */
  grip?: number;
  /** v0.15.8: hexed, you take 20% more damage. */
  hex?: number;
  /** v0.13.9: the turn Fall back is ready again; whether the first advance (a charge) is spent. */
  fb?: number;
  charged?: boolean;
  /** v0.17.1: the hero's signature mechanic (Grit, Chi, Aim, songs, forms...). */
  cm?: import('./classmech').ClassMech;
  /** v0.34.6: the answer this hero has ready, and the first turn it can fire again. */
  an?: AnswerState;
  /** v0.40.8: after a defeat: the place where the hero wakes, and (while the party fights on) the place where they lie. */
  wake?: string;
  lie?: string;
  /** Turns in a row whose time ran out on this hero (party fights). */
  away?: number;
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
  /** v0.17.8: the line's code and values; the client shows it in the player's language (textcodes.ts). */
  k?: string;
  p?: unknown[];
  /** In party fights: the hero (character id) the line is about. */
  n?: string;
  /** v0.36.0, party fights: a line without a code as that hero reads it ("You recover 34 HP."). */
  y?: string;
}

export interface Battle {
  id: number;
  /** v0.5.8 range combat: steps between you and the monster, reaches and moves. */
  distance?: number;
  m_reach?: number;
  m_move?: number;
  h_move?: number;
  monster_id: string;
  monster_name: string;
  monster_level: number;
  mode: 'manual' | 'auto';
  kind: Monster['kind'];
  ambush: boolean;
  monster_heavy: number | null;
  m_state?: MState | null;
  h_state?: HState | null;
  /** v0.22.20: the size and rarity this monster rolled (null for bosses, guards and party fights). */
  variant?: { size: string; rar: string; hp: number; dmg: number; pay: number; loot: number } | null;
  status: 'active' | 'won' | 'lost' | 'fled';
  turn: number;
  /** v0.22.24: when the current turn of a solo fight began (the turn clock). */
  turn_at?: string | null;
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
  dot_type?: DmgType;
  m_dmg_type?: DmgType;
  m_res?: Resists;
  /** Party fight this battle belongs to (v0.2.5). */
  group_id?: number | null;
  /** Companions and summons fighting beside this hero (v0.3.4). */
  pets?: Pet[];
  bandages: number;
  /** Mana potions left on the belt for this fight (v0.4.7). */
  potions?: number;
  stunned: boolean;
  hero: Record<string, number | string | Resists | GearInfo | null>;
  log: BattleLine[];
  /**
   * v0.17.7: set when the server sent only the new log lines. `log` then holds the lines from this
   * index on; logjoin.ts glues them onto the lines the client already has.
   */
  log_from?: number;
  /** v0.17.7 party poll: your own battle row came without its log (the fight shows the shared one). */
  log_omitted?: boolean;
  /** v0.17.7 party poll: your own battle's log is the same as the party fight's log. */
  log_shared?: boolean;
  /** Of a party fight: the parts of the XP and the gold this hero gets (v0.38.4: smaller in a party of more than four). */
  xp_share?: number;
  gold_share?: number;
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

export type FightAction = 'attack' | 'advance' | 'retreat' | 'skill' | 'guard' | 'skip' | 'bandage' | 'potion' | 'flee' | 'tick' | `skill:${string}` | `use:${string}` | `target:${number}` | `swear:${string}` | 'swap' | `order:${string}` | `plan:${string}` | `back:${number}` | `omen:${string}` | `take:${string}` | `rewrite:${string}`;

/** v0.7.0: a consumable you carry into a fight (battles.hero.kit). Mirrors battle_kit() in 0047. */
export type ConsumableCategory = 'medical' | 'potion' | 'mana' | 'other';
export interface KitItem {
  id: string; name: string; category: ConsumableCategory; qty: number;
  heal_pct: number; mana_pct: number; atk_pct: number; ward_pct: number; crit_pct: number; buff_turns: number;
  bomb_mult: number; bomb_type: string | null;
}
export const CONSUMABLE_CATS: { id: ConsumableCategory; name: string; pool: 'heal' | 'mana' | 'other' }[] = [
  { id: 'medical', name: 'Medical supplies', pool: 'heal' },
  { id: 'potion', name: 'Healing potions', pool: 'heal' },
  { id: 'mana', name: 'Mana', pool: 'mana' },
  { id: 'other', name: 'Other', pool: 'other' },
];
/** "+30% HP, +20% attack for 3 turns" for a consumable. */
export function consumableText(k: Partial<KitItem>): string {
  const p: string[] = [];
  const pc = (v?: number) => Math.round(Number(v ?? 0) * 100);
  if (Number(k.heal_pct)) p.push(__t('+{0}% HP', [pc(k.heal_pct)]));
  if (Number(k.mana_pct)) p.push(__t('+{0}% mana', [pc(k.mana_pct)]));
  if (Number(k.bomb_mult)) p.push(__t('thrown: {0}% of your attack as {1} damage', [pc(k.bomb_mult), elWord(k.bomb_type ?? 'fire')]));
  if (Number(k.atk_pct)) p.push(__t('+{0}% attack', [pc(k.atk_pct)]));
  if (Number(k.ward_pct)) p.push(__t('+{0}% all resistances', [pc(k.ward_pct)]));
  if (Number(k.crit_pct)) p.push(__t('+{0}% crit', [pc(k.crit_pct)]));
  if (Number(k.buff_turns) && (Number(k.atk_pct) || Number(k.ward_pct) || Number(k.crit_pct))) p.push(__t('for {0} turns', [k.buff_turns]));
  return p.join(', ');
}

export interface Skill {
  id: string;
  /** v0.35.0: 'echo' = a move a Mimic learned by living through it (fx.echo; a great one also says whose it was: fx.of).
   *  v0.35.1: 'kit' = in no slot, always there for the class (an Artificer's valve, a Flaskmaster's mixtures). */
  scope: 'universal' | 'class' | 'subclass' | 'classless' | 'wanderer' | 'role' | 'echo' | 'kit' | 'page';
  /** v0.13.8: for scope 'role', the subclass it belongs to. */
  role?: string | null;
  class: ClassId | null;
  subclass: string | null;
  kind: 'physical' | 'magic' | 'support';
  /** Missing before v0.2.5. */
  dmg_type?: DmgType;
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
  /** v0.9.4: heals, shields, mana and buffs also reach the rest of your party. */
  party?: boolean;
  /** v0.9.4: a buff for a few turns: atk = +x attack, crit = +x crit chance, ward = +x every resistance. */
  buff_k?: 'atk' | 'crit' | 'ward' | null;
  buff_add?: number;
  buff_turns?: number;
  /** v0.11.5: combat numbers (the skills table sends every column). */
  mult?: number;
  hits?: number;
  crit?: boolean;
  stun?: boolean;
  heal_pct?: number;
  mana_pct?: number;
  weak_pct?: number;
  weak_turns?: number;
  exec_below?: number;
  exec_mult?: number;
  dot_pct?: number;
  dot_turns?: number;
  guard?: boolean;
  drain_pct?: number;
  shield_pct?: number;
  summon?: string | null;
  /** v0.18.7: the same tags as the Thornweb (Melee, Spell, Fire, Summon...). */
  tags?: string[];
  /** v0.17.1: class mechanic hooks (song, hot, form...). */
  fx?: Record<string, unknown>;
}

/** v0.34.6: a skill that fires by itself on the enemy's turn. Three per class. */
export interface Answer {
  id: string;
  class: ClassId;
  sort: number;
  name: string;
  /** When it fires: "an announced blow comes". */
  when_text: string;
  what: string;
  line: string;
  trig: string[];
  ally: boolean;
  min_level: number;
  /** Turns until it is ready again; 999 = once a fight. */
  cd: number;
  dtype: DmgType;
  fx: Record<string, unknown>;
}
export interface AnswerState { id: string; r: number }
/** v0.35.0: a trait of beaten monsters that a Ravener can wear. */
export interface Hide { trait: string; sort: number; effects: Partial<Record<PerkEffect, number>>; flavor: string }

/** v0.18.7: a skill modifier, unlocked on a diamond Sigil node of the Thornweb. */
export interface Sigil {
  id: string;
  name: string;
  fits: string;
  description: string;
  /** Changes the damage type: one per skill. */
  brand: boolean;
  sort: number;
  /** v0.34.8: bound from two runes at the Enhancement Center instead of found on the Thornweb. */
  bind?: { runes: string[]; level: number } | null;
}
export const SIGIL_BRANDS = ['stone', 'venom', 'frost', 'arcana', 'storm', 'ember'];
export function socketLevel(n: number): number {
  return n <= 1 ? 10 : n === 2 ? 20 : 35;
}
export function socketsAt(level: number): number {
  return level >= 65 ? 5 : level >= 50 ? 4 : level >= 35 ? 3 : level >= 20 ? 2 : level >= 10 ? 1 : 0;
}
/** Mirrors sigil_fits() on the server. */
export function sigilFits(g: string, s: Skill): boolean {
  const t = s.tags ?? [], has = (...x: string[]) => x.some((y) => t.includes(y));
  const mult = s.mult ?? 0, dmg = mult > 0 && !s.summon;
  switch (g) {
    case 'bulwark': return has('Melee', 'Block', 'Armor');
    case 'rot': return !!s.summon || (mult > 0 && has('Poison'));
    case 'hex': return dmg && has('Shadow', 'Spell');
    case 'overcharge': return s.kind === 'magic';
    case 'chorus': return !!s.buff_k || (s.heal_pct ?? 0) > 0 || (s.shield_pct ?? 0) > 0 || has('Song');
    case 'split': return dmg && has('Melee', 'Ranged');
    case 'swift': return s.cooldown >= 2;
    case 'leech': return dmg && has('Melee', 'Shadow');
    case 'mending': return (s.heal_pct ?? 0) > 0 || (s.shield_pct ?? 0) > 0;
    case 'stone': case 'venom': case 'frost': case 'arcana': case 'storm': case 'ember': case 'echo': return dmg;
    // v0.34.8: bound from runes
    case 'breaker': case 'reaper': return dmg;
    case 'patience': case 'moon': return mult > 0 || (s.heal_pct ?? 0) > 0 || (s.shield_pct ?? 0) > 0;
    case 'kindler': return dmg && opens(s) === null;
    case 'closing': return dmg && opens(s) !== null;
    case 'blood': return s.mana > 0;
    case 'bell': return true;
    default: return false;
  }
}
const r4 = (v: number) => Math.round(v * 10000) / 10000;
/** Mirrors skill_sigiled() on the server: the skill as a fight sees it. */
export function applySigils(s: Skill, sig: string[], owned: string[], level: number): Skill {
  if (!sig.length) return s;
  const r: Skill = { ...s };
  let n = 0, branded = false;
  for (const g of sig) {
    if (n >= socketsAt(level)) break;
    n++;
    if (!owned.includes(g) || !sigilFits(g, s)) continue;
    if (SIGIL_BRANDS.includes(g)) { if (branded) continue; branded = true; }
    const m = r.mult ?? 0, hp = r.heal_pct ?? 0, sh = r.shield_pct ?? 0;
    switch (g) {
      case 'bulwark': r.shield_pct = sh + 0.08; break;
      case 'rot':
        if (r.summon) { r.dmg_type = 'poison'; r.dot_pct = r4((r.dot_pct ?? 0) * 1.15); }
        else { r.dot_pct = Math.max(r.dot_pct ?? 0, 0.2); r.dot_turns = Math.max(r.dot_turns ?? 0, 3); }
        break;
      case 'hex':
        if ((r.weak_turns ?? 0) > 0) r.weak_turns = (r.weak_turns ?? 0) + 2; else { r.weak_pct = 0.1; r.weak_turns = 2; }
        break;
      case 'overcharge': r.mult = r4(m * 1.35); r.heal_pct = r4(hp * 1.35); r.shield_pct = r4(sh * 1.35); r.mana = Math.ceil(Math.max(r.mana, 10) * 1.5); break;
      case 'chorus': r.party = true; if (r.buff_k) r.buff_turns = (r.buff_turns ?? 0) + 1; break;
      case 'split': r.hits = Math.max(r.hits ?? 1, 1) * 2; r.mult = r4(m * 0.6); break;
      case 'swift': r.cooldown = Math.max(1, r.cooldown - 1); r.mult = r4(m * 0.85); r.heal_pct = r4(hp * 0.85); r.shield_pct = r4(sh * 0.85); r.dot_pct = r4((r.dot_pct ?? 0) * 0.85); break;
      case 'leech': r.drain_pct = (r.drain_pct ?? 0) + 0.1; break;
      case 'stone': r.dmg_type = 'physical'; break;
      case 'venom': r.dmg_type = 'poison'; break;
      case 'arcana': r.dmg_type = 'arcane'; break;
      case 'frost': r.dmg_type = 'frost'; if (!(r.weak_turns ?? 0)) { r.weak_pct = 0.1; r.weak_turns = 2; } break;
      case 'storm': r.dmg_type = 'lightning'; r.stun = true; r.cooldown += 2; break;
      case 'ember': r.dmg_type = 'fire'; if (!(r.dot_turns ?? 0)) { r.dot_pct = 0.15; r.dot_turns = 2; } break;
      case 'echo': { const h = Math.max(r.hits ?? 1, 1); r.mult = r4((m * (h + 0.4)) / (h + 1)); r.hits = h + 1; r.cooldown += 1; break; }
      case 'mending': r.heal_pct = r4(hp * 1.2); r.shield_pct = sh + 0.05; break;
      case 'breaker': r.fx = { ...r.fx, crack: 2 }; break;
      case 'patience': r.fx = { ...r.fx, wait: 0.05 }; break;
      case 'moon': r.fx = { ...r.fx, moon: 0.2 }; break;
      case 'bell': r.fx = { ...r.fx, bell: 1 }; break;
    }
  }
  // These four look at what the others have made of the skill.
  const on = (g: string) => sig.slice(0, n).includes(g) && owned.includes(g) && sigilFits(g, s);
  if (on('reaper')) {
    r.exec_mult = r4(((r.exec_below ?? 0) > 0 ? r.exec_mult ?? 0 : r.mult ?? 0) * 1.5);
    r.exec_below = Math.max(r.exec_below ?? 0, 0.3); r.mult = r4((r.mult ?? 0) * 0.9);
  }
  if (on('kindler')) { r.fx = { ...r.fx, opens: stateOf(r.dmg_type) }; r.mult = r4((r.mult ?? 0) * 0.9); }
  if (on('closing')) r.fx = { ...r.fx, opens: '' };
  if (on('blood')) { r.mana = 0; r.fx = { ...r.fx, hp_cost: r4(Number(r.fx?.hp_cost ?? 0) + 0.04) }; }
  return r;
}
/** v0.18.7: what your owned Thornweb nodes add to a skill with these tags (damage only). */
export function treeBonusFor(s: Skill, fx: Partial<Record<string, number>>): { pct: number; parts: string[] } {
  const parts: string[] = [];
  let pct = 0;
  const add = (k: string, label: string) => { const v = fx[k] ?? 0; if (v) { pct += v; parts.push(`${label} ${v > 0 ? '+' : ''}${Math.round(v * 100)}%`); } };
  if ((s.mult ?? 0) <= 0 && !s.summon) return { pct, parts };
  const t = s.tags ?? [];
  if (t.includes('Melee')) add('melee_pct', __t('Melee'));
  if (t.includes('Ranged')) add('ranged_pct', __t('Ranged'));
  add(`dmg_${s.dmg_type ?? 'physical'}`, DMG_INFO[s.dmg_type ?? 'physical'].name);
  add(s.kind === 'magic' ? 'spell_pct' : 'skill_pct', s.kind === 'magic' ? 'Spell damage' : 'Skill damage');
  return { pct, parts };
}

export interface ChatMessage {
  id: number;
  author: string;
  kind: 'player' | 'system';
  body: string;
  created_at: string;
  /** v0.20.1: who said it (for reports and moderation); null for system lines. */
  character_id?: string | null;
  /** v0.42.3: a piece of the author's shown in this line: its name and rarity (the card itself is asked for by a tap: showpiece.svelte.ts). */
  shown?: { n: string; r: Rarity } | null;
}

/** v0.20.1: your chat mute and moderation notices (warnings, mutes) not seen yet. */
export interface ChatStatus {
  muted_until: string | null;
  mute_reason: string | null;
  notices: { id: number; kind: 'warn' | 'mute'; reason: string; until: string | null; at: string }[];
}

export const CLASSES: Record<ClassId, { name: string; blurb: string; primary: StatId }> = trObj({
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
    blurb: 'Hunter of the thorn-woods. Dexterity drives the bow and lands critical hits; Agility dodges blows.',
    primary: 'dex',
  },
  priest: {
    name: 'Priest',
    blurb: 'Keeper of the chapel light. Intellect fuels holy and shadow spells, heals and blessings for the whole party.',
    primary: 'intellect',
  },
  monk: {
    name: 'Monk',
    blurb: 'Martial artist of the empty hand. Dexterity for fists and staves, the most dodge, and chi that strengthens the party.',
    primary: 'dex',
  },
  necromancer: {
    name: 'Necromancer',
    blurb: 'Raiser of the dead. Intellect and a scythe; your skills raise undead that fight for you, Souls from the fallen feed them, and blood magic trades health for power. Frail on your own.',
    primary: 'intellect',
  },
  druid: {
    name: 'Druid',
    blurb: 'Shapeshifter of the wild wood. Intellect and a totem; take the shape of a bear to hold, a wolf to tear or a tree to heal, or stay yourself and call down roots and storms.',
    primary: 'intellect',
  },
  bard: {
    name: 'Bard',
    blurb: 'Singer of war songs and dirty tricks. Dexterity and a lute; songs bless the party every turn and build to a crescendo, and Finales cash it in.',
    primary: 'dex',
  },
  mimic: {
    name: 'Mimic',
    blurb: 'Learns by being hit. Agility and a chain blade; every special move you live through becomes an Echo you can use yourself, and an Echo thrown against the same move cancels it.',
    primary: 'agi',
  },
  oathsworn: {
    name: 'Oathsworn',
    blurb: 'Swears an oath before the first blow and grows heavier with every turn it is kept. Resolve and a vowblade; keep your word until nothing moves you, or break it over somebody.',
    primary: 'resolve',
  },
  twinsoul: {
    name: 'Twinsoul',
    blurb: 'Two people in one body, the Day and the Night, each with a health bar of its own. Spirit and a twinblade; let whoever is needed step out, and fall only when both have fallen.',
    primary: 'spirit',
  },
  marshal: {
    name: 'Marshal',
    blurb: 'Tells everybody else when. Strength and a banner spear; shout an order between two blows, stand by your banner while it grows, or write down three turns and make them come true.',
    primary: 'str',
  },
  augur: {
    name: 'Augur',
    blurb: 'Knows what is coming and has bet on it. Spirit and a deck of cards; play from a hand of three, lay a card face down and say what the foe will do next. If you are right, it hurts.',
    primary: 'spirit',
  },
  deathless: {
    name: 'Deathless',
    blurb: 'Has been dead and did not think much of it. Vitality and a grave spade; step out of your body and fight as a ghost for as long as your candles burn, and let the blows go right through you.',
    primary: 'vit',
  },
  tidecaller: {
    name: 'Tidecaller',
    blurb: 'Gave the sea a small fish back, and the sea has kept in touch. Agility and a trident; the water comes and goes by itself, and you fight with the one that is there: blows on the wet sand, spells when it is deep.',
    primary: 'agi',
  },
  unwritten: {
    name: 'Unwritten',
    blurb: 'Found a pen in the middle of the Combo book, where the pages were empty. Intellect and a very long quill; you have no skills at all until you write them yourself, and then nobody else has them.',
    primary: 'intellect',
  },
  hourkeeper: {
    name: 'Hourkeeper',
    blurb: 'Has time, and spends it. Intellect and the hand of a tower clock; take back the turns that went badly, stop everything for a moment, or borrow a turn from later and hope that later never comes.',
    primary: 'intellect',
  },
  artificer: {
    name: 'Artificer',
    blurb: 'Builds things that hit for you. Dexterity, a crossbow or a gun; machines that grow part by part, or bottles of whatever was left over, and a boiler that is always one skill away from too much.',
    primary: 'dex',
  },
});

/** "Warden", or "Classless" before initiation. */
export const className = (c: ClassId | null | undefined) => (c && CLASSES[c] ? CLASSES[c].name : __t('Classless'));

export const STAT_NAMES: Record<StatId, string> = trObj({
  str: 'Strength',
  agi: 'Agility',
  intellect: 'Intellect',
  vit: 'Vitality',
  dex: 'Dexterity',
  spirit: 'Spirit',
  resolve: 'Resolve',
});
/** v0.13.6: what each attribute does, for the hero sheet. */
export const STAT_BLURB: Record<StatId, string> = {
  // v0.22.20: what a point gives today, with its numbers (kept in step with char_stats_calc on the server).
  str: 'Each point: +1.5 attack with swords, axes, maces, hammers, polearms and banner spears (half of that with a vowblade), +0.1% armor penetration, and +0.1% block with a shield in hand. Every 4 points: +1 armor. Every 5 points: +1 bag slot.',
  dex: "Each point: +1.5 attack with bows, crossbows, guns, daggers, knuckles, lutes and quarterstaves (and a Monk's bare fists), +0.25% critical chance and +0.1% accuracy.",
  agi: 'Each point: +0.3% dodge, +0.6% attack speed and +0.25% chance to strike twice. With a chain blade or a trident in hand it is your attack too: +1.5 a point, with a twinblade half of that.',
  intellect: 'Each point: +1.5 spell attack. Magic skills strike with it, and so do staves, wands, grimoires, scythes, totems, clock hands and quills. An Hourkeeper also gets +0.3% attack speed for each point.',
  spirit: 'Each point: +4 mana, +0.05% of your mana back each turn of a fight, and healing and shields of your own that are 0.4% stronger. With a twinblade or a deck of cards in hand it is your attack too: +1.5 a point, with a quill half of that.',
  vit: 'Each point: +10 health and a little more health back each turn of a fight. Every 2 points: +1 armor. It also raises poison resistance. With a grave spade in hand it is your attack too: +1.5 a point.',
  resolve: 'Raises your resistance to fire, frost, lightning, shadow and arcane damage, and your tenacity: bleeding, burning, poison and roars on you are weaker, and you shake off seals and dazes more often. With a vowblade in hand it is your attack too: +1.5 a point.',
};

export interface Subclass {
  id: string;
  class: ClassId;
  name: string;
  description: string;
  sort: number;
  /** v0.13.8: the subclass this specialization sits under. */
  role?: string | null;
}

/** v0.13.8: a subclass (two per class), chosen at level 10. Its effects are written onto the stat sheet. */
export interface ClassRole {
  id: string;
  class: ClassId;
  name: string;
  /** Tank, Healer, Melee damage... */
  role: string;
  blurb: string;
  effects: Record<string, number>;
  sort: number;
}
const ROLE_FX_LABEL: Record<string, string> = trObj({
  dmg_pct: 'damage', shield_dmg: 'damage with a shield', def_pct: 'armor', hp_pct: 'max HP', crit: 'critical chance', dodge: 'dodge', block: 'block', acc: 'accuracy', spen: 'spell penetration', tenacity: 'tenacity', mregen: 'mana recovery a turn', heal_pow: 'healing power', double: 'double strike', speed: 'attack speed', pet: 'summon damage',
});
const ROLE_FX_FLAT = new Set(['speed']);
/** '+18% damage', '−10% armor'... in the order the server lists them. */
export function roleEffects(r: ClassRole): { text: string; good: boolean }[] {
  return Object.entries(r.effects ?? {}).filter(([, v]) => v !== 0).map(([k, v]) => {
    const label = ROLE_FX_LABEL[k] ?? k;
    const kind = ROLE_FX_FLAT.has(k) ? 'flat' : 'pct';
    const n = kind === 'pct' ? `${Math.round(Math.abs(v) * 100)}%` : `${Math.abs(v)}`;
    return { text: `${v >= 0 ? '+' : '−'}${n} ${label}`, good: v >= 0 };
  });
}

export type PerkEffect =
  | 'atk_pct' | 'def_pct' | 'hp_pct' | 'crit' | 'dodge' | 'crit_dmg' | 'lifesteal' | 'first_strike'
  | 'double_strike' | 'thorns' | 'weaken' | 'pet' | 'xp_pct' | 'gold_pct' | 'loot_pct' | 'boss_pct'
  | 'hunt_speed' | 'skill_pct' | 'spell_pct' | 'res_all'
  // v0.9.4 (Priest and Monk)
  | 'heal_power' | 'unarmed' | 'staff'
  // v0.14.2: the v0.13.6 stats can come from the tree and masteries too
  | 'block' | 'tenacity' | 'acc' | 'pen' | 'spen' | 'regen' | 'mregen'
  // v0.17.6
  | 'summon_scale' | 'summon_dmg' | 'summon_hp' | 'summon_def' | 'summon_leech' | 'summon_taunt' | 'ally_dmg' | 'ally_hp'
  // v0.18.6 (the Thornweb): attributes, damage by type, melee or ranged, max mana
  | 'a_str' | 'a_agi' | 'a_int' | 'a_vit' | 'a_dex' | 'a_spi' | 'a_res'
  | 'dmg_physical' | 'dmg_fire' | 'dmg_frost' | 'dmg_lightning' | 'dmg_poison' | 'dmg_shadow' | 'dmg_arcane'
  | 'melee_pct' | 'ranged_pct' | 'mana_pct'
  // v0.34.7: effects that need a moment, "condition:effect" (whenfx.ts)
  | WhenEffect;

/** v0.8.8: one colour per specialization, in the class's order (tree branches, choosers, masteries). */
/** Glyphs for perk effects (tree nodes, totals, masteries). */
export const EFFECT_GLYPH: Record<PerkEffect, string> = {
  atk_pct: '⚔', def_pct: '⛨', hp_pct: '♥', crit: '✦', dodge: '≈', crit_dmg: '✸', lifesteal: '❦',
  first_strike: '➶', double_strike: '»', thorns: '✶', weaken: '↓', pet: '✿', xp_pct: '★', gold_pct: '◎',
  loot_pct: '◆', boss_pct: '♛', hunt_speed: '➤', skill_pct: '✧', spell_pct: '✺', res_all: '◈',
  heal_power: '✚', unarmed: '✊', staff: '⚚',
  block: '▣', tenacity: '⚓', acc: '◉', pen: '➹', spen: '✴', regen: '✙', mregen: '☄',
  summon_scale: '☠', summon_dmg: '☠', summon_hp: '☠', summon_def: '☠', summon_leech: '☠', summon_taunt: '☠', ally_dmg: '✿', ally_hp: '✿',
  a_str: 'S', a_agi: 'A', a_int: 'I', a_vit: 'V', a_dex: 'D', a_spi: 'Sp', a_res: 'R',
  dmg_physical: '⚔', dmg_fire: '🔥', dmg_frost: '❄', dmg_lightning: '⚡', dmg_poison: '☣', dmg_shadow: '☾', dmg_arcane: '✦',
  melee_pct: '⚔', ranged_pct: '➶', mana_pct: '☄',
};
export const effectGlyph = (k: PerkEffect): string => (isWhen(k) ? whenGlyph(k) : EFFECT_GLYPH[k] ?? '•');
/** v0.34.7: is this effect a drawback? */
export const effectBad = (k: PerkEffect, v: number): boolean => (isWhen(k) ? whenBad(k, v) : v < 0);
/** v0.14.3: how the Skill tree's effects panel groups what you have. */
export const EFFECT_GROUPS: { title: string; keys: PerkEffect[] }[] = [
  { title: 'Attributes', keys: ['a_str', 'a_dex', 'a_agi', 'a_int', 'a_spi', 'a_vit', 'a_res'] },
  { title: 'Offense', keys: ['atk_pct', 'melee_pct', 'ranged_pct', 'dmg_physical', 'dmg_fire', 'dmg_frost', 'dmg_lightning', 'dmg_poison', 'dmg_shadow', 'dmg_arcane', 'skill_pct', 'spell_pct', 'unarmed', 'staff', 'crit', 'crit_dmg', 'first_strike', 'double_strike', 'acc', 'pen', 'spen', 'boss_pct', 'pet'] },
  { title: 'Defense and sustain', keys: ['hp_pct', 'def_pct', 'res_all', 'dodge', 'block', 'tenacity', 'weaken', 'thorns', 'lifesteal', 'regen', 'heal_power', 'mregen', 'mana_pct'] },
  { title: 'Summons and companions', keys: ['summon_scale', 'summon_dmg', 'summon_hp', 'summon_def', 'summon_leech', 'summon_taunt', 'ally_dmg', 'ally_hp'] },
  { title: 'Rewards and travel', keys: ['xp_pct', 'gold_pct', 'loot_pct', 'hunt_speed'] },
];

/** v0.8.8: a Mastery, a very strong perk. A hero wears up to 3 (slots at levels 10, 25 and 40). */
export interface Mastery {
  id: string;
  class: ClassId | 'wanderer';
  /** Needs this specialization (first or second); null = any hero of the class. */
  subclass: string | null;
  name: string;
  flavor: string | null;
  effects: Partial<Record<PerkEffect, number>>;
  sort: number;
}

export interface Perk {
  id: string;
  /** v0.18.6: 'web' = the shared tree, 'branch' = a subclass branch (older trees were per class). */
  class: ClassId | 'wanderer' | 'web' | 'branch';
  /** Path branch this node belongs to (null for the root and general branches). */
  subclass_id: string | null;
  /** General branch name (null on path branches). */
  branch: string | null;
  tier: number;
  sort: number;
  /** v0.18.6: start (a class crest in the web, a subclass root in a branch), travel (+attribute), sigil. */
  /** v0.34.7: gate (a pair on opposite sides), fork (one of two), grow (stronger with deeds), curse, combo. */
  /** v0.34.9: graft (holds one named node of another crown). */
  kind: 'root' | 'minor' | 'notable' | 'keystone' | 'start' | 'travel' | 'sigil' | 'gate' | 'fork' | 'grow' | 'curse' | 'combo' | 'graft';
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
  /** v0.17.6: needs this path (class role), e.g. Dread Command needs the Bonelord path. */
  req_role?: string | null;
  req_level: number;
  /** Plain rule text shown under the bonus (v0.3.7+, e.g. Crown of Thorns). */
  rule?: string | null;
  /** v0.18.6 (Thornweb): every effect of the node (effect is then 'multi'). */
  fx?: Partial<Record<PerkEffect, number>> | null;
  tags?: string[];
  /** A web start: whose crest it is ('wanderer' = the Crossroads). */
  start_class?: string | null;
  /** A Sigil node: the Sigil it unlocks for skill sockets. */
  sigil?: string | null;
  /** Only heroes who start here may take it. */
  req_start?: string | null;
  /** A branch node made from this mastery. */
  mastery?: string | null;
  /** v0.34.7: the circle this node belongs to (id of the node in its middle). */
  ring?: string | null;
  /** On the node in the middle: what the full circle gives, and how many nodes the circle has. */
  ring_fx?: Partial<Record<PerkEffect, number>> | null;
  ring_n?: number | null;
  /** The two halves of a fork share this; a hero owns one of them. */
  fork?: string | null;
  /** The gate on the other side of the tree. */
  gate?: string | null;
  /** A growing node: fx is what it gives when full grown. */
  grow?: { deed: string; goal: number; steps: number } | null;
}
/** v0.34.7: what it costs to open a pair of gates, in passive points. */
export const GATE_COST = 3;

/** v0.18.6: a node's effects as a list (old nodes have one effect, web nodes a few). */
export function perkFx(p: Perk): [PerkEffect, number][] {
  if (p.fx) return Object.entries(p.fx).filter(([, v]) => v) as [PerkEffect, number][];
  return (p.effect as string) === 'multi' ? [] : [[p.effect, p.per_rank]];
}

/** v0.18.6: the web's tags and their colours (same families as the skill tags). */
/** v0.19.3: a tag's name in the player's language (tags themselves stay English ids). */
export const TAG_NAME: Record<string, string> = trObj({ Melee: 'Melee', Ranged: 'Ranged', Spell: 'Spell', Summon: 'Summon', Song: 'Song', Physical: 'Physical', Fire: 'Fire', Frost: 'Frost', Lightning: 'Lightning', Poison: 'Poison', Shadow: 'Shadow', Arcane: 'Arcane', Life: 'Life', Armor: 'Armor', Dodge: 'Dodge', Block: 'Block', Resist: 'Resist', Recovery: 'Recovery', Mana: 'Mana', Crit: 'Crit', Party: 'Party', Wealth: 'Wealth' });
export const tagName = (t: string) => TAG_NAME[t] ?? t;
export const WEB_TAGS: Record<string, { color: string; family: 'Style' | 'Element' | 'Defence' | 'Utility' }> = {
  Melee: { color: '#d0644f', family: 'Style' }, Ranged: { color: '#7fb069', family: 'Style' }, Spell: { color: '#5b9bd5', family: 'Style' },
  Summon: { color: '#cfc6ad', family: 'Style' }, Song: { color: '#e0c25a', family: 'Style' },
  Physical: { color: '#d8d2c4', family: 'Element' }, Fire: { color: '#e8814a', family: 'Element' }, Frost: { color: '#8fd0ef', family: 'Element' },
  Lightning: { color: '#f0d461', family: 'Element' }, Poison: { color: '#8cc06a', family: 'Element' }, Shadow: { color: '#a88bd6', family: 'Element' },
  Arcane: { color: '#d98ad8', family: 'Element' },
  Life: { color: '#e06b7a', family: 'Defence' }, Armor: { color: '#b0a28a', family: 'Defence' }, Dodge: { color: '#6fc1b5', family: 'Defence' },
  Block: { color: '#8a9bb0', family: 'Defence' }, Resist: { color: '#9b8bd0', family: 'Defence' }, Recovery: { color: '#7fc98f', family: 'Defence' },
  Mana: { color: '#6f9be8', family: 'Utility' }, Crit: { color: '#f2a65a', family: 'Utility' }, Party: { color: '#f0b4d0', family: 'Utility' },
  Wealth: { color: '#e8c66a', family: 'Utility' },
};
/** v0.18.6: each class's colour on the web (crest ring, start label). */
export const CLASS_COLORS: Record<string, string> = {
  warden: '#d0644f', druid: '#4fa08a', necromancer: '#a88bd6', arcanist: '#5b9bd5', priest: '#efdc9a', bard: '#e0c25a',
  ranger: '#7fb069', monk: '#e8973a', mimic: '#d66aa8', artificer: '#d1935c', oathsworn: '#d5dbe6', twinsoul: '#93a4f5', marshal: '#d24a56', hourkeeper: '#dcb77f', augur: '#4fc3c9', deathless: '#b7c9a2', tidecaller: '#9be3dc', unwritten: '#e9dfc6', wanderer: '#cfc6ad',
};
/** v0.34.7: the names of the classes that are still to come (none at the moment). Their crests on the tree are closed. */
export const COMING_CLASSES: Record<string, string> = trObj({});

export interface SkillPoints {
  total: number;
  left: number;
}

/** Wins against a monster needed to unlock auto-combat for it. Mirrors auto_unlock_kills(). */
export const AUTO_COMBAT_KILLS = 20;
/** v0.22.15: on Hearthmoor Isle (dungeons excepted) Auto-Battle unlocks after 5 wins. Mirrors auto_unlock_kills(text). */
export const ISLE_AUTO_KILLS = 5;
export { ISLE_REGIONS };
/** v0.40.9: a hero without a side walks the isle's roads and paths in half the time. Mirrors isle_pace(). */
export const isleMul = (side: string | null | undefined, land: string | null | undefined) => (!side && ISLE_REGIONS.has(land ?? '') ? 0.5 : 1);
export function autoKills(m: { zone_id: string }, zones: { id: string; region?: string | null; dungeon?: string | null }[]): number {
  const z = zones.find((x) => x.id === m.zone_id);
  return z && !z.dungeon && ISLE_REGIONS.has(z.region ?? '') ? ISLE_AUTO_KILLS : AUTO_COMBAT_KILLS;
}
export const DEFAULT_AUTO_STYLE: AutoStyle = { skill: true, heal_below: 40, flee_below: 0, rest_at: 50, keep_going: false };
/** Mirrors boss_cooldown() and offline_cap() on the server. */
export const BOSS_COOLDOWN_MIN = 30;
export const OFFLINE_HOURS = 12;
const pct = (v: number) => `${Math.round(v * 1000) / 10}%`;
export function describeEffect(effect: PerkEffect, v: number, cls?: string | null): string {
  if (isWhen(effect)) return describeWhen(effect, v);
  // A drawback (some masteries have one): the same words with a minus.
  if (v < 0) return describeEffect(effect, -v, cls).replace(/^\+/, '−').replace(/^(?=[^−])/, '−');
  switch (effect) {
    case 'skill_pct': return __t('+{0} damage with all skills', [pct(v)]);
    case 'spell_pct': return __t('+{0} damage with magic skills', [pct(v)]);
    case 'res_all': return __t('+{0} to every resistance', [pct(v)]);
    case 'atk_pct': return __t('+{0} attack', [pct(v)]);
    case 'def_pct': return __t('+{0} armor', [pct(v)]);
    case 'hp_pct': return __t('+{0} max HP', [pct(v)]);
    case 'crit': return __t('+{0} critical hit chance', [pct(v)]);
    case 'dodge': return __t('+{0} dodge chance', [pct(v)]);
    case 'crit_dmg': return __t('critical hits deal +{0} more damage', [pct(v)]);
    case 'lifesteal': return __t('heal {0} of the damage you deal', [pct(v)]);
    case 'first_strike': return __t('your first hit in each fight deals +{0} damage', [pct(v)]);
    case 'double_strike': return __t('+{0} attack speed', [Math.round(v * 100) / 100]);
    case 'thorns': return __t('reflect {0} of the damage you take', [pct(v)]);
    case 'weaken': return __t('enemies deal {0} less damage', [pct(v)]);
    // v0.18.0: a Necromancer has no companion, so their pet bonus only speaks of summons.
    case 'pet': return cls === 'necromancer'
      ? __t('+{0} damage dealt by your summons', [pct(v * 0.2)])
      : __t('your companion hits for +{0} of your attack every turn (summons: +{1} damage)', [pct(v), pct(v * 0.2)]);
    case 'summon_scale': return __t('your summons gain {0} of your spell damage bonus as damage, health and armor', [pct(v)]);
    case 'summon_dmg': return __t('+{0} damage dealt by your summons', [pct(v)]);
    case 'summon_hp': return __t('+{0} health for your summons', [pct(v)]);
    case 'summon_def': return __t('+{0} armor for your summons', [pct(v)]);
    case 'summon_leech': return __t('you heal {0} of the damage your summons deal', [pct(v)]);
    case 'summon_taunt': return __t('+{0} chance foes strike your summons instead of you', [pct(v)]);
    case 'ally_dmg': return __t('+{0} damage dealt by all your companions and summons', [pct(v)]);
    case 'ally_hp': return __t('+{0} health for all your companions and summons', [pct(v)]);
    case 'xp_pct': return __t('+{0} XP from fights', [pct(v)]);
    case 'gold_pct': return __t('+{0} gold from fights', [pct(v)]);
    case 'loot_pct': return __t('+{0} chance to find gear', [pct(v)]);
    case 'boss_pct': return __t('+{0} damage to bosses and the world boss', [pct(v)]);
    case 'hunt_speed': return __t('auto-combat searches and travel are {0} faster', [pct(v)]);
    case 'heal_power': return __t('+{0} healing and shields from your skills', [pct(v)]);
    case 'unarmed': return __t('+{0} attack while you fight with no weapon', [pct(v)]);
    case 'staff': return __t('+{0} attack while you wield a quarterstaff', [pct(v)]);
    case 'block': return __t('+{0} chance to block with a shield', [pct(v)]);
    case 'tenacity': return __t('+{0} tenacity (afflictions end sooner)', [pct(v)]);
    case 'acc': return __t('+{0} accuracy', [pct(v)]);
    case 'pen': return __t('ignore {0} of physical resistance', [pct(v)]);
    case 'spen': return __t('ignore {0} of magic resistance', [pct(v)]);
    case 'regen': return __t('recover {0} of max HP every turn', [pct(v)]);
    case 'mregen': return __t('recover +{0} of max mana every turn', [pct(v)]);
    case 'a_str': return `+${Math.round(v)} Strength`;
    case 'a_agi': return `+${Math.round(v)} Agility`;
    case 'a_int': return `+${Math.round(v)} Intellect`;
    case 'a_vit': return `+${Math.round(v)} Vitality`;
    case 'a_dex': return `+${Math.round(v)} Dexterity`;
    case 'a_spi': return `+${Math.round(v)} Spirit`;
    case 'a_res': return `+${Math.round(v)} Resolve`;
    case 'dmg_physical': case 'dmg_fire': case 'dmg_frost': case 'dmg_lightning': case 'dmg_poison': case 'dmg_shadow': case 'dmg_arcane':
      return `+${pct(v)} ${elWord(effect.slice(4))} damage`;
    case 'melee_pct': return `+${pct(v)} damage with melee weapons`;
    case 'ranged_pct': return `+${pct(v)} damage with ranged weapons (reach 3+)`;
    case 'mana_pct': return `+${pct(v)} max mana`;
  }
}

/** XP and gold multiplier from the level gap, same as the server's xp_gap() (v0.27.0: x0.75 a level past 2 below, gold too). */
export function xpGap(heroLevel: number, monsterLevel: number): number {
  const d = heroLevel - monsterLevel;
  if (d > 2) return Math.pow(0.75, d - 2);
  if (monsterLevel > heroLevel) return Math.min(1.4, 1 + 0.08 * (monsterLevel - heroLevel));
  return 1;
}

/** Gear drop chance multiplier from monsters below you, same as the server's drop_gap(). */
export function dropGap(heroLevel: number, monsterLevel: number): number {
  return Math.min(1, Math.sqrt(xpGap(heroLevel, monsterLevel)));
}

// ---------------------------------------------------------------------------
// Damage types and resistances (v0.2.5)
// ---------------------------------------------------------------------------

export type DmgType = 'physical' | 'fire' | 'frost' | 'lightning' | 'poison' | 'shadow' | 'arcane';
export type Resists = Partial<Record<DmgType, number>>;
export const DMG_TYPES: DmgType[] = ['physical', 'fire', 'frost', 'lightning', 'poison', 'shadow', 'arcane'];
export const DMG_INFO: Record<DmgType, { name: string; icon: string; color: string }> = trObj({
  physical: { name: 'Physical', icon: '⚔', color: '#d8d2c4' },
  fire: { name: 'Fire', icon: '🔥', color: '#e8814a' },
  frost: { name: 'Frost', icon: '❄', color: '#8fd0ef' },
  lightning: { name: 'Lightning', icon: '⚡', color: '#f0d461' },
  poison: { name: 'Poison', icon: '☣', color: '#8cc06a' },
  shadow: { name: 'Shadow', icon: '☾', color: '#a88bd6' },
  arcane: { name: 'Arcane', icon: '✦', color: '#d98ad8' },
});
/** The word for a damage type inside a sentence, in the player's language ("fire"). */
export const elWord = (t?: string | null): string => (DMG_INFO[(t ?? 'physical') as DmgType]?.name ?? String(t)).toLowerCase();

/** "+25% fire, -30% frost" style list of a monster's notable resistances. */
export function resistList(r: Resists | undefined): { type: DmgType; v: number }[] {
  if (!r) return [];
  return DMG_TYPES.filter((t) => (r[t] ?? 0) !== 0)
    .map((t) => ({ type: t, v: r[t] ?? 0 }))
    .sort((a, b) => a.v - b.v);
}

// ---------------------------------------------------------------------------
// Parties (v0.2.5)
// ---------------------------------------------------------------------------

/** Mirrors party_max() and help_max(): heroes in a party, and in a fight somebody called for help in. */
export const PARTY_MAX = 20;

export interface PartyMember {
  id: string;
  name: string;
  /** v0342: the title they wear. */
  title?: string | null;
  class: ClassId | null;
  subclass: string | null;
  level: number;
  hp: number;
  max_hp: number;
  location: string;
  action: Character['action'];
  auto: boolean;
}

/** A companion (own HP, back every fight) or a summon (no HP, lasts a few turns). Mirrors hero_pets() / battle_pets_act(). */
export interface Pet {
  id: string;
  name: string;
  icon: string;
  kind: 'companion' | 'summon';
  /** Share of the hero's attack it hits for each turn. */
  power: number;
  dtype?: DmgType;
  hp?: number;
  max_hp?: number;
  turns?: number;
  max_turns?: number;
  /** v0.17.6 summons: armor, attack range in steps, draws the foe's blows, already at the foe's side. */
  def?: number;
  reach?: number;
  taunt?: boolean;
  eng?: boolean;
  /** v0.42.4: which companion of the taverns it is (mercenaries.id); a fight begun before 0344 does not say it. */
  merc?: string;
  /** v0.35.1 machines: how many parts it has; a keg counts for more when it goes up. */
  part?: number;
  fuse?: number;
}

export interface PartyHero {
  character_id: string;
  name: string;
  class: ClassId | null;
  subclass: string | null;
  level: number;
  hp: number;
  max_hp: number;
  mana: number;
  max_mana: number;
  shield: number;
  status: Battle['status'];
  guarding: boolean;
  /** v0.35.7: a Deathless out of the body; hp is the health of the body. */
  gh?: boolean;
  swings_left: number;
  swings_total: number;
  done: boolean;
  /** v0.40.8: two turns ran out on them: nobody waits any more, instinct plays */
  away?: boolean;
  pets?: Pet[];
}

export interface PartyFight {
  id: number;
  monster_id: string;
  monster_name: string;
  monster_level: number;
  kind: Monster['kind'];
  monster_hp: number;
  monster_max_hp: number;
  monster_heavy: number | null;
  m_state?: MState | null;
  m_dmg_type: DmgType;
  m_res: Resists;
  strikes: number;
  stunned: boolean;
  m_weak_turns: number;
  dot_dmg: number;
  dot_turns: number;
  dot_type: DmgType;
  turn: number;
  status: Battle['status'];
  turn_ends_at: string;
  ended_at: string | null;
  log: BattleLine[];
  /** v0.17.7: `log` holds only the lines from this index on (see logjoin.ts). */
  log_from?: number;
  heroes: PartyHero[];
  mine: Battle | null;
}

export interface PartyState {
  /** `keep` (v0.38.4): a fight is on and the members are the ones we have (see joinParty in logjoin.ts). */
  party: { id: number; leader_id: string; members: PartyMember[]; invited: string[]; keep?: boolean } | null;
  invites: { party_id: number; from: string; size: number; created_at: string }[];
  fight: PartyFight | null;
  /** v0.16.7 Group Auto-Battle: my strategy and my party's run (running, or ended in the last 15 minutes). */
  auto?: { style: GroupStyle; run: GroupRun | null } | null;
  /** v0.38.4: names what this answer showed. Sent back with the next question; `same`: nothing happened since, and nothing else is in the answer. */
  stamp?: string;
  same?: boolean;
  server_time: string;
}

/** Mirrors default_group_style() / set_group_style() on the server (migration 0114). */
export type GroupRole = 'damage' | 'support' | 'tank';
export interface GroupStyle {
  role: GroupRole;
  heal_ally_below: number;
  guard_ally_below: number;
  bandage_below: number;
  potions: boolean;
  join: boolean;
}
export const DEFAULT_GROUP_STYLE: GroupStyle = { role: 'damage', heal_ally_below: 60, guard_ally_below: 40, bandage_below: 40, potions: true, join: true };
export const GROUP_ROLES: { id: GroupRole; icon: string; name: string; text: string }[] = [
  { id: 'damage', icon: '⚔', name: 'Damage', text: 'Hits as hard as possible with the best skill that is ready.' },
  { id: 'support', icon: '✚', name: 'Support', text: 'Heals and shields the party when someone is hurt, keeps blessings up, fights the rest of the time. Needs skills that reach the party.' },
  { id: 'tank', icon: '🛡', name: 'Defender', text: 'Defends on heavy strikes and when an ally is hurt, which draws the monster onto this hero. Fights the rest of the time.' },
];
export interface GroupRunMember {
  id: string; name: string; class: ClassId | null; level: number; role: GroupRole; active: boolean;
  hp: number; max_hp: number; fights: number; won: number; xp: number; gold: number; items: number; end_reason: string | null;
}
export interface GroupRun {
  id: number; leader_id: string; monster_id: string; monster_name: string; zone_id: string;
  status: 'active' | 'ended'; end_reason: string | null; keep_going: boolean; rest_at: number;
  next_at: string; started_at: string; ended_at: string | null; fights: number; won: number; lost: number;
  members: GroupRunMember[]; last_log: BattleLine[] | null; last_status: string | null;
}
export const GROUP_END: Record<string, string> = {
  defeat: 'the group was beaten', stopped: 'stopped by the leader', left: 'left the group', alone: 'too few members left', offline: 'nobody came back for 12 hours',
  dark: 'the dark was faster than the camp fires',
};

/** A horse from the Hearthmoor stables (v0.5.3). */
export interface Mount {
  id: string;
  name: string;
  tier: number;
  price: number;
  min_level: number;
  /** Share of travel time saved (0.2 = 20% faster). */
  speed: number;
  /** Extra bag slots. */
  bag: number;
  flavor: string | null;
  sort: number;
}

/** Multiplier on travel times from the hero's horse (1 on foot). */
/** Travel time multiplier from a horse. Since v0.6.7 speed is a speed bonus: +4 (400%) = 1/5 of the time. */
export const mountMul = (m: { id?: string; speed: number } | null | undefined) => PACK_DRAG[m?.id ?? ''] ?? 1 / (1 + Math.max(0, Number(m?.speed ?? 0)));
/** A pack animal goes at the pace of its load, on paths and on roads (server: pack_mounts). */
export const PACK_DRAG: Record<string, number> = { pack_mule: 1.15, ox_cart: 1.25, cov_wagon: 1.4, caravan: 1.6 };
/** v0.8.0: on long roads between lands a horse counts 5x its speed bonus (server: mount_road_mult). */
export const MOUNT_ROAD_MULT = 5;
export const mountRoadMul = (m: { id?: string; speed: number } | null | undefined) =>
  PACK_DRAG[m?.id ?? ''] ?? 1 / (1 + MOUNT_ROAD_MULT * Math.max(0, Number(m?.speed ?? 0)));
/** The crown's post: up to this level a sworn hero without an animal of their own rides the long roads as on a Hill Pony, unless they haul trade goods. Mirrors post_ride(). */
export const POST_LEVEL = 15;
export const POST_SPEED = 0.75;
/** More trade goods than this and you are a caravan (server: trade_load_limit). */
export const TRADE_LOAD = 200;
export interface Rider { character: { side?: string | null; level: number }; mount?: { id?: string; speed: number } | null; resources?: Record<string, number> }
export const tradeGoods = (res: Record<string, number> | undefined) => Object.entries(res ?? {}).reduce((n, [id, q]) => n + (id.startsWith('cargo_') ? q : 0), 0);
export const postRide = (me: Rider) => !!me.character.side && me.character.level <= POST_LEVEL && !me.mount && tradeGoods(me.resources) <= TRADE_LOAD;
/** Multiplier on the times of long roads: your horse, else the post, else on foot (server: mount_road_speed). */
export const roadMul = (me: Rider) => mountRoadMul(postRide(me) ? { speed: POST_SPEED } : me.mount);

// ---------------------------------------------------------------------------
// v0.5.7: weapon and armor categories
// ---------------------------------------------------------------------------
export type ArmorType = 'robe' | 'light' | 'medium' | 'heavy';
export const ARMOR_INFO: Record<ArmorType, { name: string; perk: string }> = trObj({
  robe: { name: 'Robe', perk: '+2% spell damage per piece, 50% armor' },
  light: { name: 'Light armor', perk: '+0.6% dodge per piece, 75% armor' },
  medium: { name: 'Medium armor', perk: '+1% max HP per piece, full armor' },
  heavy: { name: 'Heavy armor', perk: '135% armor, but -0.02 attack speed and -0.5% dodge per piece' },
});
export interface WeaponType {
  id: string;
  name: string;
  family: string;
  hands: 1 | 2;
  offensive: boolean;
  magic: boolean;
  crit: number;
  dbl: number;
  dodge: number;
  pierce: number;
  stun: number;
  speed_mult: number;
  reach: number;
  /** v0.13.9 range: long shot bonus, point blank penalty, brace strike, extra opening steps, parting shot. */
  far?: number;
  near?: number;
  brace?: number;
  opening?: number;
  parting?: number;
  /** v0.43.6: what it shoots from the ammunition slot. */
  ammo_kind?: AmmoKind | null;
  blurb: string | null;
  sort: number;
}
export type Grip = 'shields' | 'tome_shield' | 'fists' | 'none' | 'one' | 'two' | 'dual' | 'titan' | 'bow' | 'bow_empty' | 'grimoires' | 'one_grimoire' | 'none_grimoire';
export interface GearInfo {
  grip: Grip;
  titan: boolean;
  no_attack: boolean;
  /** v0.11.8: only brass knuckles / spiked gauntlets (or nothing) in the hands. */
  unarmed?: boolean;
  fist_weapons?: number;
  atk: number;
  atk_type: string;
  spell_bonus: number;
  crit: number;
  double: number;
  dodge: number;
  pierce: number;
  stun: number;
  reach: number;
  speed_mult: number;
  speed_add: number;
  hp_pct: number;
  arrows: number | null;
  /** v0.9.8: the arrow kind nocked from the quiver. */
  arrow_id?: string | null;
  /** v0.43.6: what the weapon in hand shoots (the grips 'bow' and 'bow_empty' stand for all three). */
  ammo_kind?: AmmoKind | null;
  armor: Record<ArmorType, number>;
}
export const GRIP_TEXT: Record<Grip, string> = trObj({
  none: 'Bare hands',
  fists: 'Fist weapons (brass knuckles, spiked gauntlets): you still fight bare-handed',
  shields: 'Two shields: no basic attack (Channel instead), skills only; both shields guard you and their spikes add up',
  tome_shield: 'Grimoire and shield: no basic attack (Channel instead), skills only; the shield guards you, the grimoire adds spell damage',
  one: 'One weapon',
  two: 'Two-handed weapon',
  dual: 'Dual wield: one attack with both, (first + second) / 2 x 1.05',
  titan: "Titan's Grip: two two-handers, (first + second) / 2 x 1.35, 10% slower",
  bow: 'Bow and arrows',
  bow_empty: 'Bow without arrows: 60% damage',
  grimoires: 'Two grimoires: no basic attack (Channel instead), spell bonuses combined x1.3',
  one_grimoire: 'Weapon and grimoire',
  none_grimoire: 'Grimoire: no weapon',
});
/** v0.43.6: the words for what a weapon shoots. */
export const AMMO_TEXT: Record<AmmoKind, { name: string; grip: string; empty: string; where: string }> = trObj({
  arrow: { name: 'Arrows', grip: 'Bow and arrows', empty: 'Bow without arrows: 60% damage', where: 'The Fletcher of any city sells arrows by the bundle, and the Ranged Workshop makes them.' },
  bolt: { name: 'Bolts', grip: 'Crossbow and bolts', empty: 'Crossbow without bolts: 60% damage', where: 'The Fletcher of any city sells bolts by the bundle, and the Ranged Workshop makes them (Woodworking).' },
  shot: { name: 'Shot', grip: 'Gun and shot', empty: 'Gun without shot: 60% damage', where: 'The Fletcher of any city sells shot by the bundle, and the Ranged Workshop makes it (Smithing).' },
});
export interface ShopItem {
  npc: string;
  item_id: string;
  price: number;
  sort: number;
  item: ItemTemplate;
}

/** How an item sits in the hands. Mirrors grip_of() in 0039. */
/** v0.9.7: the grip to describe; two shields have their own line. */
export function gripKey(me: MyState): Grip {
  const shields = me.inventory.filter((e) => e.item.slot === 'shield' && (e.equip_slot === 'hand1' || e.equip_slot === 'hand2')).length;
  if (shields === 2) return 'shields';
  if (me.gear?.unarmed && (me.gear.fist_weapons ?? 0) > 0) return 'fists';
  return (me.gear?.grip ?? 'none') as Grip;
}
/** "400 bolts": a number of one kind of ammunition. */
export const ammoCount = (kind: AmmoKind, n: number): string => (kind === 'bolt' ? __t('{0} bolts', [num(n)]) : kind === 'shot' ? __t('{0} shot', [num(n)]) : __t('{0} arrows', [num(n)]));
/** v0.43.6: the ammunition of a kind the hero has picked to shoot. */
export const pickOf = (me: MyState, kind: AmmoKind): string | null => (kind === 'bolt' ? me.character.bolt_pick : kind === 'shot' ? me.character.shot_pick : me.arrow_pick) ?? null;
/** v0.44.1: what a quiver, bolt pouch or shot bag is good for: how much of its kind it lets you carry, and its bonus while that kind is shot. */
export const holderHoldsText = (kind: AmmoKind, n: number): string => (kind === 'bolt' ? __t('Holds {0} bolts', [num(n)]) : kind === 'shot' ? __t('Holds {0} shot', [num(n)]) : __t('Holds {0} arrows', [num(n)]));
export const holderPerkText = (kind: AmmoKind, perk: number): string => {
  const n = Math.round(perk * 1000) / 10;
  return kind === 'bolt' ? __t('+{0}% armor ignored with bolts', [n]) : kind === 'shot' ? __t('+{0}% stun chance with shot', [n]) : __t('+{0}% critical chance with arrows', [n]);
};
/** How the hands strike, in words; a weapon that shoots is named by what it shoots. */
export function gripText(me: MyState): string {
  const key = gripKey(me), kind = me.gear?.ammo_kind ?? 'arrow';
  if (key === 'bow') return AMMO_TEXT[kind].grip;
  if (key === 'bow_empty') return AMMO_TEXT[kind].empty;
  return GRIP_TEXT[key] ?? '';
}
/** v0.9.7: Spikes of the shields in your hands (fraction), like gear_spikes() in 0064. */
export function gearSpikes(me: MyState): number {
  return me.inventory
    .filter((e) => e.item.slot === 'shield' && (e.equip_slot === 'hand1' || e.equip_slot === 'hand2') && (e.durability ?? 1) > 0)
    .reduce((a, e) => a + Number(e.item.spikes ?? 0) * (e.quality_mult ?? 1) + Number(e.bonus?.spikes ?? 0), 0);
}
export function handGrip(t: ItemTemplate, types: Record<string, WeaponType>, titan: boolean): 'two' | 'bow' | 'arrows' | 'one' {
  if (t.slot === 'arrows') return 'arrows';
  if (t.wtype === 'bow') return 'bow';
  if (t.wtype && types[t.wtype]?.hands === 2 && !titan) return 'two';
  return 'one';
}
/** Attribute requirements the hero does not meet, e.g. ['20 Strength']. */
/** v0.41.0: what is not asked for is not missing, also where an attribute stands below 0. */
export function missingReqs(t: ItemTemplate, s: { str: number; agi: number; intellect: number; dex?: number }, profs?: Record<string, number>): string[] {
  const out: string[] = [];
  if (t.prof && (t.prof_level ?? 0) > 0 && profLevel(profs?.[t.prof]) < (t.prof_level ?? 0)) out.push(`${PROF_LABEL[t.prof] ?? t.prof} ${t.prof_level}`);
  if (t.req_str && t.req_str > s.str) out.push(__t('{0} Strength', [t.req_str]));
  if (t.req_agi && t.req_agi > s.agi) out.push(__t('{0} Agility', [t.req_agi]));
  if (t.req_int && t.req_int > s.intellect) out.push(__t('{0} Intellect', [t.req_int]));
  if (t.req_dex && t.req_dex > (s.dex ?? 0)) out.push(`${t.req_dex} Dexterity`);
  return out;
}
/** Short category line, e.g. 'Two-handed slashing · Str 28' or 'Heavy armor · Str 20'. needs: also what it asks for; false where chips say that (ReqTag). */
export function categoryText(t: ItemTemplate, types: Record<string, WeaponType>, needs = true): string {
  const parts: string[] = [];
  if (t.wtype && types[t.wtype]) parts.push(types[t.wtype].name);
  else if (t.armor_type) parts.push(ARMOR_INFO[t.armor_type].name);
  else if (t.slot === 'shield') parts.push(__t('Shield'));
  else if (t.slot === 'arrows') parts.push(AMMO_TEXT[ammoKind(t.id)].name);
  const req = [t.req_str ? __t('Str {0}', [t.req_str]) : '', t.req_agi ? __t('Agi {0}', [t.req_agi]) : '', t.req_int ? __t('Int {0}', [t.req_int]) : ''].filter(Boolean);
  if (t.prof && t.prof_level) req.push(`${PROF_LABEL[t.prof] ?? t.prof} ${t.prof_level}`);
  if (needs && req.length) parts.push(__t('needs {0}', [req.join(', ')]));
  return parts.join(' · ');
}

/** v0.5.9 horse training tracks at the Stables. Mirrors mount_tracks() in 0046. */
export type MountTrack = 'gait' | 'bags' | 'barding';
export const MOUNT_TRACKS: Record<MountTrack, { name: string; max: number; per: string; blurb: string }> = trObj({
  gait: { name: 'Gait', max: 10, per: '+10% travel speed', blurb: 'Longer strides on every road.' },
  bags: { name: 'Saddlebags', max: 5, per: '+2 bag slots, +200 resource capacity', blurb: 'Bigger bags, better stitched.' },
  barding: { name: 'Barding', max: 5, per: '-10% road ambushes', blurb: 'Leather and steel on the horse, so beasts on the road think twice.' },
});

/** v0.11.3: one auto-dismantle rule (an empty or missing list means "any"). */
export interface SalvageRule {
  name?: string;
  on?: boolean;
  rarities?: string[];
  qualities?: string[];
  slots?: string[];
  armor?: string[];
  wtypes?: string[];
  lvl_min?: number | null;
  lvl_max?: number | null;
  below?: number | null;
  max_bonuses?: number | null;
  unusable?: boolean;
  name_has?: string;
  /** v0.43.8: tools of this tier or lower (tools have no item level). */
  tool_tier_max?: number | null;
}
export interface AutoSalvage {
  on: boolean;
  keep: { enchanted?: boolean; /* v0.43.8, the first two on unless false */ tempered?: boolean; hearted?: boolean; tools?: boolean; min_rarity?: string | null; better?: boolean; min_bonuses?: number | null; bonus_keys?: string[]; spikes?: boolean };
  rules: SalvageRule[];
}
