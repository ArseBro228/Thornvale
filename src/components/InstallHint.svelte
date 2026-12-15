<script lang="ts">
  // v0.25.9: a one-time offer to install the game as an app. It comes once the player has been around for a while
  // (10 minutes after their first visit on this device), never in the first steps, and never again once closed.
  // Settings > App can still install it any time.
  import { onMount } from 'svelte';
  import { app, dismissHint, hintDismissed, installApp, installable } from '../lib/pwa.svelte';

  let { onsteps }: { onsteps: () => void } = $props();

  const FIRST = 'tv-first-visit';
  let ripe = $state(false);
  let closed = $state(hintDismissed());

  onMount(() => {
    let first = Date.now();
    try {
      first = Number(localStorage.getItem(FIRST)) || 0;
      if (!first) localStorage.setItem(FIRST, String((first = Date.now())));
    } catch {
      return;
    }
    const wait = first + 10 * 60_000 - Date.now();
    if (wait <= 0) { ripe = true; return; }
    const t = setTimeout(() => (ripe = true), wait);
    return () => clearTimeout(t);
  });

  function close() {
    closed = true;
    dismissHint();
  }
  async function go() {
    if (app.canInstall) await installApp();
    else onsteps();
    close();
  }
</script>

{#if ripe && !closed && installable()}
  <div class="hint" role="status">
    <span class="txt">
      <strong>Play Thornvale as an app.</strong>
      {#if app.canInstall}
        It opens in its own window, starts faster and keeps more of the game on your device.
      {:else}
        On iPhone and iPad: tap Share, then Add to Home Screen.
      {/if}
    </span>
    <span class="btns">
      <button class="primary" onclick={go}>{app.canInstall ? 'Install' : 'How?'}</button>
      <button class="link small" onclick={close}>Not now</button>
    </span>
  </div>
{/if}

<style>
  .hint {
    position: fixed; left: 50%; bottom: 0.8rem; transform: translateX(-50%); z-index: 20; /* under open windows (24+) and the phone tab bar */
    display: flex; align-items: center; gap: 0.5rem 0.8rem; flex-wrap: wrap; justify-content: center;
    width: max-content; max-width: min(560px, calc(100vw - 1.2rem)); padding: 0.55rem 0.8rem;
    background: var(--panel); border: 1px solid var(--accent); border-radius: 8px;
    box-shadow: 0 6px 24px rgba(0, 0, 0, 0.5); font-size: max(0.9rem, var(--fs-min));
  }
  .txt { flex: 1 1 16rem; min-width: 0; }
  .btns { display: flex; gap: 0.5rem; align-items: center; }
  @media (max-width: 860px) {
    /* Above the phone's tab bar. */
    .hint { bottom: calc(4.9rem + env(safe-area-inset-bottom)); width: calc(100vw - 1.2rem); }
  }
</style>
