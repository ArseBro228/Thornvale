<script lang="ts">
  // v0.28.1: one painted picture slot (see src/lib/art.ts): a wide picture at the top of a panel, fading into it at the bottom.
  // Draws nothing until the slot's file exists.
  import { artUrl } from '../lib/art';

  let { slot, alt = '', top = false }: { slot: string; alt?: string; /** v0.42.7: only the upper part, for a picture whose foot is bare paper */ top?: boolean } = $props();
  const url = $derived(artUrl(slot));
  let loaded = $state(false);
</script>

{#if url}
  <div class="art banner" class:loaded class:top aria-hidden={alt ? undefined : 'true'}>
    <img src={url} {alt} decoding="async" onload={() => (loaded = true)} />
  </div>
{/if}

<style>
  /* The whole picture (16:9, never cropped), up to 640 px wide. */
  .art { position: relative; overflow: hidden; pointer-events: none; opacity: 0; transition: opacity 0.4s; aspect-ratio: 16 / 9; width: 100%; max-width: 640px; margin: 0 auto; border-radius: 8px; }
  .art.loaded { opacity: 1; }
  .art img { display: block; width: 100%; height: 100%; object-fit: cover; }
  .art.top { aspect-ratio: 16 / 6.4; margin-top: var(--s-2); }
  .art.top img { object-position: top; }
  .art::after { content: ''; position: absolute; inset: 0; background: linear-gradient(to bottom, transparent 70%, var(--panel)); }
</style>
