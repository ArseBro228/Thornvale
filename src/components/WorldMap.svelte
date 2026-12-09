<script lang="ts">
  // The world map (v0.4.1): the big scale of travel. Lands are nodes, long roads are links, drawn
  // in the same style as the skill tree. Inside a land you still travel place to place on the
  // Adventure tab; a journey here takes minutes and arrives at the land's entry place.
  import { game, journey } from '../lib/game.svelte';
  import { questZones } from '../lib/city.svelte';
  import { mountMul, type Region, type Terrain } from '../lib/types';
  import SiegePanel from './SiegePanel.svelte';
  import SettlementsPanel from './SettlementsPanel.svelte';
  import { settle, typeOf } from '../lib/settlement.svelte';
  import { activeSiege, siege } from '../lib/siege.svelte';
  import { cells, groupBorder, inside, valleyOutline, wobblyPath, type Pt } from '../lib/mapgeo';
  import MapPaint from './MapPaint.svelte';
  import { tick } from 'svelte';

  let { onclose }: { onclose?: () => void } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const zoneRegion = (id: string | null | undefined) => game.zones.find((z) => z.id === id)?.region ?? null;
  const hereRegion = $derived(zoneRegion(c.location));
  const byId = $derived(Object.fromEntries(game.regions.map((r) => [r.id, r])));
  const travelMul = $derived((1 - Math.min(0.4, me.perk_effects?.hunt_speed ?? 0)) * mountMul(me.mount));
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
  /** Darker ink of the same colour, for drawing on the parchment. */
  function ink(r: Region) {
    if (!r.open) return '#6b5d4d';
    const t = Math.min(1, (r.min_level - 1) / 30);
    return `hsl(${110 - t * 105} 50% 30%)`;
  }

  // v0.4.8: the map is drawn at full size (1 map pixel = 1 screen pixel) and you scroll or drag around it.
  const STEP = 120;
  const R = 30;
  const RL = R, RP = 22; // node size of a main land and of a province (v0.4.9)
  const box = $derived.by(() => {
    const xs = game.regions.map((r) => r.x), ys = game.regions.map((r) => r.y);
    // Room for the names: wide at the sides, a little above, more below (two label lines).
    const x0 = (Math.min(...xs) - 1.0) * STEP, y0 = (Math.min(...ys) - 0.55) * STEP;
    return { x0, y0, w: (Math.max(...xs) + 1.0) * STEP - x0, h: (Math.max(...ys) + 0.85) * STEP - y0 };
  });
  // --- Territories (v0.4.2): each land's area, its border and its terrain ---------------------
  const outline = $derived(
    game.regions.length ? valleyOutline(box.x0 + 6, box.y0 + 6, box.x0 + box.w - 6, box.y0 + box.h - 6, 38) : [],
  );
  const territories = $derived.by(() => {
    if (!game.regions.length) return [];
    const sites: Pt[] = game.regions.map((r) => [r.x * STEP, r.y * STEP]);
    const cs = cells(sites, outline);
    return game.regions.map((r, i) => ({ r, poly: cs[i], d: wobblyPath(cs[i], 7) }));
  });
  const valleyPath = $derived(outline.length ? wobblyPath(outline, 7) : '');

  // --- Realms (v0.4.9): lands with the same ruler share one border and one name on the map ------
  const realmKey = (r: Region) =>
    !r.open || !r.owner_kind || r.owner_kind === 'none' ? null : `${r.owner_kind}:${r.owner_ref ?? r.owner_name}`;
  const realmTitle = (r: Region) =>
    r.owner_kind === 'guild' ? `Lands of ${r.owner_name}` : r.owner_kind === 'faction' ? `${r.owner_name}` : `Realm of ${(r.owner_name ?? '').replace(/^The /, 'the ')}`;
  const realms = $derived.by(() => {
    if (!territories.length) return [];
    const keys = territories.map((t) => (t.r.water ? '~' : realmKey(t.r)));
    const polys = territories.map((t) => t.poly);
    const groups = new Map<string, Region[]>();
    territories.forEach((t, i) => {
      const k = keys[i];
      if (k && k !== '~') groups.set(k, [...(groups.get(k) ?? []), t.r]);
    });
    const placed: { x: number; y: number; w: number }[] = [];
    return [...groups.entries()]
      .filter(([, rs]) => rs.length > 1)
      .sort((a, b) => b[1].length - a[1].length)
      .map(([key, rs]) => {
        const seat = rs.find((r) => !r.parent) ?? rs[0];
        const title = realmTitle(seat);
        const mine = territories.filter((t) => rs.includes(t.r)).map((t) => t.poly);
        // The name goes inside the realm, clear of every land's node and name, and of other realm names.
        const w = title.length * 10.5 + 16;
        const free = (x: number, y: number) =>
          [[x - w / 2, y], [x + w / 2, y], [x, y]].every((pt) => mine.some((poly) => inside(pt as Pt, poly))) &&
          game.regions.every((r) => Math.abs(x - r.x * STEP) > w / 2 + 78 || y < r.y * STEP - 42 || y > r.y * STEP + 80) &&
          placed.every((o) => Math.abs(x - o.x) > (w + o.w) / 2 || Math.abs(y - o.y) > 26);
        const cx = (rs.reduce((a, r) => a + r.x, 0) / rs.length) * STEP, cy = (rs.reduce((a, r) => a + r.y, 0) / rs.length) * STEP;
        let best: [number, number] | null = null, bestD = Infinity;
        for (const poly of mine) {
          const xs = poly.map((q) => q[0]), ys = poly.map((q) => q[1]);
          for (let y = Math.min(...ys); y < Math.max(...ys); y += 12)
            for (let x = Math.min(...xs); x < Math.max(...xs); x += 12) {
              const d = Math.hypot(x - cx, y - cy);
              if (d < bestD && free(x, y)) [best, bestD] = [[x, y], d];
            }
        }
        const [x, y] = best ?? [cx, cy];
        if (best) placed.push({ x, y, w });
        return { key, lands: rs, seat, title, color: ownerColor(seat), d: groupBorder(polys, keys, key, 7), x, y, shown: !!best };
      });
  });
  // Open water (v0.5.2): one name in the middle of the sea, no node.
  const seaLabels = $derived.by(() => {
    const ws = territories.filter((t) => t.r.water);
    if (!ws.length) return [];
    const mid = ws[Math.floor(ws.length / 2)];
    return [{ r: mid.r, x: mid.r.x * STEP, y: mid.r.y * STEP }];
  });
  const realmOf = (r: Region) => realms.find((rm) => rm.key === realmKey(r));

  // Places inside each land, as small marks in an arc above the land's node (names in the land card).
  const placeMarks = $derived(
    game.regions.flatMap((r) => {
      const zs = placesIn(r);
      return zs.map((z, i) => {
        const a = (-155 + (zs.length === 1 ? 65 : (130 * i) / (zs.length - 1))) * (Math.PI / 180);
        return { r, z, known: c.discovered.includes(z.id), x: r.x * STEP + Math.cos(a) * 50, y: r.y * STEP + Math.sin(a) * 50 };
      });
    }),
  );
  const terrainOf = (r: Region): Terrain => r.terrain ?? 'meadow';
  const TERRAIN_NAME: Record<Terrain, string> = {
    meadow: 'meadows and hedges', fen: 'reed and black water', highland: 'briar-choked uplands', ash: 'burned steppe',
    wither: 'dead ground', mountain: 'thorn-sealed mountains', fog: 'fog',
    fungal: 'glowing fungus and webs', coast: 'strand and grey sea', volcano: 'fire and black glass', desert: 'dunes and ruins',
    ice: 'ice and snow', cavern: 'caves and deep halls', storm: 'peaks in the storm', crystal: 'singing crystal',
  };
  const ownerColor = (r: Region) => r.owner_color ?? '#c9a14a';
  const ownerLine = (r: Region) =>
    !r.owner_kind || r.owner_kind === 'none' || !r.owner_name ? 'No known ruler' : r.owner_name;
  const ownerKind = (r: Region) =>
    ({ faction: 'Held by a faction', monster: 'Ruled by a boss', guild: 'Held by a guild', hero: 'Held by a hero', none: 'Unclaimed' })[
      r.owner_kind ?? 'none'
    ];
  const ownerBoss = (r: Region) => (r.owner_kind === 'monster' ? game.monsters.find((m) => m.id === r.owner_ref) : undefined);

  const edges = $derived(
    game.roads.map((x) => ({ road: x, a: byId[x.a], b: byId[x.b] })).filter((e) => e.a && e.b),
  );

  // The map is bigger than the screen: start centred on the land you are in (once), then let the player
  // scroll, or drag with the mouse or a finger.
  let scroller = $state<HTMLDivElement>();
  let centred = false;
  $effect(() => {
    const r = hereRegion ? byId[hereRegion] : null;
    if (!scroller || !r || centred) return;
    centred = true;
    scroller.scrollLeft = (r.x * STEP - box.x0) * zoom - scroller.clientWidth / 2;
    scroller.scrollTop = (r.y * STEP - box.y0) * zoom - scroller.clientHeight / 2;
  });

  // v0.5.0: zoom. Buttons, the mouse wheel, or two fingers on a phone. The point under the cursor
  // (or between the fingers) stays where it is.
  const ZMIN = 0.25, ZMAX = 1.8;
  let zoom = $state(1);
  async function zoomTo(z: number, cx?: number, cy?: number) {
    if (!scroller) return;
    const nz = Math.min(ZMAX, Math.max(ZMIN, z));
    if (nz === zoom) return;
    cx ??= scroller.clientWidth / 2;
    cy ??= scroller.clientHeight / 2;
    const mx = (scroller.scrollLeft + cx) / zoom, my = (scroller.scrollTop + cy) / zoom;
    zoom = nz;
    await tick();
    scroller.scrollLeft = mx * nz - cx;
    scroller.scrollTop = my * nz - cy;
  }
  /** Zoom out until the whole map fits the box. */
  function fitAll() {
    if (!scroller) return;
    zoomTo(Math.min(scroller.clientWidth / box.w, scroller.clientHeight / box.h));
  }
  $effect(() => {
    const el = scroller;
    if (!el) return;
    const at = (x: number, y: number) => {
      const b = el.getBoundingClientRect();
      return [x - b.left, y - b.top] as const;
    };
    const wheel = (e: WheelEvent) => {
      e.preventDefault();
      const [x, y] = at(e.clientX, e.clientY);
      zoomTo(zoom * Math.exp(-e.deltaY * 0.0015), x, y);
    };
    let pinch: { d: number; z: number } | null = null;
    const dist = (t: TouchList) => Math.hypot(t[0].clientX - t[1].clientX, t[0].clientY - t[1].clientY);
    const tstart = (e: TouchEvent) => {
      if (e.touches.length === 2) pinch = { d: dist(e.touches), z: zoom };
    };
    const tmove = (e: TouchEvent) => {
      if (!pinch || e.touches.length !== 2) return;
      e.preventDefault();
      const [x, y] = at((e.touches[0].clientX + e.touches[1].clientX) / 2, (e.touches[0].clientY + e.touches[1].clientY) / 2);
      zoomTo(pinch.z * (dist(e.touches) / pinch.d), x, y);
    };
    const tend = (e: TouchEvent) => {
      if (e.touches.length < 2) pinch = null;
    };
    el.addEventListener('wheel', wheel, { passive: false });
    el.addEventListener('touchstart', tstart, { passive: true });
    el.addEventListener('touchmove', tmove, { passive: false });
    el.addEventListener('touchend', tend);
    return () => {
      el.removeEventListener('wheel', wheel);
      el.removeEventListener('touchstart', tstart);
      el.removeEventListener('touchmove', tmove);
      el.removeEventListener('touchend', tend);
    };
  });
  let drag: { x: number; y: number; l: number; t: number; moved: boolean } | null = null;
  let dragging = $state(false);
  function down(e: PointerEvent) {
    if (!scroller || e.pointerType === 'touch') return; // touch scrolls natively
    drag = { x: e.clientX, y: e.clientY, l: scroller.scrollLeft, t: scroller.scrollTop, moved: false };
  }
  function move(e: PointerEvent) {
    if (!drag || !scroller) return;
    const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    if (!drag.moved && Math.hypot(dx, dy) < 5) return;
    drag.moved = true;
    dragging = true;
    scroller.scrollLeft = drag.l - dx;
    scroller.scrollTop = drag.t - dy;
  }
  function up() {
    // A drag is not a click: swallow the click that follows it.
    if (drag?.moved) setTimeout(() => (dragging = false), 0);
    drag = null;
  }
  function swallow(e: MouseEvent) {
    if (dragging) {
      e.stopPropagation();
      e.preventDefault();
    }
  }
  function centreOn(id: string | null) {
    const r = id ? byId[id] : null;
    if (!scroller || !r) return;
    scroller.scrollTo({
      left: (r.x * STEP - box.x0) * zoom - scroller.clientWidth / 2,
      top: (r.y * STEP - box.y0) * zoom - scroller.clientHeight / 2,
      behavior: 'smooth',
    });
  }

  let selected = $state<string | null>(null);
  // v0.5.5: phones. The map is a scroll area inside the page, so a finger on it pans the map and the page
  // can't be scrolled past it. Smaller map on phones, a full screen mode, and a button that jumps below it.
  let full = $state(false);
  let detailEl = $state<HTMLDivElement>();
  let belowEl = $state<HTMLDivElement>();
  function toDetail() {
    full = false;
    requestAnimationFrame(() => (detailEl ?? belowEl)?.scrollIntoView({ behavior: 'smooth', block: 'start' }));
  }
  $effect(() => {
    if (!full) return;
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && (full = false);
    addEventListener('keydown', esc);
    return () => removeEventListener('keydown', esc);
  });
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
      The world is made of lands. Inside a land you travel between its places as before. To reach another land, set out on a
      <strong>long road</strong>: it takes minutes, and you arrive at that land's first place. Further lands are more dangerous.
      Lands with the same ruler form a <strong>realm</strong>, drawn inside one coloured border. Every land but the Vale can be besieged.
    </p>
    {#if headingTo}<p class="small good">You are on the road to {byId[headingTo]?.name}.</p>{/if}
  </div>

  <div class="panel map-panel" class:full>
    {#if game.regions.length === 0}
      <p class="muted">The cartographers are still drawing. (The server has not been updated for this version yet.)</p>
    {:else}
      <div class="map-tools small">
        <span class="zoom">
          <button class="small" onclick={() => zoomTo(zoom * 1.25)} aria-label="Zoom in" title="Zoom in">＋</button>
          <button class="small" onclick={() => zoomTo(zoom / 1.25)} aria-label="Zoom out" title="Zoom out">－</button>
          <button class="small" onclick={fitAll} title="Show the whole map">Whole map</button>
          <span class="muted">{Math.round(zoom * 100)}%</span>
        </span>
        <button class="link small" onclick={() => centreOn(hereRegion)}>⌂ Where am I</button>
        <button class="small" onclick={() => (full = !full)} title={full ? 'Leave full screen' : 'Show the map on the whole screen'}>{full ? '✕ Close' : '⛶ Full screen'}</button>
        <button class="link small phone-only" onclick={toDetail}>↓ Below the map</button>
        <span class="muted">Drag to explore, wheel or pinch to zoom · {game.regions.filter((r) => r.open).length} lands · {realms.length} realms</span>
      </div>
      <div class="map-box">
      <div class="scroller" class:dragging bind:this={scroller} onpointerdown={down} onpointermove={move} onpointerup={up}
        onpointerleave={up} onclickcapture={swallow} role="presentation">
        <svg viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w * zoom} height={box.h * zoom} role="group" aria-label="World map">
          <defs>
            <radialGradient id="tv-map-glow">
              <stop offset="0%" stop-color="#c9a14a" stop-opacity="0.16" />
              <stop offset="100%" stop-color="#c9a14a" stop-opacity="0" />
            </radialGradient>
          </defs>
          <MapPaint {box} lands={territories} {outline} outlinePath={valleyPath} step={STEP} />
          {#each territories.filter((t) => !t.r.water) as t (t.r.id)}
            {@const st = landState(t.r)}
            <g class="land {st}" class:selected={selected === t.r.id} style="--o:{ownerColor(t.r)}" onclick={() => (selected = t.r.id)} role="presentation">
              <path d={t.d} class="hitarea" />
              <path d={t.d} class="border" />
            </g>
          {/each}
          {#each realms as rm (rm.key)}
            <g class="realm" style="--o:{rm.color}">
              <path d={rm.d} class="band" />
              <path d={rm.d} class="line" />
            </g>
          {/each}
          <!-- Small markers drawn inside lands (settlements, strategic points: a later update). Map pixels = land x,y × STEP. -->
          <g class="markers">
            {#each settle.data?.settlements ?? [] as st (st.id)}
              {@const ty = typeOf(st.type)}
              <g class="settle-mark" class:rest={!!st.rest_until && new Date(st.rest_until).getTime() > Date.now()} class:strategic={ty?.kind === 'strategic'}
                transform="translate({st.x * STEP} {st.y * STEP})" style="--g:{st.color}"
                onclick={() => (selected = st.region)} role="presentation">
                <title>{st.name} ({ty?.name}) · {st.guild_tag}</title>
                {#if ty?.kind === 'strategic'}<rect x="-10" y="-10" width="20" height="20" rx="4" />{:else}<circle r="10" />{/if}
                <text dy="0.36em">{ty?.icon}</text>
              </g>
            {/each}
            {#each game.regions.filter((r) => activeSiege(r.id)) as r (r.id)}
              {@const sg = activeSiege(r.id)!}
              <g class="siege-mark" transform="translate({r.x * STEP + R * 1.05} {r.y * STEP - R * 1.05})" style="--a:{sg.attacker_color}">
                <title>{sg.attacker_name} besieges {r.name}</title>
                <circle r="11" />
                <text dy="0.35em">⚔</text>
              </g>
            {/each}
          </g>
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
            {#if !sealed && (mine || e.a.id === selected || e.b.id === selected)}
              <text class="road-time" x={((e.a.x + e.b.x) / 2) * STEP} y={((e.a.y + e.b.y) / 2) * STEP} dy="-0.5em">
                {fmt(secs(e.road.seconds))}
              </text>
            {/if}
          {/each}
          {#each placeMarks as pm (pm.z.id)}
            <g class="place" class:known={pm.known} class:city={pm.z.city} transform="translate({pm.x.toFixed(1)} {pm.y.toFixed(1)})">
              <title>{pm.known ? pm.z.name : 'An unexplored place'}</title>
              {#if pm.z.city}
                <path d="M-6 4 V-2 L0 -7 L6 -2 V4 Z" />
              {:else}
                <circle r="4" />
              {/if}
            </g>
          {/each}
          {#each realms.filter((rm) => rm.shown) as rm (rm.key)}
            <text class="realm-name" x={rm.x} y={rm.y} style="--o:{rm.color}">{rm.title}</text>
          {/each}
          {#each seaLabels as t (t.r.id)}
            <text class="sea-name" x={t.x} y={t.y}>{t.r.name}</text>
          {/each}
          {#each game.regions.filter((r) => !r.water) as r (r.id)}
            {@const st = landState(r)}
            {@const R = r.parent ? RP : RL}
            <g
              class="node {st}"
              class:selected={selected === r.id}
              style="--c:{ink(r)}"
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
              {#if r.owner_kind && r.owner_kind !== 'none'}
                <g class="banner" transform="translate({-R * 0.95} {-R * 0.95})" style="--o:{ownerColor(r)}">
                  <path d="M-9 -10 h18 v9 q0 8 -9 12 q-9 -4 -9 -12 Z" />
                  <text dy="0.3em" y="-1">{r.owner_kind === 'monster' ? '☠' : r.owner_kind === 'faction' ? '⚑' : r.owner_kind === 'guild' ? '⚔' : '★'}</text>
                </g>
              {/if}
              <text class="glyph" dy="0.36em">{st === 'here' ? '⌂' : st === 'sealed' ? '✕' : st === 'locked' ? '🔒' : visited(r) ? '◉' : '?'}</text>
              {#if hasQuest(r) && st !== 'sealed'}<text class="quest" x={R * 0.75} y={-R * 0.7}>📜</text>{/if}
              <text class="name" class:prov={!!r.parent} y={R + 18}>{r.name}</text>
              <text class="lv" y={R + 34}>{st === 'here' ? 'you are here' : levels(r)}</text>
            </g>
          {/each}
        </svg>
      </div>
      {#if sel}
        <button class="sel-pill phone-only" onclick={toDetail}>{sel.name} · details ↓</button>
      {/if}
      </div>
      <div class="legend small muted" bind:this={belowEl}>
        <span><i class="dot here"></i> you are here</span>
        <span><i class="dot open"></i> road open</span>
        <span><i class="dot far"></i> further away</span>
        <span>🔒 level too low</span>
        <span>✕ sealed for now</span>
      </div>
      {#if realms.length}
        <div class="realms small">
          <span class="muted">Realms:</span>
          {#each realms as rm (rm.key)}
            <button class="link small chip" style="--o:{rm.color}" onclick={() => { selected = rm.seat.id; centreOn(rm.seat.id); }}>
              <i></i>{rm.title} · {rm.lands.length}
            </button>
          {/each}
        </div>
      {/if}
    {/if}
  </div>

  {#if sel}
    {@const why = blocker(sel)}
    {@const rd = road(hereRegion, sel.id)}
    {@const known = knownIn(sel)}
    {@const all = placesIn(sel)}
    <div class="panel detail" style="--c:{color(sel)}" bind:this={detailEl}>
      <div class="spread">
        <strong class="name">{sel.name}</strong>
        <span class="small">{levels(sel)}</span>
      </div>
      <p class="small muted"><em>{sel.description}</em></p>
      <div class="owner" style="--o:{ownerColor(sel)}">
        <div class="spread">
          <span><span class="small muted">{ownerKind(sel)}:</span> <strong class="oname">{ownerLine(sel)}</strong></span>
          <span class="small muted">{TERRAIN_NAME[terrainOf(sel)]}</span>
        </div>
        {#if sel.owner_note}<p class="small muted">{sel.owner_note}</p>{/if}
        {#if sel.parent && byId[sel.parent]}<p class="small muted">A province on the borders of {byId[sel.parent].name}.</p>{/if}
        {#if realmOf(sel)}
          {@const rm = realmOf(sel)!}
          <p class="small">Part of the <strong class="oname">{rm.title}</strong>, {rm.lands.length} lands: {rm.lands.map((r) => r.name).join(', ')}.</p>
        {/if}
        {#if ownerBoss(sel)}
          {@const b = ownerBoss(sel)!}
          <p class="small">Their seat: {game.zones.find((z) => z.id === b.zone_id)?.name}, where you can challenge them (boss, lv {b.level}).</p>
        {/if}
        {#if sel.open}
          {#if !siege.data}<p class="small muted">{sel.contestable ? 'This land can be besieged by guilds.' : 'This land cannot be besieged.'}</p>{/if}
        {/if}
      </div>
      <SiegePanel land={sel} />
      <SettlementsPanel land={sel} />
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
  .settle-mark { cursor: pointer; }
  .settle-mark circle, .settle-mark rect { fill: #f3e6c4; stroke: var(--g); stroke-width: 2.5; }
  .settle-mark text { font-size: 11px; text-anchor: middle; }
  .settle-mark.rest { opacity: 0.5; }
  .siege-mark circle { fill: #f3e6c4; stroke: var(--a); stroke-width: 2.5; }
  .siege-mark text { font-size: 13px; text-anchor: middle; fill: #3a2a12; }
  .siege-mark { animation: siege-pulse 1.6s ease-in-out infinite; }
  @keyframes siege-pulse { 50% { opacity: 0.55; } }
  @media (max-width: 600px) { .intro { display: none; } }
  .map-panel { padding: 0.5rem; }
  .scroller { overflow: auto; max-height: 72vh; overscroll-behavior: contain; -webkit-overflow-scrolling: touch; cursor: grab; border-radius: 8px; background: #15120e; }
  .scroller.dragging { cursor: grabbing; }
  svg { display: block; max-width: none; user-select: none; }
  .zoom { display: inline-flex; gap: 0.3rem; align-items: center; }
  .zoom button { min-width: 2rem; padding: 0.15rem 0.5rem; }
  .map-tools { display: flex; justify-content: space-between; align-items: center; gap: 0.6rem; padding: 0 0.3rem 0.4rem; flex-wrap: wrap; }
  .map-panel { position: relative; }
  .phone-only { display: none; }
  @media (max-width: 860px) {
    .phone-only { display: inline-block; }
    /* Half the screen, and reaching the map's edge scrolls the page on. */
    .scroller { max-height: 48vh; max-height: 48svh; overscroll-behavior: auto; }
  }
  .map-panel.full { position: fixed; inset: 0; z-index: 40; border-radius: 0; margin: 0; display: flex; flex-direction: column;
    padding: 0.5rem 0.5rem calc(0.5rem + env(safe-area-inset-bottom)); }
  .map-panel.full .scroller { flex: 1; max-height: none; min-height: 0; overscroll-behavior: contain; }
  .map-panel.full .legend, .map-panel.full .realms { display: none; }
  .sel-pill { position: absolute; left: 50%; transform: translateX(-50%); bottom: 0.6rem; z-index: 2; white-space: nowrap;
    max-width: 90%; overflow: hidden; text-overflow: ellipsis; border-color: var(--accent); color: var(--accent); background: var(--panel-2);
    box-shadow: 0 2px 10px rgba(0, 0, 0, 0.5); }
  .map-box { position: relative; }
  .map-panel.full .map-box { flex: 1; min-height: 0; display: flex; flex-direction: column; }
  .land { cursor: pointer; }
  .land .hitarea { fill: transparent; }
  .land .border { fill: none; stroke: var(--o); stroke-opacity: 0.75; stroke-width: 2; stroke-dasharray: 8 5; stroke-linejoin: round; filter: brightness(0.6); }
  .land.here .border { stroke-opacity: 1; stroke-width: 3.5; stroke-dasharray: none; }
  .land.selected .border { stroke: #2b1d10; stroke-opacity: 0.9; stroke-width: 2.5; filter: none; }
  .land.here.selected .border { stroke: var(--o); filter: brightness(0.6); }
  .place { pointer-events: auto; }
  .place circle, .place path { fill: #efe0bb; stroke: #4a3220; stroke-width: 1.5; }
  .place.known circle, .place.known path { fill: #4a3220; }
  .place.city.known path { fill: #a8742c; }
  .banner { pointer-events: none; }
  .realm { pointer-events: none; }
  .realm .band { fill: none; stroke: var(--o); stroke-opacity: 0.38; stroke-width: 11; stroke-linejoin: round; stroke-linecap: round; }
  .realm .line { fill: none; stroke: var(--o); stroke-width: 2.6; stroke-linejoin: round; stroke-linecap: round; filter: brightness(0.55); }
  .realm-name { pointer-events: none; text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 15px; font-style: italic;
    font-weight: 700; letter-spacing: 0.12em; text-transform: uppercase; fill: var(--o); filter: brightness(0.55); paint-order: stroke;
    stroke: #f1e4c2; stroke-width: 5px; stroke-opacity: 0.85; }
  .sea-name { pointer-events: none; text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 22px; font-style: italic;
    letter-spacing: 0.25em; fill: #2f5f78; opacity: 0.8; paint-order: stroke; stroke: #e6eef0; stroke-width: 3px; stroke-opacity: 0.5; }
  .realms { display: flex; flex-wrap: wrap; gap: 0.35rem 0.8rem; align-items: center; justify-content: center; margin-top: 0.4rem; }
  .chip i { display: inline-block; width: 0.7rem; height: 0.7rem; border-radius: 2px; background: var(--o); margin-right: 0.3rem; vertical-align: -0.05rem; }
  .banner path { fill: var(--o); stroke: #17130d; stroke-width: 1.5; }
  .banner text { text-anchor: middle; font-size: 11px; fill: #17130d; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .owner { border-left: 3px solid var(--o); padding-left: 0.6rem; margin: 0.5rem 0; }
  .owner .oname { color: var(--o); }
  .road { stroke: #5a3d22; stroke-opacity: 0.55; stroke-width: 3.5; stroke-linecap: round; stroke-dasharray: 2 9; }
  .road.mine { stroke: #7a3b12; stroke-opacity: 0.85; stroke-dasharray: 10 8; }
  .road.going { stroke-opacity: 1; stroke-width: 5; animation: march 1s linear infinite; }
  .road.sealed { stroke-opacity: 0.4; }
  @keyframes march { to { stroke-dashoffset: -18; } }
  .road-time { font-size: 13px; font-weight: 600; fill: #3b2a1a; text-anchor: middle; paint-order: stroke; stroke: #ead9b3; stroke-width: 4px; }
  .node { cursor: pointer; outline: none; }
  .node .hit { fill: transparent; }
  .node .shape { fill: #efe0bb; stroke: var(--c); stroke-width: 2.5; stroke-opacity: 0.8; transition: fill 0.2s; }
  .node .glyph { text-anchor: middle; font-size: 22px; fill: var(--c); pointer-events: none; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .node .quest { font-size: 15px; pointer-events: none; }
  .node .name { text-anchor: middle; font-size: 15px; font-weight: 600; fill: #2b1d10; font-family: Georgia, 'Times New Roman', serif; letter-spacing: 0.03em; pointer-events: none; paint-order: stroke; stroke: #ead9b3; stroke-width: 4px; }
  .node .name.prov { font-size: 13px; }
  .node .lv { text-anchor: middle; font-size: 12px; fill: #5b4630; pointer-events: none; paint-order: stroke; stroke: #ead9b3; stroke-width: 4px; }
  .node.here .shape { fill: #c9a14a; stroke: #6b3f12; stroke-width: 4; stroke-opacity: 1; }
  .node.here .glyph { fill: #17130d; }
  .node.open .shape { stroke-opacity: 1; stroke-width: 3; animation: pulse 1.8s ease-in-out infinite; }
  .node.far { opacity: 0.9; }
  .node.locked { opacity: 0.7; }
  .node.sealed { opacity: 0.65; }
  .node.sealed .shape { stroke-dasharray: 5 4; }
  .node.selected .shape { stroke: #2b1d10; stroke-width: 3.5; stroke-opacity: 1; }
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
