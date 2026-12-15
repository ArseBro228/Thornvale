<script lang="ts">
  // v0.25.1: the latest Auto-Battle drops with what became of each: kept in the bag, dismantled by a rule
  // (🔨), or left on the ground because the bag was full (⤓). Used on the Auto card and in the activity window.
  import { game } from '../lib/game.svelte';
  import { itemGlyph } from '../lib/icons';
  import type { AutoSession } from '../lib/auto.svelte';
  import ItemIcon from './ItemIcon.svelte';

  let { items, max = 8, size = 22 }: { items: AutoSession['items']; max?: number; size?: number } = $props();

  type Fate = 'kept' | 'dismantled' | 'left';
  const fateOf = (it: AutoSession['items'][number]): Fate => it.fate ?? (it.salvaged ? 'dismantled' : 'kept');
  const latest = $derived(items.slice(-max).reverse());
  const n = $derived.by(() => {
    const r = { kept: 0, dismantled: 0, left: 0 };
    for (const it of items) r[fateOf(it)]++;
    return r;
  });
  const last = $derived(items.length ? items[items.length - 1] : null);
  const fateText = (it: AutoSession['items'][number]) => {
    const f = fateOf(it);
    if (f === 'dismantled') return it.rule ? `dismantled by the rule "${it.rule}"` : 'dismantled';
    if (f === 'left') return it.ground ? 'bag full: on the ground here for 30 minutes' : 'bag full: left behind';
    return 'kept in your bag';
  };
</script>

<div class="adrops">
  <div class="icons">
    {#each latest as it, i (i)}
      {@const f = fateOf(it)}
      <span class="ic {f}" title="{it.name}: {fateText(it)}">
        <ItemIcon kind={itemGlyph(game.itemBrief[it.id] ?? { slot: it.slot, name: it.name }, game.weaponTypes)} rarity={it.rarity ?? 'trash'} {size} />
        {#if f === 'dismantled'}<span class="mk" aria-label="dismantled">🔨</span>{:else if f === 'left'}<span class="mk" aria-label="on the ground">⤓</span>{/if}
      </span>
    {/each}
  </div>
  {#if last}
    <div class="small last"><span class="muted">Last drop:</span> <span class={last.rarity ?? ''}>{last.name}</span> <span class="f {fateOf(last)}">· {fateText(last)}</span></div>
  {/if}
  <div class="small counts">
    <span class="kept">✓ {n.kept} kept</span>
    <span class="dismantled">🔨 {n.dismantled} dismantled</span>
    {#if n.left}<span class="left">⤓ {n.left} on the ground</span>{/if}
  </div>
</div>

<style>
  .adrops { display: flex; flex-direction: column; gap: 0.2rem; min-width: 0; }
  .icons { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .ic { position: relative; display: inline-flex; flex: none; }
  .ic.dismantled :global(.tile), .ic.left :global(.tile) { opacity: 0.5; filter: grayscale(0.6); }
  .mk { position: absolute; right: -4px; bottom: -4px; font-size: max(0.7rem, var(--fs-min)); line-height: 1; text-shadow: 0 0 3px #000; }
  .ic.left .mk { color: #d98080; font-weight: 800; }
  .last { overflow-wrap: anywhere; }
  .counts { display: flex; flex-wrap: wrap; gap: 0.2rem 0.7rem; }
  .kept { color: var(--muted); }
  .dismantled, .f.dismantled { color: #e0a35a; }
  .left, .f.left { color: #d98080; }
  .f.kept { color: var(--muted); }
</style>
