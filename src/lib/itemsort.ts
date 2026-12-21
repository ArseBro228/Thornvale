// v0.9.9: one way to sort and group items everywhere (Arsen's update 6, point 4).
// Weapons by weapon type, armor by armor category, accessories, travel gear and tools by kind.
// Used by the bag, the Junk Dealer, the Smith, enchanting, the auction house and more.
import { ARMOR_INFO, CAMP_INFO, CAMP_KINDS, type CampKind, type ArmorType, type InventoryEntry, type ItemTemplate, type WeaponType } from './types';

export interface ItemCat {
  /** Top category id, e.g. 'weapons'. */
  cat: string;
  catLabel: string;
  catOrder: number;
  /** Sub-type id inside it, e.g. 'slash1'. */
  sub: string;
  subLabel: string;
  subOrder: number;
}

export const CATEGORIES: { id: string; label: string; icon: string }[] = [
  { id: 'weapons', label: 'Weapons', icon: 'weapon' },
  { id: 'shields', label: 'Shields', icon: 'shield' },
  { id: 'armor', label: 'Armor', icon: 'chest' },
  { id: 'accessories', label: 'Accessories', icon: 'ring' },
  { id: 'travel', label: 'Belts, bags & mounts', icon: 'backpack' },
  { id: 'tools', label: 'Tools', icon: 'tool' },
  { id: 'camp', label: 'Camp gear', icon: 'tool' },
  { id: 'tomes', label: 'Tomes', icon: 'tome' },
  { id: 'other', label: 'Other', icon: 'chest' },
];
const CAT_ORDER = Object.fromEntries(CATEGORIES.map((c, i) => [c.id, i]));
const CAT_LABEL = Object.fromEntries(CATEGORIES.map((c) => [c.id, c.label]));
const ARMOR_ORDER: ArmorType[] = ['robe', 'light', 'medium', 'heavy'];
const BODY = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet'];
const ACC: Record<string, [string, number]> = { ring: ['Rings', 0], necklace: ['Necklaces', 1], artifact: ['Artifacts', 2] };
const TRAVEL: Record<string, [string, number]> = { belt: ['Belts', 0], backpack: ['Backpacks', 1], mount: ['Mounts', 2] };
// v0.31.7: every tool kind has its own group name (crafting tools all showed as "Tools" in the filter).
const TOOLS: Record<string, [string, number]> = {
  pick: ['Pickaxes', 0], axe: ['Woodaxes', 1], sickle: ['Sickles', 2], fishrod: ['Fishing rods', 3], skinknife: ['Skinning knives', 4],
  hammer: ['Smithing hammers', 5], saw: ['Carpenter\'s saws', 6], knife: ['Tanner\'s knives', 7], needle: ['Tailor\'s needles', 8],
  mortar: ['Mortars and pestles', 9], chisel: ['Gem chisels', 10], rod: ['Enchanter\'s rods', 11], cookpot: ['Chef\'s pots', 12],
};
const SLOT_NAME: Record<string, string> = { head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', legs: 'Legs', feet: 'Feet' };

const mk = (cat: string, sub: string, subLabel: string, subOrder: number): ItemCat => ({
  cat, catLabel: CAT_LABEL[cat], catOrder: CAT_ORDER[cat], sub, subLabel, subOrder,
});

/** Category and sub-type of an item template. */
export function itemCat(t: ItemTemplate, types: Record<string, WeaponType>): ItemCat {
  if (t.slot === 'weapon') {
    const w = t.wtype ? types[t.wtype] : undefined;
    return mk('weapons', t.wtype ?? 'weapon', w?.name ?? 'Weapons', w ? 1 + ((w as { sort?: number }).sort ?? 0) : 999);
  }
  if (t.slot === 'shield') return mk('shields', Number(t.spikes ?? 0) > 0 ? 'spiked' : 'shield', Number(t.spikes ?? 0) > 0 ? 'Spiked shields' : 'Shields', Number(t.spikes ?? 0) > 0 ? 1 : 0);
  if (BODY.includes(t.slot)) {
    if (t.armor_type) {
      const i = ARMOR_ORDER.indexOf(t.armor_type);
      return mk('armor', t.armor_type, ARMOR_INFO[t.armor_type]?.name ?? t.armor_type, i < 0 ? 9 : i);
    }
    return mk('armor', 'plain_' + t.slot, `${SLOT_NAME[t.slot] ?? t.slot} (no category)`, 10 + BODY.indexOf(t.slot));
  }
  if (t.slot in ACC) return mk('accessories', t.slot, ACC[t.slot][0], ACC[t.slot][1]);
  if (t.slot in TRAVEL) return mk('travel', t.slot, TRAVEL[t.slot][0], TRAVEL[t.slot][1]);
  if (t.slot === 'tool') {
    const k = TOOLS[t.tool_kind ?? ''] ?? ['Tools', 99];
    return mk('tools', t.tool_kind ?? 'tool', k[0], k[1]);
  }
  if (t.slot === 'camp') {  // v0.32.6
    const i = CAMP_KINDS.indexOf((t.camp_kind ?? '') as CampKind);
    return mk('camp', t.camp_kind ?? 'camp', i < 0 ? 'Camp gear' : CAMP_INFO[CAMP_KINDS[i]].name, i < 0 ? 99 : i);
  }
  if (t.slot === 'tome') return mk('tomes', 'tome', 'Tomes', 0);
  return mk('other', t.slot, 'Other', 0);
}

export type SortMode = 'category' | 'newest' | 'oldest' | 'rarity' | 'level' | 'value' | 'name';
export const SORT_MODES: { id: SortMode; label: string }[] = [
  { id: 'category', label: 'By category' },
  { id: 'newest', label: 'Newest first' },
  { id: 'oldest', label: 'Oldest first' },
  { id: 'rarity', label: 'Rarity' },
  { id: 'level', label: 'Level needed' },
  { id: 'value', label: 'Value' },
  { id: 'name', label: 'Name' },
];
export const RARITY_ORDER: Record<string, number> = { trash: 0, common: 1, uncommon: 2, rare: 3, epic: 4, legendary: 5, mythical: 6 };
const QUALITY_ORDER: Record<string, number> = { crude: 0, normal: 1, fine: 2, superior: 3, masterwork: 4 };

/** What sorting needs from a row (inventory entries, auction lots, enchant targets...). */
export interface Sortable {
  t: ItemTemplate;
  id: number;
  name?: string | null;
  rarity?: string | null;
  quality?: string | null;
  value?: number | null;
  /** v0.10.8: for advanced filters (all optional: lists without them just skip those filters). */
  bonus?: Record<string, number> | null;
  equipped?: boolean;
  locked?: boolean;
  enchanted?: boolean;
  cursed?: boolean;
  broken?: boolean;
  upgrade?: number;
  /** v0.13.1: quality multiplier, for "worse than worn". */
  qm?: number;
}
export const fromEntry = (e: InventoryEntry): Sortable => ({
  t: e.item, id: e.id, name: e.name, rarity: e.rarity, quality: e.quality, value: e.value,
  bonus: e.bonus as Record<string, number>, equipped: e.equipped, locked: !!e.locked, enchanted: e.enchanted, cursed: !!e.curse,
  broken: e.durability !== null && e.durability !== undefined && e.durability <= 0, upgrade: e.upgrade ?? Number(/\+(\d+)$/.exec(e.name ?? '')?.[1] ?? 0),
  qm: e.quality_mult ?? 1,
});

export function compareBy(mode: SortMode, types: Record<string, WeaponType>) {
  const rar = (x: Sortable) => RARITY_ORDER[x.rarity ?? x.t.rarity] ?? 1;
  const name = (x: Sortable) => x.name ?? x.t.name;
  return (a: Sortable, b: Sortable): number => {
    switch (mode) {
      case 'category': {
        const ca = itemCat(a.t, types), cb = itemCat(b.t, types);
        return ca.catOrder - cb.catOrder || ca.subOrder - cb.subOrder || ca.subLabel.localeCompare(cb.subLabel)
          || b.t.min_level - a.t.min_level || rar(b) - rar(a) || b.id - a.id;
      }
      case 'oldest': return a.id - b.id;
      case 'rarity': return rar(b) - rar(a) || (QUALITY_ORDER[b.quality ?? ''] ?? 1) - (QUALITY_ORDER[a.quality ?? ''] ?? 1) || b.id - a.id;
      case 'level': return b.t.min_level - a.t.min_level || b.id - a.id;
      case 'value': return (b.value ?? b.t.value) - (a.value ?? a.t.value) || b.id - a.id;
      case 'name': return name(a).localeCompare(name(b));
      default: return b.id - a.id;
    }
  };
}

export interface Group<T> { key: string; label: string; items: T[] }

/**
 * Sort a list and, in category mode, cut it into labelled groups ("Weapons · Swords").
 * Other modes return a single unlabelled group.
 */
export function sortAndGroup<T>(list: T[], mode: SortMode, get: (x: T) => Sortable, types: Record<string, WeaponType>): Group<T>[] {
  const cmp = compareBy(mode, types);
  const sorted = [...list].sort((a, b) => cmp(get(a), get(b)));
  if (mode !== 'category') return [{ key: 'all', label: '', items: sorted }];
  const out: Group<T>[] = [];
  for (const x of sorted) {
    const c = itemCat(get(x).t, types);
    const key = `${c.cat}:${c.sub}`;
    const last = out[out.length - 1];
    if (last && last.key === key) last.items.push(x);
    else out.push({ key, label: c.catLabel === c.subLabel ? c.catLabel : `${c.catLabel} · ${c.subLabel}`, items: [x] });
  }
  return out;
}

/** A sort choice remembered per list. */
export function savedSort(key: string, fallback: SortMode = 'category'): SortMode {
  const v = localStorage.getItem(`tv-sort-${key}`) as SortMode | null;
  return v && SORT_MODES.some((m) => m.id === v) ? v : fallback;
}
export const saveSort = (key: string, v: SortMode) => localStorage.setItem(`tv-sort-${key}`, v);
