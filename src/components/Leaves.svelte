<script lang="ts">
  // v0.37.4: what a monster leaves, in small: the marks of its materials, and the names of their kinds.
  import SlotIcon from './SlotIcon.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { spoilsOf } from '../lib/spoils';
  import { game } from '../lib/game.svelte';
  import { RESOURCE_KIND, type Monster } from '../lib/types';
  let { monster }: { monster: Monster } = $props();
  const kinds = $derived([...new Set(spoilsOf(monster).map((x) => game.resources[x.id].kind))]);
</script>

{#if kinds.length}
  <span class="lv small">{#each kinds as k (k)}<span class="k"><i style:color={RESOURCE_TINT[k]}><SlotIcon kind={RESOURCE_GLYPH[k]} size={13} /></i>{RESOURCE_KIND[k]}</span>{/each}</span>
{/if}

<style>
  .lv { display: flex; flex-wrap: wrap; gap: 0 0.6rem; color: var(--muted); }
  .k { display: inline-flex; align-items: center; gap: 0.25rem; }
  i { display: grid; }
</style>
