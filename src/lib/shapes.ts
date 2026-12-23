// v0.38.0: the shapes of gear. A pattern of the workshops (its tier) is made in one of several shapes: an Iron Sword, an Iron Sabre, an Iron Falchion. A shape has a name, a look
// (lib/shapeart.ts), a plus and a minus. Mirrors the table shapes and shape_numbers() of 0289_shapes.sql; tests/db/shapes.test.mjs compares them. v0.38.1: armor too (0290).
import { __t, trData, trObj } from './i18n/index.svelte';
import { describeBonus, itemTier, type BonusKey, type ItemTemplate } from './types';
import { SHAPES, WORDS } from './shapesdata';

/** k: what is left of attack, spell power and armor; speed and mods come on top; need: the skill it asks for. */
export interface Shape { id: string; family: string; no: number; name: string; mat: string; need: number; k: number; speed?: number; mods: Partial<Record<BonusKey, number>> }

/** What the plain shape of each family is called. Armor: category and place. */
export const PLAIN: Record<string, string> = trObj({
  slash1: 'Sword', slash2: 'Greatsword', blunt1: 'Mace', blunt2: 'Maul', pierce1: 'Dagger', pierce2: 'Warpick', pole1: 'Spear', pole2: 'Halberd', knuckles: 'Knuckles', gauntlet: 'Spiked Gauntlets', chain: 'Chain Blade',
  scythe: 'Scythe', clockhand: 'Clock Hand', gravespade: 'Grave Spade', trident: 'Trident', twinblade: 'Twinblade', vowblade: 'Vowblade', bannerspear: 'Banner Spear', quill: 'Quill', bow: 'Bow', crossbow: 'Crossbow', qstaff: 'Quarterstaff',
  staff: 'Staff', wand: 'Wand', totem: 'Totem', lute: 'Lute', deck: 'Deck of Cards', grimoire: 'Codex', shield: 'Shield', spiked: 'Spiked Shield',
  heavy_chest: 'Breastplate', heavy_head: 'Helmet', heavy_legs: 'Greaves', heavy_hands: 'Gauntlets', heavy_feet: 'Sabatons', heavy_shoulders: 'Pauldrons',
  medium_chest: 'Hauberk', medium_head: 'Coif', medium_legs: 'Chausses', medium_hands: 'Scale Gauntlets', medium_feet: 'Scale Boots', medium_shoulders: 'Shoulderguards',
  light_chest: 'Jerkin', light_head: 'Cap', light_legs: 'Breeches', light_hands: 'Gloves', light_feet: 'Boots', light_shoulders: 'Spaulders',
  robe_chest: 'Robe', robe_head: 'Hood', robe_legs: 'Leggings', robe_hands: 'Wraps', robe_feet: 'Slippers', robe_shoulders: 'Mantle',
});

const BY_ID = Object.fromEntries(SHAPES.map((s) => [s.id, s]));
export const shapeOf = (id: string | null | undefined): Shape | null => (id ? BY_ID[id] ?? null : null);
type Piece = Pick<ItemTemplate, 'id' | 'slot' | 'wtype'> & { spikes?: number; armor_type?: string | null };
/** Mirrors shape_family(). Masks, plumed helms, circlets and so on are patterns of their own and come in one shape. */
export const shapeFamily = (t: Piece): string | null => {
  if (t.slot === 'weapon') return t.wtype ?? null;
  if (t.slot === 'shield') return Number(t.spikes ?? 0) > 0 ? 'spiked' : 'shield';
  const f = `${t.armor_type}_${t.slot}`;
  return t.armor_type && PLAIN[f] && (t.slot !== 'head' || t.id.startsWith(`shop_${f}_`)) ? f : null;
};
export const shapesFor = (t: Piece): Shape[] => { const f = shapeFamily(t); return f ? SHAPES.filter((s) => s.family === f) : []; };
export const plainName = (t: Piece): string => PLAIN[shapeFamily(t) ?? ''] ?? '';

/** The id of a shaped piece is '<pattern>~<shape>'. */
export const shapedId = (item: string, s: Shape | null): string => (s ? `${item}~${s.id}` : item);
/** The shape in an id, if there is one ('sun_diadem~28' is a reforged piece). */
export const shapeIn = (id: string): Shape | null => shapeOf(id.split('~')[1]);
export const shapeName = (s: Shape): string => trData(s.name);
export const shapedName = (t: ItemTemplate, s: Shape): string => trData(`${WORDS[s.mat]?.[itemTier(t) - 1] ?? ''} ${s.name}`.trim());

/** A pattern in this shape, with its numbers. Mirrors shape_numbers(). */
export function shaped(t: ItemTemplate, s: Shape | null): ItemTemplate {
  if (!s) return t;
  const body = (v: number | undefined) => (s.k > 1 ? Math.ceil(Number(((v ?? 0) * s.k).toFixed(6))) : Math.round((v ?? 0) * s.k));
  const mods: Record<string, number> = { ...(t.mods as Record<string, number> | undefined) };
  for (const [k, v] of Object.entries(s.mods)) mods[k] = Math.round(((mods[k] ?? 0) + v) * 10000) / 10000;
  return {
    ...t, id: shapedId(t.id, s), name: shapedName(t, s), flavor: null, shape: s.id, atk: body(t.atk), def: body(t.def),
    ...(t.spell_power ? { spell_power: Math.round(t.spell_power * s.k * 1000) / 1000 } : {}), speed: Number(((t.speed ?? 0) + (s.speed ?? 0)).toFixed(4)), mods,
  } as ItemTemplate;
}

/** What the body gives, in the words of "less attack". */
const BODY: Record<string, (p: number, more: boolean) => string> = {
  atk: (p, more) => (more ? __t('{0}% more attack', [p]) : __t('{0}% less attack', [p])),
  spell: (p, more) => (more ? __t('{0}% more attack and spell power', [p]) : __t('{0}% less attack and spell power', [p])),
  only: (p, more) => (more ? __t('{0}% more spell power', [p]) : __t('{0}% less spell power', [p])),
  def: (p, more) => (more ? __t('{0}% more armor', [p]) : __t('{0}% less armor', [p])),
};
/** Weapons whose body gives spell power too, and the one that gives nothing else. */
const SPELLS: Record<string, string> = { staff: 'spell', wand: 'spell', totem: 'spell', scythe: 'spell', grimoire: 'only' };
/** What a shape gives and what it takes: "+4% critical hit chance", "7% less attack". */
export function shapeLines(s: Shape, t: Piece): { plus: string[]; minus: string[] } {
  const body = BODY[t.slot !== 'weapon' ? 'def' : SPELLS[t.wtype ?? ''] ?? 'atk'], p = Math.round(Math.abs(s.k - 1) * 100), v = s.speed ?? 0;
  const line = (k: string, x: number) => describeBonus(k as BonusKey, x).replace('+-', '−');
  return {
    plus: [...(s.k > 1 ? [body(p, true)] : []), ...(v > 0 ? [line('speed', v)] : []), ...Object.entries(s.mods).map(([k, x]) => line(k, Number(x)))],
    minus: [...(s.k < 1 ? [body(p, false)] : []), ...(v < 0 ? [line('speed', v)] : [])],
  };
}
