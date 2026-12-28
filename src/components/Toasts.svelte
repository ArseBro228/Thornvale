<script lang="ts">
  // The short messages of login.svelte.ts (toast), over everything else. `top`: how tall the bar at the top of the screen is.
  import { door, toastClock } from '../lib/login.svelte';
  let { top = 0 }: { top?: number } = $props();
  $effect(toastClock);
</script>

<!-- v0.40.3: the two places that are read out stand here from the start; one that comes together with its text is often not read. -->
{#snippet toastOf(kind: 'error' | 'ok')}
  {#if door.toast?.kind === kind}<button class="toast {kind}" style:--header="{top}px" onclick={() => (door.toast = null)} title="Dismiss">{kind === 'error' ? '⚠ ' : ''}{door.toast.text}</button>{/if}
{/snippet}
<div role="status" aria-live="polite">{@render toastOf('ok')}</div>
<div role="alert">{@render toastOf('error')}</div>

<style>
  .toast {
    position: fixed;
    left: 50%;
    bottom: 5rem;
    transform: translateX(-50%);
    background: var(--panel-2);
    border: 1px solid var(--accent);
    padding: 0.6rem 1rem;
    border-radius: 10px;
    /* v0.18.0: above every popup (trade, ring, setups, the full tree), so a refusal is never hidden. */
    z-index: 200;
    max-width: 90vw;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.6);
    min-height: 0; text-align: center; color: inherit; font-size: 0.95rem;
  }
  .toast.error { border: 2px solid var(--bad); color: #f3c2b8; font-weight: 600; }
  /* v0.22.17: on phones the toast sits at the top, clear of the tab bar and of the fight buttons. v0.40.3: under the hero bar, which it covered. */
  @media (max-width: 860px) { .toast { bottom: auto; top: calc(var(--header, 0px) + 0.4rem); width: max-content; max-width: 94vw; } }
</style>
