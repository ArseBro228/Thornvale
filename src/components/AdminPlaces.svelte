<script lang="ts">
  // v0.29.9: admin panel, Places: where each place stands inside its land. Drag a place to move it and save:
  // a saved spot is kept for good (locked), whatever later changes to the world map do. "Lay out again" lets
  // the game place the unlocked ones anew around the locked ones (shown first, saved only on Save).
  import { adminCall, game, reloadSpots, toast } from '../lib/game.svelte';
  import { city } from '../lib/city.svelte';
  import { areasOf, spotItemsOf, type Area } from '../lib/areas';
  import { centroid, landShapes, landUnit, layoutLand, spotOf, STEP, trail } from '../lib/layout';
  import { wobblyPath, type Pt } from '../lib/mapgeo';

  let filter = $state('');
  let landId = $state<string | null>(null);
  /** Points (map units) being edited, by spot key; `moved` = changed since the last save. */
  let pts = $state<Record<string, Pt>>({});
  let locked = $state<Record<string, boolean>>({});
  let moved = $state<Record<string, boolean>>({});
  let drag = $state<string | null>(null);
  let svg = $state<SVGSVGElement>();

  const shapes = $derived(landShapes(game.regions));
  const lands = $derived(
    game.regions
      .filter((r) => r.open && !r.water && (!filter || r.name.toLowerCase().includes(filter.toLowerCase())))
      .sort((a, b) => a.name.localeCompare(b.name))
      .slice(0, 60),
  );
  const land = $derived(landId ? game.regions.find((r) => r.id === landId) ?? null : null);
  const poly = $derived(land ? (shapes.get(land.id) ?? []) : []);
  const anchor = $derived<Pt>(land ? [land.x * STEP, land.y * STEP] : [0, 0]);
  const entries = $derived(new Map(game.dungeons.map((d) => [d.id, d.entry])));
  const areas = $derived(land ? areasOf(land.id, game.zones, game.monsters, city.spots) : []);
  const items = $derived(spotItemsOf(areas, (d) => entries.get(d)));
  /** The name to show for a spot: a city's own name, not one of its districts. */
  const nameOf = (key: string) => {
    const a = areas.find((x) => (x.district ? x.zone.id : x.key) === key);
    return a ? (a.district ? a.zone.name : a.name) : key;
  };
  const typeOf = (key: string) => items.find((i) => i.key === key)?.type ?? 'hunt';
  const savedOf = (keys: (k: string) => boolean) =>
    new Map<string, [number, number]>(game.spots.filter((s) => keys(s.key)).map((s) => [s.key, [s.dx, s.dy]]));

  function load(id: string) {
    landId = id;
    const r = game.regions.find((x) => x.id === id)!;
    const sh = shapes.get(id) ?? [];
    const its = spotItemsOf(areasOf(id, game.zones, game.monsters, city.spots), (d) => entries.get(d));
    const at = layoutLand([r.x * STEP, r.y * STEP], sh, its, savedOf(() => true));
    pts = Object.fromEntries([...at].map(([k, p]) => [k, p]));
    locked = Object.fromEntries(its.map((i) => [i.key, !!game.spots.find((s) => s.key === i.key)?.locked]));
    // A place with no saved spot yet counts as changed, so Save stores it.
    moved = Object.fromEntries(its.map((i) => [i.key, !game.spots.some((s) => s.key === i.key)]));
  }
  function relayout() {
    const fixed = savedOf((k) => !!locked[k] && items.some((i) => i.key === k));
    for (const k of Object.keys(locked)) if (locked[k] && pts[k]) fixed.set(k, spotOf(anchor, pts[k]));
    const at = layoutLand(anchor, poly, items, fixed);
    for (const [k, p] of at) if (!locked[k]) { pts[k] = p; moved[k] = true; }
  }
  async function save() {
    if (!land) return;
    const spots = items.filter((i) => moved[i.key] && pts[i.key]).map((i) => {
      const [dx, dy] = spotOf(anchor, pts[i.key]);
      return { key: i.key, dx, dy, locked: !!locked[i.key] };
    });
    if (!spots.length) return toast('Nothing has moved.');
    const n = await adminCall<number>('admin_place_spots_save', { p_region: land.id, p_spots: spots }, 'Places saved.');
    if (n === null) return;
    await reloadSpots();
    moved = {};
  }
  function toggleLock(k: string) {
    locked[k] = !locked[k];
    moved[k] = true;
  }

  // Dragging: pointer position in the drawing's own units.
  function at(e: PointerEvent): Pt | null {
    const m = svg?.getScreenCTM();
    if (!m) return null;
    const p = new DOMPoint(e.clientX, e.clientY).matrixTransform(m.inverse());
    return [p.x, p.y];
  }
  function down(e: PointerEvent, k: string) {
    drag = k;
    (e.currentTarget as Element).setPointerCapture(e.pointerId);
  }
  function move(e: PointerEvent) {
    if (!drag) return;
    const p = at(e);
    if (!p) return;
    // A lair or dungeon that is not locked goes along with the place it stands beside.
    const was = pts[drag];
    if (was)
      for (const it of items)
        if (it.parent === drag && !locked[it.key] && pts[it.key]) {
          pts[it.key] = [pts[it.key][0] + p[0] - was[0], pts[it.key][1] + p[1] - was[1]];
          moved[it.key] = true;
        }
    pts[drag] = p;
    moved[drag] = true;
    locked[drag] = true;
  }
  const up = () => (drag = null);

  const box = $derived.by(() => {
    if (poly.length < 3) return '0 0 100 100';
    const xs = poly.map((q) => q[0]), ys = poly.map((q) => q[1]);
    const pad = 20;
    return `${Math.min(...xs) - pad} ${Math.min(...ys) - pad} ${Math.max(...xs) - Math.min(...xs) + 2 * pad} ${Math.max(...ys) - Math.min(...ys) + 2 * pad}`;
  });
  const u = $derived(poly.length > 2 ? landUnit(poly) : 10);
  const keyOf = (a: Area) => (a.district ? a.zone.id : a.key);
  /** The land's walks between its places, plus lairs and dungeons to the place beside them. */
  const links = $derived.by(() => {
    const keys = new Set(items.map((i) => i.key));
    const byZone = (z: string) => {
      const a = areas.find((x) => x.zone.id === z && x.type !== 'lair');
      return a ? keyOf(a) : null;
    };
    const out: [string, string][] = [];
    for (const p of game.paths) {
      const a = byZone(p.a), b = byZone(p.b);
      if (a && b && a !== b && keys.has(a) && keys.has(b)) out.push([a, b]);
    }
    for (const i of items) if (i.parent && keys.has(i.parent)) out.push([i.parent, i.key]);
    return out;
  });
  const changed = $derived(Object.values(moved).filter(Boolean).length);
