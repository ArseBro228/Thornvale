// v0.36.4: what a job at a workshop takes and what comes of it, in one place: the lists of Workshop.svelte and the forge (Forge.svelte) count with it.
// `aim` is a rarity above the pattern's own (v0.16.2), `temper` the material a piece gets its temper from.
import { city } from './city.svelte';
import { game } from './game.svelte';
import { bundleRoom } from './gearslots';
import { supabase } from './supabase';
import { __t } from './i18n/index.svelte';
import { craftAim, craftAimCost, craftExc, craftFail, craftQuality, craftSecs, profLevel, QUALITIES, QUALITY_LABEL, qualityChances, RARITY_ORDER, tierName, type ProfSheet, type Recipe } from './types';
import { temperUnits } from './temper';
import { ownAt } from './homes.svelte';
import { isHolderId } from './ammo';

const me = () => game.me!;
/** v0.37.1: "Make it" on a town order: the workshop opens this pattern, with the temper, the rarity and the number that were asked for. */
export const bench = $state<{ order: { recipe: string; n: number; rarity: string | null; temper: string | null; /** the forge has opened it: what is picked after that stays */ shown?: boolean } | null }>({ order: null });
/** v0.36.5: in the hero's own workshop there is no fee, the work is better and faster, and it can do patterns up to its grade. v0.37.3: the same at a host's, for the host's price. */
const own = (r: Recipe) => ownAt(r.station ?? 'general');
/** A pattern this workshop is not good enough for yet. */
export const above = (r: Recipe): boolean => r.tier > (own(r)?.tier ?? 99);
export const have = (id: string): number => me().resources?.[id] ?? 0;
export const pct = (v: number): string => `${Math.round(v * 100)}%`;
export const dur = (s: number): string => (s >= 3600 ? `${Math.floor(s / 3600)}h ${Math.round((s % 3600) / 60)}m` : s >= 60 ? `${Math.floor(s / 60)}m ${Math.round(s % 60)}s` : `${Math.round(s * 10) / 10}s`);

/** What the lessons of a profession master add. */
const trained = (prof: string | null | undefined, eff: string): number =>
  !prof ? 0 : game.trainings.filter((t) => t.kind === 'prof' && t.master === prof && t.effect === eff).reduce((a, t) => a + t.per_rank * (me().trainings?.[t.id] ?? 0), 0);
export const skillOf = (r: Recipe): number => (r.prof ? profLevel(me().profs?.[r.prof]) : 0);
export const lacks = (r: Recipe): boolean => !!r.prof && skillOf(r) < (r.prof_level ?? 0);
// v0.16.0: anything may be attempted; below the asked level the work mostly fails. Jobs take time.
export const failP = (r: Recipe): number => (r.prof ? craftFail(skillOf(r), r.prof_level ?? 0, trained(r.prof, 'craft_safe')) : 0);
export const excP = (r: Recipe): number => (r.prof ? craftExc(skillOf(r), r.prof_level ?? 0, trained(r.prof, 'craft_exc')) : 0);
export const secsOf = (r: Recipe): number => craftSecs(r.kind, r.tier, skillOf(r), trained(r.prof, 'craft_speed') + (own(r)?.speed ?? 0));

export const baseRar = (r: Recipe): string => game.itemBrief[r.out_id]?.rarity ?? 'common';
/** Arrows, tomes, camp gear and everything that is not gear come as they are (craft_untaxed() drops the aim for them). */
export const canAim = (r: Recipe): boolean => bagBound(r) && !['tome', 'camp', 'holder'].includes(game.itemBrief[r.out_id]?.slot ?? '');
const steps = (r: Recipe, aim: string) => RARITY_ORDER.indexOf(aim) - RARITY_ORDER.indexOf(baseRar(r));
export const aimChoices = (r: Recipe): string[] => RARITY_ORDER.slice(Math.max(1, RARITY_ORDER.indexOf(baseRar(r)) + 1), RARITY_ORDER.indexOf('mythical') + 1);
export const aimP = (r: Recipe, aim: string): number => craftAim(steps(r, aim), skillOf(r) - (r.prof_level ?? 0));
/** v0.16.3: an aimed piece takes more of every material and a higher fee (x1.5 one step up, +0.5 a step). */
export const aimCost = (r: Recipe, aim: string): number => (aim ? craftAimCost(steps(r, aim)) : 1);
/** The chance that one piece does not come out, with the aim counted in. */
export const missP = (r: Recipe, aim: string): number => 1 - (1 - failP(r)) * (aim ? aimP(r, aim) : 1);

export const goldOf = (r: Recipe, aim: string): number => Math.ceil(r.gold * aimCost(r, aim) * (own(r)?.pct ?? 1));
/** Every material of one piece. A temper of the body's own material adds to it. v0.37.6: and one heart. */
export function needs(r: Recipe, aim = '', temper: string | null = null, heart: string | null = null): Record<string, number> {
  const out = Object.fromEntries(Object.entries(r.inputs).map(([k, v]) => [k, Math.ceil(v * aimCost(r, aim))]));
  const t = temper ? game.itemBrief[r.out_id] : null;
  if (temper && t) out[temper] = (out[temper] ?? 0) + temperUnits(t);
  if (heart) out[heart] = 1;
  return out;
}
/** How many times it can be made from the Resource Bag and the purse. */
export function canMake(r: Recipe, aim = '', temper: string | null = null, heart: string | null = null): number {
  if (above(r)) return 0;
  let n = Infinity;
  for (const [k, v] of Object.entries(needs(r, aim, temper, heart))) n = Math.min(n, Math.floor(have(k) / v));
  if (goldOf(r, aim) > 0) n = Math.min(n, Math.floor(me().character.gold / goldOf(r, aim)));
  return Number.isFinite(n) ? n : 0;
}
/**
 * Mirrors craft_batch_max(). v0.31.3: it was 500 and cut big jobs short; now it is only a guard (100,000), and a
 * job is bound by materials, gold and room. A server without migration 0223 still quietly makes 500 at most.
 */
