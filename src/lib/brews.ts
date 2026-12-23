// v0.38.7: brews. Everything of the alchemy bench can be made in several forms (a Healing Draught as a Healing Dram, a Healing Cordial ...) and with one extra herb. The numbers mirror
// brew_numbers() of migration 0295 (tests/db/brews.test.mjs compares them); the lists are written by scripts/brews/gen.mjs, the drawings are in lib/brewart.ts.
import { FORMS, HERBS, STEMS } from './brewsdata';
import { __t, herbed, trData } from './i18n/index.svelte';
import { elWord, type DmgType, type Recipe } from './types';

export type BrewFamily = 'salve' | 'draught' | 'vial' | 'oil' | 'flask';
/** What a form or a herb adds: shares of health, mana, attack, resistances and crit. */
interface Gains { heal?: number; mana?: number; atk?: number; ward?: number; crit?: number; /** Its boosts last longer or shorter. */ turns?: number }
export interface BrewForm extends Gains {
  id: string; family: BrewFamily; no: number; name: string; /** Alchemy it asks for. */ need: number; /** What is left of the brew's own numbers. */ k: number;
  /** Bottles from one lot, and materials for it. */ out?: number; cost?: number; blurb: string;
}
export interface Herb extends Gains { id: string; name: string; tier: number; /** The damage a thrown flask does with it. */ blast?: DmgType; /** What it brings to food. */ virtue: string }
/** What the form and the herb change of a consumable. */
export interface BrewStats {
  id: string; name: string; category?: string; heal_pct: number; mana_pct: number; atk_pct?: number; ward_pct?: number; crit_pct?: number; buff_turns?: number; bomb_mult?: number; bomb_type?: string | null; flavor?: string | null;
}

export { FORMS, HERBS, STEMS };
export const FAMILY_NAME = (f: BrewFamily): string => ({ salve: __t('Salves and bandages'), draught: __t('Healing draughts'), vial: __t('Mana potions'), oil: __t('Oils and charms'), flask: __t('Things to throw') })[f];
export const FAMILIES: BrewFamily[] = ['salve', 'draught', 'vial', 'oil', 'flask'];

const CATEGORY: Record<string, BrewFamily> = { medical: 'salve', potion: 'draught', mana: 'vial', other: 'oil' };
/** Which forms it can take: brew_family() on the server. */
export const brewFamily = (c: { category?: string; bomb_mult?: number }): BrewFamily => (Number(c.bomb_mult) > 0 ? 'flask' : CATEGORY[c.category ?? 'medical'] ?? 'salve');
export const formsFor = (c: { id: string; category?: string; bomb_mult?: number }): BrewForm[] => (STEMS[c.id] ? FORMS.filter((f) => f.family === brewFamily(c)) : []);
export const formOf = (id: string | null | undefined): BrewForm | null => FORMS.find((f) => f.id === id) ?? null;
export const herbOf = (id: string | null | undefined): Herb | null => HERBS.find((h) => h.id === id) ?? null;
/** The plain brew an id was made from: "healing_draught~cordial~herb_5" is a healing_draught. */
export const plainId = (id: string): string => id.split('~')[0];
export const formName = (f: BrewForm): string => trData(f.name);
export const herbName = (h: Herb): string => trData(h.name);

// The database rounds decimals: 0.85 * 0.3 is 0.255 there and 0.25499999 here.
const r2 = (x: number): number => Math.round(Number(x.toFixed(6)) * 100 + 1e-9) / 100;
const num = (x: unknown): number => Number(x ?? 0);
/** What it is called: "Healing Cordial with Frostleaf". */
function nameOf(c: BrewStats, f: BrewForm | null, h: Herb | null): string {
  const base = f ? trData(`${STEMS[plainId(c.id)]} ${f.name}`) : trData(c.name, 'Consumable');
  return h ? herbed(base, h.name) : base;
}