</script>

<div class="panel stack">
  <div class="spread">
    <h3>Places inside lands</h3>
    <span class="small muted">Drag a place, then Save. Saved places stay put when the world map changes.</span>
  </div>
  <div class="row wrap">
    <input placeholder="Find a land" bind:value={filter} style="min-width:12rem" />
    {#each lands as r (r.id)}
      <button class="chip" class:active={r.id === landId} onclick={() => load(r.id)}>{r.name}</button>
    {/each}
  </div>

  {#if land}
    <div class="editor">
      <svg bind:this={svg} viewBox={box} onpointermove={move} onpointerup={up} onpointercancel={up} role="application" aria-label="Places of {land.name}">
        <path d={wobblyPath(poly, 3)} class="land" />
        {#each links as [a, b] (a + b)}
          {#if pts[a] && pts[b]}<path d={trail(pts[a], pts[b], a < b ? a + b : b + a).d} class="trail" />{/if}
        {/each}
        <circle cx={anchor[0]} cy={anchor[1]} r={u * 0.25} class="anchor"><title>The land's point on the world map</title></circle>
        <circle cx={centroid(poly)[0]} cy={centroid(poly)[1]} r={u * 0.15} class="middle" />
        {#each items as it (it.key)}
          {#if pts[it.key]}
            {@const p = pts[it.key]}
            <g class="pin" class:locked={locked[it.key]} class:moved={moved[it.key]} class:drag={drag === it.key} transform="translate({p[0]} {p[1]})"
              onpointerdown={(e) => down(e, it.key)} role="button" tabindex="-1" aria-label={nameOf(it.key)}>
              <circle r={(typeOf(it.key) === 'city' ? 3.4 : 1) * u} class="spot {typeOf(it.key)}" />
              <circle r={u * 0.32} class="dot" />
              <text y={(typeOf(it.key) === 'city' ? 3.4 : 1) * u + u * 0.55} style="font-size:{u * 0.42}px;stroke-width:{u * 0.1}px">{locked[it.key] ? '🔒 ' : ''}{nameOf(it.key)}</text>
            </g>
          {/if}
        {/each}
      </svg>
      <div class="side stack">
        <div class="row wrap">
          <button disabled={game.busy || !changed} onclick={save}>Save {changed ? `(${changed})` : ''}</button>
          <button disabled={game.busy} onclick={relayout} title="Places that are not locked are laid out again around the locked ones">Lay out unlocked again</button>
          <button disabled={game.busy} onclick={() => load(land!.id)}>Undo changes</button>
        </div>
        <span class="small muted">The small gold dot is the land's point on the world map: spots are kept as distances from it, so a land's places move with it.</span>
        <ul class="list">
          {#each items as it (it.key)}
            <li class="spread">
              <span>{nameOf(it.key)} <span class="small muted">{typeOf(it.key)}{moved[it.key] ? ' · changed' : ''}</span></span>
              <button class="small" onclick={() => toggleLock(it.key)}>{locked[it.key] ? '🔒 Locked' : 'Unlocked'}</button>
            </li>
          {/each}
        </ul>
      </div>
    </div>
  {/if}
</div>

<style>
  .editor { display: grid; grid-template-columns: minmax(0, 1fr) 18rem; gap: 1rem; align-items: start; }
  @media (max-width: 860px) { .editor { grid-template-columns: 1fr; } }
  svg { width: 100%; height: auto; max-height: 72vh; background: #2a2118; border: 1px solid #5a4630; border-radius: 6px; touch-action: none; user-select: none; }
  .land { fill: #a8916a; stroke: #1d1710; stroke-width: 1.5; }
  .trail { fill: none; stroke: #3b2814; stroke-width: 1.2; stroke-dasharray: 4 3; }
  .anchor { fill: #c9a14a; stroke: #1d1710; }
  .middle { fill: #1d1710; opacity: 0.4; }
  .pin { cursor: grab; }
  .pin.drag { cursor: grabbing; }
  .spot { fill: #f0e2bc; fill-opacity: 0.55; stroke: #3b2814; stroke-width: 1; stroke-dasharray: 3 2; }
  .spot.lair { fill: #7a4030; }
  .spot.dungeon { fill: #4d4458; }
  .spot.city { fill: #d9b25a; fill-opacity: 0.35; }
  .dot { fill: #1d1710; stroke: #c9a14a; stroke-width: 1.2; }
  .pin.locked .dot { stroke: #7fbf6a; }
  .pin.moved .dot { fill: #6b2a14; }
  text { text-anchor: middle; font-family: Georgia, serif; font-weight: 600; fill: #1a120a; paint-order: stroke; stroke: #d8c49a; pointer-events: none; }
  .list { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.3rem; max-height: 50vh; overflow: auto; }
  .chip.active { outline: 1px solid var(--accent, #c9a14a); }
</style>