const BATCH_MAX = 100000;
export const bagBound = (r: Recipe): boolean => r.out_kind === 'item' && r.kind !== 'ammo';
/** v0.44.1: a quiver, bolt pouch or shot bag is gear and stands on the bench with the ammunition it is for. */
export const benchTab = (r: Recipe): Recipe['kind'] => (r.kind === 'gear' && isHolderId(r.out_id) ? 'ammo' : r.kind);
const bagFree = () => { const b = me().bag; return b ? Math.max(0, b.capacity - b.used) : Infinity; };
// v0.31.3: a recipe that gives back more than it takes (splitting essence) must fit in the Resource Bag,
// or the server would drop what does not fit.
const resFree = () => Math.max(0, (me().res_cap ?? 10000) - Object.values(me().resources ?? {}).reduce((a, b) => a + b, 0));
const resGrow = (r: Recipe, aim: string) => (r.out_kind === 'resource' ? r.out_qty - Object.values(needs(r, aim)).reduce((a, v) => a + v, 0) : 0);
export const resBound = (r: Recipe, aim = ''): boolean => resGrow(r, aim) > 0;
/** v0.42.5: how many more of a brew the pouch takes; each form is a stack of its own. Nobody knows before the city has told. */
export const pouchFree = (r: Recipe): number => (r.out_kind === 'consumable' && city.state ? Math.max(0, city.state.pouch_max - (city.state.pouch[r.out_id] ?? 0)) : Infinity);
/** Everything that materials, gold and room allow. */
export const maxOf = (r: Recipe, aim = '', temper: string | null = null, heart: string | null = null): number =>
  Math.max(0, Math.min(BATCH_MAX, canMake(r, aim, temper, heart), bagBound(r) ? bagFree() : Infinity, r.out_kind === 'item' ? bundleRoom(r.out_id) : Infinity, Math.floor(pouchFree(r) / r.out_qty), resBound(r, aim) ? Math.floor(resFree() / resGrow(r, aim)) : Infinity));

// v0.16.5: the quality bonus of a piece, from the profession sheet (skill, crafting tool, its upgrades, Fine Finish).
let qsheet = $state<ProfSheet['quality'] | null>(null);
let qseen = '';
/** Asks for the sheet again when lessons or worn tools have changed. Call it from an effect. */
export function loadQuality(): void {
  const key = JSON.stringify(me().trainings ?? {}) + me().inventory.filter((e) => e.equipped).map((e) => `${e.id}+${e.upgrade ?? 0}`).join(',');
  if (key === qseen) return;
  qseen = key;
  void supabase.rpc('profession_sheet').then(({ data, error }) => {
    if (error) qseen = ''; // the next look at a bench asks again
    else qsheet = (data as ProfSheet | null)?.quality ?? null;
  });
}
export const hasQ = (r: Recipe): boolean => bagBound(r) && !!r.prof && !!qsheet?.[r.prof] && !['tome', 'holder'].includes(game.itemBrief[r.out_id]?.slot ?? '');
export const qOf = (r: Recipe): number => craftQuality(qsheet?.[r.prof ?? ''], r.prof_level ?? 0) + (own(r)?.quality ?? 0);
export const fineP = (r: Recipe): number => { const c = qualityChances(qOf(r)); return c[2] + c[3] + c[4]; };
export function qTip(r: Recipe): string {
  const p = qsheet![r.prof!], c = qualityChances(qOf(r));
  const skill = Math.min(0.3, 0.01 * Math.max(0, p.level - (r.prof_level ?? 0))), mine = own(r)?.quality ?? 0;
  return __t('Quality bonus {0}: skill above the pattern +{1}, crafting tool ({2}) +{3}, its upgrades (+{4}) +{5}, Fine Finish +{6}. ',
    [pct(qOf(r)), pct(skill), p.tool_tier ? tierName(p.tool_tier) : '-', pct(p.tool), p.upgrade_lv, pct(p.upgrade), pct(p.train)])
    + (!mine ? '' : own(r)?.host ? __t('The workshop of {0}: +{1}. ', [own(r)!.host!, pct(mine)]) : __t('Your own workshop: +{0}. ', [pct(mine)]))
    + __t('A piece that comes out: {0}. Exceptional work is at least Superior.', [QUALITIES.map((k, i) => `${QUALITY_LABEL[k]} ${pct(c[i])}`).join(', ')]);
}

/** v0.36.4: what one job costs in gold (materials at the Junk Dealer's prices, and the fee) and what the dealer pays for what usually comes of it. Null where he does not buy it. A temper costs its material and brings nothing at the dealer's. */
export function worthOf(r: Recipe, aim = '', temper: string | null = null, heart: string | null = null): { cost: number; pays: number } | null {
  const mats = Object.entries(needs(r, aim, temper, heart)).reduce((a, [k, v]) => a + v * (game.resources[k]?.value ?? 0), 0);
  const pays = r.out_kind === 'resource' ? (game.resources[r.out_id]?.value ?? 0) * r.out_qty : bagBound(r) && !aim ? game.itemBrief[r.out_id]?.made_value ?? 0 : 0;
  return pays > 0 && mats > 0 ? { cost: mats + goldOf(r, aim), pays } : null;
}
