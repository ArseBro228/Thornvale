<script lang="ts">
  // v0.38.7: a consumable's own picture (its form, the color of the brew and of its herb); the old sign where there is none.
  import { brewLook } from '../lib/brewart';
  import { conIcon } from '../lib/consumables';
  import ForgeArt from './ForgeArt.svelte';
  import ItemIcon from './ItemIcon.svelte';
  let { k, size = 32 }: { k: { id: string; category?: string; slot?: string; bomb_mult?: number }; size?: number } = $props();
  const look = $derived(brewLook(k.id));
</script>

{#if look}<span class="bi" style:width="{size}px" style:height="{size}px"><ForgeArt {...look} {size} anvil={false} /></span>{:else}<ItemIcon kind={conIcon(k)[0]} tint={conIcon(k)[1]} {size} />{/if}

<style>
  .bi { display: inline-block; flex: none; border-radius: 8px; background: #0f0c0a; box-shadow: inset 0 0 0 1px var(--line); }
</style>
