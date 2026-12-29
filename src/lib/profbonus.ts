import { __t, trObj } from './i18n/index.svelte';
import { softUp } from './softcap';
import { TIER_LEVELS, tierName } from './types';
// v0.9.6: what each proficiency level gives, in numbers. Mirrors the server formulas:
// 0045 (gathering, skinning, tier needs), 0051 (enchanting), 0052 (alchemy), 0053 (runes).
// Keep in step with those functions when they change.

/** Proficiency each tier (1-18) of gear, tools and Workshop patterns needs (prof_need() in 0277). */
export const TIER_NEED = [0, 5, 10, 20, 30, 40, 50, 55, 60, 65, 70, 75, 80, 84, 88, 90, 95, 100];
/** Material patterns (ingots, planks, leather, cut gems) need less (0277). */
export const MATERIAL_NEED = [0, 3, 6, 12, 18, 24, 30, 33, 36, 39, 42, 45, 48, 50, 53, 75, 80, 85];

export interface ProfBonus {
  /** Every bonus at this level, worded. */
  now: string[];
  /** What the next level adds (empty at 100). */
  next: string[];
  /** Level milestones: something opens or changes at exactly this level. */
  milestones: { level: number; text: string }[];
}

const pct = (x: number) => `${Math.round(x * 1000) / 10}%`;

const GATHER: Record<string, { what: string; tool: string }> = trObj({
  mining: { what: 'mining ore and gems', tool: 'pickaxes' },
  woodcutting: { what: 'cutting logs', tool: 'woodaxes' },
  herbalism: { what: 'picking herbs', tool: 'sickles' },
  fishing: { what: 'fishing', tool: 'fishing rods' },
});
const CRAFT_MATERIAL: Record<string, string> = trObj({
  smithing: 'ingots', woodworking: 'planks', leatherworking: 'leather', tailoring: 'cloth', gemcutting: 'cut gems',
});
const WEAPON_WHAT: Record<string, string> = trObj({
  blades: 'swords, greatswords, daggers and warpicks', blunt: 'maces and mauls', polearms: 'spears and halberds',
  bows: 'bows', quarterstaves: 'quarterstaves', magic_staves: 'magic staves', wands: 'wands', grimoires: 'grimoires', unarmed: 'brass knuckles and spiked gauntlets',
  scythes: 'scythes', totems: 'totems', lutes: 'lutes', chains: 'chain blades', crossbows: 'crossbows', firearms: 'firearms', vowblades: 'vowblades', twinblades: 'twinblades', bannerspears: 'banner spears', clockhands: 'clock hands', decks: 'decks of cards', gravespades: 'grave spades', tridents: 'tridents', quills: 'quills',
});
const ARMOR_WHAT: Record<string, string> = trObj({
  robes: 'robes', light_armor: 'light armor', medium_armor: 'medium armor', heavy_armor: 'heavy armor',
});

/** Tiers 2-18 open at TIER_NEED levels: one milestone each. */
function tierMilestones(what: string, needs = TIER_NEED): { level: number; text: string }[] {
  return needs.slice(1).map((lv, i) => ({ level: lv, text: `${tierName(i + 2)}: ${what} (item level ${TIER_LEVELS[i + 1]})` }));
}
function tierNow(lv: number, needs = TIER_NEED) {
  let t = 1;
  for (let i = 0; i < needs.length; i++) if (lv >= needs[i]) t = i + 1;
  return t;
}

