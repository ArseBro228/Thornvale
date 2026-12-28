// v0.9.9: the state behind every item list's toolbar (category, type, search, sort).
// One ItemView per list; ItemTools.svelte draws its controls. Choices are remembered per list.
import { store } from './store';
import { compareBy, itemCat, savedSort, saveSort, type Group, type SortMode, type Sortable } from './itemsort';
import { BONUS_INFO, rarityName, type WeaponType } from './types';

/** v0.10.8: advanced filters, every group multi-select (Arsen's update 6, point 13). */
export interface AdvFilter {
  rarity: string[];
  slot: string[];
  stat: string[];
  flag: string[];
  lvMin: number | null;
  lvMax: number | null;
  /** v0.13.1: quality (crude, normal, fine, masterwork...) and value range in gold. */
  quality: string[];
  valMin: number | null;
  valMax: number | null;
}
export const emptyFilter = (): AdvFilter => ({ rarity: [], slot: [], stat: [], flag: [], lvMin: null, lvMax: null, quality: [], valMin: null, valMax: null });
/** v0.13.1: what the toolbar knows about the hero, for the selling flags. */
export interface HeroCtx {
  /** Best attack/armor worn per template slot. */
  worn: Record<string, { atk: number; def: number }>;
  /** Template ids you hold more than one of. */
  dupes: Set<string>;
  /** Does the hero meet every requirement of this template? */
  meets: (t: import('./types').ItemTemplate) => boolean;
}

/** Stats an item can have: from the template or rolled/enchanted/runed bonus. */
export const FILTER_STATS: { id: string; label: string }[] = [
  { id: 'atk', label: 'Attack' }, { id: 'def', label: 'Armor' }, { id: 'str', label: 'Strength' }, { id: 'agi', label: 'Agility' },
  { id: 'intellect', label: 'Intellect' }, { id: 'vit', label: 'Vitality' }, { id: 'dex', label: 'Dexterity' }, { id: 'spirit', label: 'Spirit' }, { id: 'resolve', label: 'Resolve' }, { id: 'hp_pct', label: 'HP %' }, { id: 'crit', label: 'Crit' },
  { id: 'dodge', label: 'Dodge' }, { id: 'speed', label: 'Speed' }, { id: 'double', label: 'Double strike' }, { id: 'lifesteal', label: 'Lifesteal' },
  { id: 'spikes', label: 'Spikes' }, { id: 'spell_power', label: 'Spell power' },
  // v0.14.0: the newer enchantment lines.
  ...(['mana', 'acc', 'pen', 'spen', 'block', 'tenacity', 'regen', 'mregen', 'heal_pow', 'crit_dmg', 'first_strike', 'thorns', 'boss_pct', 'xp_pct', 'gold_pct', 'loot_pct', 'pet'] as const)
    .map((id) => ({ id, label: BONUS_INFO[id].label })),
  // v0.34.8: living lines.
  ...(['combo:dmg', 'hi:dmg', 'lo:dmg', 'broke:dmg', 'state:dmg', 'night:dmg', 'day:taken', 'hurt:taken', 'full:taken', 'start:shield', 'ans:pow', 'combo:mana', 'kill:heal', 'broke:heal'] as const)
    .map((id) => ({ id, label: BONUS_INFO[id].label })),
  // v0.31.8: work lines on tools and jewelry.
  ...(['w_speed', 'w_yield', 'w_finesse', 'w_steady', 'w_thrift', 'w_learn', 'wg_speed', 'wg_yield', 'wc_speed', 'wc_yield', 'wc_thrift', 'wa_speed', 'wa_yield', 'wa_learn'] as const).map((id) => ({ id, label: BONUS_INFO[id].label })),
];
export const FILTER_FLAGS: { id: string; label: string; title: string }[] = [
  { id: 'wearable', label: 'Can wear now', title: 'Your level is high enough' },
  { id: 'worn', label: 'Worn', title: 'Equipped right now' },
  { id: 'bag', label: 'In the bag', title: 'Not equipped' },
  { id: 'bonus', label: 'Has bonuses', title: 'At least one rolled, enchanted or rune bonus' },
  { id: 'nobonus', label: 'No bonuses', title: 'Plain items' },
  { id: 'enchanted', label: 'Enchanted', title: 'Carries an enchant' },
  { id: 'upgraded', label: 'Upgraded', title: 'Upgraded at the Enhancement Center (+1 or more)' },
  { id: 'locked', label: 'Locked', title: 'Locked against selling' },
  { id: 'unlocked', label: 'Not locked', title: 'Can be sold' },
  { id: 'cursed', label: 'Known curse', title: 'A curse you found out about' },
  { id: 'broken', label: 'Broken', title: 'Needs a repair' },
  { id: 'worse', label: 'Worse than worn', title: 'Less attack and armor than the best piece you wear in that slot' },
  { id: 'cantwear', label: "Can't wear", title: 'Your level, attributes or proficiency are too low for it' },
  { id: 'dupe', label: 'Duplicates', title: 'You carry more than one of this item' },
];
const TEMPLATE_STAT: Record<string, keyof import('./types').ItemTemplate> = {
  atk: 'atk', def: 'def', str: 'str', agi: 'agi', intellect: 'intellect', vit: 'vit', dex: 'dex', spirit: 'spirit', resolve: 'resolve', spikes: 'spikes', spell_power: 'spell_power',
};
function loadFilter(key: string): AdvFilter {
  return { ...emptyFilter(), ...store.json<object>(`tv-filter-${key}`, {}) };
}

