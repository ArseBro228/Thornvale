<script lang="ts" module>
  export interface Swatch {
    id: string;
    color: string | null;
    name: string;
    /** What it does or what it asks for. */
    sub?: string;
    /** Under it, small: how much of it you have. */
    note?: string;
    /** The note in green or red. */
    ok?: boolean;
    title?: string;
    /** Can be picked, but not made yet. */
    dim?: boolean;
  }
</script>

<script lang="ts">
  import { screen } from '../lib/screen.svelte';
  // v0.36.4: materials to pick from, each with its color: round for the body of a piece, a diamond for its temper.
  let { list, value, onpick, label, gem = false, long = false, glow = false }: { list: Swatch[]; value: string; onpick: (id: string) => void; label: string; gem?: boolean; long?: boolean; /** v0.37.6: hearts, a spark instead of a diamond */ glow?: boolean } = $props();
  // v0.39.3: on phones what you can use now comes first, and the rest under a line of its own. The body keeps its order: that is the tiers.
  const parts = $derived(screen.phone && gem && list.some((s) => s.dim) ? [list.filter((s) => !s.dim), list.filter((s) => s.dim)] : [list]);
</script>

<div class="sw" class:gem class:long class:glow role="group" aria-label={label}>
  {#each parts as part, i (i)}
  {#if i}<p class="rest small muted">Not enough material or skill yet</p>{/if}
  {#each part as s (s.id)}
    <button class:on={value === s.id} class:dim={s.dim} aria-pressed={value === s.id} title={s.title} onclick={() => onpick(s.id)} style:--c={s.color ?? '#4a4038'}>
      <i aria-hidden="true" class:none={!s.color}></i>
      <span class="n">{s.name}</span>
      {#if s.sub}<span class="s">{s.sub}</span>{/if}
      {#if s.note}<span class="k" class:good={s.ok === true} class:bad={s.ok === false}>{s.note}</span>{/if}
    </button>
  {/each}
  {/each}
</div>

<style>
  /* Words on a tile stand on its colour, chosen ones on a quarter of it: grey and green are mixed lighter there, so that they can be read on every metal (tests/unit/bench.test.ts). */
  .sw { --quiet: color-mix(in srgb, var(--muted) 40%, var(--text)); --ok: color-mix(in srgb, var(--good) 62%, #fff); --no: color-mix(in srgb, var(--bad-text) 62%, #fff); display: grid; grid-template-columns: repeat(auto-fill, minmax(7.4rem, 1fr)); gap: 0.35rem; }
  .gem { grid-template-columns: repeat(auto-fill, minmax(8.8rem, 1fr)); }
  button {
    display: grid; grid-template-columns: auto minmax(0, 1fr); align-content: start; align-items: center; gap: 0 0.45rem; padding: 0.4rem 0.5rem; min-height: 3rem; text-align: left; line-height: 1.25;
    background: color-mix(in srgb, var(--c) 9%, var(--panel-2)); border: 1px solid color-mix(in srgb, var(--c) 28%, var(--line)); border-radius: 8px; white-space: normal;
  }
  button.on { background: color-mix(in srgb, var(--c) 20%, var(--panel-2)); border-color: color-mix(in srgb, var(--c) 80%, #fff); box-shadow: 0 0 0 1px color-mix(in srgb, var(--c) 80%, #fff); }
  button.dim:not(.on) .n { color: var(--quiet); }
  button.dim:not(.on) i { opacity: 0.6; }
  i { width: 1.05rem; height: 1.05rem; border-radius: 50%; background: radial-gradient(circle at 34% 28%, color-mix(in srgb, var(--c) 35%, #fff), var(--c) 48%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0 1px rgb(255 255 255 / 0.24); }
  .gem i { width: 0.8rem; height: 0.8rem; margin: 0 0.15rem; border-radius: 2px; transform: rotate(45deg); background: linear-gradient(135deg, color-mix(in srgb, var(--c) 45%, #fff), var(--c) 50%, color-mix(in srgb, var(--c) 62%, #000)); }
  .glow i { width: 0.85rem; height: 0.85rem; border-radius: 50%; background: radial-gradient(circle at 40% 35%, #fff, var(--c) 45%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0.5rem 0.1rem color-mix(in srgb, var(--c) 60%, transparent); }
  .glow i.none { background: none; box-shadow: inset 0 0 0 1.5px var(--muted); }
  i.none { background: none; box-shadow: inset 0 0 0 1.5px var(--muted); }
  /* v0.37.2: long names over the whole width, the dot beside the line under them */
  .long .n { grid-area: 1 / 1 / 2 / 3; }
  .long button { column-gap: 0.3rem; padding-inline: 0.4rem; }
  .long i { grid-area: 2 / 1; width: 0.65rem; height: 0.65rem; margin: 0; }
  .long .s { grid-area: 2 / 2; }
  .n { font-weight: 600; font-size: var(--fs-2); overflow-wrap: break-word; }
  .gem .n { font-size: var(--fs-3); }
  .s, .k { grid-column: 1 / -1; font-size: var(--fs-1); color: var(--quiet); overflow-wrap: break-word; }
  .gem .s { color: var(--text); }
  .rest { grid-column: 1 / -1; margin: 0.5rem 0 0; }
  /* v0.39.3: phones: tiers two in a row, everything with a nature of its own one under the other: the name and what it gives on the left, how much of it you have on the right. */
  @media (max-width: 860px) {
    .sw { grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.45rem; }
    .gem { grid-template-columns: minmax(0, 1fr); }
    button { min-height: 3.4rem; padding: 0.5rem 0.65rem; }
    .n { font-size: 0.95rem; }
    .s, .k { font-size: 0.85rem; }
    .gem button { grid-template-columns: auto minmax(0, 1fr) minmax(0, auto); column-gap: 0.65rem; }
    .gem i { grid-area: 1 / 1 / 3 / 2; }
    .gem .n { grid-area: 1 / 2; font-size: 1rem; }
    .gem .s { grid-area: 2 / 2; }
    .gem .k { grid-area: 1 / 3 / 3 / 4; max-width: 7.5rem; text-align: right; }
  }
  .k.good { color: var(--ok); } .k.bad { color: var(--no); }
</style>
