// v0.43.2: what one point of the attribute a class strikes with adds to a blow, for the places where a class is looked at
// before it is chosen. Numbers only, so that a database test can hold them against the server
// (tests/db/class_damage.test.mjs asks char_stats() itself).
import type { ClassId, StatId } from './types';

/** char_stats_calc(): attack = weapon + 1.5 × the weapon's attribute + level, and the whole is multiplied by the class's own factor. */
export const ATTACK_PER_POINT = 1.5;
/** That factor: class_balance.dmg. */
export const CLASS_DMG: Record<ClassId, number> = {
  warden: 1.95, arcanist: 0.8, ranger: 1.03, priest: 1.6, monk: 1.35, necromancer: 1.3, druid: 2.8, bard: 1.7, mimic: 1.2,
  artificer: 1, oathsworn: 2.6, twinsoul: 1.6, marshal: 1.45, hourkeeper: 1.7, augur: 1.25, deathless: 1.75, tidecaller: 1.4, unwritten: 1.4,
};
/** The second attribute that a class's own weapon counts at half beside its main one. */
export const CLASS_HALF: Partial<Record<ClassId, StatId>> = {
  oathsworn: 'str', twinsoul: 'agi', augur: 'intellect', deathless: 'str', tidecaller: 'intellect', unwritten: 'spirit',
};
export const pointDamage = (cls: ClassId): number => ATTACK_PER_POINT * CLASS_DMG[cls];
