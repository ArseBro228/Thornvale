<script lang="ts">
  // v0.39.3: the sheet of one choice at a workbench on a phone: the piece itself stays in sight above the list, because its numbers change with every tap; the foot leads to the next choice or back to the bench.
  import type { Snippet } from 'svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  let { title, onclose, art, now, info, next = null, onnext, children }:
    { title: string; onclose: () => void; /** the drawing, 58 pixels */ art: Snippet; /** its name and numbers */ now: Snippet; info?: Snippet; /** the name of the next choice */ next?: string | null; onnext?: () => void; children: Snippet } = $props();
</script>

<PhoneSheet {title} {onclose} {info}>
  {#snippet head()}<div class="mini">{@render art()}<div>{@render now()}</div></div>{/snippet}
  {@render children()}
  {#snippet foot()}
    <div class="nav">
      {#if next}<button onclick={() => onnext?.()}>{next} ›</button>{/if}
      <button class="primary" onclick={onclose}>Done</button>
    </div>
  {/snippet}
</PhoneSheet>

<style>
  .mini { display: flex; align-items: center; gap: 0.7rem; min-height: 3.6rem; }
  .mini > div { min-width: 0; overflow-wrap: anywhere; }
  .mini > :global(.fa) { flex: none; }
  .nav { display: flex; gap: 0.6rem; }
  .nav button { flex: 1; min-width: 0; min-height: 3rem; }
</style>
