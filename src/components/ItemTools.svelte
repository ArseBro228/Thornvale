<script lang="ts" generics="T">
  // v0.9.9: toolbar for any item list: category chips, type picker, search and sort.
  import { game } from '../lib/game.svelte';
  import { CATEGORIES, SORT_MODES, itemCat, type SortMode } from '../lib/itemsort';
  import type { ItemView } from '../lib/itemview.svelte';
  import SlotIcon from './SlotIcon.svelte';

  let { view, items, placeholder = 'Search', modes }: { view: ItemView<T>; items: T[]; placeholder?: string; modes?: SortMode[] } = $props();

  const counts = $derived.by(() => {
    const n: Record<string, number> = {};
    for (const x of items) {
      if (!view.pass(x, game.weaponTypes, true)) continue;
      const c = itemCat(view.get(x).t, game.weaponTypes).cat;
      n[c] = (n[c] ?? 0) + 1;
    }
    return n;
  });
  const total = $derived(Object.values(counts).reduce((a, b) => a + b, 0));
  const subs = $derived.by(() => {
    if (view.cat === 'all') return [];
    const m = new Map<string, { label: string; order: number; n: number }>();
    for (const x of items) {
      const c = itemCat(view.get(x).t, game.weaponTypes);
      if (c.cat !== view.cat) continue;
      const cur = m.get(c.sub) ?? { label: c.subLabel, order: c.subOrder, n: 0 };
      cur.n++;
      m.set(c.sub, cur);
    }
    return [...m.entries()].sort((a, b) => a[1].order - b[1].order || a[1].label.localeCompare(b[1].label));
  });
  const sortList = $derived(modes ? SORT_MODES.filter((m) => modes.includes(m.id)) : SORT_MODES);
</script>

<div class="tools">
  <div class="chips">
    <button class="chip small" class:active={view.cat === 'all'} onclick={() => view.setCat('all')}>All <span class="n">{total}</span></button>
    {#each CATEGORIES as k (k.id)}
      {#if counts[k.id] || view.cat === k.id}
        <button class="chip small" class:active={view.cat === k.id} onclick={() => view.setCat(k.id)} title={k.label}>
          <SlotIcon kind={k.icon} size={15} /><span>{k.label}</span><span class="n">{counts[k.id] ?? 0}</span>
        </button>
      {/if}
    {/each}
  </div>
  <div class="row line">
    {#if subs.length > 1}
      <select class="small" aria-label="Type" value={view.sub} onchange={(e) => (view.sub = (e.target as HTMLSelectElement).value)}>
        <option value="all">Every type</option>
        {#each subs as [id, s] (id)}<option value={id}>{s.label} ({s.n})</option>{/each}
      </select>
    {/if}
    <input type="search" class="q" {placeholder} aria-label={placeholder} bind:value={view.query} />
    <select class="small" aria-label="Sort" value={view.sort} onchange={(e) => view.setSort((e.target as HTMLSelectElement).value as SortMode)}>
      {#each sortList as m (m.id)}<option value={m.id}>{m.label}</option>{/each}
    </select>
  </div>
</div>

<style>
  .tools { display: flex; flex-direction: column; gap: 0.35rem; margin: 0.3rem 0; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chip { display: inline-flex; align-items: center; gap: 0.3rem; padding: 0.2rem 0.55rem; border-radius: 999px; min-height: 0; }
  .chip.active { border-color: var(--accent); color: var(--accent); }
  .chip .n { color: var(--muted); font-size: 0.85em; }
  .line { gap: 0.4rem; flex-wrap: wrap; align-items: center; }
  .q { flex: 1; min-width: 8rem; }
</style>
