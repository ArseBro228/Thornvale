<script lang="ts" generics="T">
  // v0.9.9: toolbar for any item list: category chips, type picker, search and sort.
  import { game } from '../lib/game.svelte';
  import { CATEGORIES, RARITY_ORDER, SORT_MODES, itemCat, type SortMode } from '../lib/itemsort';
  import { FILTER_FLAGS, FILTER_STATS, type ItemView } from '../lib/itemview.svelte';
  import { missingReqs, rarityName, SLOT_LABEL } from '../lib/types';
  import type { Snippet } from 'svelte';
  import SlotIcon from './SlotIcon.svelte';

  let { view, items, placeholder = 'Search', modes, extra }: { view: ItemView<T>; items: T[]; placeholder?: string; modes?: SortMode[]; /** more switches at the end of the row */ extra?: Snippet } = $props();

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
  // v0.10.8: advanced filters (multi-select inside each group).
  let open = $state(false);
  $effect(() => { view.heroLevel = game.me?.character.level ?? 999; });
  // v0.13.1: worn gear, duplicates and requirements for the selling flags.
  $effect(() => {
    const me = game.me;
    if (!me) return;
    const worn: Record<string, { atk: number; def: number }> = {};
    const seen = new Map<string, number>();
    for (const e of me.inventory) {
      seen.set(e.item.id, (seen.get(e.item.id) ?? 0) + 1);
      if (!e.equipped) continue;
      const q = e.quality_mult ?? 1, w = (worn[e.item.slot] ??= { atk: 0, def: 0 });
      w.atk = Math.max(w.atk, Math.round(Number(e.item.atk ?? 0) * q));
      w.def = Math.max(w.def, Math.round(Number(e.item.def ?? 0) * q));
    }
    view.hero = {
      worn,
      dupes: new Set([...seen].filter(([, n]) => n > 1).map(([id]) => id)),
      meets: (t) => missingReqs(t, me.stats, me.profs).length === 0,
    };
  });

  const all = $derived(items.map((x) => view.get(x)));
  const rarities = $derived([...new Set(all.map((s) => s.rarity ?? s.t.rarity))].sort((a, b) => (RARITY_ORDER[a] ?? 0) - (RARITY_ORDER[b] ?? 0)));
  const slots = $derived([...new Set(all.map((s) => s.t.slot))].sort((a, b) => (SLOT_LABEL[a as keyof typeof SLOT_LABEL] ?? a).localeCompare(SLOT_LABEL[b as keyof typeof SLOT_LABEL] ?? b)));
  const statsHere = $derived(FILTER_STATS.filter((st) => all.some((s) => Number((s.t as unknown as Record<string, number>)[st.id] ?? 0) > 0 || Number(s.bonus?.[st.id] ?? 0) !== 0)));
  const qualities = $derived([...new Set(all.map((s) => s.quality ?? 'normal'))].sort((a, b) => (QUALITY_ORDER[a] ?? 9) - (QUALITY_ORDER[b] ?? 9)));
  const QUALITY_ORDER: Record<string, number> = { crude: 0, normal: 1, fine: 2, superior: 3, masterwork: 4 };
  const hasValue = $derived(all.some((s) => s.value != null));
  const flagsHere = $derived(FILTER_FLAGS.filter((f) =>
    (f.id !== 'worn' && f.id !== 'bag') || all.some((s) => s.equipped !== undefined)).filter((f) =>
    (f.id !== 'locked' && f.id !== 'unlocked') || all.some((s) => s.locked !== undefined)));
  const shown = $derived(items.filter((x) => view.pass(x, game.weaponTypes)).length);
  const num = (v: string) => (v.trim() === '' ? null : Math.max(1, Math.floor(Number(v)) || 1));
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
    <button class="small fbtn" class:on={view.advCount > 0} class:open aria-expanded={open} onclick={() => (open = !open)} title="Filter by rarity, slot, level, stats and more">
      Filters{view.advCount ? ` (${view.advCount})` : ''} <span aria-hidden="true">{open ? '▴' : '▾'}</span>
    </button>
    <select class="small" aria-label="Sort" value={view.sort} onchange={(e) => view.setSort((e.target as HTMLSelectElement).value as SortMode)}>
      {#each sortList as m (m.id)}<option value={m.id}>{m.label}</option>{/each}
    </select>
    {#if extra}{@render extra()}{/if}
  </div>
  {#if open}
    <div class="adv small">
      <div class="fg"><span class="fl">Rarity</span>
        {#each rarities as r (r)}<button class="chip small {r}" class:active={view.adv.rarity.includes(r)} onclick={() => view.toggle('rarity', r)}>{rarityName(r)}</button>{/each}
      </div>
      {#if slots.length > 1}
      <div class="fg"><span class="fl">Slot</span>
        {#each slots as sl (sl)}<button class="chip small" class:active={view.adv.slot.includes(sl)} onclick={() => view.toggle('slot', sl)}>{SLOT_LABEL[sl as keyof typeof SLOT_LABEL] ?? sl}</button>{/each}
      </div>
      {/if}
      <div class="fg"><span class="fl">Level</span>
        <input type="number" min="1" class="lv" placeholder="from" aria-label="Lowest level needed" value={view.adv.lvMin ?? ''} onchange={(e) => view.setAdv({ ...view.adv, lvMin: num((e.target as HTMLInputElement).value) })} />
        <span class="muted">to</span>
        <input type="number" min="1" class="lv" placeholder="to" aria-label="Highest level needed" value={view.adv.lvMax ?? ''} onchange={(e) => view.setAdv({ ...view.adv, lvMax: num((e.target as HTMLInputElement).value) })} />
      </div>
      {#if qualities.length > 1}
      <div class="fg"><span class="fl">Quality</span>
        {#each qualities as q (q)}<button class="chip small" class:active={view.adv.quality?.includes(q)} onclick={() => view.toggle('quality', q)}>{q[0].toUpperCase() + q.slice(1)}</button>{/each}
      </div>
      {/if}
      {#if hasValue}
      <div class="fg"><span class="fl">Value</span>
        <input type="number" min="1" class="lv" placeholder="from" aria-label="Lowest value in gold" value={view.adv.valMin ?? ''} onchange={(e) => view.setAdv({ ...view.adv, valMin: num((e.target as HTMLInputElement).value) })} />
        <span class="muted">to</span>
        <input type="number" min="1" class="lv" placeholder="to" aria-label="Highest value in gold" value={view.adv.valMax ?? ''} onchange={(e) => view.setAdv({ ...view.adv, valMax: num((e.target as HTMLInputElement).value) })} />
        <span class="muted">gold</span>
      </div>
      {/if}
      {#if statsHere.length}
      <div class="fg"><span class="fl" title="Shows items that have every stat you pick">Has stats</span>
        {#each statsHere as st (st.id)}<button class="chip small" class:active={view.adv.stat.includes(st.id)} onclick={() => view.toggle('stat', st.id)}>{st.label}</button>{/each}
      </div>
      {/if}
      <div class="fg"><span class="fl">Other</span>
        {#each flagsHere as f (f.id)}<button class="chip small" class:active={view.adv.flag.includes(f.id)} title={f.title} onclick={() => view.toggle('flag', f.id)}>{f.label}</button>{/each}
      </div>
      <div class="fg spread"><span class="muted">Showing {shown} of {items.length}. Pick several in a row to see any of them; rows narrow each other down.</span>
        {#if view.advCount}<button class="small" onclick={() => view.clearAdv()}>Clear filters</button>{/if}
      </div>
    </div>
  {/if}
</div>

<style>
  .fbtn { background: transparent; border-style: dashed; }
  .fbtn.on { border-color: var(--accent); color: var(--accent); }
  .fbtn.open { border-style: solid; }
  .adv { display: flex; flex-direction: column; gap: 0.35rem; padding: 0.5rem 0.6rem; border: 1px solid var(--line); border-radius: 8px; background: rgba(0, 0, 0, 0.15); }
  .fg { display: flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; }
  .fl { min-width: 4.8rem; color: var(--muted); }
  .lv { width: 4.5rem; }
  .tools { display: flex; flex-direction: column; gap: 0.35rem; margin: 0.3rem 0; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chip { display: inline-flex; align-items: center; gap: 0.3rem; padding: 0.2rem 0.55rem; border-radius: 999px; min-height: 0; }
  .chip.active { border-color: var(--accent); color: var(--accent); }
  .chip .n { color: var(--muted); font-size: 0.85em; }
  .line { gap: 0.4rem; flex-wrap: wrap; align-items: center; }
  .q { flex: 1; min-width: 8rem; }
</style>
