<script lang="ts">
  // v0.39.3: phones: what the bench does next stands under the thumb and stays there while the page above it scrolls. It belongs last in a PhoneSheet.
  import type { Snippet } from 'svelte';
  let { children }: { children: Snippet } = $props();
</script>

<div class="phone-bar">{@render children()}</div>

<style>
  .phone-bar { position: sticky; bottom: 0; z-index: 3; flex: none; display: grid; gap: 0.45rem; grid-template-columns: minmax(0, 1fr); margin: auto -0.9rem 0; padding: 0.6rem 0.9rem calc(0.7rem + env(safe-area-inset-bottom)); border-top: 1px solid var(--line); background: var(--panel-2); box-shadow: 0 -8px 16px -10px #000; }
  .phone-bar :global(p) { margin: 0; }
</style>