/** Bonuses one proficiency gives at `lv` (0-100). */
export function profBonus(id: string, kind: string, lv: number): ProfBonus {
  const now: string[] = [];
  const next: string[] = [];
  let milestones: { level: number; text: string }[] = [];
  const nl = Math.min(100, lv + 1);
  const atMax = lv >= 100;

  if (id in GATHER) {
    const g = GATHER[id];
    now.push(`+${pct(0.004 * lv)} chance of success when ${g.what}`);
    next.push('+0.4% gathering chance');
    now.push(`Usable up to the ${tierName(tierNow(lv))} tier: ${g.tool}`);
    const extra = TIER_NEED.filter((n) => lv >= n + 25).length;
    now.push(extra ? `+1 to every haul in places up to the ${tierName(extra)} tier (25 levels above their need)` : 'No extra haul yet (comes 25 levels above a tier\'s need)');
    if (id === 'herbalism') {
      now.push(`+${pct(0.005 * lv)} extra-brew chance at the Herb Garden (with Alchemy, up to 60%)`);
      next.push('+0.5% extra-brew chance');
    }
    milestones = [
      ...tierMilestones(g.tool),
      ...TIER_NEED.map((n, i) => ({ level: n + 25, text: `+1 haul in places of the ${tierName(i + 1)} tier` })).filter((m) => m.level <= 100),
    ];
  } else if (id === 'skinning') {
    now.push(`${pct(0.35 + 0.003 * lv)} chance to take a hide from a beast (35% base +0.3% a level)`);
    next.push('+0.3% hide chance');
  } else if (kind === 'crafting') {
    if (id in CRAFT_MATERIAL) {
      now.push(`Patterns up to the ${tierName(tierNow(lv, MATERIAL_NEED))} tier: ${CRAFT_MATERIAL[id]}`);
      milestones.push(...tierMilestones(`${CRAFT_MATERIAL[id]} patterns`, MATERIAL_NEED));
    }
    if (!['enchanting', 'runecrafting', 'gemcutting'].includes(id)) {
      now.push(`Gear and item patterns up to the ${tierName(tierNow(lv))} tier`);
      milestones.push(...tierMilestones('patterns'));
    }
    if (id === 'alchemy') {
      now.push(`+${pct(0.0025 * lv)} extra-brew chance (with Herbalism, up to 60%)`);
      next.push('+0.25% extra-brew chance');
    }
    if (id === 'enchanting') {
      const lines = 1 + Number(lv >= 25) + Number(lv >= 60);
      now.push(`${lines} enchantment line${lines === 1 ? '' : 's'} per item`);
      now.push(`Enchantment rolls up to +${lv}% stronger`);
      next.push('+1% to the best enchantment roll');
      now.push(lv >= 10 ? 'Targeted enchanting: pick the stats yourself' : 'Targeted enchanting opens at level 10');
      milestones = [
        { level: 10, text: 'Targeted enchanting' },
        { level: 25, text: 'Second enchantment line' },
        { level: 60, text: 'Third enchantment line' },
      ];
    }
    if (id === 'runecrafting') {
      const rank = Math.min(10, Math.floor(lv / 8) + 1);
      now.push(`Runes up to rank ${rank}`);
      now.push(`Refining costs ${pct(softUp(0.005 * lv, 0.4))} less gold (0.5% a level, slower past 40%)`);
      if (lv < 80) next.push('-0.5% refining gold');
      milestones = Array.from({ length: 9 }, (_, i) => ({ level: (i + 1) * 8, text: `Rank ${i + 2} runes` }));
      milestones.push({ level: 80, text: 'Refining discount reaches its 40% cap' });
    }
  } else if (kind === 'weapon') {
    // v0.11.9 (0078): +0.5% attack per level while holding them (two weapons: the average).
    now.push(`+${pct(0.005 * lv)} attack while you fight with ${id === 'unarmed' ? __t('bare hands, ') : ''}${WEAPON_WHAT[id] ?? id}`);
    next.push('+0.5% attack');
    if (['wands', 'magic_staves', 'grimoires'].includes(id)) {
      now.push(`+${pct(0.005 * lv)} spell damage while you hold them`);
      next.push('+0.5% spell damage');
    }
    now.push(`Can be held up to the ${tierName(tierNow(lv))} tier: ${WEAPON_WHAT[id] ?? id}`);
    milestones = tierMilestones(WEAPON_WHAT[id] ?? id);
  } else if (kind === 'armor') {
    // v0.11.9 (0078): +0.4% armor per level, weighted by how much armor each worn piece gives.
    now.push(`+${pct(0.004 * lv)} armor from your ${ARMOR_WHAT[id] ?? id}${id === 'heavy_armor' ? __t(' and shields') : ''} (counted by how much of your armor they give)`);
    next.push('+0.4% armor');
    now.push(`Can be worn up to the ${tierName(tierNow(lv))} tier: ${ARMOR_WHAT[id] ?? id}`);
    milestones = tierMilestones(ARMOR_WHAT[id] ?? id);
  }

  // Milestones reached exactly at the next level.
  if (!atMax) for (const m of milestones) if (m.level === nl) next.push(m.text);
  milestones = milestones.filter((m) => m.level <= 100).sort((a, b) => a.level - b.level);
  return { now, next: atMax ? [] : next, milestones };
}
