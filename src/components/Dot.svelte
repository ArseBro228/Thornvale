<script lang="ts">
  // v0.39.3: the color of a material as a small sign: round for a body, a diamond for a temper, a spark for a heart (as in Swatches.svelte). An empty ring: nothing is picked.
  let { color, kind = 'body' }: { color?: string | null; kind?: 'body' | 'gem' | 'glow' } = $props();
</script>

<i class={kind} class:none={!color} style:--c={color ?? '#4a4038'}></i>

<style>
  i { display: block; width: 1.5rem; height: 1.5rem; border-radius: 50%; background: radial-gradient(circle at 34% 28%, color-mix(in srgb, var(--c) 35%, #fff), var(--c) 48%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0 1px rgb(255 255 255 / 0.24); }
  .gem { width: 1.15rem; height: 1.15rem; border-radius: 3px; transform: rotate(45deg); }
  .glow { width: 1.2rem; height: 1.2rem; background: radial-gradient(circle at 40% 35%, #fff, var(--c) 45%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0.6rem 0.15rem color-mix(in srgb, var(--c) 60%, transparent); }
  i.none { background: none; box-shadow: inset 0 0 0 1.5px var(--muted); }
</style>
