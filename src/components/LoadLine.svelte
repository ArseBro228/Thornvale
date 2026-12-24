<script lang="ts">
  // v0.39.8: the line that stands where a screen's content will be: "Loading…" while it is on its way, and a way on when it did
  // not come. `of` is the key of its loadInto() (the server function's name), `again` asks once more.
  import type { Snippet } from 'svelte';
  import { trouble } from '../lib/loading.svelte';

  let { of, again, children }: { of: string; again: () => unknown; children?: Snippet } = $props();
  const t = $derived(trouble[of] ?? null);
  function retry() { trouble[of] = null; again(); }
</script>

{#if t?.why === 'no'}
  <p class="small muted">{t.text}</p>
{:else if t?.why === 'old'}
  <p class="small muted">The server has not been updated for this version yet. Try again in a few minutes.</p>
{:else if t}
  <p class="small muted line" role="status">Could not load this. <button class="small" onclick={retry}>Try again</button></p>
{:else}
  <p class="small muted">{#if children}{@render children()}{:else}Loading…{/if}</p>
{/if}

<style>
  p { margin: 0; }
  .line { display: flex; align-items: center; gap: 0.6rem; flex-wrap: wrap; }
</style>
