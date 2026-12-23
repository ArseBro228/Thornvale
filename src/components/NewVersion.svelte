<script lang="ts">
  // v0.15.2: tells a player with an old tab open that a newer release is out. An old page keeps
  // talking to a server that has moved on, which is where "it fixed itself" bug reports came from.
  import { onMount } from 'svelte';
  import { fetchNewRelease } from '../lib/pwa.svelte';

  let newer = $state<string | null>(null);
  let hidden = $state(false);
  let noticed = false;

  async function look() {
    if (newer || noticed || !import.meta.env.PROD) return;
    try {
      const r = await fetch(`/version.json?t=${Date.now()}`, { cache: 'no-store' });
      if (!r.ok) return;
      const v = (await r.json()) as { version?: string };
      if (v.version && v.version !== __APP_VERSION__) {
        noticed = true;
        // v0.25.9: the new release's files start downloading now, so the reload is quick.
        // v0.39.1: a minute after it is out, because a release needs some seconds to reach every server.
        setTimeout(() => { newer = v.version!; fetchNewRelease(); }, 60_000);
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

{#if newer && !hidden}
  <div class="newver" role="status">
    <span>Thornvale <strong>v{newer}</strong> is out. Reload to play the new version.</span>
    <button class="primary" onclick={() => location.reload()}>Reload</button>
    <button class="link small" onclick={() => (hidden = true)} aria-label="Later">Later</button>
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
</style>