/** A brew in this form and with this herb. */
export function brewed<T extends BrewStats>(b: T, f: BrewForm | null, h: Herb | null): T {
  if (!f && !h) return b;
  const k = f?.k ?? 1, add = (own: unknown, key: 'heal' | 'mana' | 'atk' | 'ward' | 'crit') => r2(num(own) * k + (f?.[key] ?? 0) + (h?.[key] ?? 0));
  const own = num(b.atk_pct) > 0 || num(b.ward_pct) > 0 || num(b.crit_pct) > 0, atk = add(b.atk_pct, 'atk'), ward = add(b.ward_pct, 'ward'), crit = add(b.crit_pct, 'crit');
  return {
    ...b, id: b.id + (f ? `~${f.id}` : '') + (h ? `~${h.id}` : ''), name: nameOf(b, f, h), flavor: f ? trData(f.blurb) : b.flavor,
    heal_pct: Math.min(1, add(b.heal_pct, 'heal')), mana_pct: Math.min(1, add(b.mana_pct, 'mana')), atk_pct: atk, ward_pct: ward, crit_pct: crit,
    bomb_mult: r2(num(b.bomb_mult) * k), bomb_type: num(b.bomb_mult) > 0 ? h?.blast ?? b.bomb_type : b.bomb_type,
    buff_turns: atk > 0 || ward > 0 || crit > 0 ? Math.max(1, (own ? num(b.buff_turns) : 3) + (f?.turns ?? 0) + (h?.turns ?? 0)) : 0,
  };
}
/** What one lot takes and gives in this form with this herb: brew_recipe() on the server. */
export function brewRecipe(r: Recipe, f: BrewForm | null, h: Herb | null, name = r.name): Recipe {
  if (!f && !h) return r;
  const inputs = Object.fromEntries(Object.entries(r.inputs).map(([k, v]) => [k, Math.ceil(Number((v * (f?.cost ?? 1)).toFixed(6)))]));
  if (h) inputs[h.id] = (inputs[h.id] ?? 0) + 1;
  return { ...r, inputs, out_qty: r.out_qty * (f?.out ?? 1), name };
}

const pc = (x: number): number => Math.round(Math.abs(x) * 100);
function gains(g: Gains): string[] {
  const p: string[] = [];
  if (g.heal) p.push(__t('+{0}% HP', [pc(g.heal)]));
  if (g.mana) p.push(__t('+{0}% mana', [pc(g.mana)]));
  if (g.atk) p.push(__t('+{0}% attack', [pc(g.atk)]));
  if (g.ward) p.push(__t('+{0}% all resistances', [pc(g.ward)]));
  if (g.crit) p.push(__t('+{0}% crit', [pc(g.crit)]));
  if ((g.turns ?? 0) > 0) p.push(g.turns === 1 ? __t('boosts last a turn longer') : __t('boosts last {0} turns longer', [g.turns]));
  return p;
}
/** What a form gives and what it takes. */
export function formLines(f: BrewForm): { plus: string[]; minus: string[] } {
  const plus: string[] = [], minus: string[] = [];
  if ((f.out ?? 1) > 1) plus.push(__t('{0} times as many from one lot', [f.out]));
  if (f.k > 1) plus.push(__t('+{0}% strength', [pc(f.k - 1)])); else if (f.k < 1) minus.push(__t('−{0}% strength', [pc(1 - f.k)]));
  plus.push(...gains(f));
  if ((f.cost ?? 1) > 1) minus.push(__t('+{0}% materials', [pc(f.cost! - 1)]));
  if ((f.turns ?? 0) < 0) minus.push(__t('its boosts end a turn sooner'));
  return { plus, minus };
}
/** What a herb adds to a brew; to a flask also its kind of damage. */
export function herbText(h: Herb, family: BrewFamily | null = null): string {
  const p = gains(h);
  if (h.blast && family === 'flask') p.unshift(__t('{0} damage', [elWord(h.blast)]));
  return p.join(', ');
}
