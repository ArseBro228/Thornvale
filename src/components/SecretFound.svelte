<script lang="ts">
  /** v0.35.7: the hero has found a class that is on no list. Says so once, and leads to its crest on the tree. */
  import { holdFocus } from '../lib/modal';
  import { game } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { crest, freshSecret, sawSecret } from '../lib/secrets.svelte';
  import { CRESTS } from '../lib/crests';
  import { CLASS_COLORS } from '../lib/types';

  const id = $derived(freshSecret());
  // Never in the middle of a fight: it can wait until the hero has put the weapon away.
  const show = $derived(!!id && game.me?.battle?.status !== 'active' && !game.me?.catching_up);
  function look() {
    crest.show = id;
    if (id) sawSecret(id);
    game.perksView = 'perks';
    game.wantTab = 'perks';
  }
</script>

{#if show && id}
  <div class="back" role="presentation">
    <div class="panel box" role="dialog" aria-modal="true" aria-label={__t('Something new stands in your skill tree')} tabindex="-1" {@attach holdFocus} onkeydown={(e) => e.key === 'Escape' && id && sawSecret(id)} style="--c:{CLASS_COLORS[id]}">
      <svg viewBox="0 0 160 110" aria-hidden="true">
        <path class="way" d="M4 92q30-26 52-14t40-10" /><circle class="step" cx="18" cy="83" r="5" /><circle class="step" cx="54" cy="77" r="5" />
        <circle class="halo" cx="112" cy="54" r="48" /><circle class="crest" cx="112" cy="54" r="38" /><svg x="84" y="26" width="56" height="56" viewBox="0 0 100 100"><g class="mark">{@html CRESTS[id]}</g></svg>
      </svg>
      <h2>Something new stands in your skill tree</h2>
      {#if id === 'tidecaller'}<p>The sea has written back. Wet footprints lead away from the last circle of your tree, and a crest stands where they end. The name on it is not on any list in Hearthmoor.</p>
      {:else if id === 'unwritten'}<p>In the middle of your Combo book, where the pages are empty, there was a pen. And in the middle of your skill tree, where there was never anything, a crest stands. The ink on it is not dry yet.</p>
      {:else}<p>Two nodes out there have always led nowhere. Now somebody has put up a crest behind them, and the name on it is not on any list in Hearthmoor.</p>{/if}
      <p class="small muted">Nobody will teach you this class, and nobody will ask you for gold. Walk to the crest, and it is yours if you want it.</p>
      <div class="row">
        <button class="primary" onclick={look}>Show me</button>
        <button onclick={() => id && sawSecret(id)}>Later</button>
      </div>
    </div>
  </div>
{/if}

<style>
  .back { position: fixed; inset: 0; z-index: 70; display: grid; place-items: center; padding: 1rem; background: rgb(0 0 0 / 0.65); }
  .box { max-width: 27rem; display: grid; gap: 0.6rem; justify-items: center; text-align: center; border-color: color-mix(in srgb, var(--c) 55%, transparent); box-shadow: 0 0 40px color-mix(in srgb, var(--c) 25%, transparent); }
  .box h2, .box p { margin: 0; }
  .box > svg { width: 200px; max-width: 70%; overflow: visible; }
  .way { fill: none; stroke: color-mix(in srgb, var(--c) 60%, #000); stroke-width: 4; stroke-dasharray: 2 7; stroke-linecap: round; }
  .step { fill: color-mix(in srgb, var(--c) 45%, #000); stroke: var(--c); stroke-width: 1.500; }
  .halo { fill: color-mix(in srgb, var(--c) 26%, transparent); animation: glow 2.600s ease-in-out infinite; transform-origin: 112px 54px; }
  .crest { fill: color-mix(in srgb, var(--c) 24%, #17140f); stroke: var(--c); stroke-width: 2.500; stroke-linejoin: round; }
  .mark { fill: none; color: color-mix(in srgb, var(--c) 60%, #fff); stroke: currentColor; stroke-width: 4; stroke-linecap: round; stroke-linejoin: round; }
  @keyframes glow { 50% { transform: scale(1.120); opacity: 0.6; } }
  @media (prefers-reduced-motion: reduce) { .halo { animation: none; } }
</style>
