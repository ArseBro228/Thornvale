<script lang="ts">
  import { TRADE_SIZE } from '../lib/trade';
  import { trObj, fmtDur, __t, plural, trData } from '../lib/i18n/index.svelte';
  // The world map (v0.4.1): the big scale of travel. Lands are nodes, long roads are links, drawn
  // in the same style as the skill tree. Inside a land you still travel place to place on the
  // Adventure tab; a journey here takes minutes and arrives at the land's entry place.
  import { borderDue, game, ISLE_REGIONS, planRoute, planWalk, stopRoute, stopWalk } from '../lib/game.svelte';
  import { planEnd, planToggle, walkPlan } from '../lib/walkplan.svelte';
  import { city, districtOf, DISTRICTS, questZones, sellsAt } from '../lib/city.svelte';
  import { DUNGEON_KIND, GATHER_INFO, mountRoadMul, type Region, type Terrain } from '../lib/types';
  import SiegePanel from './SiegePanel.svelte';
  import SettlementsPanel from './SettlementsPanel.svelte';
  import { settle, typeOf, resting as stlResting, type Settlement } from '../lib/settlement.svelte';
  import SettlementArt from './SettlementArt.svelte';
  import { artUrl, heroArt } from '../lib/art';
  import { plotRadius } from '../lib/plots';
  import { activeSiege, siege } from '../lib/siege.svelte';
  import { diplo, loadDiplo } from '../lib/diplomacy.svelte';
  import { loadWars, wars } from '../lib/guildwar.svelte';
  import { loadBanners, type Banners } from '../lib/guildhall.svelte';
  import { cells, cellsNear, circleOutline, groupBorder, inside, seaPoints, valleyOutline, wobblyEdge, wobblyPath, type Pt } from '../lib/mapgeo';
  import { trail } from '../lib/layout';
  import { loadSides, sideName, sideOf, sides } from '../lib/sides.svelte';
  import MapPaint from './MapPaint.svelte';
  import { geoCached } from '../lib/geocache';
  import { hashOf } from '../lib/bake';
  import AreaPanel from './AreaPanel.svelte';
  import { SITE_LABEL, siteState, siteWorks } from '../lib/sites.svelte';
  import { areaLinks, areasOf, inArea, zonesByRegion, cityQuarters, insidePoly, placeLand, plotCells, routeThrough, townLook, type AreaCell } from '../lib/areas';
  import { social } from '../lib/social.svelte';
  import { eventsIn, loadNews, news } from '../lib/news.svelte';
  import { loadSkyMap, sky, weatherIn, weatherOf } from '../lib/clime.svelte';
  import WorldNews from './WorldNews.svelte';
  import { mountMul } from '../lib/types';
  import { onMount, tick, type Snippet } from 'svelte';

  // v0.12.6: the unified map. This is the main screen: the world map with every land split into its
  // areas, a region layer that zooms into one land, and a panel for the picked area or land.
  let { onclose, overlay }: { onclose?: () => void; overlay?: Snippet } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  // v0.29.6: your portrait marks where you stand (the 🧝 until you pick one).
  const myPic = $derived(heroArt(c.race, c.class, c.portrait));
  const zoneRegion = (id: string | null | undefined) => (id ? zoneById.get(id)?.region ?? null : null);
  const hereRegion = $derived(zoneRegion(c.location));
  const byId = $derived(Object.fromEntries(game.regions.map((r) => [r.id, r])));
  const travelMul = $derived((1 - (me.perk_effects?.hunt_speed ?? 0)) * mountRoadMul(me.mount));
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster);
  // Only a long road to another land counts; walking between areas of this land does not.
  const headingTo = $derived(c.action === 'travel' && zoneRegion(c.action_zone) !== hereRegion ? zoneRegion(c.action_zone) : null);
  const questZoneSet = $derived(questZones(game.monsters));

  // v0.21.0: lookups by id instead of scanning every place, road or discovery for each of 300+ lands.
  const discovered = $derived(new Set(c.discovered));
  const zonesHere = $derived(zonesByRegion(game.zones));
  const roadIndex = $derived(new Map(game.roads.flatMap((x) => [[`${x.a}|${x.b}`, x], [`${x.b}|${x.a}`, x]] as const)));
  const zoneById = $derived(new Map(game.zones.map((z) => [z.id, z])));
  const placesIn = (r: Region) => (zonesHere.get(r.id) ?? []).filter((z) => !z.settlement);
  const knownIn = (r: Region) => placesIn(r).filter((z) => discovered.has(z.id));
  const visited = (r: Region) => knownIn(r).length > 0;
  const hasQuest = (r: Region) => placesIn(r).some((z) => questZoneSet.has(z.id));
  /** Highest place level inside a land, for the "Lv 8-12" label. */
  const topLevel = (r: Region) => Math.max(r.min_level, ...placesIn(r).map((z) => z.min_level));
  const levels = (r: Region) => (r.open ? (topLevel(r) > r.min_level ? `Lv ${r.min_level}-${topLevel(r)}` : `Lv ${r.min_level}+`) : 'Sealed');

  function road(a: string | null, b: string) {
    return a ? roadIndex.get(`${a}|${b}`) : undefined;
  }
  const secs = (s: number) => Math.max(60, Math.round(s * travelMul));
  const fmt = (s: number) => fmtDur(s);

  /** Why the hero can't set out for this land now, or null. Mirrors journey() on the server. */
  function blocker(r: Region): string | null {
    if (r.id === hereRegion) return 'You are here';
    if (!r.open || !r.entry) return 'Sealed. Nobody can get through yet';
    if (fogged(r)) return 'Nobody you know has mapped the way there yet';
    if (hereRegion && ISLE_REGIONS.has(hereRegion) && !ISLE_REGIONS.has(r.id))
      return 'Only the Harbourmaster\'s ship leaves Hearthmoor Isle: finish the story, then board at the Harbour in Hearthmoor';
    if (hereRegion && !ISLE_REGIONS.has(hereRegion) && ISLE_REGIONS.has(r.id)) return 'No ship takes you back to Hearthmoor Isle';
    if (!pathBetween(hereRegion, r.id)) return 'No known road leads there yet. Explore the lands around it first';
    if (c.auto_monster) return 'Stop auto-combat first';
    if (c.action === 'walk') return 'Finish walking through the city first';
    if (c.action) return 'You are busy';
    return null;
  }

  type St = 'here' | 'open' | 'far' | 'sealed';
  function landState(r: Region): St {
    if (r.id === hereRegion) return 'here';
    if (!r.open) return 'sealed';
    if (road(hereRegion, r.id)) return 'open';
    return 'far';
  }
  /** v0.6.0: no level locks, only a warning when a land is well above you. */
  const risky = (r: Region) => r.open && r.min_level > c.level + 2;

  // --- Fog of war (v0.6.0) ------------------------------------------------------------------
  // Lands you have set foot in are drawn in full. Their neighbours show as unexplored outlines
  // (you have heard of them, and can see the road). Everything else is fog.
  const seenSet = $derived.by(() => {
    const s = new Set<string>();
    for (const id of c.discovered) {
      const r = zoneById.get(id)?.region;
      if (r) s.add(r);
    }
    if (hereRegion) s.add(hereRegion);
    if (headingTo) s.add(headingTo);
    return s;
  });
  const edgeSet = $derived.by(() => {
    const s = new Set<string>();
    for (const x of game.roads) {
      if (seenSet.has(x.a) && !seenSet.has(x.b)) s.add(x.b);
      if (seenSet.has(x.b) && !seenSet.has(x.a)) s.add(x.a);
    }
    return s;
  });
  const seen = (r: Region) => seenSet.has(r.id);
  const fogged = (r: Region) => !r.water && !seenSet.has(r.id) && !edgeSet.has(r.id);
  const knownRoad = (a: string, b: string) => !!byId[a] && !!byId[b] && !fogged(byId[a]) && !fogged(byId[b]) && (seenSet.has(a) || seenSet.has(b));

  // --- Routes (v0.6.0) ----------------------------------------------------------------------
  // Shortest known way between two lands (by road time), over roads you know about.
  function pathBetween(from: string | null, to: string): string[] | null {
    if (!from || from === to) return from === to ? [] : null;
    const dist = new Map<string, number>([[from, 0]]), prev = new Map<string, string>(), done = new Set<string>();
    while (true) {
      let u: string | null = null, best = Infinity;
      for (const [k, d] of dist) if (!done.has(k) && d < best) [u, best] = [k, d];
      if (u === null) return null;
      if (u === to) break;
      done.add(u);
      for (const x of game.roads) {
        // v0.21.5: the sea lanes from the isle are the Harbourmaster's, not a road anyone can take.
        if (x.kind === 'ship' && (ISLE_REGIONS.has(x.a) || ISLE_REGIONS.has(x.b))) continue;
        const v = x.a === u ? x.b : x.b === u ? x.a : null;
        if (!v || done.has(v) || !byId[v]?.open || !byId[v].entry || !knownRoad(u, v)) continue;
        // You can pass through lands you know or can see; an unexplored land can only be the end of a leg.
        if (u !== from && !seenSet.has(u)) continue;
        const nd = best + x.seconds;
        if (nd < (dist.get(v) ?? Infinity)) { dist.set(v, nd); prev.set(v, u); }
      }
    }
    const out: string[] = [];
    for (let k: string | undefined = to; k && k !== from; k = prev.get(k)) out.unshift(k);
    return out;
  }
  /** Stops picked on the map, in order. The route runs from where you are through each of them. */
  let stops = $state<string[]>([]);
  const plan = $derived.by(() => {
    if (!stops.length) return null;
    let at = hereRegion, all: string[] = [];
    for (const s of stops) {
      const leg = pathBetween(at, s);
      if (!leg) return { lands: all, broken: s };
      all = all.concat(leg);
      at = s;
    }
    return { lands: all, broken: null as string | null };
  });
  /** v0.21.4: gold for the ships on a way (paid when each one sails). */
  const fareOf = (lands: string[], from = hereRegion) =>
    lands.reduce((a, id, i) => a + (road(i ? lands[i - 1] : from, id)?.fare ?? 0), 0);
  const legSecs = (lands: string[], from = hereRegion) =>
    lands.reduce((a, id, i) => a + secs(road(i ? lands[i - 1] : from, id)?.seconds ?? 0), 0);
  const ambushPct = $derived(Math.round(30 * (1 - Number(me.mount?.barding ?? 0))));
  /** The roads to highlight: the plan being made, or the route you are on. */
  const routeRoads = $derived.by(() => {
    const keys = new Set<string>();
    const add = (a: string | null, list: string[]) => list.forEach((id, i) => { const p = i ? list[i - 1] : a; if (p) keys.add([p, id].sort().join('|')); });
    if (plan) add(hereRegion, plan.lands);
    if (headingTo && c.route?.length) add(headingTo, c.route);
    return keys;
  });

  // Region colours climb from green (safe) to red (deadly) with the land's level.
  function color(r: Region) {
    if (!r.open) return '#7d7468';
    const t = Math.min(1, (r.min_level - 1) / 30);
    const hue = 110 - t * 105;
    // v0.29.8: muted like the painted icons (it was a bright 45% / 55%).
    return `hsl(${hue} 30% 48%)`;
  }
  /** Darker ink of the same colour, for drawing on the parchment. */
  function ink(r: Region) {
    if (!r.open) return '#6b5d4d';
    const t = Math.min(1, (r.min_level - 1) / 30);
    return `hsl(${110 - t * 105} 34% 27%)`;
  }
  /** The same colour lit up, for the glyph inside a dark marker. */
  function glow(r: Region) {
    if (!r.open) return '#8a8072';
    const t = Math.min(1, (r.min_level - 1) / 30);
    return `hsl(${110 - t * 105} 38% 64%)`;
  }

  // v0.4.8: the map is drawn at full size (1 map pixel = 1 screen pixel) and you scroll or drag around it.
  const STEP = 120;
  const R = 30;
  const RL = R, RP = 22; // node size of a main land and of a province (v0.4.9)
  // v0.20.3: once the kingdoms are on the map the world is a disc of radius WORLD_R around the crater.
  const WORLD_R = $derived(Math.ceil(Math.max(20, ...game.regions.map((r) => Math.hypot(r.x, r.y) + 0.9))));
  const round = $derived(game.regions.some((r) => r.side));
  const box = $derived.by(() => {
    if (round) {
      const e = (WORLD_R + 0.5) * STEP;
      return { x0: -e, y0: -e, w: 2 * e, h: 2 * e };
    }
    const xs = game.regions.map((r) => r.x), ys = game.regions.map((r) => r.y);
    // Room for the names: wide at the sides, a little above, more below (two label lines).
    const x0 = (Math.min(...xs) - 1.0) * STEP, y0 = (Math.min(...ys) - 0.55) * STEP;
    return { x0, y0, w: (Math.max(...xs) + 1.0) * STEP - x0, h: (Math.max(...ys) + 0.85) * STEP - y0 };
  });
  // --- Territories (v0.4.2): each land's area, its border and its terrain ---------------------
  const outline = $derived(
    !game.regions.length ? []
    : round ? circleOutline(0, 0, WORLD_R * STEP)
    : valleyOutline(box.x0 + 6, box.y0 + 6, box.x0 + box.w - 6, box.y0 + box.h - 6, 38),
  );
  // v0.21.4: continents across the Open Sea. The round world keeps its coast at DISC_R; outside it, points of open
  // sea (not regions: they only shape the coasts and fill the water) surround the round world and the continents.
  const hasSea = $derived(round && game.regions.some((r) => r.continent));
  const DISC_R = $derived(Math.max(20, ...game.regions.filter((r) => !r.continent).map((r) => Math.hypot(r.x, r.y) + 0.9)));
  const sea = $derived.by((): Region[] => {
    if (!hasSea) return [];
    const pts = seaPoints(game.regions.map((r) => [r.x, r.y] as Pt), DISC_R, WORLD_R);
    return pts.map(([x, y], i) => ({ id: `~sea${i}`, name: 'The Open Sea', description: '', min_level: 41, x, y, entry: null, open: false,
      sort: 0, terrain: 'coast', water: true, owner_kind: 'none' }) as Region);
  });
  type Cell = { poly: Pt[]; across: number[] | null; d: string };
  const territories = $derived.by(() => {
    if (!game.regions.length) return [];
    const all = hasSea ? [...game.regions, ...sea] : game.regions;
    // v0.26.4: the shapes only depend on where the lands are, so they are kept on the device (lib/geocache.ts).
    const key = hashOf(`${hasSea}|${STEP}|${all.map((r) => `${r.id}:${r.x}:${r.y}`).join(';')}|${outline.map((q) => `${q[0].toFixed(1)},${q[1].toFixed(1)}`).join(';')}`);
    const geo = geoCached<Cell[]>(
      'territories',
      key,
      () => {
        if (hasSea) {
          const cs = cellsNear(all.map((r) => [r.x * STEP, r.y * STEP] as Pt), outline, 4 * STEP);
          return cs.map((c) => ({ poly: c.poly, across: c.across, d: wobblyPath(c.poly, 7) }));
        }
        const cs = cells(all.map((r) => [r.x * STEP, r.y * STEP] as Pt), outline);
        return cs.map((poly) => ({ poly, across: null, d: wobblyPath(poly, 7) }));
      },
      (v) => v,
      (v) => (Array.isArray(v) && v.length === all.length ? (v as Cell[]) : null),
    );
    return all.map((r, i) => ({ r, poly: geo[i].poly, across: geo[i].across, d: geo[i].d }));
  });
  /** v0.21.4: the coastlines of the round world and the continents (edges between land and the open sea). */
  const coast = $derived.by(() => {
    if (!hasSea) return '';
    const n = game.regions.length;
    let d = '';
    territories.forEach((t, i) => {
      if (i >= n || t.r.water || !t.across) return;
      t.poly.forEach((a, k) => {
        const j = t.across![k];
        if (j < n) return;
        const b = t.poly[(k + 1) % t.poly.length];
        if (Math.hypot(b[0] - a[0], b[1] - a[1]) < 0.5) return;
        d += 'M' + wobblyEdge(a, b, 7).map(([x, y]) => `${x.toFixed(1)} ${y.toFixed(1)}`).join('L');
      });
    });
    return d;
  });
  /** v0.21.4: one big name per continent, over the middle of its lands. */
  const CONTINENT_NAME: Record<string, string> = trObj({ varrowmere: 'Varrowmere', kharzul: 'The Kharzul Wastes', cradle: 'The Briar Cradle' });
  const continents = $derived.by(() => {
    const by = new Map<string, Region[]>();
    for (const r of game.regions) if (r.continent) by.set(r.continent, [...(by.get(r.continent) ?? []), r]);
    return [...by.entries()].map(([id, rs]) => {
      const x = rs.reduce((a, r) => a + r.x, 0) / rs.length, y = rs.reduce((a, r) => a + r.y, 0) / rs.length;
      // Pushed a little out to sea beyond the continent, so it does not sit on a land's name.
      const len = Math.hypot(x, y) || 1, k = (len + 6.2) / len;
      return { id, name: CONTINENT_NAME[id] ?? id, x: x * k * STEP, y: y * k * STEP };
    });
  });
  const valleyPath = $derived(outline.length ? wobblyPath(outline, 7) : '');

  // --- Realms (v0.4.9): lands with the same ruler share one border and one name on the map ------
  const realmKey = (r: Region) =>
    !r.open || !r.owner_kind || r.owner_kind === 'none' ? null
    // A kingdom's own cities are drawn by the kingdom border below, not as a realm of their own.
    : r.owner_kind === 'faction' && r.side && r.owner_ref === r.side ? null
    : `${r.owner_kind}:${r.owner_ref ?? r.owner_name}`;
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
  // --- Kingdoms (v0.20.3): one wide border and one big name per kingdom, and for the Free City ------------
  $effect(() => void loadSides());
  const kingdoms = $derived.by(() => {
    if (!round || !territories.length) return [];
    const keys = territories.map((t) => t.r.side ?? null);
    const polys = territories.map((t) => t.poly);
    return [...new Set(keys.filter((k): k is string => !!k))].map((side) => {
      const s = sideOf(side);
      const cap = game.regions.find((r) => r.side === side && r.owner_ref === side && r.entry === s?.capital?.toLowerCase())
        ?? game.regions.find((r) => r.side === side && r.owner_ref === side);
      // The name sits on the outer part of the wedge, beyond the capital (the Free City's above the crater).
      const k = side === 'ashcross' ? 0 : 1.4;
      let [x, y] = cap && k ? [cap.x * STEP * k, cap.y * STEP * k] : [0, -1.7 * STEP];
      if (s?.kind === 'crown') {
        // v0.33.6: a player kingdom's name sits on the land nearest the middle of its realm.
        const ls = territories.filter((t) => t.r.side === side).map((t) => t.r);
        const mx = ls.reduce((a, r) => a + r.x, 0) / ls.length, my = ls.reduce((a, r) => a + r.y, 0) / ls.length;
        const mid = ls.reduce((a, r) => (Math.hypot(r.x - mx, r.y - my) < Math.hypot(a.x - mx, a.y - my) ? r : a));
        [x, y] = [mid.x * STEP, mid.y * STEP];
      }
      return { side, name: s ? trData(s.name) : side, color: s?.color ?? '#a89f91', crest: s?.crest ?? '', d: groupBorder(polys, keys, side, 7), x, y };
    });
  });
  // Open water (v0.5.2): one name in the middle of the sea, no node.
  const seaLabels = $derived.by(() => {
    const ws = territories.filter((t) => t.r.water && !t.r.id.startsWith('~'));
    if (!ws.length) return [];
    const mid = ws[Math.floor(ws.length / 2)];
    return [{ r: mid.r, x: mid.r.x * STEP, y: mid.r.y * STEP }];
  });
  const realmOf = (r: Region) => realms.find((rm) => rm.key === realmKey(r));

  const terrainOf = (r: Region): Terrain => r.terrain ?? 'meadow';
  const TERRAIN_NAME: Record<Terrain, string> = trObj({
    meadow: 'meadows and hedges', fen: 'reed and black water', highland: 'briar-choked uplands', ash: 'burned steppe',
    wither: 'dead ground', mountain: 'thorn-sealed mountains', fog: 'fog',
    fungal: 'glowing fungus and webs', coast: 'strand and grey sea', volcano: 'fire and black glass', desert: 'dunes and ruins',
    ice: 'ice and snow', cavern: 'caves and deep halls', storm: 'peaks in the storm', crystal: 'singing crystal',
  });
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

  // v0.21.0: the few animated marks live on their own small layers (see the template), so the big map never repaints.
  /** Lands next to you: their rings pulse. */
  const pulsing = $derived(game.regions.filter((r) => !r.water && !fogged(r) && landState(r) === 'open'));
  const sieged = $derived(game.regions.filter((r) => activeSiege(r.id) && !fogged(r)));
  // v0.33.3: the war layer: lands of guilds we fight ringed red, of our allies blue, and the lands our wars claim flagged.
  const relOf = $derived(new Map((diplo.data?.guilds ?? []).map((x) => [x.id, x.relation] as const)));
  const claimed = $derived(new Set((wars.data?.wars ?? []).filter((w) => w.status !== 'ended').flatMap((w) => w.claims.map((c) => c.id))));
  // v0.33.4: War banners (a Guild Hall upgrade) fly over the lands their guilds hold.
  let banners = $state<Banners>({});
  const bannerLands = $derived(game.regions.filter((r) => !fogged(r) && r.owner_kind === 'guild' && !!banners[r.owner_ref ?? '']));
  const warLands = $derived(game.regions.filter((r) => !fogged(r) && (claimed.has(r.id) ||
    (r.owner_kind === 'guild' && ['war', 'allied'].includes(relOf.get(r.owner_ref ?? '') ?? '')))));
  // v0.26.7: lands with a world event going on (in the land or at one of its trade posts).
  const evLands = $derived(news.data ? game.regions.filter((r) => !r.water && !fogged(r) && eventsIn(r.id).length) : []);
  /** The long road you are on, trimmed to the rims of the two lands' rings so it runs under them as before. */
  const goingLine = $derived.by(() => {
    if (!headingTo || !hereRegion) return null;
    const e = edges.find((x) => (x.a.id === hereRegion && x.b.id === headingTo) || (x.b.id === hereRegion && x.a.id === headingTo));
    if (!e || !knownRoad(e.a.id, e.b.id)) return null;
    const ax = e.a.x * STEP, ay = e.a.y * STEP, bx = e.b.x * STEP, by = e.b.y * STEP;
    const len = Math.hypot(bx - ax, by - ay) || 1, ux = (bx - ax) / len, uy = (by - ay) / len;
    const ra = (e.a.parent ? RP : RL) + 1, rb = (e.b.parent ? RP : RL) + 1;
    return [ax + ux * ra, ay + uy * ra, bx - ux * rb, by - uy * rb, routeRoads.has([e.a.id, e.b.id].sort().join('|'))] as const;
  });

  // The map is bigger than the screen: start centred on the land you are in (once), then let the player
  // scroll, or drag with the mouse or a finger.
  let scroller = $state<HTMLDivElement>();
  let centred = false;
  $effect(() => {
    const r = hereRegion ? byId[hereRegion] : null;
    if (!scroller || !r || centred) return;
    centred = true;
    scroller.scrollLeft = (r.x * STEP - box.x0) * zoom - scroller.clientWidth / 2;
    scroller.scrollTop = (r.y * STEP - box.y0) * zoom - visibleH() / 2;
  });

  // v0.5.0: zoom. Buttons, the mouse wheel, or two fingers on a phone. The point under the cursor
  // (or between the fingers) stays where it is.
  const ZMIN = 0.25, ZMAX = 8;
  let zoom = $state(1);
  async function zoomTo(z: number, cx?: number, cy?: number) {
    if (!scroller) return;
    await commitGesture();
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
  // v0.21.0: while the wheel turns or two fingers pinch, the stage is only scaled with a CSS transform (cheap, the
  // compositor does it); the real zoom is set once the gesture rests, so the map is redrawn once, not on every step.
  let gesture = $state<{ s: number; tx: number; ty: number } | null>(null);
  let gestureTimer: ReturnType<typeof setTimeout> | undefined;
  function liveZoom(z: number, cx: number, cy: number) {
    if (!scroller) return;
    const g = gesture ?? { s: 1, tx: 0, ty: 0 };
    const cur = zoom * g.s;
    const nz = Math.min(ZMAX, Math.max(ZMIN, z));
    if (nz === cur) return;
    // The stage point under the cursor stays under it.
    const px = (scroller.scrollLeft + cx - g.tx) / cur, py = (scroller.scrollTop + cy - g.ty) / cur;
    gesture = { s: nz / zoom, tx: scroller.scrollLeft + cx - px * nz, ty: scroller.scrollTop + cy - py * nz };
    clearTimeout(gestureTimer);
    gestureTimer = setTimeout(commitGesture, 180);
  }
  async function commitGesture() {
    clearTimeout(gestureTimer);
    const g = gesture;
    if (!g || !scroller) return;
    const sl = scroller.scrollLeft, st = scroller.scrollTop;
    zoom = zoom * g.s;
    gesture = null;
    await tick();
    scroller.scrollLeft = sl - g.tx;
    scroller.scrollTop = st - g.ty;
  }
  // v0.22.4: the part of the map on screen, in map units and with half a screen of margin, so the painted layer only
  // keeps the terrain pieces near it. Rounded to a coarse grid, so it changes a few times per screen scrolled.
  let view = $state.raw<{ x0: number; y0: number; x1: number; y1: number } | null>(null);
  const VIEW_GRID = 320;
  function measureView() {
    const el = scroller;
    if (!el || !el.clientWidth) return;
    const g = gesture;
    const z = zoom * (g?.s ?? 1), tx = g?.tx ?? 0, ty = g?.ty ?? 0;
    const w = el.clientWidth, h = el.clientHeight;
    const q = (v: number, up: boolean) => (up ? Math.ceil(v / VIEW_GRID) : Math.floor(v / VIEW_GRID)) * VIEW_GRID;
    const v = {
      x0: box.x0 + q((el.scrollLeft - tx - w * 0.5) / z, false),
      y0: box.y0 + q((el.scrollTop - ty - h * 0.5) / z, false),
      x1: box.x0 + q((el.scrollLeft - tx + w * 1.5) / z, true),
      y1: box.y0 + q((el.scrollTop - ty + h * 1.5) / z, true),
    };
    if (!view || v.x0 !== view.x0 || v.y0 !== view.y0 || v.x1 !== view.x1 || v.y1 !== view.y1) view = v;
    // The live map's small marks follow once a pinch or wheel zoom rests, so the gesture itself stays smooth.
    if (!g && liveView !== view) liveView = view;
  }
  let liveView = $state.raw<typeof view>(null);
  /** True for a land whose middle is on screen or within `lands` land widths of it. */
  const landNear = (id: string, lands = 2) => {
    const v = liveView, r = byId[id];
    if (!v || !r) return false;
    const x = r.x * STEP, y = r.y * STEP, pad = STEP * lands;
    return x > v.x0 - pad && x < v.x1 + pad && y > v.y0 - pad && y < v.y1 + pad;
  };
  // Always measured at the start of a frame, never in the middle of a change: reading the scroll position right
  // after the zoom changed would make the browser lay the whole map out on the spot.
  let viewRaf = 0;
  function viewLater() {
    if (!viewRaf)
      viewRaf = requestAnimationFrame(() => {
        viewRaf = 0;
        measureView();
      });
  }
  $effect(() => {
    const el = scroller;
    if (!el) return;
    el.addEventListener('scroll', viewLater, { passive: true });
    const ro = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(viewLater);
    ro?.observe(el);
    return () => {
      el.removeEventListener('scroll', viewLater);
      ro?.disconnect();
      cancelAnimationFrame(viewRaf);
      viewRaf = 0;
    };
  });
  $effect(() => {
    void zoom;
    void gesture;
    void box;
    viewLater();
  });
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
      liveZoom(zoom * (gesture?.s ?? 1) * Math.exp(-e.deltaY * 0.0015), x, y);
    };
    let pinch: { d: number; z: number } | null = null;
    const dist = (t: TouchList) => Math.hypot(t[0].clientX - t[1].clientX, t[0].clientY - t[1].clientY);
    const tstart = (e: TouchEvent) => {
      if (e.touches.length === 2) pinch = { d: dist(e.touches), z: zoom * (gesture?.s ?? 1) };
    };
    const tmove = (e: TouchEvent) => {
      if (!pinch || e.touches.length !== 2) return;
      e.preventDefault();
      const [x, y] = at((e.touches[0].clientX + e.touches[1].clientX) / 2, (e.touches[0].clientY + e.touches[1].clientY) / 2);
      liveZoom(pinch.z * (dist(e.touches) / pinch.d), x, y);
    };
    const tend = (e: TouchEvent) => {
      if (e.touches.length < 2 && pinch) {
        pinch = null;
        void commitGesture();
      }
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
      top: (r.y * STEP - box.y0) * zoom - visibleH() / 2,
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
  /** v0.21.5: the kingdoms on a route whose border writs you would have to buy. */
  function writsOn(lands: string[]): string[] {
    const out: string[] = [];
    let at = hereRegion;
    for (const l of lands) {
      const due = borderDue(at, l);
      if (due && !out.includes(due)) out.push(due);
      at = l;
    }
    return out;
  }
  const fee = $derived(me.border_fee ?? Math.max(600, 100 * c.level));
  const writLine = (ss: string[]) =>
    __t('Border writs: {0}. Each costs {1} gold and lasts 24 hours.', [ss.map((s) => sideName(s)).join(', '), fee.toLocaleString()]);
  async function go(r: Region) {
    const path = pathBetween(hereRegion, r.id);
    if (!path?.length) return;
    await planRoute(path);
    if (game.me?.character.action === 'travel') { stops = []; onclose?.(); }
  }
  async function goPlan() {
    if (!plan || plan.broken || !plan.lands.length) return;
    await planRoute(plan.lands);
    if (game.me?.character.action === 'travel') { stops = []; onclose?.(); }
  }
  const nameOf = (id: string) => byId[id]?.name ?? id;

  // --- v0.12.6: areas, the region layer and the side panel ----------------------------------
  let narrow = $state(typeof window !== 'undefined' && window.matchMedia('(max-width: 860px)').matches);
  onMount(() => {
    void loadNews();
    void loadSkyMap();
    if (!diplo.data) void loadDiplo();   // v0.33.3: the war layer
    if (!wars.data) void loadWars();
    void loadBanners().then((b) => (banners = b));
    const mq = window.matchMedia('(max-width: 860px)');
    const on = () => (narrow = mq.matches);
    mq.addEventListener('change', on);
    return () => mq.removeEventListener('change', on);
  });
  /**
   * Every open land split into its areas (same split for everyone).
   * v0.26.4: worked out per land when it is first needed (a land near the screen, the land you open or stand in),
   * not for all 500+ lands while the map opens.
   */
  const areaCells = $derived.by(() => {
    const zones = game.zones, monsters = game.monsters, spots = city.spots;
    const terr = new Map(territories.filter((t) => !t.r.water && t.r.open).map((t) => [t.r.id, t]));
    const memo = new Map<string, AreaCell[] | undefined>();
    // v0.29.9: every place stands on its saved spot (lib/layout.ts), so a change to the world map moves no place.
    const saved = new Map<string, [number, number]>(game.spots.map((x) => [x.key, [x.dx, x.dy]]));
    const entries = new Map(game.dungeons.map((d) => [d.id, d.entry]));
    return {
      ids: [...terr.keys()],
      get(id: string): AreaCell[] | undefined {
        if (!memo.has(id)) {
          const t = terr.get(id);
          const cs = t ? placeLand(t.r, t.poly, areasOf(t.r.id, zones, monsters, spots), saved, (d) => entries.get(d)) : [];
          memo.set(id, cs.length ? cs : undefined);
        }
        return memo.get(id);
      },
    };
  });
  /** v0.16.6: every guild building's own plot, by land. A plot is an area you can walk to and enter. */
  const plots = $derived.by(() => {
    const m = new Map<string, AreaCell[]>();
    const list = settle.data?.settlements ?? [];
    if (!list.length) return m;
    for (const t of territories) {
      if (t.r.water || !t.r.open || !list.some((b) => b.region === t.r.id)) continue;
      const cs = plotCells(t.r.id, t.poly, game.zones, list, STEP, [...(areaCells.get(t.r.id) ?? []).map((x) => x.c), [t.r.x * STEP, t.r.y * STEP]]);
      if (cs.length) m.set(t.r.id, cs);
    }
    return m;
  });
  const stlOf = (x: AreaCell): Settlement | undefined => settle.data?.settlements.find((b) => b.id === x.area.settlement);
  /** v0.17.0: the quarters of guild cities (shops, workshops, halls) appear inside the walls as they are built. */
  const quarters = $derived.by(() => {
    const m = new Map<string, AreaCell[]>();
    for (const [land, cs] of plots) {
      const qs = cs.flatMap((x) => {
        const b = stlOf(x);
        return b?.type === 'city' ? cityQuarters(x, city.spots, plotRadius(b.type, b.level)) : [];
      });
      if (qs.length) m.set(land, qs);
    }
    return m;
  });
  const plotInfo = (b: Settlement) => ({ id: b.id, type: b.type, level: b.level ?? 1, color: b.color, soldiers: b.soldiers, upgrades: b.upgrades, resting: stlResting(b) });
  // v0.22.4: only the places of lands on screen are in the page (a well-travelled hero has some 2,600 of them, most
  // of the map's elements); the others are added as the map moves.
  // A land that has its places stays a while after it scrolls away, so moving to and fro changes little.
  let hadAreas = new Set<string>();
  const shownAreas = $derived.by(() => {
    const out: [string, AreaCell[]][] = [];
    for (const id of areaCells.ids) {
      if (!(landNear(id) || (hadAreas.has(id) && landNear(id, 8))) || !seen(byId[id])) continue;
      const cs = areaCells.get(id);
      if (cs) out.push([id, cs]);
    }
    hadAreas = new Set(out.map(([id]) => id));
    return out;
  });
  /** v0.26.4: the area with this key (`zone`, `zone:district`, `zone:lair` or `dungeon:id`), found in its own land. */
  function findArea(key: string | null): AreaCell | null {
    if (!key) return null;
    const head = key.split(':')[0];
    const z = head === 'dungeon' ? game.zones.find((x) => x.dungeon === key.slice(8)) : game.zones.find((x) => x.id === head);
    const lands = z?.region ? [z.region] : [];
    for (const land of lands)
      for (const list of [areaCells.get(land), plots.get(land), quarters.get(land)]) {
        const hit = list?.find((x) => x.area.key === key);
        if (hit) return hit;
      }
    // A guild's own place may sit outside the land its zone belongs to: look through all plots and quarters.
    for (const m of [plots, quarters]) for (const cs of m.values()) for (const x of cs) if (x.area.key === key) return x;
    return null;
  }
  /** The land shown in the region layer, or null for the world layer. */
  let focus = $state<string | null>(null);
  /** What the side panel shows: an area (by key) or the selected land. */
  let panel = $state<'area' | 'land'>('area');
  let areaKey = $state<string | null>(null);
  let sheetOpen = $state(true);
  // v0.13.0: on a phone the sheet has three heights: folded, half and full; drag the handle or tap it.
  let sheetFull = $state(false);
  let dragY: number | null = null;
  function grabDown(e: PointerEvent) {
    dragY = e.clientY;
    (e.currentTarget as HTMLElement).setPointerCapture?.(e.pointerId);
  }
  function grabUp(e: PointerEvent) {
    if (dragY === null) return;
    const dy = e.clientY - dragY;
    dragY = null;
    if (dy < -30) {
      if (sheetOpen) sheetFull = true;
      else sheetOpen = true;
    } else if (dy > 30) {
      if (sheetFull) sheetFull = false;
      else sheetOpen = false;
    } else if (sheetFull) sheetFull = false;
    else sheetOpen = !sheetOpen;
    if (!sheetOpen) sheetFull = false;
  }
  // Your area is picked whenever you arrive somewhere new.
  /** The area you stand in; in a city, the district of the building you are at. */
  const myAreaKey = $derived.by(() => {
    const z = game.zones.find((x) => x.id === c.location);
    if (z?.dungeon) return `dungeon:${z.dungeon}`;   // v0.22.10: every floor is the one dungeon area
    if (!z?.city) return c.location;
    const spotId = city.town?.spot ?? c.city_spot;
    const sp = city.spots.find((s) => s.id === spotId && s.city === z.id) ?? city.spots.find((s) => s.city === z.id && s.kind === 'gate');
    const k = sp ? `${z.id}:${districtOf(sp)}` : z.id;
    return findArea(k) ? k : z.id;
  });
  let lastLoc: string | null = null;
  $effect(() => {
    const k = myAreaKey;
    if (k === lastLoc) return;
    lastLoc = k;
    areaKey = k;
    panel = 'area';
  });
  // v0.22.22: on a phone the half-height sheet left only a line or two of a building's counter under the map.
  // Arriving at a building in a city (not its gate) opens the sheet at full height; ▾ folds it back.
  let lastSpot: string | null = null;
  $effect(() => {
    const spotId = city.town?.spot ?? c.city_spot;
    if (!narrow || spotId === lastSpot) return;
    lastSpot = spotId ?? null;
    const sp = spotId ? city.spots.find((s) => s.id === spotId) : null;
    if (!sp || sp.kind === 'gate' || c.action === 'travel') return;
    sheetOpen = true;
    sheetFull = true;
  });
  // v0.18.2: the status line's window asks the map to show where you are and what you are doing there.
  $effect(() => {
    if (!game.mapHere || !scroller) return;
    game.mapHere = 0;
    void (async () => {
      if (hereRegion) await openRegion(hereRegion);
      areaKey = myAreaKey;
      panel = 'area';
      sheetOpen = true;
    })();
  });
  const pickedArea = $derived(findArea(areaKey));
  const k = $derived(1 / zoom);
  const walkMul = $derived((1 - (me.perk_effects?.hunt_speed ?? 0)) * mountMul(me.mount));
  const focusCells = $derived(focus ? (areaCells.get(focus) ?? []) : []);
  const focusPlots = $derived(focus ? (plots.get(focus) ?? []) : []);
  const focusQuarters = $derived(focus ? (quarters.get(focus) ?? []) : []);
  /** v0.17.0: where a place sits on the region map (its area marker, or its plot). */
  const zoneAt = (zid: string): [number, number] | null => {
    const x = [...focusCells, ...focusPlots].find((q) => inArea(q.area, zid) && q.area.type !== 'lair' && (!q.area.district || q.area.district === 'square'));
    return x ? x.c : null;
  };
  const inLand = (zid: string) => game.zones.find((x) => x.id === zid)?.region === hereRegion;
  /** The walk being planned by hand: the places it passes, in order, and the time. */
  const walkDraft = $derived(walkPlan.on && walkPlan.dest ? routeThrough(c.location, [...walkPlan.vias, walkPlan.dest], game.paths, inLand) : null);
  const walkDraftSecs = $derived(walkDraft ? Math.max(10 * walkDraft.zones.length, Math.round(walkDraft.total * walkMul)) : 0);
  /** The walk under way: where you are going now and the stops after it. */
  const walkNow = $derived(c.action === 'travel' && c.action_zone && inLand(c.action_zone) ? [c.action_zone, ...(c.walk_route ?? [])] : []);
  const lineOf = (zs: string[]) => [c.location, ...zs].map(zoneAt).filter((q): q is [number, number] => !!q).map((q) => `${q[0].toFixed(1)},${q[1].toFixed(1)}`).join(' ');
  const zoneName = (zid: string) => game.zones.find((x) => x.id === zid)?.name ?? zid;
  async function goWalk() {
    if (!walkDraft?.zones.length) return;
    await planWalk(walkDraft.zones);
    planEnd();
  }
  const focusLinks = $derived(focusCells.length ? areaLinks([...focusCells, ...focusPlots], game.paths) : []);
  /** v0.15.1: the name on the region map; a gathering site drops its land's name ("Hearthmoor Vale Timberwood" -> "Timberwood"). */
  function shortName(x: (typeof focusCells)[number]): string {
    const land = byId[x.area.land]?.name;
    const n = x.area.name;
    return x.area.type === 'gather' && land && n.startsWith(land + ' ') ? n.slice(land.length + 1) : n;
  }
  /**
   * v0.15.1: labels that would run into each other are put above their node instead of below.
   * Greedy, top to bottom; sizes are estimated from the text length.
   */
  type LBox = { x0: number; x1: number; y0: number; y1: number };
  const lhit = (a: LBox, b: LBox) => a.x0 < b.x1 && a.x1 > b.x0 && a.y0 < b.y1 && a.y1 > b.y0;
  /** v0.26.2: rough length of the small line under a place's name, in characters (translations run ~15% longer). */
  function subLen(x: (typeof focusCells)[number]): number {
    const n = x.area.type === 'city' ? 12
      : x.area.type === 'gather' ? GATHER_INFO[x.area.zone.gather!].name.length + 16
      : x.area.type === 'dungeon' ? 16 : x.area.type === 'village' ? 14 : 20;
    return Math.ceil(n * 1.15);
  }
  /** v0.26.2: the walking times written on the paths between places, as boxes the place names keep clear of. */
  const walkBoxes = $derived.by(() => {
    const kk = k;
    const out: { i: number; b: LBox }[] = [];
    focusLinks.forEach((l, i) => {
      const toPlot = l.a.area.type === 'settlement' || l.b.area.type === 'settlement';
      if (toPlot || !(l.s > 0)) return;
      const m = trailOf(l).mid, mx = m[0], my = m[1] - 5 * kk;
      const w = 10 * 6.4 * kk;
      out.push({ i, b: { x0: mx - w / 2, x1: mx + w / 2, y0: my - 11 * kk, y1: my + 3 * kk } });
    });
    return out;
  });
  /**
   * v0.15.1: labels that would run into each other are put above their node instead of below.
   * Greedy, top to bottom; sizes are estimated from the text length.
   * v0.26.2: the box covers the longer of the name and the line under it, and also keeps clear of walking times;
   * a walking time that still sits under a name is left out (see hiddenWalk).
   */
  const labelLayout = $derived.by(() => {
    const pos = new Map<string, 'b' | 'a' | 'r' | 'l'>();
    const mute = new Set<string>();
    const kk = k, rr = (narrow ? 15 : 19) * kk, ch = (narrow ? 7.4 : 7.8) * kk, chs = 6.2 * kk, lh = (narrow ? 16 : 31) * kk;
    const placed: LBox[] = [];
    const discs: LBox[] = focusCells.map((x) => ({ x0: x.c[0] - rr, x1: x.c[0] + rr, y0: x.c[1] - rr, y1: x.c[1] + rr }));
    const walks = walkBoxes.map((w) => w.b);
    const box = (x: (typeof focusCells)[number], at: 'b' | 'a' | 'r' | 'l'): LBox => {
      const w = Math.max(shortName(x).length * ch, narrow ? 0 : Math.max(13 * ch, subLen(x) * chs));
      if (at === 'r') return { x0: x.c[0] + rr + 5 * kk, x1: x.c[0] + rr + 5 * kk + w, y0: x.c[1] - lh / 2, y1: x.c[1] + lh / 2 };
      if (at === 'l') return { x0: x.c[0] - rr - 5 * kk - w, x1: x.c[0] - rr - 5 * kk, y0: x.c[1] - lh / 2, y1: x.c[1] + lh / 2 };
      const y0 = at === 'a' ? x.c[1] - rr - lh - 4 * kk : x.c[1] + rr + 3 * kk;
      return { x0: x.c[0] - w / 2, x1: x.c[0] + w / 2, y0, y1: y0 + lh };
    };
    for (const x of [...focusCells].sort((a, b) => a.c[1] - b.c[1])) {
      const own = discs[focusCells.indexOf(x)];
      const clash = (b: LBox, soft: boolean) =>
        placed.some((q) => lhit(b, q)) || discs.some((d) => d !== own && lhit(b, d)) || (!soft && walks.some((q) => lhit(b, q)));
      const order = ['b', 'a', 'r', 'l'] as const;
      const free = order.find((o) => !clash(box(x, o), false)) ?? order.find((o) => !clash(box(x, o), true));
      const at = free ?? 'b';
      pos.set(x.area.key, at);
      // On a phone a name with no free spot at all is left off (it would sit on another place); tap the place to see it.
      if (!free && narrow && !isYou(x) && x.area.key !== areaKey) { mute.add(x.area.key); continue; }
      placed.push(box(x, at));
    }
    const hidden = new Set(walkBoxes.filter((w) => placed.some((q) => lhit(w.b, q)) || discs.some((d) => lhit(w.b, d))).map((w) => w.i));
    return { pos, placed, hidden, mute };
  });
  const labelPos = $derived(labelLayout.pos);
  const hiddenWalk = $derived(labelLayout.hidden);
  const mutedNames = $derived(labelLayout.mute);
  /**
   * v0.26.2: where each long road's sign stands. Several roads often leave the land from the same place (the isle's
   * north shore has five), so their signs piled up on one spot. Each sign now slides out along its own road, past
   * the border, until it clears the signs already placed and the place names.
   */
  const exitSigns = $derived.by(() => {
    const out = new Map<string, { at: [number, number]; below: boolean }>();
    if (!focus) return out;
    const kk = k;
    const taken: LBox[] = [...labelLayout.placed, ...walkBoxes.filter((w) => !labelLayout.hidden.has(w.i)).map((w) => w.b)];
    for (const e of edges.filter((e) => e.a.id === focus || e.b.id === focus)) {
      const to = e.a.id === focus ? e.b : e.a;
      const ex = exitOf(to);
      if (!ex || fogged(to)) continue;
      const dx = to.x * STEP - ex.from[0], dy = to.y * STEP - ex.from[1];
      const len = Math.hypot(dx, dy) || 1;
      const ux = dx / len, uy = dy / len;
      const below = ex.at[1] > ex.from[1];
      const name = `➜ ${to.name}`;
      const w = Math.max(name.length * 7.4, 22 * 6) * kk;
      const boxAt = (p: [number, number]): LBox =>
        below ? { x0: p[0] - w / 2, x1: p[0] + w / 2, y0: p[1] + 8 * kk, y1: p[1] + 38 * kk }
        : { x0: p[0] - w / 2, x1: p[0] + w / 2, y0: p[1] - 36 * kk, y1: p[1] - 4 * kk };
      let at: [number, number] = ex.at;
      for (let step = 0; step <= 12; step++) {
        const p: [number, number] = [ex.at[0] + ux * step * 26 * kk, ex.at[1] + uy * step * 26 * kk];
        if (!taken.some((q) => lhit(boxAt(p), q))) { at = p; break; }
        if (step === 12) at = [ex.at[0] + ux * 26 * kk, ex.at[1] + uy * 26 * kk];
      }
      taken.push(boxAt(at));
      out.set(e.road.a + e.road.b, { at, below });
    }
    return out;
  });
  /** v0.13.0: a city's districts drawn as a walled town (paving, houses, walls, towers, gates). */
  const town = $derived(focusCells.length ? townLook(focusCells, focusLinks) : null);
  const focusTerr = $derived(focus ? territories.find((t) => t.r.id === focus) : undefined);
  /** v0.29.9: a walk between two places is a bent trail from one clearing's rim to the other's. */
  const rimOf = (x: AreaCell) => (x.area.type === 'city' || !x.poly.length ? 0 : Math.hypot(x.poly[0][0] - x.c[0], x.poly[0][1] - x.c[1]) * 0.85);
  const trailOf = (l: { a: AreaCell; b: AreaCell }) => trail(l.a.c, l.b.c, l.a.area.key < l.b.area.key ? l.a.area.key + l.b.area.key : l.b.area.key + l.a.area.key, rimOf(l.a), rimOf(l.b));
  const wallD = $derived(town ? town.walls.map(([a, b]) => `M${a[0].toFixed(1)} ${a[1].toFixed(1)}L${b[0].toFixed(1)} ${b[1].toFixed(1)}`).join('') : '');
  const hereCount = $derived(social.data?.here?.length ?? 0);

  function pickLand(id: string) {
    selected = id;
    panel = 'land';
    sheetOpen = true;
  }
  function pickArea(cell: AreaCell) {
    // v0.17.0: while planning a walk, tapping a place adds it to the route (or takes it out).
    if (walkPlan.on && cell.area.land === hereRegion && cell.area.type !== 'lair' && !cell.area.district) {
      planToggle(cell.area.zone.id);
      return;
    }
    areaKey = cell.area.key;
    panel = 'area';
    sheetOpen = true;
    if (focus !== cell.area.land) openRegion(cell.area.land);
  }
  async function openRegion(id: string) {
    const t = territories.find((x) => x.r.id === id);
    if (!t || !scroller) return;
    focus = id;
    selected = id;
    if (id === hereRegion) { areaKey = myAreaKey; panel = 'area'; }
    // On phones the sheet folds away so the whole land shows; tapping an area opens it again.
    if (narrow) sheetOpen = false;
    const xs = t.poly.map((q) => q[0]), ys = t.poly.map((q) => q[1]);
    const bw = Math.max(...xs) - Math.min(...xs), bh = Math.max(...ys) - Math.min(...ys);
    const vh = visibleH();
    const nz = Math.min(ZMAX, scroller.clientWidth / (bw * 1.3), vh / (bh * 1.3));
    clearTimeout(gestureTimer);
    gesture = null;
    zoom = nz;
    await tick();
    const cx = (Math.max(...xs) + Math.min(...xs)) / 2, cy = (Math.max(...ys) + Math.min(...ys)) / 2;
    scroller.scrollLeft = (cx - box.x0) * zoom - scroller.clientWidth / 2;
    scroller.scrollTop = (cy - box.y0) * zoom - vh / 2;
  }
  /** The height of the map you can see: on phones the panel sheet covers the lower part. */
  function visibleH() {
    if (!scroller) return 0;
    return narrow ? scroller.clientHeight * (sheetOpen ? 0.38 : 1) - (sheetOpen ? 0 : 74) : scroller.clientHeight;
  }
  async function toWorld() {
    const id = focus;
    focus = null;
    clearTimeout(gestureTimer);
    gesture = null;
    zoom = narrow ? 0.8 : 1;
    await tick();
    centreOn(id ?? hereRegion);
  }
  /** Where a long road leaves the focused land: from the nearest area to the border towards the other land. */
  function exitOf(to: Region): { from: [number, number]; at: [number, number] } | null {
    const t = territories.find((x) => x.r.id === focus);
    if (!t || !focusCells.length) return null;
    let best = focusCells[0], bd = Infinity;
    for (const x of focusCells) {
      const d = Math.hypot(x.c[0] - to.x * STEP, x.c[1] - to.y * STEP);
      if (d < bd) [best, bd] = [x, d];
    }
    const dx = to.x * STEP - best.c[0], dy = to.y * STEP - best.c[1];
    let f = 0;
    while (f < 1 && insidePoly([best.c[0] + dx * f, best.c[1] + dy * f], t.poly)) f += 0.01;
    return { from: best.c, at: [best.c[0] + dx * f, best.c[1] + dy * f] };
  }
  // v0.31.3: the coin mark on a place where you can sell: a city quarter with a buyer in it (Junk Dealer, Market,
  // auction house), a village or a guild settlement with a trade post. Worked out once per spot list, not per marker.
  const sellQuarters = $derived.by(() => {
    const out = new Set<string>();
    for (const sp of city.spots) if (sellsAt(sp)) { out.add(sp.city); out.add(`${sp.city}:${districtOf(sp)}`); }
    return out;
  });
  const sellsHere = (x: AreaCell) =>
    x.area.type === 'village' ? true
    : x.area.type === 'city' ? sellQuarters.has(x.area.district ? `${x.area.zone.id}:${x.area.district}` : x.area.zone.id)
    : x.area.type === 'settlement' ? (x.area.zone.city ? sellQuarters.has(x.area.zone.id) : !!x.area.zone.trade)
    : false;
  // v0.22.11: a gathering place is a resource site; a guild's works on it show their own icon and colour.
  const siteOf = (x: AreaCell) => (x.area.type === 'gather' ? siteState(x.area.zone) : null);
  const worksOf = (x: AreaCell) => (x.area.type === 'gather' ? siteWorks(x.area.zone) : null);
  const areaIcon = (x: AreaCell) =>
    worksOf(x) ? (typeOf(worksOf(x)!.type)?.icon ?? '🏗') : x.area.type === 'settlement' ? (typeOf(stlOf(x)?.type ?? '')?.icon ?? '🏗') : x.area.type === 'city' ? (DISTRICTS.find((d) => d.id === x.area.district)?.icon ?? '🏰') : x.area.type === 'gather' ? GATHER_INFO[x.area.zone.gather!].icon : x.area.type === 'lair' ? '☠' : x.area.type === 'dungeon' ? (DUNGEON_KIND[game.dungeons.find((d) => d.id === x.area.dungeon)?.kind ?? 'crypt']?.icon ?? '🕳️') : x.area.type === 'village' ? (x.area.zone.trade === 'town' ? '🏘' : '🏡') : '⚔';
  // v0.29.7: painted marker icons (src/assets/art/icon-<key>.webp); the emoji stays where a picture is missing.
  const areaPic = (x: AreaCell): string | null => {
    const w = worksOf(x);
    const t = x.area.type;
    const key = w ? `stl-${w.type}` : t === 'settlement' ? `stl-${stlOf(x)?.type ?? ''}` : t === 'city' ? (x.area.district ? `district-${x.area.district}` : 'city')
      : t === 'gather' ? `gather-${x.area.zone.gather}` : t === 'lair' ? 'lair'
      : t === 'dungeon' ? `dungeon-${game.dungeons.find((d) => d.id === x.area.dungeon)?.kind ?? 'crypt'}`
      : t === 'village' ? (x.area.zone.trade === 'town' ? 'town' : 'village')
      : `hunt-${byId[x.area.land] ? terrainOf(byId[x.area.land]) : 'meadow'}`;
    return artUrl(`icon-${key}`);
  };
  // v0.30.2: painted land markers on the world map: a capital, a land with a city (peaceful ground), or open country.
  const capitalLands = $derived(new Set(game.zones.filter((z) => z.city && z.region && sides.list.some((s) => s.capital === z.name)).map((z) => z.region!)));
  const cityLands = $derived(new Set(game.zones.filter((z) => z.city && z.region).map((z) => z.region!)));
  const landKind = (r: Region) => (capitalLands.has(r.id) ? 'capital' : cityLands.has(r.id) ? 'town' : 'wild');
  const landPic = (r: Region): string | null => artUrl(landKind(r) === 'capital' ? 'icon-land-capital' : landKind(r) === 'town' ? 'icon-land-town' : 'icon-land');
  const areaFill = (x: AreaCell) =>
    x.area.type === 'settlement' ? (stlOf(x)?.color ?? '#c9a14a') : x.area.type === 'city' ? '#d9b25a' : x.area.type === 'gather' ? '#7d9b56' : x.area.type === 'lair' ? '#9b2d14' : x.area.type === 'dungeon' ? '#4a3f5c' : x.area.type === 'village' ? '#b8864a' : color({ ...byId[x.area.land], min_level: x.area.level } as Region);
  // v0.32.2: the hero's pitched camp.
  const myCamp = $derived(game.me?.clime?.my_camp ?? null);
  const isYou = (x: AreaCell) =>
    x.area.district || x.area.dungeon ? x.area.key === myAreaKey : x.area.zone.id === c.location && (x.area.type !== 'lair' || areaKey === x.area.key);

  // v0.6.1: officers choose where a new building goes. Lands are the cells of the nearest land heart,
  // so the spot must be nearer this land's heart than any other's (the server checks the same).
  let svgEl = $state<SVGSVGElement>();
  let spotWhy = $state<string | null>(null);
  function pickSpot(e: MouseEvent) {
    const land = settle.picking ? byId[settle.picking] : null;
    if (!land || !svgEl || dragging) return;
    const m = svgEl.getScreenCTM();
    if (!m) return;
    const pt = new DOMPoint(e.clientX, e.clientY).matrixTransform(m.inverse());
    const x = +(pt.x / STEP).toFixed(3), y = +(pt.y / STEP).toFixed(3);
    let near = land, nd = Infinity;
    for (const r of game.regions) {
      const d = (r.x - x) ** 2 + (r.y - y) ** 2;
      if (d < nd) [near, nd] = [r, d];
    }
    const d = Math.hypot(x - land.x, y - land.y);
    spotWhy =
      near.id !== land.id ? `That spot lies outside ${land.name}`
      : d < 0.22 ? 'Too close to the heart of the land'
      : d > 1.2 ? 'Too far out, at the edge of the wilds'
      : (settle.data?.settlements ?? []).some((st) => st.region === land.id && Math.hypot(st.x - x, st.y - y) < 0.16) ? 'Another building already stands there'
      : null;
    if (!spotWhy) settle.spot = { x, y };
    e.stopPropagation();
  }
</script>

<div class="umap" class:narrow class:folded={!sheetOpen}>
  <div class="map-col">
      {#if settle.picking}
        <p class="small pickbar">
          📍 Tap a spot inside {nameOf(settle.picking)} for the new building.
          {#if spotWhy}<span class="bad">{spotWhy}.</span>{:else if settle.spot}<span class="good">Spot chosen.</span>{/if}
          <button class="link small" onclick={() => { settle.picking = null; settle.spot = null; spotWhy = null; }}>Cancel</button>
        </p>
      {/if}
    <div class="map-box">
      <div class="scroller" class:dragging bind:this={scroller} onpointerdown={down} onpointermove={move} onpointerup={up}
        onpointerleave={up} onclickcapture={swallow} role="presentation">
        <!-- v0.21.0: the map is three stacked layers on a stage that is zoomed with a CSS transform, so a zoom only
             re-rasterises it and never rebuilds it: the painted background (static, its own layer), the live map,
             and the pulsing marks (their own layer, animated by the compositor). -->
        <div class="sizer" style="width:{box.w * zoom}px;height:{box.h * zoom}px">
        <div class="stage" class:pinching={!!gesture} style="width:{box.w}px;height:{box.h}px;transform:{gesture ? `translate(${gesture.tx}px,${gesture.ty}px) scale(${zoom * gesture.s})` : `scale(${zoom})`}">
        <svg class="paint" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} aria-hidden="true">
          <MapPaint {box} lands={territories} {outline} outlinePath={valleyPath} {coast} step={STEP} zoom={zoom * (gesture?.s ?? 1)} {view} />
        </svg>
        <svg class="live" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} role="group" aria-label="World map"
          bind:this={svgEl} onclickcapture={(e) => settle.picking && pickSpot(e)} class:picking={!!settle.picking}>
          <defs>
            <clipPath id="tv-you-clip" clipPathUnits="objectBoundingBox"><circle cx="0.5" cy="0.5" r="0.5" /></clipPath>
            <pattern id="tv-paving" patternUnits="userSpaceOnUse" width="9" height="6">
              <rect width="9" height="6" fill="#8a7d66" />
              <path d="M0 0H9M0 3H9M0 6H9M2.5 0V3M7 0V3M0.5 3V6M5 3V6" stroke="#5e5442" stroke-width="0.45" fill="none" />
              <rect x="3.1" y="0.5" width="3.2" height="2" fill="#978a72" />
              <rect x="5.7" y="3.5" width="2.6" height="2" fill="#7d705a" />
            </pattern>
            <radialGradient id="tv-map-glow">
              <stop offset="0%" stop-color="#c9a14a" stop-opacity="0.16" />
              <stop offset="100%" stop-color="#c9a14a" stop-opacity="0" />
            </radialGradient>
          </defs>
          <!-- v0.21.0: --k (1 / zoom) is set only on the groups whose lines keep their width on screen, so a zoom
               restyles those lines and not every element of the map.
               v0.26.4: lands, roads, fog and place marks exist only near the part of the map on screen (landNear), so
               zooming and scrolling restyle and repaint a few hundred shapes instead of the whole world's ten thousand. -->
          <g class="lands" style="--k:{k}">
          {#each territories.filter((t) => !t.r.water && landNear(t.r.id, 1.5)) as t (t.r.id)}
            {@const st = landState(t.r)}
            <g class="land {st}" class:selected={selected === t.r.id} style="--o:{ownerColor(t.r)}" onclick={() => !fogged(t.r) && !focus && pickLand(t.r.id)} role="presentation">
              <path d={t.d} class="hitarea" />
              <path d={t.d} class="border" />
            </g>
          {/each}
          </g>
          {#each kingdoms as k (k.side)}
            <g class="kingdom" style="--o:{k.color}">
              <path d={k.d} class="band" />
              <path d={k.d} class="line" />
            </g>
          {/each}
          <g style="--k:{k}">
          {#each realms as rm (rm.key)}
            <g class="realm" style="--o:{rm.color}">
              <path d={rm.d} class="band" />
              <path d={rm.d} class="line" />
            </g>
          {/each}
          </g>
          <!-- Siege markers. Guild buildings are drawn on their own plots further down (v0.16.6). -->
          <g class="markers">
            {#each game.regions.filter((r) => activeSiege(r.id)) as r (r.id)}
              {@const sg = activeSiege(r.id)!}
              <g class="siege-hit" transform="translate({r.x * STEP + R * 1.05} {r.y * STEP - R * 1.05})">
                <title>{sg.attacker_name} besieges {r.name}</title>
                <circle r="11" />
              </g>
            {/each}
            <!-- v0.26.7: world events on a land or its trade posts. -->
            {#each evLands as r (r.id)}
              {@const evs = eventsIn(r.id)}
              <g class="event-hit" role="button" tabindex="-1" transform="translate({r.x * STEP - R * 1.05} {r.y * STEP - R * 1.05})"
                onclick={(e) => { e.stopPropagation(); news.open = true; }} onkeydown={() => {}}>
                <title>{evs.map((e) => `${trData(e.name)} (${trData(e.place)})`).join(', ')}</title>
                <circle r="13" />
              </g>
            {/each}
          </g>
          <!-- v0.6.0 fog: unknown lands are clouded over, lands at the edge of what you know are veiled. -->
          {#each territories.filter((t) => t.r.water || landNear(t.r.id, 1.5)) as t (t.r.id)}
            {#if fogged(t.r)}<path d={t.d} class="fog" />{:else if !t.r.water && !seen(t.r)}<path d={t.d} class="veil" />{/if}
          {/each}
          {#if settle.picking && settle.spot}
            <g class="ghost" transform="translate({settle.spot.x * STEP} {settle.spot.y * STEP})"><circle r="11" /><text dy="0.36em">🏗</text></g>
          {/if}
          {#if hereRegion && byId[hereRegion]}
            <circle cx={byId[hereRegion].x * STEP} cy={byId[hereRegion].y * STEP} r={STEP * 1.6} fill="url(#tv-map-glow)" />
          {/if}
          <!-- v0.21.0: the world layer stays built while a region is open (hidden), so going back and forth is instant. -->
          <g class="world-layer" style:display={focus ? 'none' : null}>
          <g class="roads" style="--k:{k}">
          {#each edges.filter((e) => (landNear(e.a.id, 3) || landNear(e.b.id, 3)) && knownRoad(e.a.id, e.b.id)) as e (e.road.a + e.road.b)}
            {@const planned = routeRoads.has([e.a.id, e.b.id].sort().join('|'))}
            {@const sealed = !e.a.open || !e.b.open}
            {@const mine = e.a.id === hereRegion || e.b.id === hereRegion}
            {@const going = headingTo && mine && (e.a.id === headingTo || e.b.id === headingTo)}
            {@const ship = e.road.kind === 'ship'}
            <line
              x1={e.a.x * STEP} y1={e.a.y * STEP} x2={e.b.x * STEP} y2={e.b.y * STEP}
              class="road" class:ship class:quiet={ship && !mine && !planned && e.a.id !== selected && e.b.id !== selected}
              class:sealed class:mine class:going class:planned class:moving={!!going}
            />
            {#if !sealed && (mine || planned || e.a.id === selected || e.b.id === selected)}
              <text class="road-time" x={((e.a.x + e.b.x) / 2) * STEP} y={((e.a.y + e.b.y) / 2) * STEP} dy="-0.5em">
                {#if e.road.kind === 'ship' && !e.road.fare}⛵{:else}{e.road.kind === 'ship' ? '⛵ ' : ''}{fmt(secs(e.road.seconds))}{e.road.fare ? ` · ${e.road.fare} 🪙` : ''}{/if}
              </text>
            {/if}
          {/each}
          </g>
          <!-- v0.12.6: every land split into its areas -->
          <g style="--k:{k}">
            {#each shownAreas as [id, cs] (id)}{#each cs as x (x.area.key)}{#if x.d}<path d={x.d} class="area-line" />{/if}{/each}{/each}
          </g>
          {#each shownAreas as [id, cs] (id)}
            {#each cs as x (x.area.key)}
              {#if Math.hypot(x.c[0] - byId[id].x * STEP, x.c[1] - byId[id].y * STEP) > 36}
                <g class="amark" class:known={discovered.has(x.area.zone.id) || x.area.type === 'dungeon'} transform="translate({x.c[0].toFixed(1)} {x.c[1].toFixed(1)})"
                  onclick={() => pickArea(x)} role="presentation">
                  <title>{x.area.name}</title>
                  <circle r="10" style="fill:{areaFill(x)}" />{#if areaPic(x)}<image class="youpic" href={areaPic(x)} x="-9.5" y="-9.5" width="19" height="19" clip-path="url(#tv-you-clip)" />{:else}<text dy="0.36em">{areaIcon(x)}</text>{/if}
                </g>
              {/if}
            {/each}
          {/each}
          <!-- v0.16.6: guild buildings on their plots -->
          {#each [...plots.entries()].filter(([id]) => !fogged(byId[id])) as [id, ps] (id)}
            {#each ps as x (x.area.key)}
              {@const b = stlOf(x)}
              {#if b}
                <g class="plot" transform="translate({x.c[0]} {x.c[1]})" onclick={() => pickArea(x)} role="presentation">
                  <title>{b.name} ({typeOf(b.type)?.name}, level {b.level ?? 1}) · {b.guild_tag}</title>
                  <SettlementArt info={plotInfo(b)} poly={x.poly.map((q) => [q[0] - x.c[0], q[1] - x.c[1]])} R={plotRadius(b.type, b.level)} />
                </g>
              {/if}
            {/each}
          {/each}
          {#each realms.filter((rm) => rm.shown && rm.lands.some(seen)) as rm (rm.key)}
            <text class="realm-name" x={rm.x} y={rm.y} style="--o:{rm.color}">{rm.title}</text>
          {/each}
          {#each seaLabels as t (t.r.id)}
            <text class="sea-name" x={t.x} y={t.y}>{t.r.name}</text>
          {/each}
          {#each kingdoms as k (k.side)}
            <text class="kingdom-name" x={k.x} y={k.y} style="--o:{k.color}">{k.crest} {k.name}</text>
          {/each}
          {#each continents as ct (ct.id)}
            <text class="kingdom-name continent-name" x={ct.x} y={ct.y}>{ct.name}</text>
          {/each}
          {#if hasSea}<text class="sea-name" x={Math.sin(2.36) * (DISC_R + 1.8) * STEP} y={-Math.cos(2.36) * (DISC_R + 1.8) * STEP}>The Open Sea</text>{/if}
          {#each game.regions.filter((r) => !r.water && landNear(r.id, 1.5) && !fogged(r)) as r (r.id)}
            {@const st = landState(r)}
            {@const R = r.parent ? RP : RL}
            <g
              class="node {st}"
              class:selected={selected === r.id}
              class:unknown={!seen(r)}
              class:risky={risky(r)}
              style="--c:{ink(r)};--lc:{glow(r)}"
              transform="translate({r.x * STEP} {r.y * STEP})"
              role="button"
              tabindex="0"
              aria-label="{r.name}, {levels(r)}"
              onclick={() => (selected === r.id && panel === 'land' && seen(r) ? openRegion(r.id) : pickLand(r.id))}
              ondblclick={() => seen(r) && openRegion(r.id)}
              onkeydown={(ev) => (ev.key === 'Enter' || ev.key === ' ') && pickLand(r.id)}
            >
              <circle class="hit" r={R + 14} />
              {#if stops.includes(r.id)}<circle class="stop-ring" r={R + 6} />{/if}
              {#if st === 'sealed'}
                <rect class="shape" x={-R * 0.8} y={-R * 0.8} width={R * 1.6} height={R * 1.6} rx="6" transform="rotate(45)" />
              {:else}
                <circle class="shape" r={R} />
              {/if}
              {#if seen(r) && r.owner_kind && r.owner_kind !== 'none'}
                <g class="banner" transform="translate({-R * 0.95} {-R * 0.95})" style="--o:{ownerColor(r)}">
                  <path d="M-9 -10 h18 v9 q0 8 -9 12 q-9 -4 -9 -12 Z" />
                  <text dy="0.3em" y="-1">{r.owner_kind === 'monster' ? '☠' : r.owner_kind === 'faction' ? '⚑' : r.owner_kind === 'guild' ? '⚔' : '★'}</text>
                </g>
              {/if}
              {#if st !== 'sealed' && seen(r) && landPic(r)}
                {@const ir = landKind(r) === 'capital' ? R * 1.18 : R - 1.5}
                {#if landKind(r) === 'capital'}<circle class="crown-ring" r={ir + 2.5} />{/if}
                <image class="landpic" href={landPic(r)} x={-ir} y={-ir} width={ir * 2} height={ir * 2} clip-path="url(#tv-you-clip)" />
                {#if risky(r)}<text class="risk" x={R * 0.8} y={R * 0.85}>⚠</text>{/if}
              {:else}
                <text class="glyph" dy="0.36em">{st === 'here' ? '⌂' : st === 'sealed' ? '✕' : !seen(r) ? '?' : risky(r) ? '⚠' : '◉'}</text>
              {/if}
              {#if hasQuest(r) && st !== 'sealed'}<text class="quest" x={R * 0.75} y={-R * 0.7}>📜</text>{/if}
              <text class="name" class:prov={!!r.parent} y={R + 18}>{r.name}</text>
              <text class="lv" y={R + 34}>{st === 'here' ? 'you are here' : levels(r)}</text>
            </g>
          {/each}
          </g>
          {#if focus}
            <g style="--k:{k}">
            <!-- v0.12.6: the region layer, one land up close -->
            {#each territories.filter((t) => t.r.id !== focus) as t (t.r.id)}<path d={t.d} class="dim" />{/each}
            <!-- v0.29.9: the land is one piece of country; its places are clearings on it, joined by trails -->
            <path d={focusTerr?.d} class="wash" />
            {#if town}
              {#each focusCells.filter((x) => x.area.type === 'city') as x (x.area.key)}<path d={x.d} class="paving" />{/each}
              {#each focusCells.filter((x) => x.area.type === 'city') as x (x.area.key)}<circle cx={x.c[0]} cy={x.c[1]} r="12" class="plaza" />{/each}
              <g class="houses">
                {#each town.houses as h, i (i)}
                  <rect x={h.x - h.w / 2 + 0.5} y={h.y - h.h / 2 + 0.6} width={h.w} height={h.h} transform="rotate({h.r} {h.x} {h.y})" class="shadow" />
                  <rect x={h.x - h.w / 2} y={h.y - h.h / 2} width={h.w} height={h.h} transform="rotate({h.r} {h.x} {h.y})" style="fill:{h.roof}" />
                  <line x1={h.x - h.w / 2} y1={h.y} x2={h.x + h.w / 2} y2={h.y} transform="rotate({h.r} {h.x} {h.y})" class="ridge" />
                {/each}
              </g>
            {/if}
            {#each focusCells as x (x.area.key)}
              {#if x.area.type !== 'city'}<path d={x.d} class="clearing" class:lair={x.area.type === 'lair'} class:deep={x.area.type === 'dungeon'} />{/if}
              <path d={x.d || focusTerr?.d} class="area-fill" class:site={x.area.type !== 'city'} class:on={x.area.key === areaKey} style="fill:{areaFill(x)}"
                onclick={() => pickArea(x)} role="presentation" />
            {/each}
            {#each focusCells as x (x.area.key)}{#if x.d}<path d={x.d} class="area-line hot" class:street={x.area.type === 'city'} />{/if}{/each}
            {#if town}
              <g class="walls">
                <path d={wallD} class="w0" /><path d={wallD} class="w1" /><path d={wallD} class="w2" />
                {#each town.towers as t, i (i)}<circle cx={t[0]} cy={t[1]} r="3.4" class="tower" /><circle cx={t[0]} cy={t[1]} r="1.6" class="tower-top" />{/each}
                {#each town.gates as g, i (i)}<rect x={g[0] - 3.2} y={g[1] - 3.2} width="6.4" height="6.4" rx="1" class="gate" />{/each}
              </g>
            {/if}
            {#each focusPlots as x (x.area.key)}
              {@const b = stlOf(x)}
              {#if b}
                <g class="plot" class:on={x.area.key === areaKey} transform="translate({x.c[0]} {x.c[1]})" onclick={() => pickArea(x)} role="button" tabindex="0"
                  aria-label="{b.name}, {typeOf(b.type)?.name}" onkeydown={(ev) => (ev.key === 'Enter' || ev.key === ' ') && pickArea(x)}>
                  <SettlementArt info={plotInfo(b)} poly={x.poly.map((q) => [q[0] - x.c[0], q[1] - x.c[1]])} R={plotRadius(b.type, b.level)} />
                </g>
              {/if}
            {/each}
            {#each edges.filter((e) => e.a.id === focus || e.b.id === focus) as e (e.road.a + e.road.b)}
              {@const to = e.a.id === focus ? e.b : e.a}
              {@const ex = exitOf(to)}
              {@const sign = exitSigns.get(e.road.a + e.road.b)}
              {#if ex && sign && !fogged(to)}
                {@const below = sign.below}
                <line x1={ex.from[0]} y1={ex.from[1]} x2={to.x * STEP} y2={to.y * STEP} class="road mine" class:planned={routeRoads.has([e.a.id, e.b.id].sort().join('|'))} />
                <g class="exit" transform="translate({sign.at[0]} {sign.at[1]})" onclick={() => pickLand(to.id)} role="presentation">
                  <circle r={6 * k} />
                  <text class="exit-t" y={(below ? 20 : -22) * k} style="font-size:{13 * k}px;stroke-width:{4 * k}px">➜ {to.name}</text>
                  <text class="exit-s" y={(below ? 34 : -8) * k} style="font-size:{11 * k}px;stroke-width:{3 * k}px">{to.open ? `long road · ${fmt(secs(e.road.seconds))}` : 'sealed'}</text>
                </g>
              {/if}
            {/each}
            {#each focusLinks as l, i (i)}
              {@const toPlot = l.a.area.type === 'settlement' ? l.a : l.b.area.type === 'settlement' ? l.b : null}
              {#if toPlot && toPlot.area.key !== areaKey}
                <line x1={l.a.c[0]} y1={l.a.c[1]} x2={l.b.c[0]} y2={l.b.c[1]} class="walk lane" />
              {:else if l.s > 0}
                {@const tr = trailOf(l)}
                <path d={tr.d} class="trail" /><path d={tr.d} class="walk" />
                {#if !hiddenWalk.has(i)}<text class="walk-t" x={tr.mid[0]} y={tr.mid[1] - 5 * k} style="font-size:{11.5 * k}px;stroke-width:{3.5 * k}px">
                  {fmt(Math.max(10, Math.round(l.s * walkMul)))}
                </text>{/if}
              {:else if l.a.area.type !== 'city' || l.b.area.type !== 'city'}
                {@const tr = trailOf(l)}
                <path d={tr.d} class="trail" /><path d={tr.d} class="walk near" />
              {:else}
                <line x1={l.a.c[0]} y1={l.a.c[1]} x2={l.b.c[0]} y2={l.b.c[1]} class="walk near" />
              {/if}
            {/each}
            {#each focusCells as x (x.area.key)}
              {@const you = isYou(x)}
              {@const known = discovered.has(x.area.zone.id)}
              {@const rr = (narrow ? 15 : 19) * k}
              {@const lp = labelPos.get(x.area.key) ?? 'b'}
              {@const lx = lp === 'r' ? rr + 6 * k : lp === 'l' ? -rr - 6 * k : 0}
              {@const la = lp === 'r' ? 'start' : lp === 'l' ? 'end' : 'middle'}
              {@const st = siteOf(x)}
              {@const wk = st === 'enterprise' ? worksOf(x) : null}
              <g class="anode" class:you class:on={x.area.key === areaKey} class:unknown={!known} transform="translate({x.c[0]} {x.c[1]})"
                onclick={() => pickArea(x)} role="button" tabindex="0" aria-label={x.area.name}
                onkeydown={(ev) => (ev.key === 'Enter' || ev.key === ' ') && pickArea(x)}>
                <circle r={rr + 12 * k} class="hit" />
                {#if x.area.key === areaKey}<circle r={rr + 7 * k} class="ring" />{/if}
                <circle r={rr} class="disc" class:lair={x.area.type === 'lair' || st === 'wild'} style="stroke-width:{2.5 * k}px{wk ? `;stroke:${wk.color}` : ''}" />
                {#if st && st !== 'enterprise' && known}<text class="sitemark" x={-rr * 0.85} y={-rr * 0.55} style="font-size:{11 * k}px">{SITE_LABEL[st].icon}</text>{/if}
                {#if you && myPic}<image class="youpic" href={myPic} x={-rr + 1.25 * k} y={-rr + 1.25 * k} width={rr * 2 - 2.5 * k} height={rr * 2 - 2.5 * k} clip-path="url(#tv-you-clip)" />{:else if !you && (known || x.area.type !== 'hunt') && areaPic(x)}<image class="youpic" href={areaPic(x)} x={-rr + 1.25 * k} y={-rr + 1.25 * k} width={rr * 2 - 2.5 * k} height={rr * 2 - 2.5 * k} clip-path="url(#tv-you-clip)" />{:else}<text dy="0.36em" style="font-size:{(narrow ? 13 : 17) * k}px">{you ? '🧝' : known || x.area.type !== 'hunt' ? areaIcon(x) : '?'}</text>{/if}
                {#if myCamp && myCamp.zone === x.area.zone.id && !x.area.district && !x.area.dungeon}<text x={-rr * 0.95} y={rr * 0.95} style="font-size:{13 * k}px" class:campout={!myCamp.lit}><title>{myCamp.lit ? 'Your camp' : 'Your camp (the fire is out)'}</title>⛺</text>{/if}
                {#if questZoneSet.has(x.area.zone.id) && x.area.type !== 'lair'}<text x={rr * 0.9} y={-rr * 0.8} style="font-size:{13 * k}px">📜</text>{/if}
                {#if sellsHere(x)}<g class="coin" transform="translate({rr * 0.86} {rr * 0.72})"><title>You can sell here</title><circle r={8.5 * k} style="stroke-width:{1.8 * k}px" /><circle class="in" r={4.4 * k} style="stroke-width:{1.5 * k}px" /></g>{/if}
                {#if you && hereCount}
                  <g transform="translate({rr - 4 * k} {-rr - 3 * k})"><rect class="badge" y={-9 * k} rx={8 * k} width={(hereCount > 9 ? 36 : 30) * k} height={17 * k} />
                    <text class="badge-t" x={5 * k} y={4 * k} style="font-size:{11 * k}px">👥{hereCount}</text></g>
                {/if}
                {#if !mutedNames.has(x.area.key)}<text class="aname" x={lx} y={lp === 'a' ? -rr - (narrow ? 7 : 21) * k : lp === 'b' ? rr + 16 * k : (narrow ? 4 : -2) * k} style="text-anchor:{la};font-size:{(narrow ? 12.5 : 14.5) * k}px;stroke-width:{4 * k}px">{shortName(x)}</text>{/if}
                {#if !narrow}
                  <text class="asub" x={lx} y={lp === 'a' ? -rr - 7 * k : lp === 'b' ? rr + 30 * k : 12 * k} style="text-anchor:{la};font-size:{11.5 * k}px;stroke-width:{3.5 * k}px">
                    {x.area.type === 'city' ? (x.area.district ? `${city.spots.filter((sp) => sp.city === x.area.zone.id && districtOf(sp) === x.area.district).length} buildings` : __t('city')) : x.area.type === 'gather' ? `${GATHER_INFO[x.area.zone.gather!].name} · tier ${x.area.zone.gather_tier ?? 1}${wk ? ` · [${wk.guild_tag}]` : st === 'wild' ? ' · wild' : st === 'safe' ? ' · safe' : st === 'cleared' ? ' · cleared' : ''}` : x.area.type === 'dungeon' ? `Lv ${x.area.level}+ · ${plural(x.area.floors?.length ?? 1, 'floor', 'floors')}` : x.area.type === 'village' ? `${TRADE_SIZE[x.area.zone.trade ?? ''] ?? ''} · trade post` : `Lv ${x.area.level}${!x.area.monsters.length ? '' : x.area.type === 'lair' ? ` · ${plural(x.area.monsters.length, 'boss', 'bosses')}` : ` · ${plural(x.area.monsters.length, 'monster', 'monsters')}`}`}
                  </text>
                {/if}
              </g>
            {/each}
            {#each focusPlots as x (x.area.key)}
              {@const b = stlOf(x)}
              {#if b}
                {@const pr = plotRadius(b.type, b.level)}
                {@const you = myAreaKey === x.area.key}
                <g class="plabel" class:on={x.area.key === areaKey} transform="translate({x.c[0]} {x.c[1]})" onclick={() => pickArea(x)} role="presentation">
                  {#if x.area.key === areaKey}<circle r={pr + 3 * k} class="pring" style="stroke-width:{2.5 * k}px" />{/if}
                  {#if you}
                    <circle r={11 * k} class="pyou" style="stroke-width:{2 * k}px" />{#if myPic}<image class="youpic" href={myPic} x={-11 * k} y={-11 * k} width={22 * k} height={22 * k} clip-path="url(#tv-you-clip)" />{:else}<text dy="0.36em" style="font-size:{14 * k}px">🧝</text>{/if}
                  {/if}
                  {#if sellsHere(x)}<g class="coin" transform="translate({pr * 0.75} {-pr * 0.75})"><title>You can sell here</title><circle r={6 * k} style="stroke-width:{1.5 * k}px" /><circle class="in" r={3 * k} style="stroke-width:{1.2 * k}px" /></g>{/if}
                  <text class="aname pname" y={pr + 11 * k} style="text-anchor:middle;font-size:{(x.area.key === areaKey ? 13 : 11) * k}px;stroke-width:{3 * k}px">{typeOf(b.type)?.icon} {b.name}</text>
                  {#if !narrow && x.area.key === areaKey}
                    <text class="asub" y={pr + 25 * k} style="text-anchor:middle;font-size:{10.5 * k}px;stroke-width:{3 * k}px">{typeOf(b.type)?.name} · level {b.level ?? 1} · {b.guild_tag}{b.soldiers ? ` · 🛡 ${b.soldiers}` : ''}</text>
                  {/if}
                </g>
              {/if}
            {/each}
            {#if focus === hereRegion && walkDraft?.zones.length}<polyline points={lineOf(walkDraft.zones)} class="walkroute draft" />{/if}
            {#if focus === hereRegion && walkNow.length && !walkPlan.on}<polyline points={lineOf(walkNow)} class="walkroute" />{/if}
            {#if focus === hereRegion && walkPlan.on}
              {#each walkPlan.vias as v, i (v)}
                {@const q = zoneAt(v)}
                {#if q}<g class="via" transform="translate({q[0]} {q[1]})"><circle r={9 * k} /><text dy="0.36em" style="font-size:{10 * k}px">{i + 1}</text></g>{/if}
              {/each}
            {/if}
            {#each focusQuarters as x (x.area.key)}
              {@const p = focusPlots.find((q) => q.area.settlement === x.area.settlement)}
              {@const you = myAreaKey === x.area.key}
              {#if p}<line x1={p.c[0]} y1={p.c[1]} x2={x.c[0]} y2={x.c[1]} class="walk near" />{/if}
              <g class="anode quarter" class:you class:on={x.area.key === areaKey} transform="translate({x.c[0]} {x.c[1]})"
                onclick={() => pickArea(x)} role="button" tabindex="0" aria-label={x.area.name}
                onkeydown={(ev) => (ev.key === 'Enter' || ev.key === ' ') && pickArea(x)}>
                <circle r={15 * k} class="hit" />
                {#if x.area.key === areaKey}<circle r={13 * k} class="ring" />{/if}
                <circle r={10 * k} class="disc" style="stroke-width:{1.8 * k}px" />
                {#if you && myPic}<image class="youpic" href={myPic} x={-10 * k} y={-10 * k} width={20 * k} height={20 * k} clip-path="url(#tv-you-clip)" />{:else if !you && areaPic(x)}<image class="youpic" href={areaPic(x)} x={-10 * k} y={-10 * k} width={20 * k} height={20 * k} clip-path="url(#tv-you-clip)" />{:else}<text dy="0.36em" style="font-size:{11.5 * k}px">{you ? '🧝' : areaIcon(x)}</text>{/if}
                {#if x.area.key === areaKey}
                  <text class="aname" y={-12 * k} style="text-anchor:middle;font-size:{11 * k}px;stroke-width:{3 * k}px">{x.area.name}</text>
                {/if}
              </g>
            {/each}
            </g>
          {/if}
        </svg>
        {#if !focus}
          <svg class="fx pulse" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} aria-hidden="true">
            {#each pulsing as r (r.id)}
              <circle cx={r.x * STEP} cy={r.y * STEP} r={r.parent ? RP : RL} class:unknown={!seen(r)}
                style="stroke:{selected === r.id ? '#2b1d10' : risky(r) ? '#9b2d14' : ink(r)};stroke-width:{selected === r.id ? 3.5 : 3}px" />
            {/each}
          </svg>
          {#if goingLine}
            <svg class="fx going" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} style="--k:{k}" aria-hidden="true">
              <line x1={goingLine[0]} y1={goingLine[1]} x2={goingLine[2]} y2={goingLine[3]} class="road mine going" class:planned={goingLine[4]} />
            </svg>
          {/if}
        {/if}
        {#if evLands.length}
          <svg class="fx news" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} aria-hidden="true">
            {#each evLands as r (r.id)}
              <g class="event-mark" transform="translate({r.x * STEP - R * 1.05} {r.y * STEP - R * 1.05})">
                <circle r="11" />
                <text dy="0.36em">{eventsIn(r.id)[0].icon}</text>
              </g>
            {/each}
          </svg>
        {/if}
        {#if bannerLands.length}
          <svg class="fx banners" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} aria-hidden="true">
            {#each bannerLands as r (r.id)}
              {@const b = banners[r.owner_ref ?? '']}
              <g class="banner" class:charter={b.charter} transform="translate({r.x * STEP + R * 0.8} {r.y * STEP - R * 1.1})">
                <line x1="0" y1="0" x2="0" y2="22" />
                <path d="M0 0 L15 4 L0 9 Z" style="fill:{b.color}" />
              </g>
            {/each}
          </svg>
        {/if}
        {#if warLands.length}
          <svg class="fx warmap" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} aria-hidden="true">
            {#each warLands as r (r.id)}
              {@const rel = r.owner_kind === 'guild' ? relOf.get(r.owner_ref ?? '') : undefined}
              {#if rel === 'war' || rel === 'allied'}
                <circle class="wring {rel}" cx={r.x * STEP} cy={r.y * STEP} r={R * 1.15} />
              {/if}
              {#if claimed.has(r.id)}
                <g class="claim-mark" transform="translate({r.x * STEP - R * 1.05} {r.y * STEP + R * 1.05})">
                  <circle r="10" />
                  <text dy="0.35em">⚑</text>
                </g>
              {/if}
            {/each}
          </svg>
        {/if}
        {#if sieged.length}
          <svg class="fx siege" viewBox="{box.x0} {box.y0} {box.w} {box.h}" width={box.w} height={box.h} aria-hidden="true">
            {#each sieged as r (r.id)}
              {@const sg = activeSiege(r.id)!}
              <g class="siege-mark" transform="translate({r.x * STEP + R * 1.05} {r.y * STEP - R * 1.05})" style="--a:{sg.attacker_color}">
                <circle r="11" />
                <text dy="0.35em">⚔</text>
              </g>
            {/each}
          </svg>
        {/if}
        </div>
        </div>
      </div>
      <div class="ov crumbs">
        <button class="link" onclick={toWorld} disabled={!focus}>🌍 World</button>
        {#if focus}<span class="muted">›</span><button class="link" onclick={() => pickLand(focus!)}>{byId[focus]?.name}</button>{/if}
        {#if focus && pickedArea && pickedArea.area.land === focus}<span class="muted">›</span><span>{pickedArea.area.name}</span>{/if}
        {#if !focus}<span class="muted small hint">{narrow ? 'tap a land, then open it' : 'click a land to see it, double-click to open its region'}</span>{/if}
      </div>
      <div class="ov tools">
        <button class="zoomb" onclick={() => zoomTo(zoom * 1.25)} aria-label="Zoom in" title="Zoom in">＋</button>
        <button class="zoomb" onclick={() => zoomTo(zoom / 1.25)} aria-label="Zoom out" title="Zoom out">－</button>
        <button onclick={() => { focus = null; fitAll(); }} title="Show the whole map">⛶</button>
        <button onclick={() => (focus ? openRegion(focus) : centreOn(hereRegion))} title="Where am I">⌂</button>
        <button onclick={() => (news.open = true)} title="World news" aria-label="World news">📰</button>
      </div>
      {#if news.open}<WorldNews modal />{/if}
      <div class="ov floats">
        {@render overlay?.()}
  {#if walkPlan.on && walkPlan.dest}
    <div class="panel route float">
      <div class="spread">
        <strong>🧭 Your route to {zoneName(walkPlan.dest)}</strong>
        <button class="link small" onclick={planEnd}>Cancel</button>
      </div>
      <p class="small muted">Tap places on the map to pass through them, in the order you tap. Tap one again to take it out. Each leg takes the shortest path.</p>
      {#if walkPlan.vias.length}
        <ol class="small">
          {#each walkPlan.vias as v (v)}<li>{zoneName(v)} <button class="link small" onclick={() => planToggle(v)} aria-label="Remove stop">✕</button></li>{/each}
          <li><strong>{zoneName(walkPlan.dest)}</strong></li>
        </ol>
      {/if}
      {#if walkDraft}
        <p class="small">{walkDraft.zones.length} {walkDraft.zones.length === 1 ? 'stop' : 'stops'}: {walkDraft.zones.map(zoneName).join(' → ')} · about {fmt(walkDraftSecs)}</p>
      {:else}
        <p class="small bad">No known path links those places.</p>
      {/if}
      <div class="row">
        <button class="primary" disabled={!walkDraft?.zones.length || !!c.action || game.busy} onclick={goWalk}>Walk this route</button>
      </div>
    </div>
  {:else if walkNow.length > 1}
    <div class="panel route float">
      <div class="spread"><strong>🚶 Walking: {walkNow.map(zoneName).join(' → ')}</strong></div>
      <div class="row"><button class="small" disabled={game.busy} onclick={stopWalk}>Stop at the next place</button></div>
    </div>
  {/if}
  {#if plan}
    <div class="panel route float">
      <div class="spread">
        <strong>Planned route</strong>
        <button class="link small" onclick={() => (stops = [])}>Clear</button>
      </div>
      <ol class="small">
        {#each stops as s, i (s + i)}
          <li>
            <span class:bad={plan.broken === s}>{nameOf(s)}</span>
            {#if byId[s] && risky(byId[s])}<span class="bad" title="Well above your level"> ⚠ Lv {byId[s].min_level}+</span>{/if}
            <button class="link small" onclick={() => (stops = stops.filter((_, j) => j !== i))} aria-label="Remove stop">✕</button>
          </li>
        {/each}
      </ol>
      {#if plan.broken}
        <p class="small bad">No known road reaches {nameOf(plan.broken)} from the stop before it.</p>
      {:else}
        <p class="small muted">
          {plan.lands.length} long {__t(plan.lands.length === 1 ? 'road' : 'roads')} through {plan.lands.map(nameOf).join(' → ')},
          about {fmt(legSecs(plan.lands))} on the road. Each road has a {ambushPct}% chance that something attacks you on the way.
          You stop in every land you pass and go on by yourself, offline too.
        </p>
        {@const ws = writsOn(plan.lands)}
        {#if ws.length}<p class="small warn">⚖ {writLine(ws)}{ws.length * fee > c.gold ? ' ' + __t('You do not have enough gold.') : ''}</p>{/if}
      {/if}
      <div class="row">
        <button class="primary" disabled={!!plan.broken || !plan.lands.length || busy} onclick={goPlan}>Set out on this route</button>
      </div>
    </div>
  {/if}
      </div>
    </div>
  </div>
  <aside class="side panel" class:open={sheetOpen} class:full={sheetOpen && sheetFull}>
    {#if narrow}
      <div class="grab-row">
        <button class="grab" onpointerdown={grabDown} onpointerup={grabUp} aria-label={sheetOpen ? 'Fold the panel' : 'Open the panel'}><i></i></button>
        {#if sheetOpen}<button class="link small grow-btn" onclick={() => (sheetFull = !sheetFull)} aria-label={sheetFull ? 'Make the panel smaller' : 'Make the panel full height'}>{sheetFull ? '▾' : '▴'}</button>{/if}
      </div>
    {/if}
    {#if panel === 'area' && pickedArea}
      <AreaPanel area={pickedArea.area} phone={narrow} />
    {:else if sel}
    {@const why = blocker(sel)}
    {@const rd = road(hereRegion, sel.id)}
    {@const known = knownIn(sel)}
    {@const all = placesIn(sel)}
      <div class="land-side">
    <div class="panel detail" style="--c:{color(sel)}" bind:this={detailEl}>
      <div class="spread">
        <strong class="name">{sel.name}</strong>
        <span class="small">{levels(sel)}</span>
      </div>
      {#if sel.open && !fogged(sel) && focus !== sel.id}
        <button class="primary open-region" onclick={() => openRegion(sel.id)}>🔍 Open the region map</button>
      {/if}
      {#if sel.open && areaCells.get(sel.id)}
        <div class="area-chips">
          {#each [...areaCells.get(sel.id)!, ...(plots.get(sel.id) ?? [])] as x (x.area.key)}
            <button class="chip" onclick={() => pickArea(x)}>{areaIcon(x)} {x.area.name}</button>
          {/each}
        </div>
      {/if}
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
        {#if all.some((z) => z.gather)}
          <p class="small">Gathering: {all.filter((z) => z.gather).map((z) => `${GATHER_INFO[z.gather!].icon} ${z.name} (tier ${z.gather_tier})`).join(', ')}.</p>
        {/if}
        {#if sel.id !== hereRegion && sel.entry}
          <p class="small muted">The road arrives at {game.zones.find((z) => z.id === sel.entry)?.name}.</p>
        {/if}
      {/if}
      {#if sky() && sel.open && !sel.water}
        {@const hn = game.zones.find((z) => z.id === sel.hearth)?.name ?? ''}
        {@const wt = weatherOf(weatherIn(sel.id))}
        <p class="small">
          {#if (sel.gloom ?? 0) > 0}🌑 {__t('Gloom {0}, nearest Great Hearth: {1}.', [sel.gloom, hn])} At night the dark takes HP every 5 s outside cities and villages.{/if}
          {wt.icon} {wt.name()} now.
        </p>
      {/if}
      {#if why && sel.id !== hereRegion}<p class="small warn">{why}.</p>{/if}
      {#if sel.id !== hereRegion && sel.open}
        {@const path = pathBetween(hereRegion, sel.id)}
        {#if risky(sel)}<p class="small bad">⚠ Monsters here are level {sel.min_level} and up, and you are level {c.level}. You may go, at your own risk.</p>{/if}
        {#if path?.length}
          <p class="small muted">
            {#if path.length > 1}Shortest known way: {path.map(nameOf).join(' → ')} ({path.length} roads, about {fmt(legSecs(path))}).{/if}
            Each long road has a {ambushPct}% chance of an ambush{me.mount?.barding ? ' (less thanks to your horse\'s barding)' : ''}.
            {#if fareOf(path)}Ship passage on this way: {fareOf(path)} gold, paid when each ship sails.{/if}
          </p>
          {@const ws = writsOn(path)}
          {#if ws.length}<p class="small warn">⚖ {writLine(ws)}{ws.length * fee > c.gold ? ' ' + __t('You do not have enough gold.') : ''}</p>{/if}
        {/if}
        <div class="row">
          <button class="primary" disabled={!!why || busy} onclick={() => go(sel)}>
            {path && path.length > 1 ? `Set out (${path.length} roads, ${fmt(legSecs(path))})` : rd ? `Set out (${fmt(secs(rd.seconds))})` : 'Set out'}
          </button>
          {#if !fogged(sel)}
            <button disabled={stops[stops.length - 1] === sel.id} onclick={() => (stops = [...stops, sel.id])}>
              {stops.length ? '+ Add as next stop' : '+ Plan a route with stops'}
            </button>
          {/if}
        </div>
      {/if}
    </div>
      </div>
    {/if}
  </aside>
</div>


<style>
  .plot { cursor: pointer; outline: none; }
  .plot.on { filter: drop-shadow(0 0 2px #f6d365); }
  .plabel { cursor: pointer; }
  .plabel text { pointer-events: none; text-anchor: middle; }
  .pring { fill: none; stroke: #c9a14a; stroke-dasharray: calc(4px * var(--k)) calc(3px * var(--k)); }
  .pyou { fill: #c9a14a; stroke: #3a2a12; }
  .settle-mark { cursor: pointer; }
  svg.picking { cursor: crosshair; }
  .ghost circle { fill: #1d1710; stroke: #9b2d14; stroke-width: 2.5; stroke-dasharray: 4 3; }
  .ghost text { font-size: 11px; text-anchor: middle; }
  .pickbar { margin: 0 0.3rem 0.4rem; padding: 0.35rem 0.6rem; border: 1px dashed var(--accent); border-radius: 8px; }
  .settle-mark circle, .settle-mark rect { fill: #1d1710; stroke: var(--g); stroke-width: 2.5; }
  .settle-mark text { font-size: 11px; text-anchor: middle; }
  .settle-mark.rest { opacity: 0.5; }
  .banner line { stroke: #2a2118; stroke-width: 2; }
  .banner path { stroke: #2a2118; stroke-width: 1; }
  .banner.charter path { stroke: #e8c25a; stroke-width: 2; }
  .wring { fill: none; stroke-width: 3; stroke-dasharray: 7 5; opacity: 0.85; }
  .wring.war { stroke: #d0463b; }
  .wring.allied { stroke: #4a7fc9; }
  .claim-mark circle { fill: #1d1710; stroke: #d0463b; stroke-width: 2; }
  .claim-mark text { font-size: 12px; text-anchor: middle; fill: #e8a39c; }
  .siege-mark circle { fill: #1d1710; stroke: var(--a); stroke-width: 2.5; }
  .siege-mark text { font-size: 13px; text-anchor: middle; fill: #e0c27a; }
  .fx.siege { animation: siege-pulse 1.6s ease-in-out infinite; }
  .siege-hit circle { fill: transparent; }
  .event-hit { cursor: pointer; }
  .event-hit circle { fill: transparent; }
  .event-mark circle { fill: #1d1710; stroke: #b0562e; stroke-width: 2; }
  .event-mark text { font-size: 12px; text-anchor: middle; }
  @keyframes siege-pulse { 50% { opacity: 0.55; } }
  @media (max-width: 600px) { .intro { display: none; } }
  .map-panel { padding: 0.5rem; }
  .scroller { overflow: auto; max-height: 72vh; overscroll-behavior: contain; -webkit-overflow-scrolling: touch; cursor: grab; border-radius: 8px; background: #15120e; }
  .scroller.dragging { cursor: grabbing; }
  svg { display: block; max-width: none; user-select: none; }
  .sizer { position: relative; }
  .stage { position: absolute; left: 0; top: 0; transform-origin: 0 0; }
  .stage.pinching { will-change: transform; }
  .stage > svg { position: absolute; left: 0; top: 0; }
  .stage > svg.paint, .stage > svg.fx { pointer-events: none; }
  /* The pulse is the opacity of a whole layer, which the compositor animates without repainting anything. */
  .fx { will-change: opacity; }
  .fx.pulse { animation: pulse 1.8s ease-in-out infinite; }
  .fx.pulse circle { fill: none; }
  .fx.pulse circle.unknown { stroke-dasharray: 4 4; }
  .road.moving { stroke-opacity: 0; }
  .zoom { display: inline-flex; gap: 0.3rem; align-items: center; }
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
  .sel-pill { position: absolute; left: 50%; transform: translateX(-50%); bottom: 0.6rem; z-index: 2; white-space: nowrap;
    max-width: 90%; overflow: hidden; text-overflow: ellipsis; border-color: var(--accent); color: var(--accent); background: var(--panel-2);
    box-shadow: 0 2px 10px rgba(0, 0, 0, 0.5); }
  .map-box { position: relative; }
  .land { cursor: pointer; }
  .land .hitarea { fill: transparent; }
  /* Darker ink of the owner's colour. color-mix(.., black) is the same as filter: brightness(), which was costly on 300+ paths. */
  .land .border { fill: none; stroke: color-mix(in srgb, color-mix(in srgb, var(--o) 60%, #5a4630) 60%, #000); stroke-opacity: 0.75; stroke-width: calc(2px * var(--k)); stroke-dasharray: calc(8px * var(--k)) calc(5px * var(--k)); stroke-linejoin: round; }
  .land.here .border { stroke-opacity: 1; stroke-width: calc(3.5px * var(--k)); stroke-dasharray: none; }
  .land.selected .border { stroke: #1a120a; stroke-opacity: 0.9; stroke-width: calc(2.5px * var(--k)); }
  .land.here.selected .border { stroke: color-mix(in srgb, var(--o) 60%, #000); }
  .place { pointer-events: auto; }
  .place circle, .place path { fill: #d8c49a; stroke: #2a1d10; stroke-width: 1.5; }
  .place.known circle, .place.known path { fill: #2a1d10; }
  .place.city.known path { fill: #c9a14a; }
  .banner { pointer-events: none; }
  .realm { pointer-events: none; }
  .realm .band { fill: none; stroke: color-mix(in srgb, var(--o) 55%, #5a4630); stroke-opacity: 0.38; stroke-width: calc(11px * var(--k)); stroke-linejoin: round; stroke-linecap: round; }
  .realm .line { fill: none; stroke: color-mix(in srgb, color-mix(in srgb, var(--o) 60%, #5a4630) 55%, #000); stroke-width: calc(2.6px * var(--k)); stroke-linejoin: round; stroke-linecap: round; }
  .realm-name { pointer-events: none; text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 15px; font-style: italic;
    font-weight: 700; letter-spacing: 0.12em; text-transform: uppercase; fill: color-mix(in srgb, var(--o) 55%, #000); paint-order: stroke;
    stroke: color-mix(in srgb, #d8c49a 70%, #000); stroke-width: 5px; stroke-opacity: 0.85; }
  .sea-name { pointer-events: none; text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 22px; font-style: italic;
    letter-spacing: 0.25em; fill: #26363a; opacity: 0.85; paint-order: stroke; stroke: #b9ab8a; stroke-width: 3px; stroke-opacity: 0.5; }
  .realms { display: flex; flex-wrap: wrap; gap: 0.35rem 0.8rem; align-items: center; justify-content: center; margin-top: 0.4rem; }
  .banner path { fill: var(--o); stroke: #17130d; stroke-width: 1.5; }
  .banner text { text-anchor: middle; font-size: 11px; fill: #17130d; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .owner { border-left: 3px solid var(--o); padding-left: 0.6rem; margin: 0.5rem 0; }
  .owner .oname { color: var(--o); }
  .road { stroke: #2e2013; stroke-opacity: 0.6; stroke-width: calc(3.5px * var(--k)); stroke-linecap: round; stroke-dasharray: calc(2px * var(--k)) calc(9px * var(--k)); }
  .road.mine { stroke: #6e2a12; stroke-opacity: 0.85; stroke-dasharray: calc(10px * var(--k)) calc(8px * var(--k)); }
  .road.going { stroke-opacity: 1; stroke-width: calc(5px * var(--k)); animation: march 1s linear infinite; }
  .road.going.moving { stroke-opacity: 0; animation: none; }
  .road.sealed { stroke-opacity: 0.4; }
  .road.ship { stroke: #2f5560; stroke-dasharray: calc(14px * var(--k)) calc(10px * var(--k)); stroke-opacity: 0.7; }
  .road.ship.quiet { stroke-opacity: 0.18; }
  .kingdom { pointer-events: none; }
  .kingdom .band { fill: none; stroke: color-mix(in srgb, var(--o) 55%, #5a4630); stroke-opacity: 0.22; stroke-width: 26; stroke-linejoin: round; }
  .kingdom .line { fill: none; stroke: color-mix(in srgb, color-mix(in srgb, var(--o) 60%, #5a4630) 60%, #000); stroke-width: 3.5; stroke-dasharray: 18 8; stroke-linejoin: round; }
  .kingdom-name { pointer-events: none; text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 34px; font-weight: 700;
    letter-spacing: 0.2em; text-transform: uppercase; fill: color-mix(in srgb, var(--o) 60%, #000); paint-order: stroke;
    stroke: color-mix(in srgb, #d8c49a 70%, #000); stroke-width: 7px; stroke-opacity: 0.8; }
  .kingdom-name.continent-name { --o: #3a4a50; font-size: 44px; letter-spacing: 0.12em; }
  .road.planned { stroke: #9b2d14; stroke-opacity: 1; stroke-width: calc(5px * var(--k)); stroke-dasharray: calc(12px * var(--k)) calc(6px * var(--k)); }
  .fog { fill: #16181b; fill-opacity: 0.94; stroke: #16181b; stroke-width: 10; stroke-linejoin: round; pointer-events: none; }
  .veil { fill: #c8b48a; fill-opacity: 0.45; pointer-events: none; }
  .node.unknown .shape { stroke-dasharray: 4 4; fill: #2a2218; }
  .node.risky .shape { stroke: #9b2d14; }
  .stop-ring { fill: none; stroke: #9b2d14; stroke-width: 3; stroke-dasharray: 6 4; }
  .route ol { margin: 0.3rem 0 0.4rem 1.2rem; padding: 0; }
  .route li { margin: 0.1rem 0; }
  @keyframes march { to { stroke-dashoffset: calc(-18px * var(--k)); } }
  .road-time { font-size: 13px; font-weight: 600; fill: #1a120a; text-anchor: middle; paint-order: stroke; stroke: #d8c49a; stroke-width: 4px; }
  .node { cursor: pointer; outline: none; }
  .node .hit { fill: transparent; }
  .node .shape { fill: #1d1710; stroke: #c9a14a; stroke-width: 2.5; stroke-opacity: 0.9; transition: fill 0.2s; }
  .node .glyph { text-anchor: middle; font-size: 22px; fill: var(--lc, #e0c27a); pointer-events: none; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .node .quest { font-size: 15px; pointer-events: none; }
  .node .landpic { pointer-events: none; }
  .node .crown-ring { fill: none; stroke: #c9a14a; stroke-width: 3; pointer-events: none; }
  .node .risk { text-anchor: middle; font-size: 15px; fill: #e0a050; pointer-events: none; paint-order: stroke; stroke: #1d1710; stroke-width: 4px; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .node.here .crown-ring, .node.here:has(.landpic) .shape { stroke: #f0d890; stroke-width: 5; }
  .node .name { text-anchor: middle; font-size: 15px; font-weight: 600; fill: #1a120a; font-family: Georgia, 'Times New Roman', serif; letter-spacing: 0.03em; pointer-events: none; paint-order: stroke; stroke: #d8c49a; stroke-width: 4px; }
  .node .name.prov { font-size: 13px; }
  .node .lv { text-anchor: middle; font-size: 12px; fill: #3d2e1c; pointer-events: none; paint-order: stroke; stroke: #d8c49a; stroke-width: 4px; }
  .node.here .shape { fill: #c9a14a; stroke: #6b3f12; stroke-width: 4; stroke-opacity: 1; }
  .node.here .glyph { fill: #17130d; }
  /* The pulse itself is drawn by the .fx.pulse layer on top: this ring stays at its faintest. */
  .node.open .shape, .node.open.selected .shape { stroke-opacity: 0.45; stroke-width: 3; }
  .node.open.selected .shape { stroke-width: 3.5; }
  .node.far { opacity: 0.9; }
  .node.sealed { opacity: 0.65; }
  .node.sealed .shape { stroke-dasharray: 5 4; }
  .node.selected .shape { stroke: #f0d890; stroke-width: 3.5; stroke-opacity: 1; }
  .node:focus-visible .shape { stroke: var(--text); }
  @keyframes pulse { 50% { opacity: 0; } }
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
  /* v0.12.6: the unified map fills the screen; the panel sits beside it (a sheet under it on phones). */
  .umap { display: flex; height: 100%; min-height: 0; gap: 0.6rem; }
  .map-col { flex: 1; min-width: 0; display: flex; flex-direction: column; min-height: 0; }
  .umap .map-box { flex: 1; min-height: 0; position: relative; display: flex; }
  .umap .scroller { flex: 1; max-height: none; min-height: 0; border-radius: 10px; overscroll-behavior: contain; }
  .ov { position: absolute; z-index: 3; }
  .ov.crumbs { left: 0.6rem; top: 0.6rem; display: flex; gap: 0.45rem; align-items: center; padding: 0.35rem 0.7rem;
    background: rgba(29, 26, 22, 0.94); border: 1px solid var(--line); border-radius: 10px; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.45); max-width: calc(100% - 5rem); }
  .ov.crumbs button, .ov.crumbs span { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .ov.crumbs button:disabled { color: var(--text); opacity: 1; cursor: default; }
  .ov.tools { right: 0.6rem; top: 50%; transform: translateY(-50%); display: flex; flex-direction: column; gap: 0.35rem; }
  .ov.tools button { width: 2.3rem; height: 2.3rem; padding: 0; background: rgba(29, 26, 22, 0.94); box-shadow: 0 4px 12px rgba(0, 0, 0, 0.45); }
  .ov.floats { left: 0.6rem; top: 3.4rem; width: min(360px, calc(100% - 4.5rem)); display: flex; flex-direction: column; gap: 0.4rem; pointer-events: none; }
  .ov.floats > :global(*) { pointer-events: auto; }
  /* v0.27.5: on a wide screen the docked chat sits over the bottom-left of the map: the floating panels stop above it and scroll. */
  :global(.layout.mapmode:has(aside:not(.folded))) .umap:not(.narrow) .ov.floats { max-height: calc(100% - 3.4rem - min(34vh, 320px) - 0.75rem); overflow-y: auto; overscroll-behavior: contain; pointer-events: auto; }
  .float { box-shadow: 0 4px 16px rgba(0, 0, 0, 0.5); background: rgba(29, 26, 22, 0.96); padding: 0.55rem 0.7rem; margin: 0; }
  .side { width: 410px; flex: none; padding: 0; margin: 0; display: flex; flex-direction: column; min-height: 0; overflow: hidden; }
  .land-side { overflow-y: auto; padding: 0.2rem; }
  .land-side .detail { border: none; border-left: 4px solid var(--c); box-shadow: none; margin: 0; }
  .open-region { width: 100%; margin: 0.4rem 0; }
  .area-chips { display: flex; flex-wrap: wrap; gap: 0.3rem; margin: 0.3rem 0; }
  .area-chips .chip { font-size: max(0.78rem, var(--fs-min)); padding: 0.15rem 0.55rem; border-radius: 999px; }
  .grab-row { position: relative; flex: none; }
  .grab { display: block; width: 100%; background: none; border: none; padding: 0.55rem 0 0.35rem; touch-action: none; min-height: 0; }
  .grow-btn { position: absolute; right: 0.7rem; top: 0.15rem; font-size: 1rem; }
  .grab i { display: block; width: 44px; height: 5px; border-radius: 3px; background: #4a4236; margin: 0 auto; }
  .umap.narrow { flex-direction: column; gap: 0; position: relative; }
  .umap.narrow .side { position: absolute; left: 0; right: 0; bottom: 0; width: auto; height: 62%; z-index: 5; border-radius: 16px 16px 0 0;
    box-shadow: 0 -6px 24px rgba(0, 0, 0, 0.55); transition: height 0.2s; }
  .umap.narrow .side:not(.open) { height: 4.6rem; }
  .umap.narrow .side.full { height: calc(100% - 0.5rem); }
  .umap.narrow .ov.tools { top: auto; bottom: calc(62% + 0.5rem); transform: none; }
  .umap.narrow .scroller { border-radius: 0; }
  .umap.narrow .ov.crumbs { font-size: 0.8rem; padding: 0.25rem 0.5rem; left: 0.4rem; top: 0.4rem; max-width: calc(100% - 0.8rem); gap: 0.3rem; }
  .umap.narrow .ov.crumbs .hint { display: none; }
  .umap.narrow .ov.floats { left: 0.4rem; top: 2.5rem; width: calc(100% - 3.6rem); gap: 0.3rem; }
  /* v0.22.23: a siege card (or several strips) taller than the map above the sheet scrolls instead of running under
     the sheet, where its Assault button could not be reached. */
  .umap.narrow .ov.floats { max-height: max(7rem, calc(38% - 3rem)); overflow-y: auto; overscroll-behavior: contain; pointer-events: auto; }
  .umap.narrow.folded .ov.floats { max-height: calc(100% - 8rem); }
  .umap.narrow .ov.tools button { width: 2.5rem; height: 2.5rem; font-size: 1.1rem; }
  /* v0.22.17: on phones you zoom with two fingers, so the + and - buttons go and the map is clearer. */
  .umap.narrow .ov.tools .zoomb { display: none; }
  .umap.narrow .ov.crumbs { font-size: 0.9rem; padding: 0.35rem 0.6rem; }
  .umap.narrow.folded .ov.tools { bottom: 4rem; }
  .hint { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  /* areas */
  /* Lines keep their width on screen at any zoom (the stage is scaled, so widths are divided by the zoom: --k). */
  .area-line { fill: none; stroke: #4a3220; stroke-opacity: 0.4; stroke-width: calc(1.1px * var(--k)); stroke-dasharray: calc(3px * var(--k)) calc(3px * var(--k)); pointer-events: none; }
  .area-line.hot { stroke-opacity: 0.9; stroke: #3b2814; stroke-width: calc(1.8px * var(--k)); }
  .amark { cursor: pointer; }
  .amark circle { stroke: #c9a14a; stroke-width: 1.4; opacity: 0.8; }
  .amark.known circle { opacity: 1; }
  .amark text { font-size: 8.5px; text-anchor: middle; pointer-events: none; }
  .dim { fill: #15120e; fill-opacity: 0.62; pointer-events: none; }
  .wash { fill: #bba57a; fill-opacity: 0.35; pointer-events: none; }
  .area-fill { fill-opacity: 0.16; cursor: pointer; }
  /* v0.29.9: places are clearings on the land, joined by trails */
  .clearing { fill: #f0e2bc; fill-opacity: 0.5; stroke: #3b2814; stroke-opacity: 0.6; stroke-width: calc(1.2px * var(--k));
    stroke-dasharray: calc(4px * var(--k)) calc(2.5px * var(--k)); pointer-events: none; }
  .clearing.lair { fill: #7a4030; fill-opacity: 0.55; }
  .clearing.deep { fill: #4d4458; fill-opacity: 0.6; }
  .area-fill.site { fill-opacity: 0.18; stroke: none; }
  .area-fill.site.on { fill-opacity: 0.4; }
  .trail { fill: none; stroke: #d8c49a; stroke-opacity: 0.55; stroke-width: calc(6px * var(--k)); stroke-linecap: round; pointer-events: none; }
  .paving { fill: url(#tv-paving); pointer-events: none; }
  .plaza { fill: #a2957c; stroke: #5e5442; stroke-width: 0.6; pointer-events: none; }
  .houses { pointer-events: none; }
  .houses .shadow { fill: #000; fill-opacity: 0.28; }
  .houses .ridge { stroke: #000; stroke-opacity: 0.3; stroke-width: 0.35; }
  .area-line.hot.street { stroke: #6a5e4b; stroke-opacity: 0.55; stroke-dasharray: none; stroke-width: calc(2.4px * var(--k)); }
  .walls { pointer-events: none; }
  .walls path { fill: none; stroke-linecap: round; stroke-linejoin: round; }
  .walls .w0 { stroke: #2a231b; stroke-width: 4.6; }
  .walls .w1 { stroke: #978d7c; stroke-width: 3.2; }
  .walls .w2 { stroke: #c9bfad; stroke-width: 1.1; stroke-dasharray: 1.1 1.1; }
  .walls .tower { fill: #978d7c; stroke: #2a231b; stroke-width: 0.9; }
  .walls .tower-top { fill: #6e6556; }
  .walls .gate { fill: #5a3d22; stroke: #2a231b; stroke-width: 0.8; }
  .area-fill.on { fill-opacity: 0.34; }
  .walk { fill: none; stroke: #4a3220; stroke-opacity: 0.85; stroke-width: calc(2.5px * var(--k)); stroke-dasharray: calc(4px * var(--k)) calc(5px * var(--k)); stroke-linecap: round; pointer-events: none; }
  .walk.near { stroke-dasharray: calc(1px * var(--k)) calc(4px * var(--k)); stroke-opacity: 0.6; }
  .walkroute { fill: none; stroke: #2f6fb0; stroke-width: calc(4px * var(--k)); stroke-opacity: 0.9; stroke-linecap: round; stroke-linejoin: round; pointer-events: none; }
  .walkroute.draft { stroke: #b0402f; stroke-dasharray: calc(9px * var(--k)) calc(6px * var(--k)); }
  .via { pointer-events: none; }
  .via circle { fill: #b0402f; stroke: #fff; stroke-width: calc(1.5px * var(--k)); }
  .via text { fill: #fff; font-weight: 700; text-anchor: middle; }
  .walk.lane { stroke-dasharray: calc(1px * var(--k)) calc(5px * var(--k)); stroke-opacity: 0.4; stroke-width: calc(1.8px * var(--k)); }
  .walk-t { fill: #1a120a; text-anchor: middle; font-weight: 600; paint-order: stroke; stroke: #d8c49a; pointer-events: none; }
  .exit { cursor: pointer; }
  .exit circle { fill: #7a3b12; }
  .exit-t { text-anchor: middle; font-weight: 700; fill: #f1e4c2; paint-order: stroke; stroke: #1d1a16; font-family: Georgia, serif; }
  .exit-s { text-anchor: middle; fill: #cbbd9c; paint-order: stroke; stroke: #1d1a16; }
  .anode { cursor: pointer; outline: none; }
  .anode .hit { fill: transparent; }
  .coin circle { fill: #d9b45a; stroke: #1d1710; }
  .coin circle.in { fill: none; stroke: #7d6024; }
  .anode .disc { fill: #1d1710; stroke: #c9a14a; }
  .anode .disc.lair { stroke: #9b2d14; }
  .anode.unknown .disc { fill: #2a2218; stroke-dasharray: 3 3; }
  .anode.you .disc { fill: #c9a14a; }
  .youpic { pointer-events: none; }
  .anode .ring { fill: rgba(201, 161, 74, 0.35); stroke: #c9a14a; }
  .anode text { text-anchor: middle; pointer-events: none; }
  .anode > text:not(.aname):not(.asub) { fill: #e0c27a; }
  .amark text { fill: #e0c27a; }
  .anode:focus-visible .disc { stroke: var(--text); }
  .aname { font-weight: 700; fill: #1a120a; paint-order: stroke; stroke: #d8c49a; font-family: Georgia, serif; }
  .asub { fill: #3d2e1c; paint-order: stroke; stroke: #d8c49a; }
  .badge { fill: #1d1a16; stroke: #7d6024; }
  .badge-t { fill: #e9e2d4; }
  .campout { opacity: 0.45; }
</style>
