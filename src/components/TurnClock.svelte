<script lang="ts">
  // v0.22.24: the turn clock above the fight buttons: a bar that empties over the longest turn, and words that
  // say whether you can act yet and how long is left before instinct takes over.
  import { U } from '../lib/i18n/index.svelte';
  import { clock, turnPhase } from '../lib/turnclock.svelte';

  let { start, now, waiting = false, label = '' }: { start: number; now: number; waiting?: boolean; label?: string } = $props();
  const ph = $derived(turnPhase(start, now));
</script>

<div class="tclock" class:soon={ph.left <= 10} class:last={ph.left <= 5} class:settling={!ph.ready}
  title="A turn lasts at least {clock.min} s and at most {clock.max} s. When the time runs out, your hero acts on instinct with your Auto-Battle settings.">
  <div class="bar" aria-hidden="true">
    <i style:transform="scaleX({ph.frac})"></i>
  </div>
  <span class="tx small">
    {#if !ph.ready}⏱ Get ready… {U(ph.wait, 's')}
    {:else if waiting}⏱ {label || 'Waiting'} · {U(ph.left, 's')}
    {:else}⏱ {label || 'Your move'} · {U(ph.left, 's')}{#if ph.left <= 10}<span class="inst">, then instinct</span>{/if}{/if}
  </span>
</div>

<style>
  .tclock { display: flex; align-items: center; gap: 0.55rem; min-width: 0; }
  .bar { position: relative; flex: 1; height: 6px; border-radius: 3px; background: var(--panel-2); border: 1px solid var(--line); overflow: hidden; }
  /* v0.39.8: a timer bar is squeezed, not made narrower: a new width four times a second lays out and paints the page
     60 times a second for as long as the fight lasts; a transform is moved by the compositor alone. */
  .bar i { position: absolute; inset: 0; background: var(--accent); transform-origin: left; transition: transform 0.25s linear; will-change: transform; }
  .settling .bar i { opacity: 0.55; }
  .soon .bar i { background: #d8a040; }
  .last .bar i { background: var(--bad); }
  .tx { min-width: 0; overflow: hidden; text-overflow: ellipsis; font-variant-numeric: tabular-nums; color: var(--muted); white-space: nowrap; }
  .soon .tx { color: #d8a040; }
  .last .tx { color: var(--bad-text); font-weight: 600; }
</style>
