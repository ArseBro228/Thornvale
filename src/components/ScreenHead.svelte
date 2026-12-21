<script lang="ts">
  // v0.34.0: the top of a screen, the same everywhere: its name, one line about it, and its painting small beside it
  // (whole, never cropped; tap it to see it large) instead of a picture that filled the first screenful.
  import type { Snippet } from 'svelte';
  import ArtSlot from './ArtSlot.svelte';
  let { title, art, sub, info, right, children }:
    { title: string; art?: string | null; sub?: Snippet; info?: Snippet; right?: Snippet; children?: Snippet } = $props();
</script>

<div class="panel sh">
  <div class="top">
    {#if art}<ArtSlot slot={art} mode="thumb" alt={title} />{/if}
    <div class="tx">
      <h2>{title}{#if info}{@render info()}{/if}</h2>
      {#if sub}<div class="sub small muted">{@render sub()}</div>{/if}
    </div>
    {#if right}<div class="rt">{@render right()}</div>{/if}
  </div>
  {#if children}<div class="bd stack">{@render children()}</div>{/if}
</div>

<style>
  .sh { padding: 0.7rem 0.9rem; }
  .top { display: flex; align-items: center; gap: 0.8rem; min-width: 0; }
  .tx { flex: 1; min-width: 0; }
  h2 { margin: 0; overflow-wrap: anywhere; }
  .rt { flex: none; text-align: right; }
  .bd { margin-top: 0.7rem; }
</style>