export class ItemView<T> {
  sort = $state<SortMode>('category');
  cat = $state('all');
  sub = $state('all');
  query = $state('');
  adv = $state<AdvFilter>(emptyFilter());
  /** Hero level for "Can wear now" (set by the toolbar). */
  heroLevel = $state(999);
  /** v0.13.1: set by the toolbar (worn gear, duplicates, requirements). */
  hero = $state<HeroCtx | null>(null);

  constructor(
    public key: string,
    public get: (x: T) => Sortable,
    /** Extra searchable text for a row (rarity, slot...). */
    public text: (x: T) => string = () => '',
    fallback: SortMode = 'category',
  ) {
    this.sort = savedSort(key, fallback);
    this.adv = loadFilter(key);
  }

  /** How many advanced filter choices are on. */
  get advCount() {
    const a = this.adv;
    return a.rarity.length + a.slot.length + a.stat.length + a.flag.length + (a.lvMin !== null ? 1 : 0) + (a.lvMax !== null ? 1 : 0) +
      (a.quality?.length ?? 0) + (a.valMin != null ? 1 : 0) + (a.valMax != null ? 1 : 0);
  }
  setAdv(a: AdvFilter) {
    this.adv = a;
    store.setJson(`tv-filter-${this.key}`, a);
  }
  toggle(group: 'rarity' | 'slot' | 'stat' | 'flag' | 'quality', id: string) {
    const cur = this.adv[group] ?? [];
    this.setAdv({ ...this.adv, [group]: cur.includes(id) ? cur.filter((x) => x !== id) : [...cur, id] });
  }
  clearAdv() { this.setAdv(emptyFilter()); }

