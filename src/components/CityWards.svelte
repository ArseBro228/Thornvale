<svelte:options namespace="svg" />
<script lang="ts">
  // v0.34.3: the sections of a guild city as blocks inside its walls. The whole block is the button, not just its sign.
  // A city has as many blocks as it has sections (wardsOf in areas.ts). Drawn around (0,0) over SettlementArt, on the map and in the view from inside.
  import { sellsAt, type CitySpot, type District } from '../lib/city.svelte';
  import { wardsOf } from '../lib/areas';
  import { artUrl } from '../lib/art';
  import type { Pt } from '../lib/mapgeo';
  import { cityWards, ptsAttr } from '../lib/plots';

  let { id, zone, poly, R, k, spots, names = true, live = true, picked = null, mine = null, myPic = null, onpick }: {
    /** The city: its building id, its place, its outline and size. */
    id: number; zone: string; poly: Pt[]; R: number;
    /** Drawing units in one pixel of the screen. */
    k: number;
    spots: CitySpot[];
    /** Names under the signs; `live` off = only a picture (too small to hit). */
    names?: boolean; live?: boolean;
    /** Area keys: the section shown in the panel, and the one you stand in. */
    picked?: string | null; mine?: string | null; myPic?: string | null;
    onpick: (key: string) => void;
  } = $props();

  const list = $derived.by(() => {
    const { n, list } = wardsOf(zone, spots);
    const wards = cityWards(poly, R, id, n);
    return list.map(({ d, seat, spots: own }) => ({ d, key: `${zone}:${d.id}`, w: wards[seat], pic: artUrl(`icon-district-${d.id}`), sells: own.some((sp) => sellsAt(sp)) }));
  });
  /** Names grow with the city, and shrink a little where a ward is narrow for its name. */
  const sizeOf = (ls: string[], r: number) =>
    Math.max(9 * k, Math.min(Math.min(15, Math.max(11, R / k / 10)) * k, (r * 2.7) / (0.58 * Math.max(1, ...ls.map((l) => l.length)))));
  /** A name of two words stands on two lines. */
  const lines = (name: string) => {
    const i = name.length > 10 ? name.indexOf(' ') : -1;
    return i < 0 ? [name] : [name.slice(0, i), name.slice(i + 1)];
  };
  const TINT: Partial<Record<District, string>> = { market: '#b98a2e', crafts: '#8b4a2b', hall: '#4c6072', masters: '#5b7048', homes: '#7a4f4a', port: '#2f6670' };
</script>

{#each list as x (x.key)}
  {@const ls = names ? lines(x.d.name) : []}
  {@const fs = sizeOf(ls, x.w.r)}
  {@const lh = ls.length * fs * 1.08}
  {@const r = names ? Math.max(x.w.r * 0.42, Math.min(x.w.r * 0.66, x.w.r - lh / 2)) : x.w.r * 0.72}
  {@const cy = x.w.c[1] - (names ? lh / 2 : 0)}
  <g class="ward" class:live class:on={x.key === picked} style="--t:{TINT[x.d.id] ?? '#6f5a7a'};--k:{k}" onclick={live ? () => onpick(x.key) : undefined}
    role="button" tabindex={live ? 0 : -1} aria-label={x.d.name} aria-hidden={!live}
    onkeydown={(ev) => { if (live && (ev.key === 'Enter' || ev.key === ' ')) { ev.preventDefault(); onpick(x.key); } }}>
    <title>{x.d.name}</title>
    <polygon points={ptsAttr(x.w.hit)} class="hit" />
    <polygon points={ptsAttr(x.w.block)} class="block" />
    <g transform="translate({x.w.c[0]} {cy})">
      <circle {r} class="sign" />
      {#if x.pic}<image href={x.pic} x={-r * 0.95} y={-r * 0.95} width={r * 1.9} height={r * 1.9} style="clip-path:circle(50%)" />{:else}<text dy="0.36em" style="font-size:{r}px">{x.d.icon}</text>{/if}
      {#if x.sells}<g class="coin" transform="translate({r * 0.8} {r * 0.7})"><title>You can sell here</title><circle r={r * 0.3} /><circle class="in" r={r * 0.15} /></g>{/if}
      {#if x.key === mine}
        <g transform="translate({-r * 0.85} {-r * 0.7})"><circle r={r * 0.52} class="me" />
          {#if myPic}<image href={myPic} x={-r * 0.48} y={-r * 0.48} width={r * 0.96} height={r * 0.96} style="clip-path:circle(50%)" />{:else}<text dy="0.36em" style="font-size:{r * 0.6}px">🧝</text>{/if}</g>
      {/if}
      {#each ls as l, i (i)}<text class="wname" y={r + fs * (0.98 + i * 1.02)} style="font-size:{fs}px">{l}</text>{/each}
    </g>
  </g>
{/each}

<style>
  .ward { outline: none; pointer-events: none; }
  .ward.live { cursor: pointer; pointer-events: auto; }
  .hit { fill: transparent; }
  .block { fill: var(--t); fill-opacity: 0.36; stroke: #2a1c10; stroke-opacity: 0.55; stroke-width: calc(1.2px * var(--k)); stroke-linejoin: round; transition: fill-opacity 0.12s; }
  @media (hover: hover) { .ward.live:hover .block { fill-opacity: 0.6; stroke-opacity: 0.9; } }
  .ward:focus-visible .block { stroke: #fff; stroke-opacity: 1; stroke-width: calc(2.5px * var(--k)); }
  .ward.on .block { fill-opacity: 0.55; stroke: #f6d365; stroke-opacity: 1; stroke-width: calc(2.5px * var(--k)); }
  .sign { fill: #1d1710; stroke: #c9a14a; stroke-width: calc(2px * var(--k)); }
  .me { fill: #c9a14a; stroke: #1d1710; stroke-width: calc(1.2px * var(--k)); }
  .coin circle { fill: #d9b45a; stroke: #1d1710; stroke-width: calc(1.2px * var(--k)); }
  .coin circle.in { fill: none; stroke: #7d6024; }
  text { text-anchor: middle; pointer-events: none; }
  .wname { font-weight: 700; fill: #1a120a; paint-order: stroke; stroke: #e2d2aa; stroke-width: calc(3px * var(--k)); stroke-linejoin: round; font-family: Georgia, serif; }
</style>
