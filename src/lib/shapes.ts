// v0.38.0: the shapes of gear. A pattern of the workshops (its tier) is made in one of several shapes: an Iron Sword, an Iron Sabre, an Iron Falchion. A shape has a name, a look
// (lib/shapeart.ts), a plus and a minus. Mirrors the table shapes and shape_numbers() of 0289_shapes.sql; tests/db/shapes.test.mjs compares them. v0.38.1: armor too (0290),
// v0.38.3: jewelry (0291), v0.38.5: tools, belts, backpacks, camp gear and arrows (0293).
import { ammoKind, ammoOf, plainAmmoAtk } from './ammo';
import { __t, trData, trObj } from './i18n/index.svelte';
import { describeBonus, itemTier, type BonusKey, type ItemTemplate } from './types';
import { SHAPES, WORDS } from './shapesdata';
import { isJewel, workLine } from './temper';

/** Lines that only shapes give: at a camp, and two moments of a fight that arrows are good for. */
type ShapeKey = BonusKey | 'c_dark' | 'c_rest' | 'c_ward' | 'c_fire' | 'early:dmg' | 'dot:dmg';
/** k: what is left of attack, spell power and armor; of a belt the uses in a fight, of a backpack the slots, of camp gear all it does. k2: of what a belt carries, of the space for resources.
 *  speed and mods come on top; need: the skill it asks for. */
export interface Shape { id: string; family: string; no: number; name: string; mat: string; need: number; k: number; k2?: number; speed?: number; mods: Partial<Record<ShapeKey, number>> }

/** What the plain shape of each family is called. Armor: category and place. */
export const PLAIN: Record<string, string> = trObj({
  slash1: 'Sword', slash2: 'Greatsword', blunt1: 'Mace', blunt2: 'Maul', pierce1: 'Dagger', pierce2: 'Warpick', pole1: 'Spear', pole2: 'Halberd', knuckles: 'Knuckles', gauntlet: 'Spiked Gauntlets', chain: 'Chain Blade',
  scythe: 'Scythe', clockhand: 'Clock Hand', gravespade: 'Grave Spade', trident: 'Trident', twinblade: 'Twinblade', vowblade: 'Vowblade', bannerspear: 'Banner Spear', quill: 'Quill', bow: 'Bow', crossbow: 'Crossbow', pistol: 'Pistol', musket: 'Musket', blunderbuss: 'Blunderbuss', qstaff: 'Quarterstaff',
  staff: 'Staff', wand: 'Wand', totem: 'Totem', lute: 'Lute', deck: 'Deck of Cards', grimoire: 'Codex', shield: 'Shield', spiked: 'Spiked Shield',
  heavy_chest: 'Breastplate', heavy_head: 'Helmet', heavy_legs: 'Greaves', heavy_hands: 'Gauntlets', heavy_feet: 'Sabatons', heavy_shoulders: 'Pauldrons',
  medium_chest: 'Hauberk', medium_head: 'Coif', medium_legs: 'Chausses', medium_hands: 'Scale Gauntlets', medium_feet: 'Scale Boots', medium_shoulders: 'Shoulderguards',
  light_chest: 'Jerkin', light_head: 'Cap', light_legs: 'Breeches', light_hands: 'Gloves', light_feet: 'Boots', light_shoulders: 'Spaulders',
  robe_chest: 'Robe', robe_head: 'Hood', robe_legs: 'Leggings', robe_hands: 'Wraps', robe_feet: 'Slippers', robe_shoulders: 'Mantle',
  might: 'Band of Might', swift: 'Band of Swiftness', sage: 'Band of Insight', fang: 'Fang Pendant', ward: 'Ward Amulet', focus: 'Focus Pendant', idol: 'Carved Idol', lens: 'Ground Lens',
  tool_pick: 'Pickaxe', tool_axe: 'Woodaxe', tool_sickle: 'Sickle', tool_skinknife: 'Skinning Knife', tool_fishrod: 'Fishing Rod', tool_hammer: 'Smithing Hammer', tool_saw: "Carpenter's Saw", tool_needle: "Tailor's Needle", tool_knife: "Tanner's Knife",
  tool_chisel: 'Gem Chisel', tool_mortar: 'Mortar and Pestle', tool_cookpot: "Chef's Pot", tool_rod: "Enchanter's Rod", belt: 'Belt', pack: 'Backpack',
  camp_bedroll: 'Bedroll', camp_tent: 'Tent', camp_spit: 'Roasting Spit', camp_cauldron: 'Camp Cauldron', camp_oven: 'Camp Oven', camp_wards: 'Ward Stakes', arrows: 'Arrows',
});
/** The patterns of jewelry have a family of shapes each: craft_might_1 to craft_might_18. */
const JEWEL = /^craft_(might|swift|sage|fang|ward|focus|idol|lens)_\d/;
/** Two arrow patterns are of the fifth tier, so arrows are named by the number of their pattern. Mirrors arrow_no(). */
const ARROWS = ['rough', 'broadhead', 'fire', 'barbed', 'frost', 'bodkin', 'storm', 'thorn', 'rime', 'dusk', 'moon', 'sky', 'sun', 'heart', 'king', 'vael', 'marrow', 'gloom', 'world'];