  /** The advanced filters: OR inside a group (any picked rarity), AND between groups; stats need all picked. */
  advPass(s: Sortable): boolean {
    const a = this.adv;
    if (a.rarity.length && !a.rarity.includes(s.rarity ?? s.t.rarity)) return false;
    if (a.slot.length && !a.slot.includes(s.t.slot)) return false;
    const lv = s.t.min_level ?? 1;
    if (a.lvMin !== null && lv < a.lvMin) return false;
    if (a.lvMax !== null && lv > a.lvMax) return false;
    if (a.quality?.length && !a.quality.includes(s.quality ?? 'normal')) return false;
    if (a.valMin != null && (s.value ?? 0) < a.valMin) return false;
    if (a.valMax != null && (s.value ?? 0) > a.valMax) return false;
    for (const st of a.stat) {
      const tk = TEMPLATE_STAT[st];
      const base = tk ? Number(s.t[tk] ?? 0) : 0;
      if (!(base > 0 || Number(s.bonus?.[st] ?? 0) !== 0)) return false;
    }
    if (a.flag.length) {
      const hasBonus = Object.values(s.bonus ?? {}).some((v) => Number(v) !== 0);
      const f: Record<string, boolean | undefined> = {
        wearable: lv <= this.heroLevel, worn: s.equipped, bag: s.equipped === undefined ? undefined : !s.equipped,
        bonus: hasBonus, nobonus: !hasBonus, enchanted: s.enchanted, upgraded: (s.upgrade ?? 0) > 0,
        locked: s.locked, unlocked: s.locked === undefined ? undefined : !s.locked, cursed: s.cursed, broken: s.broken,
      };
      const h = this.hero;
      if (h) {
        const w = h.worn[s.t.slot];
        const qm = s.qm ?? 1;
        const atk = Math.round(Number(s.t.atk ?? 0) * qm), def = Math.round(Number(s.t.def ?? 0) * qm);
        f.worse = !!w && !s.equipped && (atk > 0 || def > 0) && atk <= w.atk && def <= w.def && (atk < w.atk || def < w.def);
        f.cantwear = !h.meets(s.t) || lv > this.heroLevel;
        f.dupe = h.dupes.has(s.t.id);
      }
      // Worn/bag and locked/unlocked are pairs: picking both means either.
      const pairs = [['worn', 'bag'], ['locked', 'unlocked'], ['bonus', 'nobonus']];
      for (const id of a.flag) {
        const pair = pairs.find((p) => p.includes(id));
        if (pair && pair.every((p) => a.flag.includes(p))) continue;
        if (f[id] === false) return false;
      }
    }
    return true;
  }

  setSort(m: SortMode) {
    this.sort = m;
    saveSort(this.key, m);
  }
  setCat(c: string) {
    this.cat = c;
    this.sub = 'all';
  }

  /** Does a row pass the category, type and search? (Advanced filters hook in here too.) */
  pass(x: T, types: Record<string, WeaponType>, skipCat = false): boolean {
    const s = this.get(x);
    if (!skipCat && this.cat !== 'all') {
      const c = itemCat(s.t, types);
      if (c.cat !== this.cat) return false;
      if (this.sub !== 'all' && c.sub !== this.sub) return false;
    }
    const q = this.query.trim().toLowerCase(), r = s.rarity ?? s.t.rarity;
    // v0.42.5: in another language a piece is found by its own name there and by the English one.
    if (q && !`${s.name ?? s.t.name} ${s.t.name_en ?? ''} ${rarityName(r)} ${r} ${this.text(x)}`.toLowerCase().includes(q)) return false;
    return this.advPass(s) && this.extra(x, types);
  }
  /** Per-list extra filter hook. */
  extra(_x: T, _types: Record<string, WeaponType>): boolean {
    return true;
  }

  apply(list: T[], types: Record<string, WeaponType>): Group<T>[] {
    const cmp = compareBy(this.sort, types);
    const rows = list.filter((x) => this.pass(x, types)).sort((a, b) => cmp(this.get(a), this.get(b)));
    if (this.sort !== 'category') return rows.length ? [{ key: 'all', label: '', items: rows }] : [];
    const out: Group<T>[] = [];
    for (const x of rows) {
      const c = itemCat(this.get(x).t, types);
      const key = `${c.cat}:${c.sub}`;
      const last = out[out.length - 1];
      if (last && last.key === key) last.items.push(x);
      else out.push({ key, label: c.catLabel === c.subLabel ? c.catLabel : `${c.catLabel} · ${c.subLabel}`, items: [x] });
    }
    return out;
  }
}
