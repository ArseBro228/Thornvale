<script lang="ts">
  // v0.36.4: is it worth making? What the materials and the fee come to, and what the Junk Dealer pays for a usual one.
  import { worthOf } from '../lib/bench.svelte';
  import { type Recipe } from '../lib/types';
  import NavIcon from './NavIcon.svelte';
  let { r, aim = '', temper = null, heart = null }: { r: Recipe; aim?: string; temper?: string | null; heart?: string | null } = $props();
  const w = $derived(worthOf(r, aim, temper, heart));
</script>

{#if w}
  <span class="small worth" title="Materials at the Junk Dealer's prices, with the fee: {w.cost.toLocaleString()} gold. He pays about {w.pays.toLocaleString()} for a usual one, and more when it comes out better or rarer. Other heroes may pay more at the auction house.{temper || heart ? ' He pays nothing extra for a temper or a heart.' : ''}">
    <NavIcon name="coin" size={14} /><span><span class="muted">worth {w.cost.toLocaleString()}, sells for</span> <strong class:good={w.pays > w.cost}>{w.pays.toLocaleString()}</strong></span></span>
{/if}

<style>
  .worth { display: inline-flex; align-items: center; gap: 0.3em; cursor: help; }
  .worth > :global(.ni) { flex: none; color: var(--accent); }
</style>
