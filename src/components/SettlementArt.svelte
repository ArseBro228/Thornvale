<svelte:options namespace="svg" />
<script lang="ts">
  // v0.16.6: the drawing of one guild building on its plot (see lib/plots.ts). Used small on the map
  // and large for the view from inside. Everything is drawn around (0,0); the parent places it.
  import type { Pt } from '../lib/mapgeo';
  import { plotArt, ptsAttr, type PlotInfo } from '../lib/plots';

  let { info, poly, R, detail = false }: { info: PlotInfo; poly: Pt[]; R: number; detail?: boolean } = $props();
  const uid = $props.id();
  const art = $derived(plotArt(info, poly, R, detail));
</script>

<clipPath id="plot-{uid}"><polygon points={ptsAttr(poly)} /></clipPath>
<g clip-path="url(#plot-{uid})" class:resting={info.resting}>
  {#each art.shapes as s, i (i)}
    {#if s.k === 'poly'}
      <polygon points={ptsAttr(s.pts)} fill={s.fill} stroke={s.stroke ?? 'none'} stroke-width={s.sw ?? 0} stroke-dasharray={s.dash} opacity={s.op} stroke-linejoin="round" />
    {:else if s.k === 'rect'}
      <rect x={s.x} y={s.y} width={s.w} height={s.h} rx={s.rx} fill={s.fill} stroke={s.stroke ?? 'none'} stroke-width={s.sw ?? 0} opacity={s.op}
        transform={s.rot ? `rotate(${s.rot} ${s.x + s.w / 2} ${s.y + s.h / 2})` : undefined} />
    {:else if s.k === 'circle'}
      <circle cx={s.x} cy={s.y} r={s.r} fill={s.fill} stroke={s.stroke ?? 'none'} stroke-width={s.sw ?? 0} opacity={s.op} stroke-dasharray={s.dash} />
    {:else}
      <polyline points={ptsAttr(s.pts)} fill="none" stroke={s.stroke} stroke-width={s.sw} stroke-dasharray={s.dash} opacity={s.op}
        stroke-linecap={s.round ? 'round' : 'butt'} stroke-linejoin="round" />
    {/if}
  {/each}
</g>
<polygon points={ptsAttr(poly)} fill="none" stroke={info.color} stroke-width={detail ? R / 45 : R / 22} stroke-opacity="0.9" stroke-linejoin="round" />
{#if detail}
  {#each art.features as f, i (i)}
    <g class="feat" transform="translate({f.x} {f.y})">
      <text class="fname" style="font-size:{R / 13}px;stroke-width:{R / 34}px">{f.name}</text>
      {#if f.note}<text class="fnote" y={R / 12} style="font-size:{R / 17}px;stroke-width:{R / 40}px">{f.note}</text>{/if}
    </g>
  {/each}
{/if}

<style>
  .resting { filter: saturate(0.45) brightness(0.85); }
  .feat text { text-anchor: middle; paint-order: stroke; stroke: #f3e6c4; pointer-events: none; font-family: Georgia, serif; }
  .fname { fill: #2b1d10; font-weight: 700; }
  .fnote { fill: #5b4630; }
</style>
