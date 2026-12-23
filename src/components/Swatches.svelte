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
  // v0.36.4: materials to pick from, each with its color: round for the body of a piece, a diamond for its temper.
  let { list, value, onpick, label, gem = false }: { list: Swatch[]; value: string; onpick: (id: string) => void; label: string; gem?: boolean } = $props();
</script>

<div class="sw" class:gem role="group" aria-label={label}>
  {#each list as s (s.id)}
    <button class:on={value === s.id} class:dim={s.dim} aria-pressed={value === s.id} title={s.title} onclick={() => onpick(s.id)} style:--c={s.color ?? '#4a4038'}>
      <i aria-hidden="true" class:none={!s.color}></i>
      <span class="n">{s.name}</span>
      {#if s.sub}<span class="s">{s.sub}</span>{/if}
      {#if s.note}<span class="k" class:good={s.ok === true} class:bad={s.ok === false}>{s.note}</span>{/if}
    </button>
  {/each}
</div>

<style>
  .sw { display: grid; grid-template-columns: repeat(auto-fill, minmax(6.4rem, 1fr)); gap: 0.35rem; }
  .gem { grid-template-columns: repeat(auto-fill, minmax(9.6rem, 1fr)); }
  button {
    display: grid; grid-template-columns: auto minmax(0, 1fr); align-content: start; align-items: center; gap: 0 0.45rem; padding: 0.4rem 0.5rem; min-height: 3rem; text-align: left; line-height: 1.25;
    background: color-mix(in srgb, var(--c) 9%, var(--panel-2)); border: 1px solid color-mix(in srgb, var(--c) 28%, var(--line)); border-radius: 8px; white-space: normal;
  }
  button.on { background: color-mix(in srgb, var(--c) 26%, var(--panel-2)); border-color: color-mix(in srgb, var(--c) 80%, #fff); box-shadow: 0 0 0 1px color-mix(in srgb, var(--c) 80%, #fff); }
  button.dim:not(.on) .n, button.dim:not(.on) i { opacity: 0.6; }
  i { width: 1.05rem; height: 1.05rem; border-radius: 50%; background: radial-gradient(circle at 34% 28%, color-mix(in srgb, var(--c) 35%, #fff), var(--c) 48%, color-mix(in srgb, var(--c) 60%, #000)); box-shadow: 0 0 0 1px rgb(255 255 255 / 0.24); }
  .gem i { width: 0.8rem; height: 0.8rem; margin: 0 0.15rem; border-radius: 2px; transform: rotate(45deg); background: linear-gradient(135deg, color-mix(in srgb, var(--c) 45%, #fff), var(--c) 50%, color-mix(in srgb, var(--c) 62%, #000)); }
  i.none { background: none; box-shadow: inset 0 0 0 1.5px var(--muted); }
  .n { font-weight: 600; font-size: 0.88em; overflow-wrap: break-word; hyphens: auto; }
  .gem .n { font-size: 0.95em; }
  .s, .k { grid-column: 1 / -1; font-size: 0.8em; color: var(--muted); overflow-wrap: anywhere; }
  .gem .s { color: var(--text); }
  .k.good { color: var(--good); } .k.bad { color: var(--bad); }
</style>
