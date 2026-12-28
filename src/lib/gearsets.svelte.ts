// v0342: saved sets: what is worn, the skills with their sigils and the belt, put on again with one tap (GearSets.svelte, the row over the figure).
// The server keeps three of them, five from level 40, and as number 0 what was worn before the last change. The list is asked for once, when the
// view opens, and every change brings it along.
import { act, game } from './game.svelte';
import { __t, plural, trObj } from './i18n/index.svelte';
import { loadInto } from './loading.svelte';
import type { EquipSlot, InventoryEntry } from './types';

export interface GearSet {
  no: number;
  /** The player's own name for it. */
  tag: string | null;
  gear: Partial<Record<EquipSlot, { id: number; name: string }>>;
  skills: { id: string; name: string; s: string[] }[];
  belt: { heal?: string; mana?: string };
}
export type MissWhy = 'gone' | 'bank' | 'home' | 'auction' | 'need' | 'gather' | 'skill' | 'sigil' | 'none';
export interface SetWorn { no: number; on: number; of: number; skills: number; skills_of: number; missing: { name: string; w: MissWhy }[]; /** the new number 0, when something changed */ before: GearSet | null }
interface Page { max: number; sets: GearSet[] }

export const gearsets = $state<{ max: number; sets: GearSet[]; ready: boolean; /** what the last change could not put on */ left: string | null }>({ max: 3, sets: [], ready: false, left: null });
let whose = '', at = 0;
const KEEP = 10 * 60_000;
function take(p: Page | null) {
  if (!p) return;
  gearsets.max = p.max; gearsets.sets = p.sets ?? []; gearsets.ready = true; at = Date.now();
}
/** Asks when the view opens, and again after ten minutes at the earliest: only this hero changes the list. The first levels have none. */
export async function loadSets(): Promise<void> {
  const me = game.me?.character.id ?? '';
  if (whose !== me) { whose = me; at = 0; gearsets.sets = []; gearsets.ready = false; gearsets.left = null; }
  if (!me || game.me!.character.level < SETS_FROM || Date.now() - at < KEEP) return;
  await loadInto<Page>('gearset_state', (d) => { if (whose === me) take(d); });
}

const NAME: Record<number, string> = trObj({ 1: 'Hunt', 2: 'Gathering', 3: 'Duel', 4: 'Fourth set', 5: 'Fifth set' });
export const setName = (s: { no: number; tag?: string | null }): string => (s.no === 0 ? __t('Before') : s.tag || NAME[s.no]);
/** The row over the figure comes with level 5; from level 40 a hero has five sets. */
export const SETS_FROM = 5, MORE_SETS_AT = 40;

/** The places a set empties when it has nothing for them. Tools, backpack and mount stay on. */
const EXACT = new Set(['head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'necklace', 'ring1', 'ring2', 'artifact', 'belt', 'hand1', 'hand2']);
/** Does the hero wear just this now, with its skills and their sigils? */
export function isOn(s: GearSet, inv: InventoryEntry[], skills: Record<string, boolean> = {}, sigils: Record<string, string[]> = {}): boolean {
  const worn = inv.filter((e) => e.equipped && e.equip_slot && !e.equip_slot.startsWith('camp_'));
  if (worn.some((e) => (s.gear[e.equip_slot!] ? s.gear[e.equip_slot!]!.id !== e.id : EXACT.has(e.equip_slot!)))) return false;
  if (Object.keys(s.gear).length > worn.filter((e) => s.gear[e.equip_slot!]).length) return false;
  const on = Object.keys(skills).filter((k) => skills[k]);
  return on.length === s.skills.length && s.skills.every((k) => skills[k.id] && (sigils[k.id] ?? []).join() === k.s.join());
}
/** v0.42.5: the names of the saved sets a piece belongs to ("Hunt, Duel"), empty when it is in none. "Before" is not a set the player saved. */
export const inSets = (id: number): string => gearsets.sets.filter((s) => s.no > 0 && Object.values(s.gear).some((g) => g.id === id)).map(setName).join(', ');
/** For a question before pieces are sold or destroyed: which of them stand in a saved set. A paragraph of its own, or nothing. */
export function setLoss(list: InventoryEntry[]): string {
  const of = list.flatMap((e) => { const sets = inSets(e.id); return sets ? [`${e.name ?? e.item.name} (${sets})`] : []; });
  return of.length ? `\n\n${__t('From your saved sets: {0}.', [of.join(', ')])}` : '';
}
/** The pieces of a set that are not in the bag or on the hero any more. */
export const lost = (s: GearSet, inv: InventoryEntry[]): string[] => {
  const mine = new Set(inv.map((e) => e.id));
  return Object.values(s.gear).filter((g) => !mine.has(g.id)).map((g) => g.name);
};

const key = (s: GearSet) => JSON.stringify([Object.entries(s.gear).map(([p, g]) => `${p}:${g.id}`).sort(), s.skills.map((k) => [k.id, k.s])]);
/** The same pieces in the same places, and the same skills. */
export const same = (a: GearSet, b: GearSet): boolean => key(a) === key(b);

const WHY: Record<MissWhy, string> = trObj({
  gone: 'no longer yours', bank: 'in the bank', home: 'in the chest at home', auction: 'in your own lot at the auction house', need: 'cannot be worn now', gather: 'waits until you finish gathering',
  skill: 'cannot be used now', sigil: 'this Sigil is not known any more', none: 'used up',
});
const FIRST: MissWhy[] = ['gone', 'bank', 'home', 'auction', 'need', 'gather', 'skill', 'sigil', 'none'];
/** What did not go on, with the reason, gear before skills and drinks: "Iron Band (no longer yours), Health Potion (used up)". */
export const missWords = (list: SetWorn['missing']): string => [...list].sort((a, b) => FIRST.indexOf(a.w) - FIRST.indexOf(b.w)).map((m) => `${m.name} (${WHY[m.w]})`).join(', ');

/** Puts a set on. What is missing stays to read under the row until it is put away. */
export async function wearSet(s: GearSet): Promise<void> {
  gearsets.left = null;
  const name = setName(s);
  const got = await act<SetWorn>('gearset_wear', { p_no: s.no }, true, {
    ok: (r) => __t('{0}: {1} and {2} on', [name, plural(r.on, 'piece of gear', 'pieces of gear'), plural(r.skills, 'skill', 'skills')]),
  });
  if (!got) return;
  if (got.before) gearsets.sets = [got.before, ...gearsets.sets.filter((x) => x.no !== 0)];
  if (got.missing.length) gearsets.left = missWords(got.missing);
}
export async function saveSet(no: number): Promise<void> {
  gearsets.left = null;
  take(await act<Page>('gearset_save', { p_no: no }, false, { ok: __t('Saved: {0}', [setName(gearsets.sets.find((s) => s.no === no) ?? { no })]) }));
}
export const nameSet = async (no: number, tag: string): Promise<void> => take(await act<Page>('gearset_name', { p_no: no, p_tag: tag }, false));
export const dropSet = async (no: number): Promise<void> => take(await act<Page>('gearset_drop', { p_no: no }, false));
