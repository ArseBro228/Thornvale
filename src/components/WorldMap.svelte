<script lang="ts">
  // The world map (v0.4.1): the big scale of travel. Lands are nodes, long roads are links, drawn
  // in the same style as the skill tree. Inside a land you still travel place to place on the
  // Adventure tab; a journey here takes minutes and arrives at the land's entry place.
  import { game, journey } from '../lib/game.svelte';
  import { questZones } from '../lib/city.svelte';
  import type { Region } from '../lib/types';

  let { onclose }: { onclose?: () => void } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const zoneRegion = (id: string | null | undefined) => game.zones.find((z) => z.id === id)?.region ?? null;
  const hereRegion = $derived(zoneRegion(c.location));
  const byId = $derived(Object.fromEntries(game.regions.map((r) => [r.id, r])));
  const travelMul = $derived(1 - Math.min(0.4, me.perk_effects?.hunt_speed ?? 0));
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster);
  const headingTo = $derived(c.action === 'travel' ? zoneRegion(c.action_zone) : null);
  const questZoneSet = $derived(questZones(game.monsters));

  const placesIn = (r: Region) => game.zones.filter((z) => z.region === r.id);
  const knownIn = (r: Region) => placesIn(r).filter((z) => c.discovered.includes(z.id));
  const visited = (r: Region) => knownIn(r).length > 0;
  const hasQuest = (r: Region) => placesIn(r).some((z) => questZoneSet.has(z.id));
  /** Highest place level inside a land, for the "Lv 8-12" label. */
  const topLevel = (r: Region) => Math.max(r.min_level, ...placesIn(r).map((z) => z.min_level));
  const levels = (r: Region) => (r.open ? (topLevel(r) > r.min_level ? `Lv ${r.min_level}-${topLevel(r)}` : `Lv ${r.min_level}+`) : 'Sealed');

  function road(a: string | null, b: string) {
    return game.roads.find((x) => (x.a === a && x.b === b) || (x.b === a && x.a === b));
  }
  const secs = (s: number) => Math.max(60, Math.round(s * travelMul));
  const fmt = (s: number) => (s >= 60 ? `${Math.floor(s / 60)}m${s % 60 ? ` ${s % 60}s` : ''}` : `${s}s`);

  /** Why the hero can't set out for this land now, or null. Mirrors journey() on the server. */
  function blocker(r: Region): string | null {
    if (r.id === hereRegion) return 'You are here';
    if (!r.open || !r.entry) return 'Sealed. Nobody can get through yet';
    if (!road(hereRegion, r.id)) return 'No road from here. Go through a neighbouring land';
    if (c.level < r.min_level) return `Needs level ${r.min_level}`;
    if (c.auto_monster) return 'Stop auto-combat first';
    if (c.action === 'walk') return 'Finish walking through the city first';
    if (c.action) return 'You are busy';
    return null;
  }

  type St = 'here' | 'open' | 'far' | 'locked' | 'sealed';
  function landState(r: Region): St {
    if (r.id === hereRegion) return 'here';
    if (!r.open) return 'sealed';
    if (c.level < r.min_level) return 'locked';
    if (road(hereRegion, r.id)) return 'open';
    return 'far';
  }

  // Region colours climb from green (safe) to red (deadly) with the land's level.
  function color(r: Region) {
    if (!r.open) return '#7d7468';
    const t = Math.min(1, (r.min_level - 1) / 30);
    const hue = 110 - t * 105;
    return `hsl(${hue} 45% 55%)`;
  }

  const STEP = 100;
  const R = 30;
  const box = $derived.by(() => {
    const xs = game.regions.map((r) => r.x), ys = game.regions.map((r) => r.y);
    // Room for the names: wide at the sides, a little above, more below (two label lines).
    const x0 = (Math.min(...xs) - 1.0) * STEP, y0 = (Math.min(...ys) - 0.55) * STEP;
    return { x0, y0, w: (Math.max(...xs) + 1.0) * STEP - x0, h: (Math.max(...ys) + 0.85) * STEP - y0 };
  });
  const edges = $derived(
    game.roads.map((x) => ({ road: x, a: byId[x.a], b: byId[x.b] })).filter((e) => e.a && e.b),
  );

  // On narrow screens the map is wider than the screen: start the scroll on the land you are in.
  let scroller = $state<HTMLDivElement>();
  $effect(() => {
    const r = hereRegion ? byId[hereRegion] : null;
    if (!scroller || !r) return;
    const k = scroller.scrollWidth / box.w;
    scroller.scrollLeft = (r.x * STEP - box.x0) * k - scroller.clientWidth / 2;
  });

  let selected = $state<string | null>(null);
  const sel = $derived(selected ? byId[selected] : null);
  // Start with the nearest land you can go to picked, or where you are.
  $effect(() => {
    if (!selected && game.regions.length) {
      const next = game.regions.find((r) => landState(r) === 'open' && !visited(r)) ?? game.regions.find((r) => landState(r) === 'open');
      selected = next?.id ?? hereRegion;
    }
  });

  async function go(r: Region) {
    await journey(r.id);
    if (game.me?.character.action === 'travel') onclose?.();
  }
