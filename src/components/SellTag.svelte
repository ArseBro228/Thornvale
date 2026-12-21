<script lang="ts">
  // v0.31.3: the coin mark. It stands wherever a place is listed and says "you can sell here", and what.
  // One look and one wording for city buildings, the map and the lists of places.
  import type { SellsWhat } from '../lib/city.svelte';
  /** `mark` shows the coin alone (beside a name); otherwise the coin and what the place buys. */
  let { what, mark = false }: { what: SellsWhat; mark?: boolean } = $props();
</script>

{#if what === 'items'}
  <span class="selltag" class:mark title="You can sell here: he buys items, materials and spare consumables for gold"><span class="c" aria-hidden="true">◉</span>{#if !mark}<span class="t">Buys your items</span>{:else}<span class="sr">You can sell here</span>{/if}</span>
{:else if what === 'goods'}
  <span class="selltag" class:mark title="You can sell here: the post buys trade goods, and prices differ from place to place"><span class="c" aria-hidden="true">◉</span>{#if !mark}<span class="t">Buys trade goods</span>{:else}<span class="sr">You can sell here</span>{/if}</span>
{:else}
  <span class="selltag" class:mark title="You can sell here: put items and materials up for other heroes to buy"><span class="c" aria-hidden="true">◉</span>{#if !mark}<span class="t">Sell to other heroes</span>{:else}<span class="sr">You can sell here</span>{/if}</span>
{/if}

<style>
  .selltag { display: inline-flex; align-items: center; gap: 0.25rem; color: var(--accent); font-size: max(0.8rem, var(--fs-min)); line-height: 1.2; text-align: left; }
  .selltag:not(.mark) { align-self: flex-start; padding: 0.05rem 0.45rem 0.05rem 0.35rem; border-radius: 0.7rem;
    border: 1px solid color-mix(in srgb, var(--accent) 55%, transparent); background: color-mix(in srgb, var(--accent) 10%, transparent); }
  .selltag .c { font-size: 0.95em; }
  .selltag.mark .c { font-size: 0.9rem; }
  .sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
</style>
