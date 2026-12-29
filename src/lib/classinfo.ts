// The classes in a few facts: what each wears, wields and starts with. The guide and the class chooser show it.
import type { ClassId } from './types';
import { trObj } from './i18n/index.svelte';

export const CLASS_ORDER: ClassId[] = ['warden', 'arcanist', 'ranger', 'priest', 'monk', 'necromancer', 'druid', 'bard', 'mimic', 'artificer', 'oathsworn', 'twinsoul', 'marshal', 'hourkeeper', 'augur'];
/** v0.40.9: the four without a rule of their own (no machines, no second bar, nothing to keep up): one for each way to fight. */
export const FIRST_CLASSES: ClassId[] = ['warden', 'ranger', 'arcanist', 'priest'];
export const FIRST_WAY: Partial<Record<ClassId, string>> = trObj({
  warden: 'Close up: takes the most blows and hits back.',
  ranger: 'From afar: shoots before the monster arrives. Needs arrows.',
  arcanist: 'With magic: strikes the hardest, but breaks easily.',
  priest: 'With light: fights and heals, alone or for a party.',
});
/** v0.35.7: the classes that are on no list. A hero has to find them (characters.secrets); until then the game does not say that they are there. Mirrors hidden_classes(). */
export const HIDDEN_CLASSES: ClassId[] = ['deathless', 'tidecaller', 'unwritten'];
/** Mirrors class_weapon(), the class HP bonus in char_stats_calc() and max_mana() (0118). */
export const CLASS_INFO: Record<ClassId, { icon: string; gear: string; hp: string; /** `hp` as numbers: at once, and for each level */ tough: [number, number]; mana: number }> = trObj({
  warden: { icon: '🛡', gear: 'Swords, axes, maces, hammers and shields; heavy armor', hp: '+20, +6 a level', tough: [20, 6], mana: 0 },
  arcanist: { icon: '🔥', gear: 'Wands, staves and grimoires; robes', hp: '-', tough: [0, 0], mana: 20 },
  ranger: { icon: '🏹', gear: 'Bows and arrows, daggers; light armor', hp: '-', tough: [0, 0], mana: 0 },
  priest: { icon: '✚', gear: 'Maces, wands and grimoires; robes', hp: '+10, +2 a level', tough: [10, 2], mana: 25 },
  monk: { icon: '👊', gear: 'Bare fists, knuckles and quarterstaves; light armor', hp: '+10, +3 a level', tough: [10, 3], mana: 10 },
  necromancer: { icon: '💀', gear: 'Scythes and bone grimoires; robes, the bone circlet', hp: '+5, +1 a level', tough: [5, 1], mana: 20 },
  druid: { icon: '🐾', gear: 'Totems; medium armor, the antler crown', hp: '+10, +3 a level', tough: [10, 3], mana: 15 },
  bard: { icon: '🎵', gear: 'Lutes; light armor, the feathered hat', hp: '+10, +3 a level', tough: [10, 3], mana: 15 },
  mimic: { icon: '👥', gear: 'Chain blades; light armor, the beast mask', hp: '+10, +3 a level', tough: [10, 3], mana: 15 },
  oathsworn: { icon: '📜', gear: 'Vowblades; heavy armor, the blindfold', hp: '+15, +4 a level', tough: [15, 4], mana: 10 },
  twinsoul: { icon: '🌗', gear: 'Twinblades; light armor, the two-sided hood', hp: '+10, +3 a level', tough: [10, 3], mana: 15 },
  hourkeeper: { icon: '⏳', gear: 'Clock hands; robes, the nightcap', hp: '+12, +4 a level', tough: [12, 4], mana: 13 },
  augur: { icon: '🃏', gear: 'Decks of cards; robes, the veil', hp: '+10, +3 a level', tough: [10, 3], mana: 16 },
  deathless: { icon: '🕯️', gear: 'Grave spades; medium armor, the shroud', hp: '+12, +4 a level', tough: [12, 4], mana: 12 },
  tidecaller: { icon: '🌊', gear: "Tridents; light armor, the sou'wester", hp: '+11, +4 a level', tough: [11, 4], mana: 15 },
  unwritten: { icon: '✒️', gear: 'Quills; robes, the paper hat', hp: '+10, +4 a level', tough: [10, 4], mana: 20 },
  marshal: { icon: '🚩', gear: 'Banner spears; heavy armor, the plumed helm', hp: '+14, +4 a level', tough: [14, 4], mana: 13 },
  artificer: { icon: '⚙', gear: 'Crossbows and guns; light armor, the goggles', hp: '+10, +3 a level', tough: [10, 3], mana: 15 },
});
/** The weapon a trainer hands over (class_weapon()). */
export const CLASS_START: Record<ClassId, string> = {
  warden: 'rusty_sword', arcanist: 'ash_wand', ranger: 'hunting_bow', priest: 'chapel_mace', monk: 'training_staff', necromancer: 'grave_sickle', druid: 'oak_totem', bard: 'travel_lute', mimic: 'dock_chain', artificer: 'cracked_crossbow', oathsworn: 'notched_vowblade', twinsoul: 'split_twinblade', marshal: 'broom_with_a_flag', hourkeeper: 'kitchen_clock_hand', augur: 'fifty_one_cards', deathless: 'borrowed_spade', tidecaller: 'pitchfork_of_the_sea', unwritten: 'quill_with_no_goose',
};
/** The attribute a class strikes with, in words. */
export const ATTR: Record<string, string> = trObj({ str: 'Strength', dex: 'Dexterity', intellect: 'Intellect', agi: 'Agility', resolve: 'Resolve', spirit: 'Spirit', vit: 'Vitality' });
