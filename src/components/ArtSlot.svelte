<script lang="ts">
  // v0.28.1: one painted picture slot (see src/lib/art.ts). Draws nothing until the slot's file exists.
  //   banner   - a wide picture at the top of a window, fading into it at the bottom.
  //   thumb    - v0.34.0: the whole picture, small, beside a title; a tap shows it large. What most screens use, so the
  //              screen starts with what you came for and not with a picture.
  //   backdrop - fills the screen behind everything, darkened so text on top stays readable.
  import { artUrl } from '../lib/art';

  let { slot, mode = 'banner', alt = '' }: { slot: string; mode?: 'banner' | 'backdrop' | 'thumb'; alt?: string } = $props();
  const url = $derived(artUrl(slot));
  let loaded = $state(false);
  let big = $state<HTMLDialogElement>();
  let shown = $state(false);
  $effect(() => { if (shown) big?.showModal(); });
</script>

{#if url && mode === 'thumb'}
  <button type="button" class="thumb" class:loaded title="See the picture" aria-label="See the picture" onclick={(e) => { e.stopPropagation(); shown = true; }}>
    <img src={url} alt="" decoding="async" onload={() => (loaded = true)} />
  </button>
  {#if shown}
    <!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_noninteractive_element_interactions -->
    <dialog bind:this={big} class="big" aria-label={alt || 'Picture'} onclose={() => (shown = false)} onclick={(e) => { e.stopPropagation(); big?.close(); }}
      onkeydown={(e) => e.stopPropagation()}><img src={url} {alt} /></dialog>
  {/if}
{:else if url}
  <div class="art {mode}" class:loaded aria-hidden={alt ? undefined : 'true'}>
    <img src={url} {alt} decoding="async" onload={() => (loaded = true)} />
  </div>
{/if}

<style>
  .art { overflow: hidden; pointer-events: none; opacity: 0; transition: opacity 0.4s; }
  .art.loaded { opacity: 1; }
  .art img { display: block; width: 100%; height: 100%; object-fit: cover; }
  /* Banners show the whole picture (16:9, never cropped), up to 640 px wide. */
  .banner { position: relative; aspect-ratio: 16 / 9; width: 100%; max-width: 640px; margin: 0 auto; border-radius: 8px; }
  .banner::after { content: ''; position: absolute; inset: 0; background: linear-gradient(to bottom, transparent 70%, var(--panel)); }
  .thumb { flex: none; width: 8.5rem; aspect-ratio: 16 / 9; min-height: 0; padding: 0; overflow: hidden; border-radius: 8px; opacity: 0; transition: opacity 0.3s; }
  .thumb.loaded { opacity: 1; }
  .thumb img { display: block; width: 100%; height: 100%; object-fit: cover; }
  .big { max-width: min(1100px, 100vw); width: 100vw; padding: 0; border: 0; background: none; cursor: zoom-out; }
  .big img { display: block; width: 100%; border-radius: 10px; }
  .big::backdrop { background: rgba(8, 7, 5, 0.85); }
  @media (max-width: 860px) { .thumb { width: 6rem; } .big img { border-radius: 0; } }
  .backdrop { position: fixed; inset: 0; z-index: 0; }
  .backdrop::after { content: ''; position: absolute; inset: 0; background: linear-gradient(rgba(20, 18, 15, 0.35), rgba(20, 18, 15, 0.8)); }
  /* Tall screens (phones): the whole picture across the top, fading into the page, never cropped at the sides. */
  @media (max-aspect-ratio: 1/1) {
    .backdrop img { height: auto; }
    .backdrop::after { background: linear-gradient(rgba(20, 18, 15, 0.2), rgba(20, 18, 15, 0.45) 40vw, var(--bg) 56.25vw); }
  }
</style>
