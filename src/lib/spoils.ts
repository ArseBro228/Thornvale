// What a monster leaves (v0.37.3): it depends on what the monster is, monsters.kin. The table kin_spoils comes from the server, so the numbers
// here are the ones it rolls with; the amounts mirror spoil_amount() and the chance spoil_chance() of 0282_cloth.sql.
import { game } from './game.svelte';
import { trObj } from './i18n/index.svelte';
import { levelTier, matId, profLevel, spoilUnits, tierPow, type Kin, type KinSpoil, type Monster } from './types';

const MAGICAL = new Set(['arcane', 'fire', 'frost', 'lightning', 'shadow']);
export const KIN_NAME: Record<Kin, string> = trObj({
  beast: 'Beast', folk: 'Folk', undead: 'Undead', spirit: 'Spirit', horror: 'Horror', stone: 'Golem or elemental', plant: 'Living plant',
});
export const KIN_MANY: Record<Kin | 'magic', string> = trObj({
  beast: 'Beasts', folk: 'Folk', undead: 'The undead', spirit: 'Spirits', horror: 'Horrors', stone: 'Golems and elementals', plant: 'Plants', magic: 'Others that strike with an element or with magic',
});
/** The tool whose tier helps with it. */
const TOOL: Record<string, string> = { skinning: 'skinknife', tailoring: 'needle', mining: 'pick', herbalism: 'sickle' };

/** The rows of kin_spoils that hold for this monster. A kind that leaves no essence by itself leaves some when it strikes with an element or with magic. */
export function leaves(m: Pick<Monster, 'kin' | 'dmg_type'>): KinSpoil[] {
  const own = game.kinSpoils.filter((s) => s.kin === (m.kin ?? 'folk'));
  if (!own.length || !MAGICAL.has(m.dmg_type ?? 'physical') || own.some((s) => s.res_kind === 'essence')) return own;
  return [...own, ...game.kinSpoils.filter((s) => s.kin === 'magic')];
}
export function spoilAmount(kind: string, tier: number, monster: string): number {
  if (kind === 'essence') return (monster === 'boss' ? 5 : monster === 'aggressive' ? 2 : 1) * (tier >= 6 ? 2 : 1);
  if (kind === 'gem') return monster === 'boss' ? 4 : monster === 'aggressive' ? 2 : 1;
  return spoilUnits(tier, monster);
}
/** How often this hero gets it. */
export function spoilChance(s: KinSpoil): number {
  const me = game.me;
  if (!s.prof || !me) return Number(s.base);
  const tool = Math.max(0, ...me.inventory.filter((e) => e.equip_slot === `tool_${TOOL[s.prof!]}`).map((e) => e.item.tool_tier ?? 0));
  const lessons = s.prof === 'skinning' ? game.trainings.filter((x) => x.kind === 'prof' && x.master === 'skinning' && x.effect === 'gather_extra').reduce((a, x) => a + x.per_rank * (me.trainings?.[x.id] ?? 0), 0) : 0;
  return Math.min(1, Number(s.base) + 0.003 * profLevel(me.profs?.[s.prof]) + 0.02 * tierPow(tool) + lessons);
}
/** What one of these leaves: the material, how much ("2–3") and how often. */
export function spoilsOf(m: Monster): { id: string; n: string; p: number }[] {
  const t = levelTier(m.level);
  return leaves(m).map((s) => {
    const u = Number(s.mult) * spoilAmount(s.res_kind, t, m.kind), lo = Math.floor(u), hi = Math.ceil(u);
    return { id: matId(s.res_kind, t), n: lo === hi ? `${lo}` : `${lo}–${hi}`, p: spoilChance(s) };
  }).filter((x) => game.resources[x.id]);
}
