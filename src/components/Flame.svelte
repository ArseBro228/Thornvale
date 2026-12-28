<script lang="ts">
  // One ember: burning, or only the outline of one. Used by the panel, its week and the sign on the "Next step" card.
  let { lit = false, size = 22 }: { lit?: boolean; size?: number } = $props();
</script>

<svg class="fl" class:lit width={size} height={size} viewBox="0 0 24 24" aria-hidden="true">
  <path class="out" d="M8.5 14.5A2.5 2.5 0 0 0 11 12c0-1.38-.5-2-1-3-1.07-2.14-.22-4.05 2-6 .5 2.5 2 4.9 4 6.5 2 1.6 3 3.5 3 5.5a7 7 0 1 1-14 0c0-1.15.43-2.29 1-3a2.5 2.5 0 0 0 2.5 2.5z" />
  {#if lit}<path class="in" d="M12.2 13.2c.3 1.5 1.1 2 1.9 2.9.6.7.9 1.4.9 2.1a3 3 0 0 1-6 0c0-.8.3-1.4.8-2 .9-.2 2-1.2 2.4-3z" />{/if}
</svg>

<style>
  .fl { display: block; flex: none; }
  .out { fill: none; stroke: color-mix(in srgb, var(--muted) 70%, transparent); stroke-width: 1.7; stroke-linejoin: round; }
  .lit .out { fill: #e07b2c; stroke: #e07b2c; }
  .in { fill: #ffd98a; }
</style>
