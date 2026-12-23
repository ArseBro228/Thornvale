<script lang="ts">
  // v0.36.4: the piece on the anvil in the colors of its two materials (lib/forgeart.ts holds the drawings).
  import { inked, mixed } from '../lib/artkit';
  import type { Picture } from '../lib/forgeart';
  interface Props { picture: Picture; body: string; temper?: string | null; /** v0.37.6: the color of its heart */ heart?: string | null; wood?: string; size?: number | null; anvil?: boolean; label?: string; /** v0.39.0: engraving and gilded edges, as on the hero (gearlook: richOf) */ rich?: number }
  let { picture, body, temper = null, heart = null, wood = '#7a5232', size = null, anvil = true, label, rich = 0 }: Props = $props();
  const uid = $props.id();
  const SPARKS = [[62, 96, 15], [334, 72, 18], [352, 214, 12], [44, 236, 13], [286, 318, 10], [118, 34, 11]];
  /** Without a temper the trim is the body's own metal, a little darker. */
  const trim = $derived(temper ?? `color-mix(in srgb, ${body} 72%, #1a1410)`);
</script>

<svg viewBox="0 0 400 400" width={size ?? undefined} height={size ?? undefined} class="fa" role={label ? 'img' : undefined} aria-label={label} aria-hidden={label ? undefined : 'true'} style:--b={body} style:--t={trim} style:--w={wood}>
  {#if anvil}
    <ellipse cx="200" cy="388" rx="150" ry="10" class="shade" />
    <path d="M92 346H318Q300 362 262 364L254 388H152L146 364Q104 362 92 346Z" fill="#2b2623" /><path d="M92 346H318L314 352H98Z" fill="#5c524b" />
  {/if}
  {#if heart}
    <!-- v0.37.6: the heart glows behind the piece, and throws a few sparks. -->
    <defs><radialGradient id="{uid}-h"><stop offset="0" stop-color={heart} stop-opacity="0.75" /><stop offset="0.45" stop-color={heart} stop-opacity="0.3" /><stop offset="1" stop-color={heart} stop-opacity="0" /></radialGradient></defs>
    <circle cx="200" cy={anvil ? 180 : 200} r="195" fill="url(#{uid}-h)" />
    {#if anvil}<g fill={heart}>{#each SPARKS as [x, y, s], i (i)}<path d="M{x} {y - s}L{x + s * 0.4} {y}L{x} {y + s}L{x - s * 0.4} {y}Z" class="spark" style:animation-delay="{i * 0.45}s" />{/each}</g>{/if}
  {/if}
  <g transform={anvil ? 'translate(24 -8) scale(.88)' : undefined}>
    {#if rich > 0}{@html inked(picture, { b: body, t: temper ?? mixed(body, '#1a1410', 0.72), w: wood }, { rich, uid: uid.replace(/\W/g, '') })}
    {:else}<g transform="{picture.fit ? `translate(${picture.fit[0]} ${picture.fit[1]}) scale(${picture.fit[2]}) ` : ''}rotate({picture.tilt} 200 200)">
      {#each picture.shapes as s, i (i)}
        <path d={s.d} transform={s.turn} class={s.fill ? `f-${s.fill.replace('--', 'dd').replace('+', 'l').replace('-', 'd')}` : `l-${s.line!.replace('--', 'dd').replace('+', 'l').replace('-', 'd')}`} stroke-width={s.width} />
      {/each}
    </g>{/if}
  </g>
</svg>

<style>
  .fa { display: block; }
  .shade { fill: rgb(0 0 0 / 0.42); }
  path { transition: fill 0.25s, stroke 0.25s; }
  .spark { animation: spark 2.7s ease-in-out infinite; }
  @keyframes spark { 0%, 100% { opacity: 0.25; } 50% { opacity: 1; } }
  .f-b { fill: var(--b); } .f-bl { fill: color-mix(in srgb, var(--b) 58%, #fff); } .f-bd { fill: color-mix(in srgb, var(--b) 70%, #000); } .f-bdd { fill: color-mix(in srgb, var(--b) 46%, #0b0807); }
  .f-t { fill: var(--t); } .f-tl { fill: color-mix(in srgb, var(--t) 50%, #fff); } .f-td { fill: color-mix(in srgb, var(--t) 74%, #000); }
  .f-w { fill: var(--w); } .f-wl { fill: color-mix(in srgb, var(--w) 72%, #fff); } .f-wd { fill: color-mix(in srgb, var(--w) 62%, #000); }
  .f-k { fill: #120d0a; } .f-c { fill: #e9dcc0; } .f-cd { fill: #b8a988; }
  [class^='l-'] { fill: none; stroke-linecap: round; stroke-linejoin: round; }
  .l-b { stroke: var(--b); } .l-bl { stroke: color-mix(in srgb, var(--b) 52%, #fff); } .l-bd { stroke: color-mix(in srgb, var(--b) 70%, #000); } .l-bdd { stroke: color-mix(in srgb, var(--b) 48%, #000); }
  .l-t { stroke: var(--t); } .l-tl { stroke: color-mix(in srgb, var(--t) 50%, #fff); } .l-td { stroke: color-mix(in srgb, var(--t) 74%, #000); }
  .l-w { stroke: var(--w); } .l-wl { stroke: var(--w); } .l-wd { stroke: color-mix(in srgb, var(--w) 62%, #000); }
  .l-k { stroke: #120d0a; } .l-c { stroke: #e9dcc0; } .l-cd { stroke: #b8a988; }
  @media (prefers-reduced-motion: reduce) { path { transition: none; } .spark { animation: none; } }
</style>
