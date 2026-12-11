<script lang="ts">
  // v0.13.1: the admin "Give item" picker: an icon grid with search, slot chips, filters and sorting.
  import ItemIcon from './ItemIcon.svelte';
  import SlotIcon from './SlotIcon.svelte';
  import { itemGlyph } from '../lib/icons';
  import { game } from '../lib/game.svelte';
  import { ARMOR_INFO, PROF_LABEL, rarityName, type ItemTemplate } from '../lib/types';

  let { items, value = $bindable('') }: { items: ItemTemplate[]; value?: string } = $props();

  const CATS: { id: string; label: string; icon: string; slots: string[] }[] = [
    { id: 'all', label: 'All', icon: 'artifact', slots: [] },
    { id: 'weapon', label: 'Weapons', icon: 'weapon', slots: ['weapon'] },
    { id: 'shield', label: 'Shields', icon: 'shield', slots: ['shield'] },
    { id: 'head', label: 'Head', icon: 'head', slots: ['head'] },
    { id: 'shoulders', label: 'Shoulders', icon: 'shoulders', slots: ['shoulders'] },
    { id: 'chest', label: 'Chest', icon: 'chest', slots: ['chest'] },
    { id: 'hands', label: 'Hands', icon: 'hands', slots: ['hands'] },
    { id: 'legs', label: 'Legs', icon: 'legs', slots: ['legs'] },
    { id: 'feet', label: 'Feet', icon: 'feet', slots: ['feet'] },
    { id: 'jewel', label: 'Rings & necklaces', icon: 'ring', slots: ['ring', 'necklace'] },
    { id: 'artifact', label: 'Artifacts', icon: 'artifact', slots: ['artifact'] },
    { id: 'belt', label: 'Belts & bags', icon: 'belt', slots: ['belt', 'backpack'] },
    { id: 'tool', label: 'Tools', icon: 'axe', slots: ['tool'] },
    { id: 'arrows', label: 'Arrows', icon: 'arrows', slots: ['arrows'] },
    { id: 'mount', label: 'Horses', icon: 'mount', slots: ['mount'] },
    { id: 'tome', label: 'Tomes', icon: 'grimoire', slots: ['tome'] },
  ];
  const RAR = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'];
  const RANK: Record<string, number> = Object.fromEntries(RAR.map((r, i) => [r, i]));

  let cat = $state('all');
  let q = $state('');
  let kind = $state('');
  let rar = $state<string[]>([]);
  let lvMin = $state<number | null>(null);
  let lvMax = $state<number | null>(null);
  let sort = $state<'level' | 'name' | 'value' | 'rarity' | 'atk' | 'def'>('level');
  let desc = $state(false);
  let limit = $state(120);

  const inCat = (t: ItemTemplate, c: string) => c === 'all' || CATS.find((x) => x.id === c)!.slots.includes(t.slot);
  const counts = $derived(Object.fromEntries(CATS.map((c) => [c.id, items.filter((t) => inCat(t, c.id)).length])));
  /** Weapon / armor / tool kinds present in this category, for the Type filter. */
  const kinds = $derived.by(() => {
    const m = new Map<string, string>();
    for (const t of items) {
      if (!inCat(t, cat)) continue;
      if (t.wtype) m.set('w:' + t.wtype, game.weaponTypes[t.wtype]?.name ?? t.wtype);
      if (t.armor_type) m.set('a:' + t.armor_type, ARMOR_INFO[t.armor_type]?.name ?? t.armor_type);
      if (t.tool_kind) m.set('t:' + t.tool_kind, t.tool_kind);
    }
    return [...m.entries()].sort((a, b) => a[1].localeCompare(b[1]));
  });
  $effect(() => {
    void cat;
    kind = '';
    limit = 120;
  });

  const shown = $derived.by(() => {
    const s = q.trim().toLowerCase();
    const list = items.filter((t) => {
      if (!inCat(t, cat)) return false;
      if (s && !t.name.toLowerCase().includes(s) && !t.id.toLowerCase().includes(s) && !(t.wtype ?? '').includes(s)) return false;
      if (kind) {
        const [k, v] = [kind.slice(0, 1), kind.slice(2)];
        if (k === 'w' && t.wtype !== v) return false;
        if (k === 'a' && t.armor_type !== v) return false;
        if (k === 't' && t.tool_kind !== v) return false;
      }
      if (rar.length && !rar.includes(t.rarity)) return false;
      if (lvMin != null && t.min_level < lvMin) return false;
      if (lvMax != null && t.min_level > lvMax) return false;
      return true;
    });
    const key = (t: ItemTemplate): number | string =>
      sort === 'name' ? t.name : sort === 'value' ? t.value : sort === 'rarity' ? RANK[t.rarity] ?? 0 : sort === 'atk' ? t.atk + (t.spell_power ?? 0) * 100 : sort === 'def' ? t.def : t.min_level;
    list.sort((a, b) => {
      const x = key(a), y = key(b);
      const c = typeof x === 'string' ? x.localeCompare(String(y)) : x - (y as number);
      return (desc ? -c : c) || a.min_level - b.min_level || a.name.localeCompare(b.name);
    });
    return list;
  });
  const picked = $derived(items.find((t) => t.id === value));
  const active = $derived((kind ? 1 : 0) + (rar.length ? 1 : 0) + (lvMin != null ? 1 : 0) + (lvMax != null ? 1 : 0) + (q.trim() ? 1 : 0));
  function clear() { q = ''; kind = ''; rar = []; lvMin = null; lvMax = null; }
  const toggleR = (r: string) => (rar = rar.includes(r) ? rar.filter((x) => x !== r) : [...rar, r]);

  const statLine = (t: ItemTemplate) => {
    const p: string[] = [];
    if (t.atk) p.push(`${t.atk} atk`);
    if (t.def) p.push(`${t.def} armor`);
    if (t.spell_power) p.push(`+${Math.round(t.spell_power * 100)}% spells`);
    for (const [k, n] of [['str', 'Str'], ['agi', 'Agi'], ['intellect', 'Int'], ['vit', 'Vit']] as const) if (t[k]) p.push(`+${t[k]} ${n}`);
    if (t.speed) p.push(`${t.speed > 0 ? '+' : ''}${t.speed} speed`);
    if (t.capacity) p.push(`+${t.capacity} bag`);
    if (t.res_capacity) p.push(`+${t.res_capacity} res.`);
    if (t.mount_speed) p.push(`+${Math.round(t.mount_speed * 100)}% travel`);
    if (t.belt_uses) p.push(`${t.belt_uses} uses/fight`);
    if (t.spikes) p.push(`Spikes ${Math.round(t.spikes * 1000) / 10}%`);
    if (t.ammo) p.push(`${t.ammo} arrows`);
    return p.join(' · ');
  };
  const reqLine = (t: ItemTemplate) => {
    const p = [`lv ${t.min_level}`];
    if (t.req_str) p.push(`${t.req_str} Str`);
    if (t.req_agi) p.push(`${t.req_agi} Agi`);
    if (t.req_int) p.push(`${t.req_int} Int`);
    if (t.prof && t.prof_level) p.push(`${PROF_LABEL[t.prof] ?? t.prof} ${t.prof_level}`);
    return p.join(', ');
  };
  const kindName = (t: ItemTemplate) =>
    t.wtype ? game.weaponTypes[t.wtype]?.name ?? t.wtype : t.armor_type ? ARMOR_INFO[t.armor_type]?.name ?? t.armor_type : t.tool_kind ?? t.slot;
