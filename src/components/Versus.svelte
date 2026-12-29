<script lang="ts">
  // v0.42.1: "better or worse than yours" in one line: the numbers that change when you put a piece on, and what they are measured with. For
  // rows of a list (a shop), where the list says what the colours mean; the whole table is ItemCompare. Measured like everywhere (swapOf): a free finger is a gain, a two-handed weapon
  // stands against both hands. Gear only: tools, tomes, arrows and camp gear show nothing.
  import { __t } from '../lib/i18n/index.svelte';
  import { game } from '../lib/game.svelte';
  import { freeWords, isBetter, swapDiff, swapOf, swapWords, wornOf } from '../lib/gearslots';
  import { linesWorth, numRows, numText } from '../lib/itemnums';
  import type { InventoryEntry, ItemTemplate } from '../lib/types';
  /** A real piece, or the plain one of a shop (common, normal make). */
  let { e, item }: { e?: InventoryEntry; item?: ItemTemplate } = $props();
  const x = $derived(e ?? ({ id: -1, equipped: false, item: item!, quality_mult: 1, bonus: {}, durability: null } as unknown as InventoryEntry));
  const on = $derived(wornOf(game.me!.inventory));
  const swap = $derived(swapOf(on, x));
  const lvl = $derived(game.me!.character.level);
  const diff = $derived.by(() => {
    const change = swapDiff(on, x, swap);
    return numRows(change, {}).map((r) => { const d = change[r.key]; return { r, d, up: r.low ? d < 0 : d > 0, w: Math.abs(linesWorth({ [r.key]: d }, lvl)) }; }).sort((p, q) => q.w - p.w);
  });
  /** The two that weigh the most: a row of a list has room for no more, and says how many are left; the card of a piece shows all of them. */
  const SHOWN = 2;
  const words = (p: (typeof diff)[number]) => `${p.r.label} ${p.d > 0 ? '+' : '−'}${numText(p.r, Math.abs(p.d))}`;
  const better = $derived(isBetter(on, x));
  /** What it is measured with: the row has no room for a second name, so it stands in the title. */
  const yours = $derived(swap.also ? __t('Against your {0} and {1} together', [swap.on!.name ?? swap.on!.item.name, swap.also.name ?? swap.also.item.name]) : swap.on ? __t('Against your {0}', [swap.on.name ?? swap.on.item.name]) : '');
</script>

{#if !['tool', 'camp', 'tome', 'arrows', 'holder'].includes(x.item.slot) && swap.at}
  <span class="vs" title={[yours, ...swapWords(on, x, swap)].filter(Boolean).join('. ') || undefined}>
    {#if better}<span class="good" role="img" aria-label={__t('Better than what you wear')}>▲</span>{/if}
    {#if swap.free}<span class="good">{freeWords(on, swap)}</span>
    {:else if !diff.length}<span class="muted">{__t('The same numbers as yours')}</span>
    {:else}
      {#each diff.slice(0, SHOWN) as p (p.r.key)}<span class={p.up ? 'good' : 'bad'}>{words(p)}</span>{/each}
      {#if diff.length > SHOWN}<span class="muted" title={diff.slice(SHOWN).map(words).join(', ')}>{__t('and {0} more', [diff.length - SHOWN])}</span>{/if}
    {/if}
  </span>
{/if}

<style>
  .vs { display: flex; flex-wrap: wrap; gap: 0 0.5rem; line-height: 1.35; font-variant-numeric: tabular-nums; }
</style>
