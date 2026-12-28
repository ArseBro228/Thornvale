<script lang="ts">
  // v0.36.5: a small drawing of a house by its size: the same street, the house grows. `ghost` = one you do not have yet.
  // The painting house-<size> takes its place as soon as it is there.
  import { artUrl } from '../lib/art';
  let { size, ghost = false, building = false, width = 120, near = false }: { size: number; ghost?: boolean; building?: boolean; width?: number; /** drawn close up, for a house on its own (the default keeps every size to one scale) */ near?: boolean } = $props();
  const n = $derived(Math.max(1, Math.min(5, size)));
  type Block = { x: number; w: number; h: number; roof: number; wall: string; tile: string; win: [number, number][]; door?: number };
  const TIMBER = '#8d6a46', PLASTER = '#c9b48a', STONE = '#8b8578', FINE = '#a59a86', RED = '#8a4030', SLATE = '#4a5663', MOSS = '#5e6b42';
  const HOUSES: Block[][] = [
    [{ x: 40, w: 40, h: 20, roof: 18, wall: TIMBER, tile: MOSS, win: [[50, 11]], door: 66 }],
    [{ x: 38, w: 40, h: 38, roof: 17, wall: PLASTER, tile: RED, win: [[47, 27], [63, 27], [47, 11]], door: 64 }],
    [{ x: 66, w: 26, h: 24, roof: 12, wall: STONE, tile: SLATE, win: [[75, 12]] },
      { x: 28, w: 42, h: 40, roof: 19, wall: STONE, tile: RED, win: [[37, 28], [54, 28], [37, 12]], door: 54 }],
    [{ x: 12, w: 28, h: 30, roof: 14, wall: FINE, tile: SLATE, win: [[20, 19], [30, 19]] }, { x: 80, w: 28, h: 30, roof: 14, wall: FINE, tile: SLATE, win: [[86, 19], [97, 19]] },
      { x: 36, w: 48, h: 44, roof: 18, wall: PLASTER, tile: RED, win: [[43, 33], [57, 33], [71, 33], [43, 15], [71, 15]], door: 57 }],
    [{ x: 6, w: 30, h: 36, roof: 13, wall: FINE, tile: SLATE, win: [[12, 25], [24, 25], [12, 10], [24, 10]] }, { x: 84, w: 30, h: 36, roof: 13, wall: FINE, tile: SLATE, win: [[90, 25], [102, 25], [90, 10], [102, 10]] },
      { x: 32, w: 56, h: 48, roof: 15, wall: PLASTER, tile: RED, win: [[39, 37], [52, 37], [66, 37], [78, 37], [39, 20], [78, 20]], door: 57 },
      { x: 52, w: 16, h: 64, roof: 13, wall: FINE, tile: SLATE, win: [[58, 53], [58, 37]], door: 57 }],
  ];
  const G = 84;
  const NEAR = ['28 39 64 48', '20 26 80 60', '18 14 98 73.5', '0 0 120 90', '0 0 120 90'];
</script>

{#if artUrl(`house-${n}`)}
  <img src={artUrl(`house-${n}`)} alt="" {width} height={width * 0.75} class:ghost class:building decoding="async" />
{:else}
<svg viewBox={near ? NEAR[n - 1] : '0 0 120 90'} {width} height={width * 0.75} class:ghost aria-hidden="true">
  <ellipse cx="60" cy={G + 1} rx="58" ry="4" class="ground" />
  {#each HOUSES[n - 1] as b, i (i)}
    {@const top = G - b.h}
    {#if n > 1 && i === HOUSES[n - 1].length - 1 - (n === 5 ? 1 : 0)}<rect x={b.x + b.w - 13} y={top - b.roof - 1} width="5" height={b.roof} fill="#6b5a48" stroke="#241a11" stroke-width="1" />{/if}
    <rect x={b.x} y={top} width={b.w} height={b.h} fill={b.wall} stroke="#241a11" stroke-width="1.2" />
    <polygon points="{b.x - 4},{top} {b.x + b.w / 2},{top - b.roof} {b.x + b.w + 4},{top}" fill={b.tile} stroke="#241a11" stroke-width="1.2" stroke-linejoin="round" />
    {#each b.win as [x, y], j (j)}<rect {x} y={G - y - 7} width="6" height="7.5" class="win" />{/each}
    {#if b.door}<path d="M{b.door} {G}v-9a3.500 3.500 0 017 0v9z" fill="#4b3322" stroke="#241a11" stroke-width="1" />{/if}
  {/each}
  {#if building}
    {@const x0 = Math.min(...HOUSES[n - 1].map((b) => b.x)) - 6}
    {@const x1 = Math.max(...HOUSES[n - 1].map((b) => b.x + b.w)) + 6}
    {@const y0 = G - Math.max(...HOUSES[n - 1].map((b) => b.h + b.roof * 0.6))}
    {@const mid = (y0 + G) / 2}
    <path class="scaffold" d="M{x0} {G}V{y0 - 3}M{x1} {G}V{y0 - 3}M{x0 - 2} {y0}H{x1 + 2}M{x0 - 2} {mid}H{x1 + 2}M{x0} {mid}L{x0 + 12} {y0}M{x1} {G}L{x1 - 12} {mid}" />
  {/if}
</svg>
{/if}

<style>
  img { object-fit: cover; border-radius: 0.4rem; }
  .building { filter: grayscale(0.8) brightness(0.8); }
  svg { display: block; flex: none; }
  .ground { fill: rgb(0 0 0 / 0.35); }
  .win { fill: #f3cf74; stroke: #241a11; stroke-width: 0.9; }
  .scaffold { stroke: #c9a14a; stroke-width: 1.4; fill: none; stroke-linecap: round; }
  .ghost { filter: grayscale(1); opacity: 0.45; }
  .ghost .win { fill: #6f6a5e; }
</style>
