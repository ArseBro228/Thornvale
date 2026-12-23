<script lang="ts">
  /** v0.35.8: what the sea leaves on the beach, one small picture for each. */
  import type { Find } from '../lib/tides';
  let { id, size = 38 }: { id: Find; size?: number } = $props();
</script>

<svg class="find" viewBox="0 0 48 48" width={size} height={size} aria-hidden="true">
  <ellipse cx="24" cy="43" rx="17" ry="3" class="sand" />
  {#if id === 'anchor'}
    <circle cx="24" cy="8" r="3.500" class="iron line" /><path class="iron line" d="M24 12v28M15 18h18M8 28c1 9 8 12 16 12s15-3 16-12M8 28l-3 5M8 28l5 3M40 28l3 5M40 28l-5 3" /><path d="M27 12c7 3 2 9 8 11s4 8 9 8" class="rope" />
  {:else if id === 'barrel'}
    <path class="wood" d="M13 9q11-3 22 0 5 15 0 31-11 3-22 0-5-16 0-31z" /><path class="hoop" d="M12 16q12 3 24 0M12 33q12 3 24 0" /><path class="grain" d="M19 9v31M29 9v31" /><path class="drop" d="M37 26h5v3l-1 3h-2l-1-3" />
  {:else if id === 'bell'}
    <path class="wood" d="M8 6h32v4H8z" /><path class="gold" d="M24 11c9 0 10 9 11 17l4 6H9l4-6c1-8 2-17 11-17z" /><circle class="gold" cx="24" cy="37" r="3.500" /><path class="shine" d="M18 17q-2 5-2 11" />
  {:else if id === 'net'}
    <path class="mesh" d="M6 14q18-8 36 0-1 22-18 27Q7 36 6 14zM13 12q1 17 11 29M24 10v31M35 12q-1 17-11 29M7 21q17 7 34 0M10 30q14 6 28 0" /><circle class="cork" cx="6" cy="14" r="3" /><circle class="cork" cx="24" cy="10" r="3" /><circle class="cork" cx="42" cy="14" r="3" />
  {:else if id === 'chest'}
    <path class="wood" d="M7 22c0-14 34-14 34 0v18H7z" /><path class="hoop" d="M7 22h34M14 13v27M34 13v27" /><path class="gold" d="M20 19h8v9q-4 4-8 0z" /><path class="lock" d="M24 22v3" />
  {:else if id === 'boot'}
    <path class="leather" d="M15 7h14v20c2 4 12 3 13 9v4H15z" /><path class="hoop" d="M15 36h27M15 12h14" /><path class="lace" d="M24 17l6 1M24 21l6 1M25 25l6 1" /><path class="water" d="M20 7q-2-5 1-6M25 7q3-3 1-5" />
  {:else if id === 'bottle'}
    <path class="glass" d="M8 33l19-19 4-1 7-7 4 4-7 7-1 4-19 19q-4 1-7-2t0-5z" /><path class="paper" d="M13 33l13-13 3 3-13 13z" /><path class="cork" d="M38 6l4-3 3 3-3 4z" />
  {:else}
    <path class="wood" d="M10 18h24v22H10z" /><path class="hoop" d="M10 23h24M10 35h24" /><path class="rope" d="M22 18q1-8 9-7t9-5" /><path class="spark" d="M40 6l2-5 1 5 5 1-5 2-1 5-2-5-4-2z" /><path class="drop" d="M15 40v4M26 40v5" />
  {/if}
</svg>

<style>
  .find { display: block; flex: none; }
  .sand { fill: color-mix(in srgb, #d9bd86 45%, transparent); }
  .find path, .find circle { stroke-linecap: round; stroke-linejoin: round; stroke-width: 1.500; stroke: #1d1a15; }
  .find .line { fill: none; stroke: #9fb0bd; stroke-width: 4; }
  .wood { fill: #8d6238; }
  .hoop, .grain { fill: none; stroke: #3c2a18 !important; }
  .grain { opacity: 0.5; }
  .find .hoop { stroke-width: 2.200; }
  .gold { fill: #d8a83c; }
  .shine { fill: none; stroke: #ffe9a8 !important; }
  .find .mesh { fill: color-mix(in srgb, #7c8a5a 22%, transparent); stroke: #a9b584; stroke-width: 1.300; }
  .cork { fill: #c98c4c; }
  .lock, .lace { fill: none; }
  .leather { fill: #6f4a30; }
  .find .lace { stroke: #e6d3a3; }
  .find .water, .find .drop { fill: none; stroke: #6ec3dd; stroke-width: 2; }
  .glass { fill: color-mix(in srgb, #7fd0b0 55%, transparent); }
  .paper { fill: #f0e4c3; }
  .find .rope { fill: none; stroke: #cbb07a; stroke-width: 2.200; }
  .spark { fill: #ffb347; }
</style>
