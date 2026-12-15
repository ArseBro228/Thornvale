<script lang="ts">
  // v0.26.2: an error boundary. When something inside fails to draw (bad data, a translation that broke a lookup),
  // only this part shows a short notice with Try again, instead of the whole screen going blank or freezing.
  import type { Snippet } from 'svelte';

  let { children, what = '' }: { children: Snippet; what?: string } = $props();
  function report(error: unknown) {
    console.error(`[Thornvale] ${what || 'A part of the screen'} failed to draw:`, error);
  }
</script>

<svelte:boundary onerror={report}>
  {@render children()}
  {#snippet failed(error, reset)}
    <div class="safe-fail" role="alert">
      <p>This part of the screen could not be shown.</p>
      <p class="small muted">{error instanceof Error ? error.message : String(error)}</p>
      <button class="small" onclick={reset}>Try again</button>
    </div>
  {/snippet}
</svelte:boundary>

<style>
  .safe-fail { border: 1px solid #a8452f; background: rgba(168, 69, 47, 0.12); border-radius: 10px; padding: 0.6rem 0.8rem; margin: 0.4rem 0; }
  .safe-fail p { margin: 0 0 0.3rem; }
</style>
