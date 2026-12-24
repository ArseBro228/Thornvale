<script lang="ts">
  // v0.18.1: auto-dismantle is a status strip at the top of the bag; tapping it opens the settings
  // sheet (AutoDismantleSheet). It used to be a long panel under the bag.
  import { game } from '../lib/game.svelte';
  import { DEFAULT_SALVAGE, openSalvage, stripText } from '../lib/autosalv.svelte';

  const cfg = $derived(game.me?.auto_salvage ?? DEFAULT_SALVAGE);
</script>

<button class="strip" class:on={cfg.on} onclick={openSalvage} aria-label="Auto-dismantle settings">
  <span class="ic" aria-hidden="true">🔨</span>
  <span class="tx">
    <span><strong>Auto-dismantle</strong> <span class="st">{cfg.on ? 'ON' : 'OFF'}</span></span>
    <span class="small muted">{cfg.on || cfg.rules.length ? stripText(cfg) : 'Take junk apart the moment it drops'}</span>
  </span>
  <span class="chev" aria-hidden="true">›</span>
</button>

<style>
  .strip { display: flex; align-items: center; gap: 0.7rem; width: 100%; text-align: left; padding: 0.5rem 0.8rem; min-height: 52px; border-radius: 10px; background: var(--panel-2); border: 1px solid var(--line); font: inherit; color: inherit; cursor: pointer; }
  .strip.on { border-color: color-mix(in srgb, var(--good) 55%, var(--line)); }
  .ic { font-size: 1.2rem; }
  .tx { flex: 1; display: flex; flex-direction: column; min-width: 0; }
  .tx .muted { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; overflow: hidden; }
  .st { font-size: max(0.75rem, var(--fs-min)); font-weight: 700; letter-spacing: 0.06em; padding: 0.05rem 0.45rem; border-radius: 999px; background: var(--line); color: var(--muted); }
  .strip.on .st { background: color-mix(in srgb, var(--good) 25%, transparent); color: var(--good); }
  .chev { color: var(--muted); font-size: 1.4rem; }
</style>
