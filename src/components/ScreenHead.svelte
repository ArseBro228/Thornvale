<script lang="ts">
  // v0.34.0: the top of a screen, the same everywhere: its painting (whole, never cropped), then its name and one line about it.
  // v0.42.0: from 861 px the painting stands small beside the name and the numbers at the right end, so that the screen itself
  // begins about 200 px from the top. On a phone it stays above the name, over the whole width.
  // One painting on a screen. In a window (which has a frame and a name of its own) say `flat` and leave out `title`.
  import type { Snippet } from 'svelte';
  import ArtSlot from './ArtSlot.svelte';
  import { artUrl } from '../lib/art';
  let { title = '', art, flat = false, sub, info, right, children }:
    { title?: string; art?: string | null; /** no frame: inside a window */ flat?: boolean; /** one line under the name */ sub?: Snippet; /** ⓘ behind the name */ info?: Snippet;
      /** numbers, at the right end */ right?: Snippet; children?: Snippet } = $props();
  const pic = $derived(art && artUrl(art) ? art : null);
</script>

<div class="head" class:pic class:flat>
  {#if pic}<ArtSlot slot={pic} />{/if}
  <div class="panel sh">
    <div class="top">
      <div class="tx">
        {#if title}<h2>{title}{#if info}{@render info()}{/if}</h2>{/if}
        {#if sub}<div class="sub small muted">{@render sub()}{#if info && !title}{@render info()}{/if}</div>{/if}
      </div>
      {#if right}<div class="rt">{@render right()}</div>{/if}
    </div>
    {#if children}<div class="bd stack">{@render children()}</div>{/if}
  </div>
</div>

<style>
  .sh { padding: 0.7rem 0.9rem; }
  .top { display: flex; align-items: center; gap: 0.8rem; min-width: 0; }
  .tx { flex: 1; min-width: 0; }
  h2 { margin: 0; overflow-wrap: anywhere; }
  .rt { flex: none; text-align: right; }
  .bd { margin-top: 0.7rem; }
  .pic > .sh { margin-top: var(--s-3); }
  .flat > .sh { padding: 0; border: 0; background: none; border-radius: 0; }
  @media (min-width: 861px) {
    .pic { display: grid; grid-template-columns: 200px minmax(0, 1fr); gap: var(--s-4); align-items: center; padding: var(--s-3); background: var(--panel); border: 1px solid var(--line); border-radius: var(--r-3); }
    .pic > .sh { margin: 0; padding: 0; border: 0; background: none; border-radius: 0; }
    .pic > :global(.art)::after { display: none; }   /* beside the words it does not fade into them */
    .pic.flat { padding: 0; border: 0; background: none; border-radius: 0; }
  }
</style>
