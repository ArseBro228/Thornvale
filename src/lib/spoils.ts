// What a monster leaves (v0.37.4): it depends on what the monster is, monsters.kin. The table kin_spoils comes from the server, so the numbers
// here are the ones it rolls with; the amounts mirror spoil_amount() and the chance spoil_chance() of 0282_cloth.sql.
import { game } from './game.svelte';
import { isGiant } from './giants';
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
/** The tier of what a monster leaves (foe_tier() of 0288): item levels 75, 80 and 90 come from the far lands and from nowhere else. */
const FAR_TIER: Record<string, number> = { whalefall: 16, sunless: 17, worldsend: 18 };
let farZones: { of: unknown; tier: Map<string, number> } | null = null;
export function foeTier(m: Pick<Monster, 'zone_id' | 'level'>): number {
  if (farZones?.of !== game.zones) {
    const far = new Map(game.regions.filter((r) => FAR_TIER[r.continent ?? '']).map((r) => [r.id, FAR_TIER[r.continent!]]));
    farZones = { of: game.zones, tier: new Map(game.zones.filter((z) => far.has(z.region ?? '')).map((z) => [z.id, far.get(z.region!)!])) };
  }
  return farZones.tier.get(m.zone_id) ?? levelTier(Math.min(74, m.level));
}
/** What one of these leaves: the material, how much ("2–3") and how often. */
export function spoilsOf(m: Monster): { id: string; n: string; p: number }[] {
  const t = foeTier(m), giant = isGiant(m);   // a giant is looked through three times
  return leaves(m).map((s) => {
    const u = Number(s.mult) * spoilAmount(s.res_kind, t, m.kind), lo = Math.floor(u), hi = Math.ceil(u);
    return { id: matId(s.res_kind, t), n: giant ? `${Math.max(1, lo)}–${hi * 3}` : lo === hi ? `${lo}` : `${lo}–${hi}`, p: giant ? 1 - (1 - spoilChance(s)) ** 3 : spoilChance(s) };
  }).filter((x) => game.resources[x.id]);
}
