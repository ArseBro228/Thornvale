// v0.9.9: the state behind every item list's toolbar (category, type, search, sort).
// One ItemView per list; ItemTools.svelte draws its controls. Choices are remembered per list.
import { compareBy, itemCat, savedSort, saveSort, type Group, type SortMode, type Sortable } from './itemsort';
import type { WeaponType } from './types';

export class ItemView<T> {
  sort = $state<SortMode>('category');
  cat = $state('all');
  sub = $state('all');
  query = $state('');

  constructor(
    public key: string,
    public get: (x: T) => Sortable,
    /** Extra searchable text for a row (rarity, slot...). */
    public text: (x: T) => string = () => '',
    fallback: SortMode = 'category',
  ) {
    this.sort = savedSort(key, fallback);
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
    const q = this.query.trim().toLowerCase();
    if (q && !`${s.name ?? s.t.name} ${s.rarity ?? s.t.rarity} ${this.text(x)}`.toLowerCase().includes(q)) return false;
    return this.extra(x, types);
  }
  /** Overridden by advanced filters (v1.0.x). */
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
