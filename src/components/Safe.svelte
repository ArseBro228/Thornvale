<script lang="ts">
  // v0.26.2: an error boundary. When something inside fails to draw (bad data, a translation that broke a lookup),
  // only this part shows a short notice with Try again, instead of the whole screen going blank or freezing.
  // v0.39.8: every window has one too (`window`): the notice is then a small window of its own with a Close button, because a
  // crash in a window used to be a tap that did nothing. What cannot be closed for good (a duel, a trade) is tried again
  // some seconds later. And the admins hear of it (lib/report.ts).
  import { holdFocus } from '../lib/modal';
  import type { Snippet } from 'svelte';
  import { report } from '../lib/report';

  let { children, what = '', window: win = false, onclose }: { children: Snippet; what?: string; window?: boolean; onclose?: () => void } = $props();
  let away = $state(false);
  function close(reset: () => void) {
    onclose?.();
    away = true;
    setTimeout(() => { away = false; reset(); }, onclose ? 0 : 15_000);
  }
</script>

{#snippet notice(error: unknown, reset: () => void)}
  <div class="safe-fail" role="alert">
    <p>This part of the screen could not be shown.</p>
    <p class="small muted" data-noi18n>{error instanceof Error ? error.message : String(error)}</p>
    <div class="row">
      <button class="small" onclick={reset}>Try again</button>
      {#if win}<button class="small" onclick={() => close(reset)}>Close</button>{/if}
    </div>
  </div>
{/snippet}

<svelte:boundary onerror={(e) => report('draw', e, what)}>
  {@render children()}
  {#snippet failed(error, reset)}
    {#if win}
      {#if !away}<div class="back" role="presentation">
        <div class="panel win" role="dialog" aria-label="This part of the screen could not be shown." tabindex="-1" {@attach holdFocus} onkeydown={(e) => e.key === 'Escape' && close(reset)}>{@render notice(error, reset)}</div>
      </div>{/if}
    {:else}
      {@render notice(error, reset)}
    {/if}
  {/snippet}
</svelte:boundary>

<style>
  .safe-fail { border: 1px solid #a8452f; background: rgba(168, 69, 47, 0.12); border-radius: 10px; padding: 0.6rem 0.8rem; margin: 0.4rem 0; }
  .safe-fail p { margin: 0 0 0.3rem; }
  .back { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.55); display: grid; place-items: center; z-index: 60; padding: 1rem; }
  .win { width: min(26rem, 100%); }
</style>
