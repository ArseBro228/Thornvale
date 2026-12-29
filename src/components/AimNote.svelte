<script lang="ts">
  // v0.43.2: what aiming for a rarity gives a piece that is not made yet, in a line or two: the forge's card and All details.
  // The numbers beside it are already those of this rarity (atRarity).
  import { rarityEffect } from '../lib/itemnums';
  import { __t } from '../lib/i18n/index.svelte';
  import type { InventoryEntry } from '../lib/types';

  let { e, short = false }: { e: InventoryEntry; /** the desk of a PC is low: only what the numbers beside it do not say, in one line */ short?: boolean } = $props();
  const fx = $derived(rarityEffect(e));
  const count = $derived(fx.count[0] === fx.count[1] ? String(fx.count[0]) : `${fx.count[0]}–${fx.count[1]}`);
  const pct = (m: number) => Math.round(Math.abs(m - 1) * 100);
  /** The share is there, but every number is too small to show it. */
  const hidden = $derived(fx.base.length > 0 && fx.base.every((c) => Math.abs(c.after - c.before) < 1e-6));
</script>

<p class="an small {fx.rarity}">
  ◆
  {#if e.item.slot === 'tool'}
    {fx.count[1] > 0 ? __t('Work lines at this rarity: {0}.', [count]) : __t('No work lines at this rarity.')}
    {#if fx.strong > 1 && !short}{__t('Lines rolled at this rarity are {0}% stronger.', [pct(fx.strong)])}{/if}
  {:else}
    {#if short || !fx.base.length}{__t('Random bonuses: {0}.', [count])}{#if fx.strong > 1 && !short}{' '}{__t('Lines rolled at this rarity are {0}% stronger.', [pct(fx.strong)])}{/if}
    {:else}{fx.strong > 1 ? __t('Base stats +{0}%, random bonuses: {1}, each {2}% stronger.', [pct(fx.mult), count, pct(fx.strong)]) : __t('Base stats +{0}%, random bonuses: {1}.', [pct(fx.mult), count])}{/if}
    {#if hidden}<span class="muted">(rounding leaves it the same)</span>{/if}
  {/if}
</p>

<style>
  .an { margin: 0; line-height: 1.3; overflow-wrap: anywhere; }
</style>
