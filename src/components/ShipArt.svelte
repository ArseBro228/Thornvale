<script lang="ts">
  // v0.37.2: a ship as it is built, on a strip of water. `slip`: still on the slipway (scaffold, no water); `bare`: the ship alone, for the map.
  import { gunsDrawn, shipLook, shipSvg } from '../lib/shipart';
  let { hull, build, parts, width = 200, whole = 1, slip = false, bare = false, crew, guns = 0 }: {
    hull: string; build: string; parts: Record<string, string>; width?: number; /** 0 to 1: how whole the hull is */ whole?: number; slip?: boolean; bare?: boolean; crew?: number; /** how many guns it has */ guns?: number;
  } = $props();
  const id = $props.id();
  const drawing = $derived(shipSvg(shipLook({ hull, build, parts }, { id: `${id}`, hp: whole, guns: guns ? gunsDrawn(hull, guns) : 0, ...(crew == null ? {} : { crew }) })));
  // Every hull fills the picture its own way, so that a skiff stays small beside a cutter.
  const H = $derived(({ skiff: 128, cutter: 160, brig: 178, frigate: 212, galleon: 236 } as Record<string, number>)[hull] ?? 160);
  const W = $derived(H * 1.25);
</script>

<svg viewBox="{-W / 2} {-H + 22} {W} {H}" {width} height={width * 0.8} aria-hidden="true">
  {#if !bare && !slip}<path class="far" d="M{-W / 2} -3q{W / 16} -5 {W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0V30H{-W / 2}Z" />{/if}
  <!-- eslint-disable-next-line svelte/no-at-html-tags : made by shipart.ts from fixed colours and numbers -->
  <g>{@html drawing}</g>
  {#if slip}
    <path class="props" d="M{-W * 0.3} 22L{-W * 0.2} -6M{-W * 0.12} 22L{-W * 0.1} 4M{W * 0.3} 22L{W * 0.2} -6M{W * 0.12} 22L{W * 0.1} 4M{-W * 0.42} 10H{W * 0.42}M{-W * 0.42} 21H{W * 0.42}" />
  {:else if !bare}
    <path class="near" d="M{-W / 2} 3q{W / 16} -5 {W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0t{W / 8} 0V30H{-W / 2}Z" />
  {/if}
</svg>

<style>
  svg { display: block; flex: none; max-width: 100%; }
  .far { fill: #31656c; }
  .near { fill: #24525b; }
  .props { stroke: #c9a14a; stroke-width: 2.6; fill: none; stroke-linecap: round; opacity: 0.8; }
</style>