const BY_ID = Object.fromEntries(SHAPES.map((s) => [s.id, s]));
export const shapeOf = (id: string | null | undefined): Shape | null => (id ? BY_ID[id] ?? null : null);
type Piece = Pick<ItemTemplate, 'id' | 'slot' | 'wtype'> & { spikes?: number; armor_type?: string | null; tool_kind?: string | null; camp_kind?: string | null };
/** Mirrors shape_family(). Masks, plumed helms, circlets and so on are patterns of their own and come in one shape. */
export const shapeFamily = (t: Piece): string | null => {
  if (t.slot === 'weapon') return t.wtype ?? null;
  if (t.slot === 'shield') return Number(t.spikes ?? 0) > 0 ? 'spiked' : 'shield';
  if (isJewel(t)) return JEWEL.exec(t.id)?.[1] ?? null;
  if (t.slot === 'tool' || t.slot === 'camp') return PLAIN[`${t.slot}_${t.tool_kind ?? t.camp_kind}`] ? `${t.slot}_${t.tool_kind ?? t.camp_kind}` : null;
  if (t.slot === 'arrows') return ammoKind(t.id) === 'arrow' ? 'arrows' : null;
  if (t.slot === 'belt' || t.slot === 'backpack') return /^craft_(belt|pack)_\d/.exec(t.id)?.[1] ?? null;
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
export const shapedName = (t: ItemTemplate, s: Shape): string => trData(`${WORDS[s.mat]?.[t.slot === 'arrows' ? ARROWS.indexOf(t.id.split('~')[0].replace('arrows_', '')) : itemTier(t) - 1] ?? ''} ${s.name}`.trim());

/** A pattern in this shape, with its numbers. Mirrors shape_numbers(). */
export function shaped(t: ItemTemplate, s: Shape | null): ItemTemplate {
  if (!s) return t;
  const body = (v: number | undefined) => (s.k > 1 ? Math.ceil(Number(((v ?? 0) * s.k).toFixed(6))) : Math.round((v ?? 0) * s.k));
  const mods: Record<string, number> = { ...(t.mods as Record<string, number> | undefined) };
  // v0.43.6: a weapon that shoots has its share taken of the loaded shot, so that the ammunition's part counts too
  const shot = t.slot === 'weapon' && ammoOf(t.wtype) ? plainAmmoAtk(t.min_level) : 0;
  const atk = shot ? Math.max(1, body((t.atk ?? 0) + shot) - shot) : body(t.atk);
  const attrs = isJewel(t) ? Object.fromEntries((['str', 'dex', 'agi', 'intellect', 'spirit', 'vit', 'resolve'] as const).map((a) => [a, body(t[a])])) : {};   // jewelry has no attack to give up
  const part = (v: number | undefined, k: number) => Math.round(Number(((v ?? 0) * k).toFixed(6)));
  const kit = t.slot === 'belt' ? { belt_uses: Math.max(1, part(t.belt_uses, s.k)), belt_carry: part(t.belt_carry, s.k2 ?? s.k) } : t.slot === 'backpack' ? { capacity: part(t.capacity, s.k), res_capacity: part(t.res_capacity, s.k2 ?? s.k) } : {};
  for (const [k, v] of Object.entries(s.mods)) mods[k] = Math.round(((mods[k] ?? 0) + v) * 10000) / 10000;
  return {
    ...t, id: shapedId(t.id, s), name: shapedName(t, s), flavor: null, shape: s.id, atk, def: body(t.def), ...attrs, ...kit,
    ...(t.spell_power ? { spell_power: Math.round(t.spell_power * s.k * 1000) / 1000 } : {}), speed: Number(((t.speed ?? 0) + (s.speed ?? 0)).toFixed(4)), mods,
  } as ItemTemplate;
}

/** What the body gives, in the words of "less attack". */
const BODY: Record<string, (p: number, more: boolean) => string> = {
  atk: (p, more) => (more ? __t('{0}% more attack', [p]) : __t('{0}% less attack', [p])),
  spell: (p, more) => (more ? __t('{0}% more attack and spell power', [p]) : __t('{0}% less attack and spell power', [p])),
  only: (p, more) => (more ? __t('{0}% more spell power', [p]) : __t('{0}% less spell power', [p])),
  def: (p, more) => (more ? __t('{0}% more armor', [p]) : __t('{0}% less armor', [p])),
  jewel: (p, more) => (more ? __t('{0}% higher attributes and armor', [p]) : __t('{0}% lower attributes and armor', [p])),
  attrs: (p, more) => (more ? __t('{0}% higher attributes', [p]) : __t('{0}% lower attributes', [p])),
  uses: (p, more) => (more ? __t('{0}% more uses in a fight', [p]) : __t('{0}% fewer uses in a fight', [p])),
  carry: (p, more) => (more ? __t('carries {0}% more of each remedy', [p]) : __t('carries {0}% less of each remedy', [p])),
  slots: (p, more) => (more ? __t('{0}% more bag slots', [p]) : __t('{0}% fewer bag slots', [p])),
  space: (p, more) => (more ? __t('{0}% more space for resources', [p]) : __t('{0}% less space for resources', [p])),
  camp_bedroll: (p, more) => (more ? __t('its healing is {0}% stronger', [p]) : __t('its healing is {0}% weaker', [p])),
  camp_tent: (p, more) => (more ? __t('its shelter is {0}% better', [p]) : __t('its shelter is {0}% worse', [p])),
  camp_wards: (p, more) => (more ? __t('keeps the dark away {0}% better', [p]) : __t('keeps the dark away {0}% worse', [p])),
  cook: (p, more) => (more ? __t('its bonus to cooking is {0}% higher', [p]) : __t('its bonus to cooking is {0}% lower', [p])),
};
/** What the first and the second number of a shape stand for, by place. */
const bodies = (s: Shape, t: Piece): [string, number][] =>
  t.slot === 'belt' ? [['uses', s.k], ['carry', s.k2 ?? s.k]] : t.slot === 'backpack' ? [['slots', s.k], ['space', s.k2 ?? s.k]] : t.slot === 'camp' ? [[BODY[s.family] ? s.family : 'cook', s.k]] : t.slot === 'arrows' ? [['atk', s.k]]
    : [[isJewel(t) ? (ARMORED.includes(s.family) ? 'jewel' : 'attrs') : t.slot !== 'weapon' ? 'def' : SPELLS[t.wtype ?? ''] ?? 'atk', s.k]];
/** Weapons whose body gives spell power too, and the one that gives nothing else. */
const SPELLS: Record<string, string> = { staff: 'spell', wand: 'spell', totem: 'spell', scythe: 'spell', grimoire: 'only' };
/** Jewelry that gives armor too. */
const ARMORED = ['ward', 'focus', 'idol'];
/** What a shape gives and what it takes: "+4% critical hit chance", "7% less attack". */
export function shapeLines(s: Shape, t: Piece): { plus: string[]; minus: string[] } {
  const v = s.speed ?? 0, plus: string[] = [], minus: string[] = [];
  for (const [k, x] of bodies(s, t)) if (x !== 1) (x > 1 ? plus : minus).push(BODY[k](Math.round(Math.abs(x - 1) * 100), x > 1));
  if (v) (v > 0 ? plus : minus).push(describeBonus('speed', v).replace('+-', '−'));
  for (const [k, n] of Object.entries(s.mods)) {
    const x = Number(n);
    (x > 0 !== k.endsWith(':taken') ? plus : minus).push(k.startsWith('w_') ? workLine(k as BonusKey, x) : describeBonus(k as BonusKey, x).replace('+-', '−'));
  }
  return { plus, minus };
}
