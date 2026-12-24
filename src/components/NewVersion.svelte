<script lang="ts">
  // v0.15.2: tells a player with an old tab open that a newer release is out. An old page keeps
  // talking to a server that has moved on, which is where "it fixed itself" bug reports came from.
  // v0.39.8: "Later" is for half an hour, and every newer release says so anew: an old page used to be told once. When the
  // server no longer works with this version (play_info: min_client) the bar cannot be put off; it waits for the end of a fight.
  import { onMount } from 'svelte';
  import { fetchNewRelease } from '../lib/pwa.svelte';
  import { game, loadPlayRules } from '../lib/game.svelte';
  import { older } from '../lib/versions';

  const LATER = 30 * 60_000;
  let newer = $state<string | null>(null);
  let until = $state(0);
  let now = $state(Date.now());
  let noticed = __APP_VERSION__ as string;

  const tooOld = $derived(!!game.minClient && older(__APP_VERSION__, game.minClient));
  const show = $derived(tooOld ? game.me?.battle?.status !== 'active' : !!newer && now >= until);

  async function look() {
    now = Date.now();
    if (!import.meta.env.PROD) return;
    try {
      const r = await fetch(`/version.json?t=${Date.now()}`, { cache: 'no-store' });
      if (!r.ok) return;
      const v = (await r.json()) as { version?: string };
      if (v.version && v.version !== noticed && v.version !== __APP_VERSION__) {
        noticed = v.version;
        // v0.25.9: the new release's files start downloading now, so the reload is quick.
        // v0.39.1: a minute after it is out, because a release needs some seconds to reach every server.
        setTimeout(() => { newer = noticed; until = 0; now = Date.now(); fetchNewRelease(); void loadPlayRules(); }, 60_000);
      }
    } catch {
      // Offline, or the file is not there yet: try again later.
    }
  }

  onMount(() => {
    const t = setInterval(look, 5 * 60 * 1000);
    const vis = () => { if (!document.hidden) void look(); };
    document.addEventListener('visibilitychange', vis);
    void look();
    return () => { clearInterval(t); document.removeEventListener('visibilitychange', vis); };
  });
</script>

{#if show}
  <div class="newver" role="status">
    {#if tooOld}
      <span>This page is too old for the server. Reload to go on playing: your hero is safe.</span>
    {:else}
      <span>Thornvale <strong>v{newer}</strong> is out. Reload to play the new version.</span>
    {/if}
    <button class="primary" onclick={() => location.reload()}>Reload</button>
    {#if !tooOld}<button class="link small" onclick={() => (until = Date.now() + LATER)} aria-label="Later">Later</button>{/if}
  </div>
{/if}

<style>
  .newver {
    position: fixed; left: 50%; bottom: 0.8rem; transform: translateX(-50%); z-index: 90;
    display: flex; align-items: center; gap: 0.6rem; flex-wrap: wrap; justify-content: center;
    max-width: calc(100vw - 1.2rem); padding: 0.5rem 0.8rem;
    background: var(--panel, #1d2419); border: 1px solid var(--accent, #c9a227); border-radius: 8px;
    box-shadow: 0 6px 24px rgba(0, 0, 0, 0.5); font-size: 0.9rem;
  }
  @media (max-width: 860px) { .newver { bottom: calc(4.9rem + env(safe-area-inset-bottom)); width: calc(100vw - 1.2rem); } }   /* above the tab bar */
</style>
