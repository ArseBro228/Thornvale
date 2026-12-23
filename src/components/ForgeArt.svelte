<script lang="ts">
  // v0.36.4: the piece on the anvil in the colors of its two materials (lib/forgeart.ts holds the drawings).
  import type { Picture } from '../lib/forgeart';
  interface Props { picture: Picture; body: string; temper?: string | null; wood?: string; size?: number | null; anvil?: boolean; label?: string }
  let { picture, body, temper = null, wood = '#7a5232', size = null, anvil = true, label }: Props = $props();
  /** Without a temper the trim is the body's own metal, a little darker. */
  const trim = $derived(temper ?? `color-mix(in srgb, ${body} 72%, #1a1410)`);
</script>

<svg viewBox="0 0 400 400" width={size ?? undefined} height={size ?? undefined} class="fa" role={label ? 'img' : undefined} aria-label={label} aria-hidden={label ? undefined : 'true'} style:--b={body} style:--t={trim} style:--w={wood}>
  {#if anvil}
    <ellipse cx="200" cy="388" rx="150" ry="10" class="shade" />
    <path d="M92 346H318Q300 362 262 364L254 388H152L146 364Q104 362 92 346Z" fill="#2b2623" /><path d="M92 346H318L314 352H98Z" fill="#5c524b" />
  {/if}
  <g transform={anvil ? 'translate(24 -8) scale(.88)' : undefined}>
    <g transform="rotate({picture.tilt} 200 200)">
      {#each picture.shapes as s, i (i)}
        <path d={s.d} transform={s.turn} class={s.fill ? `f-${s.fill.replace('--', 'dd').replace('+', 'l').replace('-', 'd')}` : `l-${s.line!.replace('--', 'dd').replace('+', 'l').replace('-', 'd')}`} stroke-width={s.width} />
      {/each}
    </g>
  </g>
</svg>

<style>
  .fa { display: block; }
  .shade { fill: rgb(0 0 0 / 0.42); }
  path { transition: fill 0.25s, stroke 0.25s; }
  .f-b { fill: var(--b); } .f-bl { fill: color-mix(in srgb, var(--b) 58%, #fff); } .f-bd { fill: color-mix(in srgb, var(--b) 70%, #000); } .f-bdd { fill: color-mix(in srgb, var(--b) 46%, #0b0807); }
  .f-t { fill: var(--t); } .f-tl { fill: color-mix(in srgb, var(--t) 50%, #fff); } .f-td { fill: color-mix(in srgb, var(--t) 74%, #000); }
  .f-w { fill: var(--w); } .f-wl { fill: color-mix(in srgb, var(--w) 72%, #fff); } .f-wd { fill: color-mix(in srgb, var(--w) 62%, #000); }
  .f-k { fill: #120d0a; } .f-c { fill: #e9dcc0; } .f-cd { fill: #b8a988; }
  [class^='l-'] { fill: none; stroke-linecap: round; stroke-linejoin: round; }
  .l-b { stroke: var(--b); } .l-bl { stroke: color-mix(in srgb, var(--b) 52%, #fff); } .l-bd { stroke: color-mix(in srgb, var(--b) 70%, #000); } .l-bdd { stroke: color-mix(in srgb, var(--b) 48%, #000); }
  .l-t { stroke: var(--t); } .l-tl { stroke: color-mix(in srgb, var(--t) 50%, #fff); } .l-td { stroke: color-mix(in srgb, var(--t) 74%, #000); }
  .l-w { stroke: var(--w); } .l-wl { stroke: var(--w); } .l-wd { stroke: color-mix(in srgb, var(--w) 62%, #000); }
  .l-k { stroke: #120d0a; } .l-c { stroke: #e9dcc0; } .l-cd { stroke: #b8a988; }
  @media (prefers-reduced-motion: reduce) { path { transition: none; } }
</style>
