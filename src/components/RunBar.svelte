<script lang="ts">
  /**
   * A bar that fills by itself from one moment to another (ms on the server's clock): a walk, a road, a rest between fights, a building going up.
   * The browser moves it without the page's help. A width that grows with the clock makes the whole page lay itself out again,
   * and with a transition on it 30 to 50 times a second for as long as anything runs.
   */
  import { untrack } from 'svelte';
  import { serverNow } from '../lib/game.svelte';

  let { from, to, high = 6, tone = 'accent' }: { from: number; to: number; /** in pixels */ high?: number; tone?: 'accent' | 'good' } = $props();
  const run = $derived(`animation-duration:${Math.max(1, to - from)}ms;animation-delay:${from - untrack(serverNow)}ms`);
</script>

<!-- A running animation keeps the moment it began: another span is another bar. -->
<div class="bar" style:height="{high}px">{#key run}<div class="run" class:good={tone === 'good'} style={run}></div>{/key}</div>

<style>
  /* In steps of about a pixel: nothing is drawn in between. */
  .run { background: var(--accent); transition: none; animation: run steps(300) both; }
  .run.good { background: var(--good); }
  @keyframes run { from { transform: translateX(-100%); } to { transform: none; } }
  @media (prefers-reduced-motion: reduce) { .run { animation-timing-function: steps(20); } }
</style>
