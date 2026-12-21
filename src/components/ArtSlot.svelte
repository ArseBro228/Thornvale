<script lang="ts">
  // v0.28.1: one painted picture slot (see src/lib/art.ts). Draws nothing until the slot's file exists.
  //   banner   - a wide picture at the top of a panel, fading into it at the bottom.
  //   backdrop - fills the screen behind everything, darkened so text on top stays readable.
  import { artUrl } from '../lib/art';

  let { slot, mode = 'banner', alt = '' }: { slot: string; mode?: 'banner' | 'backdrop'; alt?: string } = $props();
  const url = $derived(artUrl(slot));
  let loaded = $state(false);
</script>

{#if url}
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
  .backdrop { position: fixed; inset: 0; z-index: 0; }
  .backdrop::after { content: ''; position: absolute; inset: 0; background: linear-gradient(rgba(20, 18, 15, 0.35), rgba(20, 18, 15, 0.8)); }
  /* Tall screens (phones): the whole picture across the top, fading into the page, never cropped at the sides. */
  @media (max-aspect-ratio: 1/1) {
    .backdrop img { height: auto; }
    .backdrop::after { background: linear-gradient(rgba(20, 18, 15, 0.2), rgba(20, 18, 15, 0.45) 40vw, var(--bg) 56.25vw); }
  }
</style>
