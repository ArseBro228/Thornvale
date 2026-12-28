<script lang="ts">
  // A small picture of an art slot (src/lib/art.ts), or what stands between the tags while the slot has no file.
  import type { Snippet } from 'svelte';
  import { artUrl } from '../lib/art';
  let { art, size = 40, round = false, children }: { /** the slot; not called so, because Svelte keeps that word for itself */ art: string; /** px, both ways */ size?: number; round?: boolean; children?: Snippet } = $props();
  const url = $derived(artUrl(art));
</script>

{#if url}<img src={url} alt="" width={size} height={size} class:round loading="lazy" decoding="async" />{:else}{@render children?.()}{/if}

<style>
  img { display: block; flex: none; object-fit: cover; border-radius: 0.4rem; border: 1px solid color-mix(in srgb, var(--accent) 35%, transparent); }
  .round { border-radius: 50%; }
</style>