</script>

<div class="picker stack">
  <div class="cats">
    {#each CATS.filter((c) => c.id === 'all' || counts[c.id]) as c (c.id)}
      <button class="chip" class:on={cat === c.id} onclick={() => (cat = c.id)} title={c.label}>
        <SlotIcon kind={c.icon} size={15} /><span>{c.label}</span><span class="n">{counts[c.id]}</span>
      </button>
    {/each}
  </div>
  <div class="row fbar">
    <input type="search" placeholder="Search name or id" bind:value={q} style="flex:2;min-width:10rem" />
    {#if kinds.length > 1}
      <select bind:value={kind} style="flex:1;min-width:8rem">
        <option value="">Any type</option>
        {#each kinds as [k, n] (k)}<option value={k}>{n}</option>{/each}
      </select>
    {/if}
    <label class="small">Lv <input type="number" min="0" max="40" placeholder="from" bind:value={lvMin} style="width:4.2rem" />–<input type="number" min="0" max="40" placeholder="to" bind:value={lvMax} style="width:4.2rem" /></label>
    <select bind:value={sort} title="Sort by">
      <option value="level">Level</option><option value="name">Name</option><option value="rarity">Rarity</option>
      <option value="value">Value</option><option value="atk">Attack / spells</option><option value="def">Armor</option>
    </select>
    <button class="small" onclick={() => (desc = !desc)} title="Flip the order">{desc ? '↓' : '↑'}</button>
  </div>
  <div class="row small">
    {#each RAR as r (r)}<button class="chip r {r}" class:on={rar.includes(r)} onclick={() => toggleR(r)}>{rarityName(r)}</button>{/each}
    <span class="muted grow">{shown.length} of {items.length} items</span>
    {#if active}<button class="link small" onclick={clear}>Clear filters</button>{/if}
  </div>

  <div class="grid">
    {#each shown.slice(0, limit) as t (t.id)}
      <button class="cell" class:sel={value === t.id} onclick={() => (value = t.id)} title="{t.name} · {kindName(t)} · {reqLine(t)}">
        <ItemIcon kind={itemGlyph(t, game.weaponTypes)} rarity={t.rarity} size={34} />
        <span class="nm {t.rarity}">{t.name}</span>
        <span class="lv muted">lv {t.min_level}</span>
      </button>
    {/each}
    {#if shown.length === 0}<p class="muted small">Nothing matches. Try fewer filters.</p>{/if}
  </div>
  {#if shown.length > limit}<button class="small" onclick={() => (limit += 240)}>Show more ({shown.length - limit} left)</button>{/if}

  {#if picked}
    <div class="pick">
      <ItemIcon kind={itemGlyph(picked, game.weaponTypes)} rarity={picked.rarity} size={44} />
      <div class="grow">
        <div><strong class={picked.rarity}>{picked.name}</strong> <span class="muted small">{rarityName(picked.rarity)} · {kindName(picked)} · {picked.value.toLocaleString()}g · <code>{picked.id}</code></span></div>
        <div class="small">{statLine(picked) || 'no base stats'}</div>
        <div class="small muted">Needs {reqLine(picked)}</div>
      </div>
    </div>
  {/if}
</div>

<style>
  .picker { gap: 0.5rem; }
  .cats { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chip { display: inline-flex; align-items: center; gap: 0.3rem; padding: 0.15rem 0.5rem; border-radius: 999px; font-size: 0.8rem; }
  .chip.on { border-color: var(--accent); color: var(--accent); background: rgba(226, 194, 122, 0.08); }
  .chip .n { opacity: 0.6; font-size: 0.72rem; }
  .chip.r { color: var(--rc, inherit); }
  .chip.r.trash { --rc: var(--trash); } .chip.r.common { --rc: var(--common); } .chip.r.uncommon { --rc: var(--uncommon); } .chip.r.rare { --rc: var(--rare); }
  .chip.r.epic { --rc: var(--epic); } .chip.r.legendary { --rc: var(--legendary); } .chip.r.mythical { --rc: var(--mythical); }
  .chip.r.on { border-color: var(--rc); background: color-mix(in srgb, var(--rc) 14%, transparent); }
  .fbar { flex-wrap: wrap; gap: 0.4rem; align-items: center; }
  .grow { flex: 1; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(104px, 1fr)); gap: 0.35rem; max-height: 22rem; overflow: auto; padding: 2px; }
  .cell { display: flex; flex-direction: column; align-items: center; gap: 0.2rem; padding: 0.4rem 0.25rem; text-align: center; min-width: 0; }
  .cell.sel { border-color: var(--accent); box-shadow: 0 0 0 1px var(--accent) inset; background: rgba(226, 194, 122, 0.08); }
  .nm { font-size: 0.74rem; line-height: 1.15; overflow: hidden; display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; }
  .lv { font-size: 0.68rem; }
  .pick { display: flex; gap: 0.6rem; align-items: center; border: 1px solid var(--line); border-radius: 10px; padding: 0.5rem 0.6rem; background: rgba(0, 0, 0, 0.2); }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); }
  .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); }
  code { font-size: 0.72rem; opacity: 0.7; }
</style>
