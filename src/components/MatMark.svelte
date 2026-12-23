<script lang="ts">
  // v0.37.6: the small mark beside a material in a list: the coin of its tier, or for a heart, which has no tier, a spark in its color.
  import Metal from './Metal.svelte';
  import { heartOf } from '../lib/hearts';
  let { r }: { r: { id: string; tier: number } } = $props();
  const h = $derived(heartOf(r.id));
</script>

{#if h}<i style:--c={h.color} aria-hidden="true"></i>{:else}<Metal t={r.tier} coin />{/if}

<style>
  i { display: inline-block; width: 0.72em; height: 0.72em; border-radius: 50%; vertical-align: -0.04em; background: radial-gradient(circle at 40% 35%, #fff, var(--c) 45%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0.5em 0.1em color-mix(in srgb, var(--c) 65%, transparent); }
</style>