</script>

<div class="stack">
  <div class="panel stack">
    <div class="spread">
      <h2>World map</h2>
      {#if onclose}<button class="link small" onclick={onclose}>Back to {byId[hereRegion ?? '']?.name ?? 'the land you are in'}</button>{/if}
    </div>
    <p class="small muted intro">
      The valley is made of lands. Inside a land you travel between its places as before. To reach another land, set out on a
      <strong>long road</strong>: it takes minutes, and you arrive at that land's first place. Further lands are more dangerous.
    </p>
    {#if headingTo}<p class="small good">You are on the road to {byId[headingTo]?.name}.</p>{/if}
  </div>

  <div class="panel map-panel">
    {#if game.regions.length === 0}
      <p class="muted">The cartographers are still drawing. (The server has not been updated for this version yet.)</p>
    {:else}
      <div class="scroller" bind:this={scroller}>
        <svg viewBox="{box.x0} {box.y0} {box.w} {box.h}" role="group" aria-label="World map">
          <defs>
            <radialGradient id="tv-map-glow">
              <stop offset="0%" stop-color="#c9a14a" stop-opacity="0.16" />
              <stop offset="100%" stop-color="#c9a14a" stop-opacity="0" />
            </radialGradient>
          </defs>
          {#if hereRegion && byId[hereRegion]}
            <circle cx={byId[hereRegion].x * STEP} cy={byId[hereRegion].y * STEP} r={STEP * 1.6} fill="url(#tv-map-glow)" />
          {/if}
          {#each edges as e (e.road.a + e.road.b)}
            {@const sealed = !e.a.open || !e.b.open}
            {@const mine = e.a.id === hereRegion || e.b.id === hereRegion}
            {@const going = headingTo && mine && (e.a.id === headingTo || e.b.id === headingTo)}
            <line
              x1={e.a.x * STEP} y1={e.a.y * STEP} x2={e.b.x * STEP} y2={e.b.y * STEP}
              class="road" class:sealed class:mine class:going
            />
            {#if !sealed}
              <text class="road-time" x={((e.a.x + e.b.x) / 2) * STEP} y={((e.a.y + e.b.y) / 2) * STEP} dy="-0.5em">
                {fmt(secs(e.road.seconds))}
              </text>
            {/if}
          {/each}
          {#each game.regions as r (r.id)}
            {@const st = landState(r)}
            <g
              class="node {st}"
              class:selected={selected === r.id}
              style="--c:{color(r)}"
              transform="translate({r.x * STEP} {r.y * STEP})"
              role="button"
              tabindex="0"
              aria-label="{r.name}, {levels(r)}"
              onclick={() => (selected = r.id)}
              onkeydown={(ev) => (ev.key === 'Enter' || ev.key === ' ') && (selected = r.id)}
            >
              <circle class="hit" r={R + 14} />
              {#if st === 'sealed'}
                <rect class="shape" x={-R * 0.8} y={-R * 0.8} width={R * 1.6} height={R * 1.6} rx="6" transform="rotate(45)" />
              {:else}
                <circle class="shape" r={R} />
              {/if}
              <text class="glyph" dy="0.36em">{st === 'here' ? '⌂' : st === 'sealed' ? '✕' : st === 'locked' ? '🔒' : visited(r) ? '◉' : '?'}</text>
              {#if hasQuest(r) && st !== 'sealed'}<text class="quest" x={R * 0.75} y={-R * 0.7}>📜</text>{/if}
              <text class="name" y={R + 18}>{r.name}</text>
              <text class="lv" y={R + 34}>{st === 'here' ? 'you are here' : levels(r)}</text>
            </g>
          {/each}
        </svg>
      </div>
      <div class="legend small muted">
        <span><i class="dot here"></i> you are here</span>
        <span><i class="dot open"></i> road open</span>
        <span><i class="dot far"></i> further away</span>
        <span>🔒 level too low</span>
        <span>✕ sealed for now</span>
        <span class="mobile-hint">swipe to see the whole map</span>
      </div>
    {/if}
  </div>

  {#if sel}
    {@const why = blocker(sel)}
    {@const rd = road(hereRegion, sel.id)}
    {@const known = knownIn(sel)}
    {@const all = placesIn(sel)}
    <div class="panel detail" style="--c:{color(sel)}">
      <div class="spread">
        <strong class="name">{sel.name}</strong>
        <span class="small">{levels(sel)}</span>
      </div>
      <p class="small muted"><em>{sel.description}</em></p>
      {#if sel.open}
        <p class="small">
          {#if known.length}Places you know: {known.map((z) => z.name).join(', ')}.{:else}You have never been here.{/if}
          {#if all.length > known.length}{all.length - known.length} more {all.length - known.length === 1 ? 'place lies' : 'places lie'} unexplored.{/if}
        </p>
        {#if sel.id !== hereRegion && sel.entry}
          <p class="small muted">The road arrives at {game.zones.find((z) => z.id === sel.entry)?.name}.</p>
        {/if}
      {/if}
      {#if why && why !== 'You are here'}<p class="small warn">{why}.</p>{/if}
      {#if sel.id !== hereRegion && sel.open}
        <div class="row">
          <button class="primary" disabled={!!why || busy} onclick={() => go(sel)}>
            {rd ? `Set out (${fmt(secs(rd.seconds))})` : 'Set out'}
          </button>
        </div>
      {/if}
    </div>
  {/if}
</div>

<style>
  @media (max-width: 600px) { .intro { display: none; } }
  .map-panel { padding: 0.5rem; }
  .scroller { overflow-x: auto; overscroll-behavior-x: contain; -webkit-overflow-scrolling: touch; }
  svg { display: block; width: 100%; min-width: 480px; max-width: 640px; margin: 0 auto; height: auto; touch-action: manipulation; user-select: none; }
  .road { stroke: var(--line); stroke-width: 4; stroke-linecap: round; stroke-dasharray: 2 9; }
  .road.mine { stroke: var(--accent); stroke-opacity: 0.6; stroke-dasharray: 10 8; }
  .road.going { stroke-opacity: 1; stroke-width: 5; animation: march 1s linear infinite; }
  .road.sealed { stroke-opacity: 0.4; }
  @keyframes march { to { stroke-dashoffset: -18; } }
  .road-time { font-size: 13px; fill: var(--muted); text-anchor: middle; paint-order: stroke; stroke: var(--panel); stroke-width: 4px; }
  .node { cursor: pointer; outline: none; }
  .node .hit { fill: transparent; }
  .node .shape { fill: var(--panel-2); stroke: var(--c); stroke-width: 2.5; stroke-opacity: 0.6; transition: fill 0.2s; }
  .node .glyph { text-anchor: middle; font-size: 22px; fill: var(--c); pointer-events: none; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .node .quest { font-size: 15px; pointer-events: none; }
  .node .name { text-anchor: middle; font-size: 15px; font-weight: 600; fill: var(--text); letter-spacing: 0.03em; pointer-events: none; paint-order: stroke; stroke: var(--panel); stroke-width: 4px; }
  .node .lv { text-anchor: middle; font-size: 12px; fill: var(--muted); pointer-events: none; paint-order: stroke; stroke: var(--panel); stroke-width: 4px; }
  .node.here .shape { fill: var(--c); stroke: var(--accent); stroke-width: 4; stroke-opacity: 1; }
  .node.here .glyph { fill: #17130d; }
  .node.open .shape { stroke-opacity: 1; stroke-width: 3; animation: pulse 1.8s ease-in-out infinite; }
  .node.far { opacity: 0.8; }
  .node.locked { opacity: 0.5; }
  .node.sealed { opacity: 0.45; }
  .node.sealed .shape { stroke-dasharray: 5 4; }
  .node.selected .shape { stroke: var(--text); stroke-width: 3.5; stroke-opacity: 1; }
  .node:focus-visible .shape { stroke: var(--text); }
  @keyframes pulse { 50% { stroke-opacity: 0.35; } }
  .legend { display: flex; gap: 0.9rem; flex-wrap: wrap; justify-content: center; margin-top: 0.3rem; }
  .dot { display: inline-block; width: 0.7rem; height: 0.7rem; border-radius: 50%; border: 2px solid var(--accent); vertical-align: -0.05rem; }
  .dot.here { background: var(--accent); }
  .dot.far { border-color: var(--line); }
  .mobile-hint { display: none; }
  @media (max-width: 600px) { .mobile-hint { display: inline; } }
  .detail { border-left: 4px solid var(--c); }
  .detail p { margin: 0.35rem 0; }
  .detail .name { font-size: 1.1rem; color: var(--c); }
  .warn { color: var(--muted); }
</style>
