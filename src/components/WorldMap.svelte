<script module lang="ts">
  /** Set once the map has seen that this device cannot keep up; it stays so until the page is loaded again. */
  const device = { slow: false };
</script>

<script lang="ts">
  import { num } from '../lib/num';
  import { screen } from '../lib/screen.svelte';
  import { lazy } from '../lib/lazy';
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import Why from './Why.svelte';
  import { goldShort, heldBy } from '../lib/held';
  import { clearOf, type At } from '../lib/placeview';
  import { TRADE_SIZE } from '../lib/trade';
  import { trObj, fmtDur, __t, plural, trData } from '../lib/i18n/index.svelte';
  // The world map (v0.4.1): the big scale of travel. Lands are nodes, long roads are links, drawn
  // in the same style as the skill tree. Inside a land you still travel place to place on the
  // Adventure tab; a journey here takes minutes and arrives at the land's entry place.
  import { beatOpen, beatUntil, beatWait, overSea } from '../lib/beat';
  import { chainFrom, chainPace, chainWait, rimOpen, windArrow, windAt, windsOf, windUntil } from '../lib/chains';
  import { borderDue, game, ISLE_REGIONS, planRoute, planWalk, serverNow, stopWalk } from '../lib/game.svelte';
  import { planEnd, planToggle, walkPlan } from '../lib/walkplan.svelte';
  import { city, districtOf, DISTRICTS, myQuests, questZones, sellsAt, standsAt } from '../lib/city.svelte';
  import { hasVillageBoard, legSeconds, myPace, roadNote } from '../lib/nextstep.svelte';
  import { DUNGEON_KIND, GATHER_INFO, isleMul, type Region, type RegionRoad, type Terrain, tierName } from '../lib/types';
  const SiegePanel = lazy('SiegePanel');
  const SettlementsPanel = lazy('SettlementsPanel');
  import { settle, typeOf, resting as stlResting, type Settlement } from '../lib/settlement.svelte';
  import SettlementArt from './SettlementArt.svelte';
  import { artUrl, heroArt } from '../lib/art';
  import { cityWards, plotRadius } from '../lib/plots';
  import { activeSiege, siege } from '../lib/siege.svelte';
  import { diplo, loadDiplo } from '../lib/diplomacy.svelte';
  import { loadWars, wars } from '../lib/guildwar.svelte';
  import { loadBanners, type Banners } from '../lib/guildhall.svelte';
  import { bboxOf, circleOutline, seedOf, valleyOutline, wobblyPath, type Pt } from '../lib/mapgeo';
  import { trail } from '../lib/layout';
  import { discOf, FAR_LANDS, FAR_RIM, farPoints, wideSea } from '../lib/farlands';
  import { capitalId, loadSides, sideName, sideOf, sides } from '../lib/sides.svelte';
  import MapSymbols from './MapSymbols.svelte';
  import { MapCam } from '../lib/mapcam.svelte';
  import { store as kept } from '../lib/store';
  import { TileStore } from '../lib/maptiles';
  import type { Fog } from '../lib/maptiledraw';
  import { drawMap, hitAt, landRadius, tilesWanted, whenPicture, type BigName, type Hit, type LandMark, type PlaceMark, type RoadLine, type Scene } from '../lib/mapdraw';
  import { bakedAssets } from '../lib/mapworld';
  import { layOf, mix, polysOf, worldKey, type Borders, type Laid, type Lay } from '../lib/maplay';
  import { shapeAt } from '../lib/geocache';
  import AreaPanel from './AreaPanel.svelte';
  import SeaMarks from './SeaMarks.svelte';
  const SeaPanel = lazy('SeaPanel');
  import { drawSea, seaCells, type SeaChart } from '../lib/seadraw';
  import { atSea, chart, chartShip, firstWaters, loadCatalog, loadWaters, shipAt, ships, watchShips, waterOf, waterUnder, wayTo, windTo } from '../lib/ships.svelte';
  import CityWards from './CityWards.svelte';
  import { SITE_LABEL, siteState, siteWorks } from '../lib/sites.svelte';
  import { areaLinks, areasOf, wardInfo, inArea, zonesByRegion, cityQuarters, insidePoly, placeLand, plotCells, routeThrough, townLook, type Area, type AreaCell } from '../lib/areas';
  import { social } from '../lib/social.svelte';
  import { eventsIn, loadNews, news } from '../lib/news.svelte';
  import { climeData, lampOf, loadSkyMap, sky, weatherIn, weatherOf } from '../lib/clime.svelte';
  const WorldNews = lazy('WorldNews');
  import { faceHidden } from '../lib/gearslots';
  import { mountMul } from '../lib/types';
  import { onMount, untrack, type Snippet } from 'svelte';

  // v0.12.6: the unified map. This is the main screen: the world map with every land split into its
  // areas, a region layer that zooms into one land, and a panel for the picked area or land.
  let { onclose, overlay }: { onclose?: () => void; overlay?: Snippet } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  // v0.29.6: your portrait marks where you stand (the 🧝 until you pick one).
  const myPic = $derived(heroArt(c.race, c.class, c.portrait, faceHidden(me.inventory)));
  const zoneRegion = (id: string | null | undefined) => (id ? zoneById.get(id)?.region ?? null : null);
  const hereRegion = $derived(zoneRegion(c.location));
  const byId = $derived(Object.fromEntries(game.regions.map((r) => [r.id, r])));
  const roadPace = $derived(myPace());
  const busy = $derived(game.busy || !!c.action || !!c.auto_monster);
  // Only a long road to another land counts; walking between areas of this land does not.
  const headingTo = $derived(c.action === 'travel' && zoneRegion(c.action_zone) !== hereRegion ? zoneRegion(c.action_zone) : null);
  const questZoneSet = $derived(questZones(game.monsters));
  /** A bounty is done: every board that pays it is marked, by the gate of a city and in a village. */
  const bountyDone = $derived(myQuests().some((q) => q.npc === 'board' && q.status === 'ready'));
  const boardCities = $derived(new Set(city.spots.filter((s) => s.npc === 'board').map((s) => s.city)));
  const paysHere = (x: AreaCell) => bountyDone && (x.area.district ? x.area.district === 'square' && boardCities.has(x.area.zone.id) : hasVillageBoard(x.area.zone) || boardCities.has(x.area.zone.id));

  // v0.21.0: lookups by id instead of scanning every place, road or discovery for each of 300+ lands.
  const discovered = $derived(new Set(c.discovered));
  const zonesHere = $derived(zonesByRegion(game.zones));
  const roadIndex = $derived(new Map(game.roads.flatMap((x) => [[`${x.a}|${x.b}`, x], [`${x.b}|${x.a}`, x]] as const)));
  const zoneById = $derived(new Map(game.zones.map((z) => [z.id, z])));
  const placesIn = (r: Region) => (zonesHere.get(r.id) ?? []).filter((z) => !z.settlement);
  const knownIn = (r: Region) => placesIn(r).filter((z) => discovered.has(z.id));
  const hasQuest = (r: Region) => placesIn(r).some((z) => questZoneSet.has(z.id));
  /** Highest place level inside a land, for the "Lv 8-12" label. */
  const topLevel = (r: Region) => Math.max(r.min_level, ...placesIn(r).map((z) => z.min_level));
  const levels = (r: Region) => (r.open ? (topLevel(r) > r.min_level ? `Lv ${r.min_level}-${topLevel(r)}` : `Lv ${r.min_level}+`) : 'Sealed');

  function road(a: string | null, b: string) {
    return a ? roadIndex.get(`${a}|${b}`) : undefined;
  }
  const fmt = (s: number) => fmtDur(s);

  /** v0.36.6: a land in one of the island groups, v0.38.2: or on a far land. No road and no ferry goes there. */
  const isle = (r: Region) => overSea(r.continent);
  // v0.38.2: the roads of Whalefall that close and open every three hours (lib/beat.ts).
  let beatAt = $state(serverNow());
  const beating = $derived(game.roads.some((x) => x.beat != null || x.chain != null));
  $effect(() => {
    if (!beating) return;
    const t = setInterval(() => (beatAt = serverNow()), 30_000);
    return () => clearInterval(t);
  });
  const nextBeat = $derived(Math.max(0, Math.round((beatUntil(beatAt) - beatAt) / 1000)));
  // v0.38.8: the chains of Worldsend and the wind over them (lib/chains.ts). The server tells five winds at a time.
  const winds = $derived(windsOf(climeData.map)), windNow = $derived(windAt(winds, beatAt));
  const windLeft = $derived(winds && windNow != null ? Math.max(0, Math.round((windUntil(winds, beatAt) - beatAt) / 1000)) : 0);
  $effect(() => { if (beating && winds && windNow == null) void loadSkyMap(true); });
  /** Seconds that somebody who comes to this road from that land at that time waits before it opens. */
  const holdOf = (x: RegionRoad | undefined, from: string, at: number) => (x ? beatWait(x.beat, at) + chainWait(chainFrom(x, from), winds, at) : 0);
  /** Seconds on this road from that land, waiting included. */
  const roadSecs = (x: RegionRoad | undefined, from: string, at: number) => {
    const hold = holdOf(x, from, at);
    return x ? Math.round(legSeconds(x.seconds, from, x.a === from ? x.b : x.a, roadPace) * chainPace(chainFrom(x, from), winds, at + hold * 1000)) + hold : 60;
  };
  /** Why the hero can't set out for this land now, or null. Mirrors journey() on the server. */
  function blocker(r: Region): string | null {
    if (r.id === hereRegion) return 'You are here';
    if (atSea()) return 'You are at sea. Sail to a water by this land and go ashore';
    if (!r.open || !r.entry) return 'Sealed. Nobody can get through yet';
    if (fogged(r)) return 'Nobody you know has mapped the way there yet';
    if (hereRegion && ISLE_REGIONS.has(hereRegion) && !ISLE_REGIONS.has(r.id))
      return 'Only the Harbourmaster\'s ship leaves Hearthmoor Isle: finish the story, then board at the Harbour in Hearthmoor';
    if (hereRegion && !ISLE_REGIONS.has(hereRegion) && ISLE_REGIONS.has(r.id)) return 'No ship takes you back to Hearthmoor Isle';
    if (!pathBetween(hereRegion, r.id))
      return isle(r) || (hereRegion && byId[hereRegion] && isle(byId[hereRegion])) ? 'Water on every side: only a ship of your own will take you there'
        : 'No known road leads there yet. Explore the lands around it first';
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
    // v0.37.2: a shore seen from the deck.
    for (const id of ships.state?.sail.seen ?? []) for (const r of ships.waters?.get(id)?.shore ?? []) if (!seenSet.has(r)) s.add(r);
    return s;
  });
  const seen = (r: Region) => seenSet.has(r.id);
  const fogged = (r: Region) => !r.water && !seenSet.has(r.id) && !edgeSet.has(r.id);
  const knownRoad = (a: string, b: string) => !!byId[a] && !!byId[b] && !fogged(byId[a]) && !fogged(byId[b]) && (seenSet.has(a) || seenSet.has(b));

  // --- Routes (v0.6.0) ----------------------------------------------------------------------
  // Shortest known way between two lands (by road time), over roads you know about. `lead`: seconds on the road before it begins.
  function pathBetween(from: string | null, to: string, lead = 0): string[] | null {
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
        // v0.38.2: a closed road is waited for, so the way round it may be the shorter one.
        const nd = best + roadSecs(x, u, beatAt + (lead + best) * 1000);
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
      const leg = pathBetween(at, s, legSecs(all));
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
    lands.reduce((a, id, i) => { const at = i ? lands[i - 1] : from; return a + roadSecs(road(at, id), at ?? '', beatAt + a * 1000); }, 0);
  /** Seconds that a way spends waiting before closed roads. */
  const waitSecs = (lands: string[]) => {
    let t = 0, wait = 0;
    lands.forEach((id, i) => { const at = i ? lands[i - 1] : hereRegion, x = road(at, id); wait += holdOf(x, at ?? '', beatAt + t * 1000); t += roadSecs(x, at ?? '', beatAt + t * 1000); });
    return wait;
  };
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
  /** The same colour lit up, for the glyph inside a dark marker. */
  function glow(r: Region) {
    if (!r.open) return '#8a8072';
    const t = Math.min(1, (r.min_level - 1) / 30);
    return `hsl(${110 - t * 105} 38% 64%)`;
  }

  // v0.4.8: the map is drawn at full size (1 map pixel = 1 screen pixel) and you scroll or drag around it.
  const STEP = 120;
  // v0.20.3: once the kingdoms are on the map the world is a disc of radius WORLD_R around the crater.
  // v0.36.6: with the islands on it, the disc reaches out to the far lands, which show as shapes in the mist.
  const wide = $derived(wideSea(game.regions));
  const WORLD_R = $derived(wide ? FAR_RIM : Math.ceil(Math.max(20, ...game.regions.map((r) => Math.hypot(r.x, r.y) + 0.9))));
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
  const DISC_R = $derived(discOf(game.regions));
  /** Lands nobody has been to and nobody can reach yet: solid ground on the map, always in the fog. */
  const far = $derived(!wide ? [] : farPoints(game.regions).map((f) => ({ id: f.id, name: f.of.name, description: '', min_level: f.of.levels[0], x: f.x, y: f.y,
    entry: null, open: false, sort: 0, terrain: 'fog', water: false, owner_kind: 'none', continent: f.of.id }) as Region));
  const solid = $derived(far.length ? [...game.regions, ...far] : game.regions);
  /**
   * v0.4.2: the shapes of the lands: outlines, and the borders of realms and kingdoms. They are kept on the device; when they are not (a first
   * visit, a land that changed hands) the map's worker works them out (lib/maptiles.ts) and the map goes on with what it has until then.
   */
  /** v0.45.4: the bridges and fords, as places in the list of lands. */
  const crossings = $derived.by(() => {
    const at = new Map(solid.map((r, i) => [r.id, i]));
    return game.roads.flatMap((road) => (road.crossing === 'bridge' || road.crossing === 'ford') && at.has(road.a) && at.has(road.b) ? [{ a: at.get(road.a)!, b: at.get(road.b)!, kind: road.crossing, road }] : []);
  });
  /** Where each of their roads meets the river. */
  const meetsRiver = $derived(new Map(crossings.flatMap((x, i) => (laid && Number.isFinite(laid.over?.[i * 2]) ? [[x.road, [laid.over[i * 2], laid.over[i * 2 + 1]] as Pt] as const] : []))));
  const lay = $derived.by((): Lay | null => (!game.regions.length ? null : layOf({
    step: STEP, box: { ...box }, outline, sea: hasSea ? { disc: DISC_R, world: WORLD_R } : null,
    lands: solid.map((r) => ({ id: r.id, x: r.x, y: r.y, terrain: r.terrain, water: !!r.water, parent: r.parent ?? null, side: r.side ?? null, realm: realmKey(r), far: r.id.startsWith('~far'), sunless: r.continent === 'sunless', bank: r.bank ?? null })),
    over: crossings.map((x) => ({ a: x.a, b: x.b, kind: x.kind })),
    realms: realmList.map(({ key, title }) => ({ key, title })),
  })));
  let come = $state(0); // shapes have come from the worker
  const laid = $derived.by(() => (void come, lay && shapeAt<Laid>('lands', lay.key)));
  let before: Borders | null = null;
  const borders = $derived.by(() => (void come, (before = (lay && shapeAt<Borders>('borders', lay.borders)) ?? before)));
  $effect(() => {
    const l = lay;
    if (l && !(shapeAt('lands', l.key) && shapeAt('borders', l.borders))) void store.shapes(l).then(() => come++);
  });
  /** Every land with its outline. Until that is there, a square around the land's heart: enough to know its places. */
  const territories = $derived.by(() => {
    const polys = laid && polysOf(laid), e = STEP * 0.8;
    return solid.map((r, i) => {
      const x = r.x * STEP, y = r.y * STEP;
      return { r, poly: polys ? polys[i] : ([[x - e, y - e], [x + e, y - e], [x + e, y + e], [x - e, y + e]] as Pt[]) };
    });
  });
  const outlineOf = (t: (typeof territories)[number]) => wobblyPath(t.poly, 7);
  /** v0.21.4: one big name per continent, over the middle of its lands. v0.36.6: also per group of islands and per far land. */
  const CONTINENT_NAME: Record<string, string> = trObj({
    varrowmere: 'Varrowmere', kharzul: 'The Kharzul Wastes', cradle: 'The Briar Cradle', isle_candle: 'The Candle Isles', isle_cutpurse: 'The Cutpurse Keys',
    isle_parrot: 'The Parrot Isles', isle_steps: 'The Giant\'s Steps', isle_salt: 'The Saltbones', isle_floes: 'The Long Floes', isle_teeth: 'The Storm Teeth',
    whalefall: 'Whalefall', sunless: 'The Sunless Coast', worldsend: 'Worldsend',
  });
  const FAR_LEVELS: Record<string, string> = Object.fromEntries(FAR_LANDS.map((f) => [f.id, f.levels.join('-')]));
  const continents = $derived.by(() => {
    const by = new Map<string, Region[]>();
    for (const r of solid) if (r.continent) by.set(r.continent, [...(by.get(r.continent) ?? []), r]);
    return [...by.entries()].map(([id, rs]) => {
      const x = rs.reduce((a, r) => a + r.x, 0) / rs.length, y = rs.reduce((a, r) => a + r.y, 0) / rs.length, name = CONTINENT_NAME[id] ?? id;
      // Islands: the name lies in the water under them. A far land: across its middle, for there are no other names on it.
      if (id.startsWith('isle_')) return { id, name, x: x * STEP, y: (Math.max(...rs.map((r) => r.y)) + 1.9) * STEP, kind: 'isles' as const };
      if (rs[0].id.startsWith('~far')) return { id, name: `${name} · ${FAR_LEVELS[id]}`, x: x * STEP, y: y * STEP, kind: 'continent' as const };
      // Pushed a little out to sea beyond the continent, so it does not sit on a land's name.
      const len = Math.hypot(x, y) || 1, k = (len + 6.2) / len;
      return { id, name, x: x * k * STEP, y: y * k * STEP, kind: 'continent' as const };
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
  const realmList = $derived.by(() => {
    const groups = new Map<string, Region[]>();
    for (const r of solid) {
      const k = r.water ? null : realmKey(r);
      if (k) groups.set(k, [...(groups.get(k) ?? []), r]);
    }
    return [...groups.entries()]
      .filter(([, rs]) => rs.length > 1)
      .sort((a, b) => b[1].length - a[1].length)
      .map(([key, rs]) => {
        const seat = rs.find((r) => !r.parent) ?? rs[0];
        return { key, lands: rs, seat, title: realmTitle(seat), color: ownerColor(seat) };
      });
  });
  const realms = $derived(realmList.map((x) => ({ ...x, ...(borders?.realms.find((b) => b.key === x.key) ?? { edges: [], x: 0, y: 0, shown: false }) })));
  // --- Kingdoms (v0.20.3): one wide border and one big name per kingdom, and for the Free City ------------
  $effect(() => void loadSides());
  const kingdoms = $derived.by(() => {
    if (!round || !borders) return [];
    return borders.kingdoms.map(({ side, edges }) => {
      const s = sideOf(side);
      const cap = game.regions.find((r) => r.side === side && r.owner_ref === side && r.entry === capitalId(s))
        ?? game.regions.find((r) => r.side === side && r.owner_ref === side);
      // The name sits on the outer part of the wedge, beyond the capital (the Free City's above the crater).
      const k = side === 'ashcross' ? 0 : 1.4;
      let [x, y] = cap && k ? [cap.x * STEP * k, cap.y * STEP * k] : [0, -1.7 * STEP];
      if (s?.kind === 'crown') {
        // v0.33.6: a player kingdom's name sits on the land nearest the middle of its realm.
        const ls = solid.filter((r) => r.side === side);
        const mx = ls.reduce((a, r) => a + r.x, 0) / ls.length, my = ls.reduce((a, r) => a + r.y, 0) / ls.length;
        const mid = ls.reduce((a, r) => (Math.hypot(r.x - mx, r.y - my) < Math.hypot(a.x - mx, a.y - my) ? r : a));
        [x, y] = [mid.x * STEP, mid.y * STEP];
      }
      return { side, name: s ? trData(s.name) : '' /* (v0.42.1: no id over the water while the sides are on their way) */, color: s?.color ?? '#a89f91', crest: s?.crest ?? '', edges, x, y };
    });
  });
  // Open water (v0.5.2): one name in the middle of the sea, no node.
  const seaLabels = $derived.by(() => {
    const ws = solid.filter((r) => r.water);
    if (!ws.length) return [];
    const mid = ws[Math.floor(ws.length / 2)];
    return [{ r: mid, x: mid.x * STEP, y: mid.y * STEP }];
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
    // v0.34.2: without the seven ship lanes of the isle: only the Harbourmaster sails them, once, from the Harbour.
    game.roads.filter((x) => !(x.kind === 'ship' && (ISLE_REGIONS.has(x.a) || ISLE_REGIONS.has(x.b))))
      .map((x) => ({ road: x, a: byId[x.a], b: byId[x.b] })).filter((e) => e.a && e.b),
  );

  // v0.33.3: the war layer: lands of guilds we fight ringed red, of our allies blue, and the lands our wars claim flagged.
  const relOf = $derived(new Map((diplo.data?.guilds ?? []).map((x) => [x.id, x.relation] as const)));
  const claimed = $derived(new Set((wars.data?.wars ?? []).filter((w) => w.status !== 'ended').flatMap((w) => w.claims.map((c) => c.id))));
  // v0.26.7: lands with a world event going on (in the land or at one of its trade posts).
  const evLands = $derived(news.data ? game.regions.filter((r) => !r.water && !fogged(r) && eventsIn(r.id).length) : []);
  // v0.33.4: War banners (a Guild Hall upgrade) fly over the lands their guilds hold.
  let banners = $state<Banners>({});
  // --- The camera (v0.34.1) ------------------------------------------------------------------------
  // The map is one canvas the size of the screen (lib/mapdraw.ts) and this camera says which part of the world it
  // shows. Dragging, two fingers, the wheel and the buttons only move the camera, so the page itself never changes
  // while you zoom. The point under the cursor (or between the fingers) stays where it is.
  const cam: MapCam = new MapCam(() => box, () => Math.max(0, cam.h - visibleH()));
  let frame = $state<HTMLDivElement>();
  let canvas = $state<HTMLCanvasElement>();
  const at = (e: { clientX: number; clientY: number }) => {
    const b = frame!.getBoundingClientRect();
    return [e.clientX - b.left, e.clientY - b.top] as const;
  };
  $effect(() => {
    const el = frame;
    if (!el) return;
    const size = () => untrack(() => {   // (nothing of the camera may start this effect again: a second watcher in the same drawing makes the browser complain)
      if (!el.clientWidth) return; // the map is hidden behind another screen
      const was = cam.w;
      cam.w = el.clientWidth;
      cam.h = el.clientHeight;
      seeDock();
      if (was && room !== hadRoom) newWidth(was);
      hadRoom = room;
    });
    size();
    const ro = typeof ResizeObserver === 'undefined' ? null : new ResizeObserver(size);
    ro?.observe(el);
    // The chat folded away or back: another part of the map can be seen. (Its size is not watched: it changes in the same step as the map's, and the browser would complain.)
    const chat = document.querySelector('.layout > aside'), mo = chat && new MutationObserver(seeDock);
    if (chat) mo?.observe(chat, { attributes: true, attributeFilter: ['class'] });
    const wheel = (e: WheelEvent) => {
      e.preventDefault();
      const [x, y] = at(e);
      // Lines and pages (some mice) in pixels; a pinch on a touchpad comes as a wheel with Ctrl and small steps.
      const dy = e.deltaY * (e.deltaMode === 1 ? 18 : e.deltaMode === 2 ? 400 : 1);
      cam.zoomBy(Math.exp(-Math.max(-300, Math.min(300, dy)) * (e.ctrlKey ? 0.009 : 0.0017)), x, y);
    };
    el.addEventListener('wheel', wheel, { passive: false });
    return () => {
      ro?.disconnect();
      mo?.disconnect();
      el.removeEventListener('wheel', wheel);
    };
  });
  // Start on the land you are in (once), then leave the map to the player.
  let centred = false;
  $effect(() => {
    const r = hereRegion ? byId[hereRegion] : null;
    if (!cam.w || !r || centred) return;
    centred = true;
    untrack(() => cam.goTo({ x: r.x * STEP, y: r.y * STEP - lift() / cam.zoom, z: cam.zoom }, false));
  });
  /** On a phone the panel covers the lower part of the map: how far above its middle the middle of what you see lies. */
  const lift = () => (visibleH() - cam.h) / 2;

  // v0.42.1: a building gets most of the window ("the room", see AreaPanel), and the map what is left beside it.
  let hadRoom = false;
  /** When the map was last tapped. */
  let tapped = -1e9;
  /** The lower left corner of the map lies under the docked chat of a PC: how much of it. Measured when the map or the chat changes its size, never while the map moves. */
  let dock = $state.raw({ w: 0, h: 0 });
  function seeDock() {
    const a = narrow ? null : document.querySelector('.layout.mapmode > aside:not(.folded)')?.getBoundingClientRect(), f = frame?.getBoundingClientRect();
    const now = a?.width && f?.width ? { w: Math.max(0, a.right - f.left), h: Math.max(0, f.bottom - a.top) } : { w: 0, h: 0 };
    if (now.w !== dock.w || now.h !== dock.h) dock = now;
  }
  /** This camera, but with the point clear of the chat (beside a room the map ends above the chat anyway). */
  const clear = (to: At, p: readonly number[] | undefined) => (!p || visibleH() < cam.h ? to : clearOf(to, p, cam, dock));
  /**
   * The panel took a part of the map, or gave it back. All of it in one step, so that the map is drawn once. What you just tapped stays under the
   * pointer, or the second click of a double click would meet another land; otherwise the opened land, or the one you stand in, comes to the middle.
   */
  function newWidth(was: number) {
    if (performance.now() - tapped > 900) return focus ? fitLand(focus, false) : centreOn(hereRegion, cam.zoom, false);
    cam.goTo({ ...cam.at, x: cam.at.x + (cam.w - was) / 2 / cam.at.z }, false);
    if (focus) fitLand(focus);
  }

  /** Fingers and the mouse button on the map now, by pointer. */
  const hands = new Map<number, { x: number; y: number }>();
  let start: { x: number; y: number } | null = null;
  let dragging = $state(false);
  /** The last moments of a drag, to throw the map on when it ends. */
  let lately: { t: number; x: number; y: number }[] = [];
  function down(e: PointerEvent) {
    if (!frame || (e.pointerType === 'mouse' && e.button !== 0)) return;
    const [x, y] = at(e);
    hands.set(e.pointerId, { x, y });
    cam.hold();
    if (hands.size === 1) {
      start = { x, y };
      dragging = false;
    }
    lately = [];
  }
  function move(e: PointerEvent) {
    if (!frame) return;
    const [x, y] = at(e), was = hands.get(e.pointerId);
    if (!was) {
      if (e.pointerType === 'mouse' && !hands.size) hover(x, y);
      return;
    }
    const others = [...hands].filter(([id]) => id !== e.pointerId).map(([, h]) => h);
    if (!dragging) {
      if (!others.length && start && Math.hypot(x - start.x, y - start.y) < (e.pointerType === 'touch' ? 9 : 5)) return;
      // From here on it is a drag, not a tap: the map keeps the pointer even when it leaves the map or its mark is gone.
      dragging = true;
      for (const id of hands.keys()) frame.setPointerCapture?.(id);
    }
    hands.set(e.pointerId, { x, y });
    if (others.length === 1) {
      const o = others[0], d0 = Math.hypot(was.x - o.x, was.y - o.y), d1 = Math.hypot(x - o.x, y - o.y);
      cam.drag((x - was.x) / 2, (y - was.y) / 2, d0 > 4 ? d1 / d0 : 1, (x + o.x) / 2, (y + o.y) / 2);
    } else if (!others.length) {
      cam.drag(x - was.x, y - was.y);
      lately.push({ t: e.timeStamp, x, y });
      if (lately.length > 8) lately.shift();
    }
  }
  function up(e: PointerEvent) {
    if (!hands.delete(e.pointerId)) return;
    if (hands.size) {
      lately = [];
      return;
    }
    const recent = lately.filter((q) => e.timeStamp - q.t < 90), a = recent[0], b = recent[recent.length - 1];
    const dt = a && b ? b.t - a.t : 0;
    cam.release(dt > 8 ? (b.x - a.x) / dt : 0, dt > 8 ? (b.y - a.y) / dt : 0);
    // A drag is not a click: `swallow` stops the click that follows it.
    if (dragging) setTimeout(() => (dragging = false), 0);
  }
  function swallow(e: MouseEvent) {
    if (!dragging) tapped = performance.now();
    if (dragging) {
      e.stopPropagation();
      e.preventDefault();
    } else if (settle.picking) pickSpot(e);
  }
  function keys(e: KeyboardEvent) {
    if (e.target !== frame) return;
    const step = { ArrowLeft: [90, 0], ArrowRight: [-90, 0], ArrowUp: [0, 90], ArrowDown: [0, -90] }[e.key];
    if (step) cam.goTo({ ...cam.at, x: cam.at.x - step[0] / cam.at.z, y: cam.at.y - step[1] / cam.at.z });
    else if (e.key === '+' || e.key === '=') cam.zoomBy(1.4);
    else if (e.key === '-') cam.zoomBy(1 / 1.4);
    else return;
    e.preventDefault();
  }
  function centreOn(id: string | null, z = cam.zoom, fly = true) {
    const r = id ? byId[id] : null;
    if (r) cam.goTo(clear({ x: r.x * STEP, y: r.y * STEP - lift() / z, z }, [r.x * STEP, r.y * STEP]), fly);
  }

  let selected = $state<string | null>(null);
  // v0.5.5: phones. The map is a scroll area inside the page, so a finger on it pans the map and the page
  // can't be scrolled past it. Smaller map on phones, a full screen mode, and a button that jumps below it.
  let full = $state(false);
  $effect(() => {
    if (!full) return;
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && (full = false);
    addEventListener('keydown', esc);
    return () => removeEventListener('keydown', esc);
  });
  const sel = $derived(selected ? byId[selected] : null);
  /** v0.21.5: the kingdoms on a route whose border writs you would have to buy. */
  /** v0.45.4: the rivers on a way, land after land: the bridges by name, how many fords, how often through the water. */
  function riversOn(lands: string[]): string {
    const names: string[] = [];
    let fords = 0, swims = 0, at = hereRegion;
    for (const l of lands) {
      const x = game.roads.find((r) => (r.a === at && r.b === l) || (r.b === at && r.a === l));
      if (x?.crossing === 'bridge') names.push(trData(x.name ?? ''));
      else if (x?.crossing === 'ford') fords++;
      else if (x?.crossing === 'swim') swims++;
      at = l;
    }
    return [names.length ? __t('over {0}', [names.join(', ')]) : '', fords ? __t('through a ford ({0}), 20 minutes each on foot', [fords]) : '',
      swims ? __t('straight through the water ({0}), an hour each on foot', [swims]) : ''].filter(Boolean).join('; ');
  }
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
  /** v0.40.5: what a way costs before it can begin: the ships and the writs. */
  const wayGold = (lands: string[]) => fareOf(lands) + writsOn(lands).length * fee;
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
  /** Wide enough for a room beside the map (v0.42.1). */
  let broad = $state(typeof window !== 'undefined' && window.matchMedia('(min-width: 1100px)').matches);
  onMount(() => {
    void loadNews();
    void loadSkyMap();
    if (!diplo.data) void loadDiplo();   // v0.33.3: the war layer
    if (!wars.data) void loadWars();
    void loadBanners().then((b) => (banners = b));
    const mq = window.matchMedia('(max-width: 860px)'), big = window.matchMedia('(min-width: 1100px)');
    const on = () => { narrow = mq.matches; broad = big.matches; };
    for (const q of [mq, big]) q.addEventListener('change', on);
    return () => { for (const q of [mq, big]) q.removeEventListener('change', on); };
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
  const plotInfo = (b: Settlement) => ({ id: b.id, type: b.type, level: b.level ?? 1, color: b.color, soldiers: b.soldiers, upgrades: b.upgrades, resting: stlResting(b), wards: b.type === 'city' ? wardInfo(b.zone, city.spots) : undefined });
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
  /** v0.42.0: whether the hero stands in a building of a city (its gate is none). By the id alone: the list of the places comes later than the first drawing. */
  const inside = () => { const id = standsAt(); return !!id && !id.endsWith('_gate') && c.action !== 'travel'; };
  let sheetFull = $state(untrack(() => narrow && inside()));   // (from the first drawing on: a sheet that grows afterwards moves everything under the thumb)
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
    const spotId = standsAt();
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
    const spotId = standsAt();
    if (!narrow || spotId === lastSpot) return;
    lastSpot = spotId ?? null;
    if (!inside()) return;
    sheetOpen = true;
    sheetFull = true;
  });
  // v0.18.2: the status line's window asks the map to show where you are and what you are doing there.
  $effect(() => {
    if (!game.mapHere || !cam.w) return;
    game.mapHere = 0;
    untrack(() => {
      if (seaOn) { focus = null; toShip(); }
      else if (hereRegion) openRegion(hereRegion);
      areaKey = myAreaKey;
      panel = 'area';
      sheetOpen = true;
    });
  });
  // v0.40.6: another screen asks for a land (the lands of your guild, a land just taken).
  $effect(() => {
    const id = game.mapLand;
    if (!id || !cam.w || !territories.length) return;
    game.mapLand = null;
    untrack(() => {
      if (!byId[id]) return;
      focus = null;
      pickLand(id);
      centreOn(id, narrow ? 0.8 : 1);
    });
  });
  const pickedArea = $derived(findArea(areaKey));
  /** v0.40.6: a siege of the land you stand in: over the map, and on a phone on top of the open sheet, where the thumb is. */
  const siegeHere = $derived(hereRegion && byId[hereRegion] && activeSiege(hereRegion) ? byId[hereRegion] : null);
  const k = $derived(1 / cam.zoom);
  const walkMul = $derived((1 - (me.perk_effects?.hunt_speed ?? 0)) * mountMul(me.mount) * isleMul(c.side, hereRegion));
  const focusCells = $derived(focus ? (areaCells.get(focus) ?? []) : []);
  const focusPlots = $derived(focus ? (plots.get(focus) ?? []) : []);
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
      : x.area.type === 'dungeon' ? 16 : x.area.type === 'village' ? 23 : 20;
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
  /** The strip of the map you see when the land is opened: names and road signs keep inside it, so that no phone cuts them off. */
  const inView = $derived.by(() => {
    const xs = (territories.find((t) => t.r.id === focus)?.poly ?? []).map((q) => q[0]);
    const lo = Math.min(...xs), hi = Math.max(...xs), half = Math.max(cam.w * k, (hi - lo) * 1.3) / 2;
    return { x0: (lo + hi) / 2 - half, x1: (lo + hi) / 2 + half };
  });
  /** The long roads out of the land: where each road's sign stands at first, the way the road runs, and the box the sign covers. */
  const exits = $derived.by(() => {
    if (!focus) return [];
    const kk = k;
    return edges.filter((e) => e.a.id === focus || e.b.id === focus).flatMap((e) => {
      const to = e.a.id === focus ? e.b : e.a;
      const ex = exitOf(to);
      if (!ex || fogged(to)) return [];
      const dx = to.x * STEP - ex.from[0], dy = to.y * STEP - ex.from[1], len = Math.hypot(dx, dy) || 1;
      const below = ex.at[1] > ex.from[1];
      const w = Math.max(`➜ ${to.name}`.length * 7.4, 22 * 6) * kk;
      // The words slide sideways to stay in view; the dot stays on its road.
      const shift = (p: [number, number]) => Math.max(-w / 2, Math.min(w / 2, Math.max(inView.x0 + w / 2 - p[0], Math.min(0, inView.x1 - w / 2 - p[0]))));
      const boxAt = (p: [number, number]): LBox => {
        const x = p[0] + shift(p);
        return below ? { x0: x - w / 2, x1: x + w / 2, y0: p[1] + 8 * kk, y1: p[1] + 38 * kk } : { x0: x - w / 2, x1: x + w / 2, y0: p[1] - 36 * kk, y1: p[1] - 4 * kk };
      };
      return [{ key: e.road.a + e.road.b, at: ex.at, ux: dx / len, uy: dy / len, below, shift, boxAt }];
    });
  });
  /**
   * v0.15.1: labels that would run into each other are put above their node instead of below.
   * Greedy, top to bottom; sizes are estimated from the text length.
   * v0.26.2: the box covers the longer of the name and the line under it, and also keeps clear of walking times;
   * a walking time that still sits under a name is left out (see hiddenWalk).
   * In a land with more places than names fit, a name without room gives up its small line, then a gathering place
   * keeps only its tier, then the text goes. The place you pick or point at always shows its name (see the end of the map).
   */
  type Show = 'all' | 'name' | 'tier' | 'none';
  type Side = 'b' | 'a' | 'r' | 'l';
  /** Who gets a name first in a crowded land: the city, then villages, then hunting grounds and dungeons, lairs, gathering places. */
  const nameRank = (x: (typeof focusCells)[number]) => ({ city: 0, village: 1, lair: 3, gather: 4 } as Record<string, number>)[x.area.type] ?? 2;
  const tierOf = (x: (typeof focusCells)[number]) => tierName(x.area.zone.gather_tier ?? 1);
  const labelLayout = $derived.by(() => {
    const kk = k, rr = (narrow ? 15 : 19) * kk, ch = (narrow ? 7.4 : 7.8) * kk, chs = 6.2 * kk;
    const disc = new Map(focusCells.map((x) => [x.area.key, { x0: x.c[0] - rr, x1: x.c[0] + rr, y0: x.c[1] - rr, y1: x.c[1] + rr } as LBox]));
    const discs = [...disc.values()], walks = walkBoxes.map((w) => w.b);
    const box = (x: (typeof focusCells)[number], at: Side, show: Show): LBox => {
      const two = !narrow && show === 'all', lh = (two ? 31 : 16) * kk;
      const w = show === 'tier' ? tierOf(x).length * ch : Math.max(shortName(x).length * ch, two ? Math.max(13 * ch, subLen(x) * chs) : 0);
      if (at === 'r') return { x0: x.c[0] + rr + 5 * kk, x1: x.c[0] + rr + 5 * kk + w, y0: x.c[1] - lh / 2, y1: x.c[1] + lh / 2 };
      if (at === 'l') return { x0: x.c[0] - rr - 5 * kk - w, x1: x.c[0] - rr - 5 * kk, y0: x.c[1] - lh / 2, y1: x.c[1] + lh / 2 };
      const y0 = at === 'a' ? x.c[1] - rr - lh - 4 * kk : x.c[1] + rr + 3 * kk;
      return { x0: x.c[0] - w / 2, x1: x.c[0] + w / 2, y0, y1: y0 + lh };
    };
    const lay = (list: typeof focusCells, signs: LBox[]) => {
      const pos = new Map<string, Side>(), show = new Map<string, Show>(), placed: LBox[] = [];
      for (const x of list) {
        const own = disc.get(x.area.key), site = x.area.type === 'gather';
        const clash = (b: LBox, soft: boolean) => placed.some((q) => lhit(b, q)) || discs.some((d) => d !== own && lhit(b, d))
          || (x.area.type !== 'city' && signs.some((q) => lhit(b, q))) || (!soft && walks.some((q) => lhit(b, q)));
        const order = ['b', 'a', 'r', 'l'] as const;
        const free = (s: Show, cut: boolean) => {
          const at = order.filter((o) => { const b = box(x, o, s); return cut || (b.x0 >= inView.x0 && b.x1 <= inView.x1); });
          return at.find((o) => !clash(box(x, o, s), false)) ?? at.find((o) => !clash(box(x, o, s), true));
        };
        const shows: Show[] = ['all', ...(narrow ? [] : ['name' as const]), ...(site ? ['tier' as const] : [])];
        let how = shows.find((s) => free(s, false)) ?? 'none', at = how === 'none' ? undefined : free(how, false);
        // Half a name is better than none, except for one of many gathering places.
        if (!at && !site && (at = free('all', true))) how = 'all';
        if (at) { pos.set(x.area.key, at); placed.push(box(x, at, how)); }
        show.set(x.area.key, how);
      }
      return { pos, show, placed };
    };
    /**
     * v0.26.2: where each long road's sign stands. Several roads often leave the land from the same place (the isle's
     * north shore has five), so their signs piled up on one spot. Each sign slides out along its own road, past
     * the border, until it clears what already stands there, in view if it can.
     */
    const post = (standing: LBox[]) => {
      const at = new Map<string, { at: [number, number]; below: boolean; shift: number }>(), boxes: LBox[] = [], step = 26 * kk;
      for (const s of exits) {
        const spots = Array.from({ length: 13 }, (_, n): [number, number] => [s.at[0] + s.ux * n * step, s.at[1] + s.uy * n * step]);
        const free = spots.filter((p) => ![...standing, ...boxes].some((q) => lhit(s.boxAt(p), q)));
        const p = free.find((p) => p[0] >= inView.x0 && p[0] <= inView.x1) ?? free[0] ?? spots[1];
        boxes.push(s.boxAt(p));
        at.set(s.key, { at: p, below: s.below, shift: s.shift(p) });
      }
      return { at, boxes };
    };
    const down = [...focusCells].sort((a, b) => a.c[1] - b.c[1]);
    const under = (names: LBox[]) => new Set(walkBoxes.filter((w) => names.some((q) => lhit(w.b, q)) || discs.some((d) => lhit(w.b, d))).map((w) => w.i));
    const first = lay(down, []);
    if ([...first.show.values()].every((s) => s === 'all')) {
      const hidden = under(first.placed);
      return { ...first, hidden, signs: post([...first.placed, ...discs, ...walkBoxes.filter((w) => !hidden.has(w.i)).map((w) => w.b)]).at };
    }
    // Too many places for all the names: the signs of the roads stand first, the names take the room that is left.
    const signs = post(discs), rest = lay(down.sort((a, b) => nameRank(a) - nameRank(b)), signs.boxes);
    return { ...rest, hidden: under([...rest.placed, ...signs.boxes]), signs: signs.at };
  });
  const labelPos = $derived(labelLayout.pos);
  const hiddenWalk = $derived(labelLayout.hidden);
  /** The place under the mouse. */
  let hoverKey = $state('');
  /** Places whose name is written over the map in full, because the map has no room for it: the picked one and the one under the mouse. */
  const spelled = $derived(focusCells.filter((x) => (x.area.key === areaKey || x.area.key === hoverKey) && labelLayout.show.get(x.area.key) !== 'all')
    .sort((a, b) => +(a.area.key === hoverKey) - +(b.area.key === hoverKey)));
  const exitSigns = $derived(labelLayout.signs);
  /** v0.13.0: a city's districts drawn as a walled town (paving, houses, walls, towers, gates). */
  const town = $derived(focusCells.length ? townLook(focusCells, focusLinks) : null);
  const focusTerr = $derived(focus ? territories.find((t) => t.r.id === focus) : undefined);
  const focusLine = $derived(focusTerr && outlineOf(focusTerr));
  /** v0.29.9: a walk between two places is a bent trail from one clearing's rim to the other's. */
  const rimOf = (x: AreaCell) => (x.area.type === 'city' || !x.poly.length ? 0 : Math.hypot(x.poly[0][0] - x.c[0], x.poly[0][1] - x.c[1]) * 0.85);
  const trailOf = (l: { a: AreaCell; b: AreaCell }) => trail(l.a.c, l.b.c, l.a.area.key < l.b.area.key ? l.a.area.key + l.b.area.key : l.b.area.key + l.a.area.key, rimOf(l.a), rimOf(l.b));
  const wallD = $derived(town ? town.walls.map(([a, b]) => `M${a[0].toFixed(1)} ${a[1].toFixed(1)}L${b[0].toFixed(1)} ${b[1].toFixed(1)}`).join('') : '');
  const hereCount = $derived(social.data?.here_n ?? social.data?.here?.length ?? 0);

  function pickLand(id: string) {
    selected = id;
    panel = 'land';
    sheetOpen = true;
  }
  function pickArea(cell: AreaCell, inPanel = false) {
    // v0.17.0: while planning a walk, tapping a place adds it to the route (or takes it out). A guild city is one place.
    if (walkPlan.on && cell.area.land === hereRegion && cell.area.type !== 'lair' && (!cell.area.district || cell.area.settlement)) {
      planToggle(cell.area.zone.id);
      return;
    }
    if (focus !== cell.area.land) openRegion(cell.area.land);
    areaKey = cell.area.key;
    panel = 'area';
    sheetOpen = true;
    if (cell.area.settlement != null) nearCity(cell, inPanel);
  }
  /** A pick made in the panel (or of a city's section): the panel stays open. */
  const pickKey = (key: string) => {
    const x = findArea(key);
    if (x) pickArea(x, true);
  };
  /** v0.34.3: a section of a city is a button of its own once a circle of this radius (pixels) fits into its block. */
  const WARD_PX = 22;
  /** That radius in map units, for the narrowest section of each guild city. The more sections, the narrower. */
  const wardRoom = $derived.by(() => {
    const m = new Map<number, number>();
    for (const x of [...plots.values()].flat()) {
      const b = stlOf(x);
      if (b?.type !== 'city') continue;
      const ws = cityWards(x.poly.map((q) => [q[0] - x.c[0], q[1] - x.c[1]]), plotRadius(b.type, b.level), b.id, wardInfo(b.zone, city.spots).n);
      m.set(b.id, Math.min(...ws.map((w) => w.r)));
    }
    return m;
  });
  const wardsLive = (id: number) => (wardRoom.get(id) ?? 0) * cam.zoom >= WARD_PX;
  /**
   * Picking a guild city whose sections are smaller than that brings it closer, so that they are easy to hit. On a phone
   * the panel folds away for it; picking a section opens the panel again and fits the city into what is left above it.
   */
  function nearCity(cell: AreaCell, inPanel: boolean) {
    const id = cell.area.settlement!, room = wardRoom.get(id);
    const b = settle.data?.settlements.find((q) => q.id === id);
    const x = [...plots.values()].flat().find((q) => q.area.settlement === id);
    if (!b || !room || !x || !cam.w) return;
    const small = room * cam.target.z < WARD_PX;
    if (narrow) sheetOpen = inPanel || !small;
    else if (!small) return;
    const R = plotRadius(b.type, b.level), view = Math.min(cam.w, visibleH());
    const z = Math.min(cam.max, Math.max((WARD_PX * 1.05) / room, (0.4 * view) / R));
    // A city with so many sections that it does not fit is shown around the one you picked.
    const at = R * z > 0.55 * view ? cell.c : x.c;
    // The path at the top of the map covers a strip of it: on a phone the city stands a little lower.
    cam.goTo({ x: at[0], y: at[1] - (lift() + (narrow ? 14 : 0)) / z, z });
  }
  function openRegion(id: string) {
    const t = territories.find((x) => x.r.id === id);
    if (!t || !cam.w) return;
    focus = id;
    selected = id;
    if (id === hereRegion) { areaKey = myAreaKey; panel = 'area'; }
    // On phones the sheet folds away so the whole land shows; tapping an area opens it again.
    if (narrow) sheetOpen = false;
    fitLand(id);
  }
  /** The whole of a land in what you can see of the map, and the place you stand in not under the chat. */
  function fitLand(id: string, fly = true) {
    const t = territories.find((x) => x.r.id === id);
    if (!t || !cam.w) return;
    const xs = t.poly.map((q) => q[0]), ys = t.poly.map((q) => q[1]);
    const bw = Math.max(...xs) - Math.min(...xs), bh = Math.max(...ys) - Math.min(...ys);
    const vh = visibleH();
    const z = Math.min(cam.max, cam.w / (bw * 1.3), vh / (bh * 1.3));
    cam.goTo(clear({ x: (Math.max(...xs) + Math.min(...xs)) / 2, y: (Math.max(...ys) + Math.min(...ys)) / 2 - lift() / z, z }, id === hereRegion ? findArea(myAreaKey)?.c : undefined), fly);
  }
  $effect(() => {
    void sheetOpen;
    untrack(() => cam.w && cam.refit());
  });
  /** The height of the map you can see: on phones the panel sheet covers the lower part, beside a room (v0.42.1) the chat. */
  function visibleH() {
    return narrow ? cam.h * (sheetOpen ? 0.38 : 1) - (sheetOpen ? 0 : 74) : cam.h - (dock.w > cam.w * 0.6 && dock.h < cam.h * 0.7 ? dock.h : 0);
  }
  /** ⌂: back to where the hero is, with the map and (v0.42.1) with the panel: it stayed at the land you had looked at, and a building had no way back. */
  function home() {
    if (seaOn) { focus = null; panel = 'area'; return toShip(); }
    if (!hereRegion) return;
    if (focus) openRegion(hereRegion);
    else { selected = null; centreOn(hereRegion); }
    areaKey = myAreaKey;
    panel = 'area';
  }
  /** Out of an opened land to the lands around it; from there (v0.40.3) to the whole world. */
  function toWorld() {
    if (!focus) return fitAll();
    const id = focus;
    focus = null;
    centreOn(id ?? hereRegion, narrow ? 0.8 : 1);
  }
  // v0.34.2: the ship off the isle lands half a world away; the map goes with the hero.
  let wasLand = untrack(() => hereRegion);
  $effect(() => {
    const now = hereRegion;
    if (now === wasLand) return;
    const sailed = !!wasLand && !!now && ISLE_REGIONS.has(wasLand) !== ISLE_REGIONS.has(now);
    wasLand = now;
    if (sailed) untrack(() => { focus = null; selected = null; centreOn(now, narrow ? 0.8 : 1); });
  });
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
  /** v0.36.6: port cities that stand inside a land with a name of its own (Kaldhavn in The Kald Glaciers). */
  const portIn = $derived(new Map(game.zones.filter((z) => z.city && z.region && byId[z.region]?.entry !== z.id).map((z) => [z.region!, z.name])));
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
  let spotWhy = $state<string | null>(null);
  function pickSpot(e: MouseEvent) {
    const land = settle.picking ? byId[settle.picking] : null;
    if (!land || !frame || dragging) return;
    const [mx, my] = mapPoint(...at(e));
    const x = +(mx / STEP).toFixed(3), y = +(my / STEP).toFixed(3);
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

  // --- The sea (v0.37.2) ----------------------------------------------------------------------------
  // At sea, or while a voyage is planned from the harbour, the waters are drawn over the world map and the panel shows the ship.
  const boat = $derived(chartShip());
  const seaOn = $derived(atSea() || (chart.ship != null && !!boat));
  /** The voyage is planned from the harbour: the hero stands in the city. */
  const planning = $derived(seaOn && !atSea());
  const siegeInSheet = $derived(!!siegeHere && narrow && sheetOpen && panel === 'area' && !planning);
  $effect(() => {
    void [c.location, c.action, c.action_zone, c.city_spot];
    untrack(watchShips);
  });
  $effect(() => { if (seaOn) { void loadWaters(); void loadCatalog(); } });
  // A plan made in the harbour ends when the hero walks away from it.
  $effect(() => { if (chart.ship != null && !atSea() && boat && boat.city !== c.location) chart.ship = null; });
  const seaPaths = $derived(seaOn && ships.waters ? seaCells(ships.waters.values(), STEP) : null);
  /** The water the hero lies in, or is on the way to. */
  const seaNow = $derived(waterOf(c.location) ?? (c.action === 'sail' ? waterOf(c.action_zone) : null));
  const seaArea = $derived.by((): Area | null => {
    const z = atSea() ? game.zones.find((x) => x.id === `sea_${c.action === 'sail' ? (waterOf(c.action_zone) ?? seaNow) : seaNow}`) : null;
    return z ? { key: z.id, zone: z, land: '', name: z.name, type: 'sea', level: z.min_level, monsters: [] } : null;
  });
  /**
   * v0.42.1: the room. In a building of a city what it offers is what you came for, so on a PC its panel gets most of the window. It stays while you walk
   * from one building to the next, and ends when the panel shows another place or land. Known before the first drawing; its width is never animated.
   */
  const room = $derived(broad && panel === 'area' && !planning && !seaArea && (areaKey ?? c.location).split(':')[0] === c.location && inside());
  const seaWay = $derived.by((): [number, number][] | null => {
    if (!boat || boat.state === 'sailing' || !boat.mine) return null;
    const way = chart.dock ? wayTo(boat, { city: chart.dock }) : chart.pick != null && chart.pick !== boat.water ? wayTo(boat, { water: chart.pick }) : null;
    return way?.route.length ? seaLine(way.route, chart.dock) : null;
  });
  /** A route as a line on the map, from the ship to the last water (or the port behind it). */
  function seaLine(route: number[], dock: string | null): [number, number][] {
    const out: [number, number][] = [], at = shipAt(boat, tick());
    if (at) out.push([at.x * STEP, at.y * STEP]);
    for (const id of route) { const w = ships.waters?.get(id); if (w) out.push([w.x * STEP, w.y * STEP]); }
    const r = dock ? byId[zoneRegion(dock) ?? ''] : null;
    if (r) out.push([r.x * STEP, r.y * STEP]);
    return out;
  }
  // The ship moves while it sails: once a second is plenty for a voyage of minutes.
  let seaClock = $state(serverNow());
  const tick = () => seaClock;
  $effect(() => {
    if (boat?.state !== 'sailing') return;
    seaClock = serverNow();
    const t = setInterval(() => (seaClock = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const seaChart = $derived.by((): SeaChart | null => {
    if (!seaPaths || !ships.waters || focus) return null;
    const free = !!boat?.mine && boat.state !== 'sailing';
    return { cells: seaPaths, waters: ships.waters, here: boat?.water ?? null, near: new Set(boat && free ? firstWaters(boat) : []), pick: chart.pick, max: boat?.spec.water ?? 1, plan: seaWay,
      way: boat?.state === 'sailing' && boat.to_water != null ? seaLine([boat.to_water, ...boat.route], boat.dock_at) : null };
  });
  function toShip(z = Math.max(cam.zoom, narrow ? 0.25 : 0.42)) {
    const at = shipAt(boat);
    if (at) cam.goTo({ x: at.x * STEP, y: at.y * STEP - lift() / z, z });
  }
  // A port picked from the list: the map draws back until the whole way is in view.
  $effect(() => {
    if (!chart.dock || !cam.w) return;
    untrack(() => {
      if (!seaWay) return;
      const xs = seaWay.map((q) => q[0]), ys = seaWay.map((q) => q[1]), [x0, x1, y0, y1] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
      const z = Math.min(narrow ? 0.25 : 0.42, cam.w / (x1 - x0 + 5 * STEP), visibleH() / (y1 - y0 + 5 * STEP));
      cam.goTo({ x: (x0 + x1) / 2, y: (y0 + y1) / 2 - lift() / z, z });
    });
  });
  function pickWater(id: number) {
    chart.pick = id === boat?.water ? null : id;
    chart.dock = null;
    panel = 'area';
    sheetOpen = true;
  }
  // Going aboard, or opening the chart in the harbour, brings the map to the ship.
  let wasSea = false, shown = 0;
  $effect(() => {
    const [on, show, ready] = [seaOn, chart.show, !!cam.w && !!boat && !!ships.waters];
    if (on && !ready) return;
    if (on && (!wasSea || show !== shown)) untrack(() => { focus = null; selected = null; panel = 'area'; sheetOpen = true; sheetFull = false; centred = true; toShip(narrow ? 0.25 : 0.42); });
    if (!on && wasSea) untrack(() => { panel = 'area'; if (hereRegion) centreOn(hereRegion, narrow ? 0.8 : 1); });
    wasSea = on;
    shown = show;
  });

  // --- What the map draws (v0.34.1) ------------------------------------------------------------------
  // The canvas gets finished tiles from a worker (lib/maptiles.ts) and a plain list of what stands on them. Only the
  // region view, guild buildings and the few pulsing rings are still part of the page.
  const mapPoint = (sx: number, sy: number): [number, number] => [cam.at.x + (sx - cam.w / 2) / cam.at.z, cam.at.y + (sy - cam.h / 2) / cam.at.z];
  const dry = $derived(territories.filter((t) => !t.r.water));
  const dpr = typeof devicePixelRatio === 'number' ? Math.min(2, Math.max(1, devicePixelRatio)) : 1;
  let arrived = $state(0); // a tile or a picture has arrived
  let queued = 0;
  function again() {
    if (!queued)
      queued = requestAnimationFrame(() => {
        queued = 0;
        arrived++;
      });
  }
  const store = new TileStore(dpr, again);
  whenPicture(again);
  onMount(() => () => {
    store.destroy();
    cam.destroy();
    cancelAnimationFrame(queued);
  });

  let shapes = $state.raw<Map<string, string> | null>(null);
  /** What the tiles are painted from, as text: only a new world or new drawings paint them again. */
  const paint = $derived(shapes && lay && laid ? worldKey(lay, [...shapes.keys()]) : null);
  $effect(() => {
    if (!paint) return;
    untrack(() => {
      const [m, l] = [shapes!, lay!];
      void store.setWorld(l, [...m.keys()], dry.map((t) => bboxOf(t.poly)));
      void store.load(() => bakedAssets(m, l, valleyPath, () => store.wash(l)));
    });
  });
  /** Fog by land, as text, so nothing downstream runs again unless it really changed. */
  const fogOf = $derived(dry.map((t) => (t.r.id.startsWith('~far') ? '3' : fogged(t.r) ? '2' : seen(t.r) ? '0' : '1')).join(''));
  const groups = $derived([
    ...kingdoms.map((x) => ({ kind: 'kingdom' as const, band: mix(x.color, 0.62, '#5a4630'), line: mix(mix(x.color, 0.62, '#5a4630'), 0.62, '#000000'), edges: x.edges })),
    ...realms.map((x) => ({ kind: 'realm' as const, band: mix(x.color, 0.55, '#5a4630'), line: mix(mix(x.color, 0.6, '#5a4630'), 0.55, '#000000'), edges: x.edges })),
  ]);
  $effect(() => {
    if (!dry.length) return;
    const fog = fogOf;
    store.setInk(
      { fog: [...fog].map(Number) as Fog[], groups },
      dry.map((t, i) => `${fog[i]}${t.r.side ?? ''}/${realmKey(t.r) ?? ''}/${t.r.owner_color ?? ''}`),
    );
  });

  /** A road is a bent track, not a ruler's line; the bend depends only on its two ends. */
  const bends = $derived(
    new Map(
      edges.map((e) => {
        const [ax, ay, bx, by] = [e.a.x * STEP, e.a.y * STEP, e.b.x * STEP, e.b.y * STEP];
        const h = seedOf([e.a.id, e.b.id].sort().join('|')), len = Math.hypot(bx - ax, by - ay) || 1;
        const side = (h & 1 ? 1 : -1) * (e.a.id < e.b.id ? 1 : -1) * (0.035 + ((h >>> 3) % 100) / 1800) * len;
        // v0.45.4: over a river the road leads to its bridge or ford, which lies halfway on the curve.
        const over = meetsRiver.get(e.road);
        const cx = over ? 2 * over[0] - (ax + bx) / 2 : (ax + bx) / 2 - ((by - ay) / len) * side * 2, cy = over ? 2 * over[1] - (ay + by) / 2 : (ay + by) / 2 + ((bx - ax) / len) * side * 2;
        const n = Math.max(6, Math.min(24, Math.round(len / 40)));
        return [e, Array.from({ length: n + 1 }, (_, i) => {
          const t = i / n, u = 1 - t;
          return [u * u * ax + 2 * u * t * cx + t * t * bx, u * u * ay + 2 * u * t * cy + t * t * by] as [number, number];
        })] as const;
      }),
    ),
  );
  const roadLines = $derived(
    edges.filter((e) => knownRoad(e.a.id, e.b.id)).map((e): RoadLine => {
      const ship = e.road.kind === 'ship', mine = e.a.id === hereRegion || e.b.id === hereRegion;
      const planned = routeRoads.has([e.a.id, e.b.id].sort().join('|')), picked = e.a.id === selected || e.b.id === selected;
      const sealed = !e.a.open || !e.b.open;
      const going = !!headingTo && mine && (e.a.id === headingTo || e.b.id === headingTo);
      const chain = e.road.chain != null, way = plan ? plan.lands : [];
      const from = e.b.id === hereRegion || (e.a.id !== hereRegion && way.indexOf(e.b.id) >= 0 && way.indexOf(e.b.id) < way.indexOf(e.a.id)) ? e.b.id : e.a.id;
      const shut = holdOf(e.road, from, beatAt);
      const time = shut ? `${chain ? '⛓' : '🫀'} ${fmt(shut)}` : ship && !e.road.fare ? '⛵' : `${ship ? '⛵ ' : chain ? '⛓ ' : ''}${fmt(roadSecs(e.road, from, beatAt))}${e.road.fare ? ` · ${e.road.fare} 🪙` : ''}`;
      return {
        a: e.a.id, b: e.b.id, pts: bends.get(e)!, ship, sealed, chain, shut: !!shut, quiet: ship && !mine && !planned && !picked,
        hot: sealed ? null : going ? 'going' : planned ? 'planned' : mine ? 'mine' : null,
        label: !sealed && (mine || planned || picked) ? time : null,
      };
    }),
  );
  const landMarks = $derived.by((): LandMark[] => {
    const evs = new Set(evLands.map((r) => r.id));
    return game.regions.filter((r) => !r.water && !fogged(r)).map((r) => {
      const st = landState(r), held = seen(r) && (r.owner_kind === 'guild' || r.owner_kind === 'hero');
      const rel = r.owner_kind === 'guild' ? relOf.get(r.owner_ref ?? '') : undefined, flag = r.owner_kind === 'guild' ? banners[r.owner_ref ?? ''] : undefined;
      return {
        id: r.id, x: r.x * STEP, y: r.y * STEP, prov: !!r.parent, name: r.name, sub: `${portIn.has(r.id) ? `⚓ ${portIn.get(r.id)} · ` : ''}${st === 'here' ? __t('you are here') : levels(r)}`,
        kind: landKind(r), seen: seen(r), sealed: st === 'sealed', here: st === 'here', next: st === 'open', risky: risky(r), tone: glow(r),
        pic: landPic(r), quest: st !== 'sealed' && hasQuest(r), stop: stops.includes(r.id), selected: selected === r.id,
        owner: held ? ownerColor(r) : null, ownerGlyph: r.owner_kind === 'guild' ? '⚔' : '★',
        war: rel === 'war' || rel === 'allied' ? rel : null, claimed: claimed.has(r.id), banner: flag ?? null,
        event: evs.has(r.id) ? eventsIn(r.id)[0].icon : beatOpen(r.beat, beatAt) ? '🫀' : rimOpen(r.rim, windNow) ? '🌬️' : lampOf(r.id, beatAt) ? '🏮' : null, siege: activeSiege(r.id)?.attacker_color ?? null,
        built: (plots.get(r.id) ?? []).some((p) => Math.abs(p.c[0] - r.x * STEP) < 62 && p.c[1] > r.y * STEP && p.c[1] < r.y * STEP + 85),
      };
    });
  });
  const bigNames = $derived<BigName[]>([
    ...kingdoms.filter((x) => x.name).map((x) => ({ text: x.name, x: x.x, y: x.y, kind: 'kingdom' as const, color: mix(x.color, 0.42, '#f0e2bc') })),
    ...continents.map((x) => ({ text: x.name, x: x.x, y: x.y, kind: x.kind, color: '#c3cdbf' })),
    ...seaLabels.map((x) => ({ text: x.r.name, x: x.x, y: x.y, kind: 'sea' as const, color: '#a9bbb2' })),
    ...(hasSea ? [{ text: __t('The Open Sea'), x: Math.sin(2.36) * (DISC_R + 1.8) * STEP, y: -Math.cos(2.36) * (DISC_R + 1.8) * STEP, kind: 'sea' as const, color: '#a9bbb2' }] : []),
    // v0.45.4: the main bridges, once you have heard of a land at one end.
    ...crossings.filter((x) => x.kind === 'bridge' && x.road.name && meetsRiver.has(x.road) && !(fogged(byId[x.road.a]) && fogged(byId[x.road.b])))
      .map((x) => ({ text: x.road.name!, x: meetsRiver.get(x.road)![0], y: meetsRiver.get(x.road)![1] + 26, kind: 'bridge' as const, color: '#c9b489' })),
    ...realms.filter((x) => x.shown && x.lands.some(seen)).map((x) => ({ text: x.title, x: x.x, y: x.y, kind: 'realm' as const, color: mix(x.color, 0.45, '#d8c79c') })),
  ]);
  /** The marks of a land's places. Working them out takes a moment per land, so while the map moves only a few are added per frame. */
  let budget = 0, owed = false;
  const placeMarks = $derived.by(() => {
    const [cells2, disc] = [areaCells, discovered];
    void settle.data;
    const memo = new Map<string, PlaceMark[]>();
    return (land: string, busyNow: boolean): PlaceMark[] | null => {
      let m = memo.get(land);
      if (!m) {
        if (budget <= 0) {
          owed = true;
          return null;
        }
        budget -= busyNow ? 2 : 1;
        m = (cells2.get(land) ?? []).map((x) => ({
          key: x.area.key, x: x.c[0], y: x.c[1], fill: areaFill(x), pic: areaPic(x), icon: areaIcon(x), known: disc.has(x.area.zone.id) || x.area.type === 'dungeon',
        }));
        memo.set(land, m);
      }
      return m;
    };
  });
  const pathOfLand = (id: string | null) => {
    const t = laid && id ? territories.find((x) => x.r.id === id) : null;
    return t ? new Path2D(outlineOf(t)) : null;
  };
  const focusPath = $derived(pathOfLand(focus));
  const outlines = $derived.by(() => {
    const out: Scene['outlines'] = [], here = pathOfLand(hereRegion), sel = selected !== hereRegion ? pathOfLand(selected) : null;
    if (here) out.push({ path: here, color: '#d9b45a', wide: 2.4 });
    if (sel) out.push({ path: sel, color: '#f0e2bc', wide: 2 });
    return out;
  });
  // Your portrait moves along the road while you travel (once a second is plenty: roads take many minutes).
  let clock = $state(serverNow());
  $effect(() => {
    if (!headingTo || !screen.map) return;
    clock = serverNow();
    const t = setInterval(() => (clock = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const walker = $derived.by(() => {
    if (!headingTo || !c.action_started_at || !c.action_ends_at) return null;
    const e = edges.find((x) => (x.a.id === hereRegion && x.b.id === headingTo) || (x.b.id === hereRegion && x.a.id === headingTo));
    if (!e) return null;
    const pts = bends.get(e)!, [t0, t1] = [new Date(c.action_started_at).getTime(), new Date(c.action_ends_at).getTime()];
    return { pts: e.a.id === hereRegion ? pts : [...pts].reverse(), t: (clock - t0) / Math.max(1, t1 - t0), pic: myPic };
  });
  const scene = $derived<Scene>({ box, lands: landMarks, roads: roadLines, names: bigNames, outlines, places: placeMarks, focus: focusPath, walker });

  /** The usual time between two frames while the map moves, in ms. */
  let pace = 16, drawnAt = 0, moved = false;
  // v0.42.0: the first picture is drawn once the page around it has been painted. Together they were one block of more than a second on a slow phone.
  let painted = $state(false);
  $effect(() => { const id = requestAnimationFrame(() => setTimeout(() => { painted = true; })); return () => cancelAnimationFrame(id); });
  $effect(() => {
    const el = canvas;
    if (!el || !cam.w || !cam.h || !screen.map || !painted) return;   // behind another tab nobody sees it
    const [s, now, moving, chartNow] = [scene, cam.at, cam.moving, seaChart];
    // A device that cannot keep up draws fewer pixels while the map moves, and all of them once it rests.
    const t = performance.now(), gap = t - drawnAt;
    if (moving && moved && gap < 400) pace += (gap - pace) * 0.18;
    [drawnAt, moved] = [t, moving];
    if (pace > 27) device.slow = true;
    const q = device.slow && moving ? Math.max(0.75, dpr * 0.6) : dpr;
    const [w, h] = [Math.round(cam.w * q), Math.round(cam.h * q)];
    if (el.width !== w) el.width = w;
    if (el.height !== h) el.height = h;
    const g = el.getContext('2d', { alpha: false });
    if (!g) return;
    void arrived;
    untrack(() => {
      budget = moving ? 4 : 10;
      owed = false;
      drawMap(g, s, now, cam.w, cam.h, dpr, store, moving, q);
      if (chartNow) drawSea(g, chartNow, now, cam.w, cam.h, q, STEP);
      if (owed) again();
      store.want(tilesWanted(s.box, cam.target, cam.w, cam.h, dpr, moving));
    });
  });

  // --- Pointing at things ---------------------------------------------------------------------------
  let tip = $state('');
  let over = $state(false);
  const hit = (sx: number, sy: number, reach: number): Hit => (focus ? null : hitAt(scene, cam.at, cam.w, cam.h, sx, sy, reach));
  function hover(sx: number, sy: number) {
    if (cam.moving) return;
    const x = hit(sx, sy, 4);
    over = !!x;
    tip = !x ? '' : 'place' in x ? (findArea(x.place.key)?.area.name ?? '')
      : 'event' in x ? eventsIn(x.event.id).map((e) => `${trData(e.name)} (${trData(e.place)})`).join(', ')
      : x.land.siege ? __t('{0} besieges {1}', [activeSiege(x.land.id)?.attacker_name ?? '', x.land.name]) : x.land.name;
  }
  /** The land whose country lies under a point: the one with the nearest heart (that is how the borders are drawn). */
  function landAt(sx: number, sy: number): Region | null {
    const [mx, my] = mapPoint(sx, sy);
    let best: Region | null = null, bd = Infinity;
    for (const r of solid) {
      const d = (r.x * STEP - mx) ** 2 + (r.y * STEP - my) ** 2;
      if (d < bd) [best, bd] = [r, d];
    }
    // Out on the open sea one of its points is nearer than any land.
    for (let i = 0; laid && i < laid.sea.length; i += 2) if ((laid.sea[i] * STEP - mx) ** 2 + (laid.sea[i + 1] * STEP - my) ** 2 < bd) return null;
    return best && !best.water && !fogged(best) ? best : null;
  }
  function tapMap(e: MouseEvent) {
    if (focus || !frame) return;
    const [x, y] = at(e), what = hit(x, y, (e as PointerEvent).pointerType === 'touch' ? 14 : 7);
    if (what && 'event' in what) news.open = true;
    else if (what && 'place' in what) {
      const cell = findArea(what.place.key);
      if (cell) pickArea(cell);
    } else {
      // v0.37.2: a tap on the water picks it on the sea chart.
      if (seaChart && !what) {
        const [mx, my] = mapPoint(x, y), w = waterUnder(mx / STEP, my / STEP);
        if (w) return pickWater(w.id);
      }
      const r = what ? byId[what.land.id] : landAt(x, y);
      if (!r) return;
      if (what && selected === r.id && panel === 'land' && seen(r)) openRegion(r.id);
      else pickLand(r.id);
    }
  }
  function openAt(e: MouseEvent) {
    if (focus || !frame) return;
    const [x, y] = at(e), what = hit(x, y, 7), r = what && 'land' in what ? byId[what.land.id] : what ? null : landAt(x, y);
    if (!r || !seen(r)) return;
    openRegion(r.id);
    if (!taught) { taught = true; kept.set('tv-map-taught', '1'); }
  }
  /** v0.42.1: how a land is opened is said until it was done once. */
  let taught = $state(kept.get('tv-map-taught') === '1');
  /** Zoom out until the whole world fits the screen. */
  function fitAll() {
    focus = null;
    const z = Math.min(cam.w / box.w, visibleH() / box.h);
    cam.goTo({ x: box.x0 + box.w / 2, y: box.y0 + box.h / 2 - lift() / z, z });
  }

  // The rings that pulse: lands one road away, and lands under siege. The browser animates them without the page's help.
  const beacons = $derived(focus ? [] : landMarks.filter((l) => l.next || l.siege));
  /** The drawing laid over the canvas in map units: the opened region, or the guild buildings near the screen. */
  const stage = $derived.by(() => {
    if (focusTerr) {
      const [x0, y0, x1, y1] = bboxOf(focusTerr.poly), m = STEP * 2.5;
      return { x: x0 - m, y: y0 - m, w: x1 - x0 + 2 * m, h: y1 - y0 + 2 * m };
    }
    return { x: box.x0, y: box.y0, w: box.w, h: box.h };
  });
  const buildings = $derived(focus ? [] : [...plots.entries()].filter(([id]) => byId[id] && !fogged(byId[id])).flatMap(([, ps]) => ps));
  /** Guild buildings are drawn from this zoom on, and only near the part of the map the camera last rested at. */
  let restAt = $state.raw({ x: 0, y: 0, z: 1 });
  $effect(() => {
    if (!cam.moving) restAt = cam.at;
  });
  const shownBuildings = $derived(
    restAt.z < 0.55 && cam.zoom < 0.55 ? []
      : buildings.filter((x) => Math.abs(x.c[0] - restAt.x) < cam.w / restAt.z + 200 && Math.abs(x.c[1] - restAt.y) < cam.h / restAt.z + 200),
  );
</script>

<!-- The spot chosen for a new building. -->
{#snippet siegeCard()}{#if siegeHere}<div class="siege-card"><SiegePanel land={siegeHere} compact /></div>{/if}{/snippet}
{#snippet ghost()}
  {#if settle.picking && settle.spot}
    <g class="ghost" transform="translate({settle.spot.x * STEP} {settle.spot.y * STEP})"><circle r="11" /><text dy="0.36em">🏗</text></g>
  {/if}
{/snippet}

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
      <!-- v0.34.1: one canvas shows the world; over it lie the pulsing rings and, in map units, the drawing of the opened
           region or the guild buildings. All of them follow the same camera in the same frame. -->
      <MapSymbols onshapes={(m) => (shapes = m)} />
      <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
      <div class="frame" class:dragging class:over={over && !dragging} class:picking={!!settle.picking} bind:this={frame} role="group" aria-label="World map" tabindex="0"
        onpointerdown={down} onpointermove={move} onpointerup={up} onpointercancel={up} onclickcapture={swallow} onkeydown={keys}>
        <canvas bind:this={canvas} title={tip || undefined} onclick={tapMap} ondblclick={openAt} aria-hidden="true"></canvas>
        {#each beacons as l (l.id)}
          {@const r = landRadius(l, cam.at.z) + (l.siege ? 5 : 3)}
          {@const x = (l.x - cam.at.x) * cam.at.z + cam.w / 2}
          {@const y = (l.y - cam.at.y) * cam.at.z + cam.h / 2}
          {#if (l.siege || cam.at.z > 0.22) && x > -60 && y > -60 && x < cam.w + 60 && y < cam.h + 60}
            <i class="beacon" class:siege={!!l.siege} class:risky={l.risky} style="width:{r * 2}px;height:{r * 2}px;transform:translate({(x - r).toFixed(1)}px,{(y - r).toFixed(1)}px){l.siege ? `;--a:${l.siege}` : ''}"></i>
          {/if}
        {/each}
        <!-- For the keyboard and screen readers: where you are and the lands one road away. -->
        {#if !focus}
          {#each landMarks.filter((l) => l.here || l.next) as l (l.id)}
            <button class="sr" onclick={() => pickLand(l.id)}>{l.name}, {l.sub}</button>
          {/each}
        {/if}
        {#if seaChart}<SeaMarks ship={boat} cam={cam.at} w={cam.w} h={cam.h} step={STEP} now={seaClock} onpick={pickWater} />{/if}
        {#if (shownBuildings.length || (settle.picking && settle.spot)) && !focus}
          <svg class="stage" class:moving={cam.moving} viewBox="{stage.x} {stage.y} {stage.w} {stage.h}" width={stage.w} height={stage.h}
            style="transform:translate({cam.w / 2 + (stage.x - cam.at.x) * cam.at.z}px,{cam.h / 2 + (stage.y - cam.at.y) * cam.at.z}px) scale({cam.at.z})">
            {#each shownBuildings as x (x.area.key)}
              {@const b = stlOf(x)}
              {#if b}
                <g class="plot" transform="translate({x.c[0]} {x.c[1]})" onclick={() => pickArea(x)} role="presentation">
                  <title>{b.name} ({typeOf(b.type)?.name}, level {b.level ?? 1}) · {b.guild_tag}</title>
                  <SettlementArt info={plotInfo(b)} poly={x.poly.map((q) => [q[0] - x.c[0], q[1] - x.c[1]])} R={plotRadius(b.type, b.level)} />
                </g>
              {/if}
            {/each}
            {@render ghost()}
          </svg>
        {/if}
        {#if focus}
          <svg class="stage" class:moving={cam.moving} viewBox="{stage.x} {stage.y} {stage.w} {stage.h}" width={stage.w} height={stage.h}
            style="--k:{k};transform:translate({cam.w / 2 + (stage.x - cam.at.x) * cam.at.z}px,{cam.h / 2 + (stage.y - cam.at.y) * cam.at.z}px) scale({cam.at.z})">
            <defs>
              <clipPath id="tv-you-clip" clipPathUnits="objectBoundingBox"><circle cx="0.5" cy="0.5" r="0.5" /></clipPath>
              <pattern id="tv-paving" patternUnits="userSpaceOnUse" width="9" height="6">
                <rect width="9" height="6" fill="#8a7d66" />
                <path d="M0 0H9M0 3H9M0 6H9M2.5 0V3M7 0V3M0.5 3V6M5 3V6" stroke="#5e5442" stroke-width="0.45" fill="none" />
                <rect x="3.1" y="0.5" width="3.2" height="2" fill="#978a72" />
                <rect x="5.7" y="3.5" width="2.6" height="2" fill="#7d705a" />
              </pattern>
            </defs>
            {@render ghost()}
            <!-- v0.12.6: the region layer, one land up close. v0.29.9: the land is one piece of country (its wash and the
                 dimmed lands around it are on the canvas); its places are clearings on it, joined by trails. -->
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
              <path d={x.d || focusLine} class="area-fill" class:site={x.area.type !== 'city'} class:on={x.area.key === areaKey} style="fill:{areaFill(x)}"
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
            {#each edges.filter((e) => e.a.id === focus || e.b.id === focus) as e (e.road.a + e.road.b)}
              {@const to = e.a.id === focus ? e.b : e.a}
              {@const ex = exitOf(to)}
              {@const sign = exitSigns.get(e.road.a + e.road.b)}
              {#if ex && sign && !fogged(to)}
                {@const below = sign.below}
                <line x1={ex.from[0]} y1={ex.from[1]} x2={to.x * STEP} y2={to.y * STEP} class="road mine" class:planned={routeRoads.has([e.a.id, e.b.id].sort().join('|'))} />
                <g class="exit" transform="translate({sign.at[0]} {sign.at[1]})" onclick={() => pickLand(to.id)} role="presentation">
                  <circle r={6 * k} />
                  <text class="exit-t" x={sign.shift} y={(below ? 20 : -22) * k} style="font-size:{13 * k}px;stroke-width:{4 * k}px">➜ {to.name}</text>
                  <text class="exit-s" x={sign.shift} y={(below ? 34 : -8) * k} style="font-size:{11 * k}px;stroke-width:{3 * k}px">{to.open ? `${e.road.chain == null ? 'long road' : 'chain'} · ${fmt(roadSecs(e.road, focus ?? '', beatAt))}` : 'sealed'}</text>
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
              {:else if l.a.area.type !== 'city' || l.b.area.type !== 'city'}
                {@const tr = trailOf(l)}
                <path d={tr.d} class="trail" /><path d={tr.d} class="walk near" />
              {:else}
                <line x1={l.a.c[0]} y1={l.a.c[1]} x2={l.b.c[0]} y2={l.b.c[1]} class="walk near" />
              {/if}
            {/each}
            {#each walkBoxes as w (w.i)}
              {#if !hiddenWalk.has(w.i)}
                {@const l = focusLinks[w.i]}
                {@const mid = trailOf(l).mid}
                <text class="walk-t" x={mid[0]} y={mid[1] - 5 * k} style="font-size:{11.5 * k}px;stroke-width:{3.5 * k}px">
                  {fmt(Math.max(10, Math.round(l.s * walkMul)))}
                </text>
              {/if}
            {/each}
            <!-- v0.34.3: over the trails, so a path that runs past a city does not cross its sections. -->
            {#each focusPlots as x (x.area.key)}
              {@const b = stlOf(x)}
              {#if b}
                <g class="plot" class:on={x.area.key === areaKey} transform="translate({x.c[0]} {x.c[1]})" onclick={() => pickArea(x)} role="button" tabindex="0"
                  aria-label="{b.name}, {typeOf(b.type)?.name}" onkeydown={(ev) => (ev.key === 'Enter' || ev.key === ' ') && pickArea(x)}>
                  <SettlementArt info={plotInfo(b)} poly={x.poly.map((q) => [q[0] - x.c[0], q[1] - x.c[1]])} R={plotRadius(b.type, b.level)} />
                </g>
              {/if}
            {/each}
            {#snippet placeText(x: (typeof focusCells)[number], show: Show, over = false)}
              {@const rr = (narrow ? 15 : 19) * k}
              {@const lp = labelPos.get(x.area.key) ?? 'b'}
              {@const lx = lp === 'r' ? rr + 6 * k : lp === 'l' ? -rr - 6 * k : 0}
              {@const la = lp === 'r' ? 'start' : lp === 'l' ? 'end' : 'middle'}
              {@const two = !narrow && show === 'all'}
              {@const st = siteOf(x)}
              {@const wk = st === 'enterprise' ? worksOf(x) : null}
              {#if show !== 'none'}<text class="aname" x={lx} y={lp === 'a' ? -rr - (two ? 21 : 7) * k : lp === 'b' ? rr + 16 * k : (two ? -2 : 4) * k} style="text-anchor:{la};font-size:{(narrow || show === 'tier' ? 12.5 : 14.5) * k}px;stroke-width:{(over ? 9 : 4) * k}px">{show === 'tier' ? tierOf(x) : shortName(x)}</text>{/if}
              {#if two}
                <text class="asub" x={lx} y={lp === 'a' ? -rr - 7 * k : lp === 'b' ? rr + 30 * k : 12 * k} style="text-anchor:{la};font-size:{11.5 * k}px;stroke-width:{(over ? 8 : 3.5) * k}px">
                  {x.area.type === 'city' ? (x.area.district ? `${city.spots.filter((sp) => sp.city === x.area.zone.id && districtOf(sp) === x.area.district).length} buildings` : __t('city')) : x.area.type === 'gather' ? `${GATHER_INFO[x.area.zone.gather!].name} · ${tierName(x.area.zone.gather_tier ?? 1)}${wk ? ` · [${wk.guild_tag}]` : st === 'wild' ? __t(' · wild') : st === 'safe' ? __t(' · safe') : st === 'cleared' ? __t(' · cleared') : ''}` : x.area.type === 'dungeon' ? `Lv ${x.area.level}+ · ${plural(x.area.floors?.length ?? 1, 'floor', 'floors')}` : x.area.type === 'village' ? `${TRADE_SIZE[x.area.zone.trade ?? ''] ?? ''} · trade post, board` : `Lv ${x.area.level}${!x.area.monsters.length ? '' : x.area.type === 'lair' ? ` · ${plural(x.area.monsters.length, 'boss', 'bosses')}` : ` · ${plural(x.area.monsters.length, 'monster', 'monsters')}`}`}
                </text>
              {/if}
            {/snippet}
            {#each focusCells as x (x.area.key)}
              {@const you = isYou(x)}
              {@const known = discovered.has(x.area.zone.id)}
              {@const rr = (narrow ? 15 : 19) * k}
              {@const st = siteOf(x)}
              {@const wk = st === 'enterprise' ? worksOf(x) : null}
              <g class="anode" class:you class:on={x.area.key === areaKey} class:unknown={!known} transform="translate({x.c[0]} {x.c[1]})"
                onclick={() => pickArea(x)} role="button" tabindex="0" aria-label={x.area.name}
                onpointerenter={(ev) => ev.pointerType === 'mouse' && (hoverKey = x.area.key)} onpointerleave={() => (hoverKey = '')}
                onkeydown={(ev) => (ev.key === 'Enter' || ev.key === ' ') && pickArea(x)}>
                <circle r={rr + 12 * k} class="hit" />
                {#if x.area.key === areaKey}<circle r={rr + 7 * k} class="ring" />{/if}
                <circle r={rr} class="disc" class:lair={x.area.type === 'lair' || st === 'wild'} style="stroke-width:{2.5 * k}px{wk ? `;stroke:${wk.color}` : ''}" />
                {#if st && st !== 'enterprise' && known}<text class="sitemark" x={-rr * 0.85} y={-rr * 0.55} style="font-size:{11 * k}px">{SITE_LABEL[st].icon}</text>{/if}
                {#if you && myPic}<image class="youpic" href={myPic} x={-rr + 1.25 * k} y={-rr + 1.25 * k} width={rr * 2 - 2.5 * k} height={rr * 2 - 2.5 * k} clip-path="url(#tv-you-clip)" />{:else if !you && (known || x.area.type !== 'hunt') && areaPic(x)}<image class="youpic" href={areaPic(x)} x={-rr + 1.25 * k} y={-rr + 1.25 * k} width={rr * 2 - 2.5 * k} height={rr * 2 - 2.5 * k} clip-path="url(#tv-you-clip)" />{:else}<text dy="0.36em" style="font-size:{(narrow ? 13 : 17) * k}px">{you ? '🧝' : known || x.area.type !== 'hunt' ? areaIcon(x) : '?'}</text>{/if}
                {#if myCamp && myCamp.zone === x.area.zone.id && !x.area.district && !x.area.dungeon}<text x={-rr * 0.95} y={rr * 0.95} style="font-size:{13 * k}px" class:campout={!myCamp.lit}><title>{myCamp.lit ? 'Your camp' : 'Your camp (the fire is out)'}</title>⛺</text>{/if}
                {#if (questZoneSet.has(x.area.zone.id) && x.area.type !== 'lair') || paysHere(x)}<text x={rr * 0.9} y={-rr * 0.8} style="font-size:{13 * k}px">{#if paysHere(x)}<title>Hand in your bounty here</title>{/if}📜</text>{/if}
                {#if sellsHere(x)}<g class="coin" transform="translate({rr * 0.86} {rr * 0.72})"><title>You can sell here</title><circle r={8.5 * k} style="stroke-width:{1.8 * k}px" /><circle class="in" r={4.4 * k} style="stroke-width:{1.5 * k}px" /></g>{/if}
                {#if you && hereCount}
                  <g transform="translate({rr - 4 * k} {-rr - 3 * k})"><rect class="badge" y={-9 * k} rx={8 * k} width={(hereCount > 99 ? 43 : hereCount > 9 ? 36 : 30) * k} height={17 * k} />
                    <text class="badge-t" x={5 * k} y={4 * k} style="font-size:{11 * k}px">👥{hereCount}</text></g>
                {/if}
                {@render placeText(x, labelLayout.show.get(x.area.key) ?? 'all')}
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
                    {@const yr = Math.max(11 * k, b.type === 'city' ? pr * 0.2 : 0)}
                    <circle r={yr} class="pyou" style="stroke-width:{2 * k}px" />{#if myPic}<image class="youpic" href={myPic} x={-yr} y={-yr} width={yr * 2} height={yr * 2} clip-path="url(#tv-you-clip)" />{:else}<text dy="0.36em" style="font-size:{yr * 1.27}px">🧝</text>{/if}
                  {/if}
                  {#if paysHere(x)}<text x={-pr * 0.9} y={-pr * 0.6} style="font-size:{12 * k}px"><title>Hand in your bounty here</title>📜</text>{/if}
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
            {#each focusPlots as x (x.area.key)}
              {@const b = stlOf(x)}
              {#if b?.type === 'city'}
                {@const pr = plotRadius(b.type, b.level)}
                <g transform="translate({x.c[0]} {x.c[1]})">
                  <CityWards id={b.id} zone={x.area.zone.id} poly={x.poly.map((q) => [q[0] - x.c[0], q[1] - x.c[1]])} R={pr} {k} spots={city.spots}
                    names={wardsLive(b.id)} live={wardsLive(b.id)} picked={areaKey} mine={myAreaKey} {myPic} onpick={pickKey} />
                </g>
              {/if}
            {/each}
            <!-- Names a crowded land has no room for: the picked place and the one under the mouse, over everything else. -->
            {#each spelled as x (x.area.key)}<g class="anode spelled" transform="translate({x.c[0]} {x.c[1]})">{@render placeText(x, 'all', true)}</g>{/each}
          </svg>
        {/if}
      </div>
      <div class="ov crumbs">
        <button class="link" onclick={toWorld} title={focus ? undefined : 'Show the whole map'}>🌍 World</button>
        {#if focus}<span class="muted">›</span><button class="link" onclick={() => pickLand(focus!)}>{byId[focus]?.name}</button>{/if}
        {#if focus && pickedArea && pickedArea.area.land === focus}<span class="muted">›</span><span>{pickedArea.area.name}</span>{/if}
        {#if !focus && !room && (seaOn || !taught)}<span class="muted small hint">{seaOn ? (narrow ? 'tap a water to sail there' : 'click a water to plan the way there') : narrow ? 'tap a land, then open it' : 'click a land to see it, double-click to open its region'}</span>{/if}
      </div>
      <div class="ov tools">
        <button class="zoomb" onclick={() => cam.zoomBy(1.5)} aria-label="Zoom in" title="Zoom in">＋</button>
        <button class="zoomb" onclick={() => cam.zoomBy(1 / 1.5)} aria-label="Zoom out" title="Zoom out">－</button>
        <button onclick={fitAll} title="Show the whole map" aria-label="Show the whole map">⛶</button>
        <button onclick={home} title="Where am I" aria-label="Where am I">⌂</button>
        <button onclick={() => (news.open = true)} title="World news" aria-label="World news">📰</button>
      </div>
      {#if news.open}<WorldNews modal />{/if}
      <div class="ov floats">
        {@render overlay?.()}
        {#if !siegeInSheet}{@render siegeCard()}{/if}
  {#if walkPlan.on && walkPlan.dest}
    <div class="panel route float">
      <div class="spread">
        <strong>🧭 Your route to {zoneName(walkPlan.dest)}</strong>
        <button class="link small" onclick={planEnd}>Cancel</button>
      </div>
      <p class="small muted">{#if narrow}Tap places on the map to pass through them, in the order you tap. Tap one again to take it out. Each leg takes the shortest path.{:else}Click places on the map to pass through them, in the order you click. Click one again to take it out. Each leg takes the shortest path.{/if}</p>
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
        <Why text={heldBy()}>{#snippet children(by)}<button class="primary" disabled={!walkDraft?.zones.length || !!c.action || game.busy} aria-describedby={by} onclick={goWalk}>Walk this route</button>{/snippet}</Why>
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
          {plural(plan.lands.length, 'long road', 'long roads')} through {plan.lands.map(nameOf).join(' → ')},
          about {fmt(legSecs(plan.lands))} on the road. Each road has a {ambushPct}% chance that something attacks you on the way.
          You stop in every land you pass and go on by yourself, offline too.
        </p>
        {@const wet = riversOn(plan.lands)}
        {#if wet}<p class="small muted">🌊 {__t('Rivers on this way: {0}.', [wet])}</p>{/if}
        {@const ws = writsOn(plan.lands)}
        {@const short = wayGold(plan.lands) > c.gold}
        {#if ws.length}<p class="small" class:warn={!short} class:bad={short}>⚖ {writLine(ws)}</p>{/if}
        {#if fareOf(plan.lands)}<p class="small" class:bad={short}>⛵ Ship passage on this way: {num(fareOf(plan.lands))} gold, paid when each ship sails.</p>{/if}
      {/if}
      <div class="row">
        <Why text={plan.broken || !plan.lands.length ? null : heldBy() ?? goldShort(wayGold(plan.lands))}>{#snippet children(by)}<button class="primary" disabled={!!plan.broken || !plan.lands.length || wayGold(plan.lands) > c.gold || busy} aria-describedby={by} onclick={goPlan}>Set out on this route</button>{/snippet}</Why>
      </div>
    </div>
  {/if}
      </div>
    </div>
  </div>
  <aside class="side panel" class:open={sheetOpen} class:full={sheetOpen && sheetFull} class:room>
    {#if narrow}
      <div class="grab-row">
        <button class="grab" onpointerdown={grabDown} onpointerup={grabUp} aria-label={sheetOpen ? 'Fold the panel' : 'Open the panel'}><i></i></button>
        {#if sheetOpen}<button class="link small grow-btn" onclick={() => (sheetFull = !sheetFull)} aria-label={sheetFull ? 'Make the panel smaller' : 'Make the panel full height'}>{sheetFull ? '▾' : '▴'}</button>{/if}
      </div>
    {/if}
    {#if siegeInSheet}{@render siegeCard()}{/if}
    {#if panel === 'area' && planning}
      <div class="land-side sea-plan">
        <div class="spread"><h2>The sea chart</h2><button class="small" onclick={() => { chart.ship = null; chart.pick = null; chart.dock = null; if (hereRegion) openRegion(hereRegion); sheetOpen = true; }}>← Back to the harbour</button></div>
        <SeaPanel />
      </div>
    {:else if panel === 'area' && seaArea}
      <AreaPanel area={seaArea} phone={narrow} onpick={pickKey} />
    {:else if panel === 'area' && pickedArea}
      <AreaPanel area={pickedArea.area} phone={narrow} {room} onpick={pickKey} />
    {:else if sel}
    {@const why = blocker(sel)}
    {@const rd = road(hereRegion, sel.id)}
    {@const known = knownIn(sel)}
    {@const all = placesIn(sel)}
    {@const rm = realmOf(sel)}
    {@const boss = ownerBoss(sel)}
      <div class="land-side">
    <!-- v0.34.0: name, owner and the way there first; the land's story, its realm and the rules of the dark are under ⓘ. -->
    <div class="panel detail" style="--c:{color(sel)}">
      <div>
        <strong class="name">{sel.name}</strong><Info label="About this land">
          <p><em>{sel.description}</em></p>
          {#if sel.owner_note}<p>{sel.owner_note}</p>{/if}
          {#if sel.parent && byId[sel.parent]}<p>A province on the borders of {byId[sel.parent].name}.</p>{/if}
          {#if rm}<p>Part of the <strong class="oname">{rm.title}</strong>, {rm.lands.length} lands: {rm.lands.map((r) => r.name).join(', ')}.</p>{/if}
          {#if sky() && sel.open && !sel.water && (sel.gloom ?? 0) > 0}
            <p>🌑 {__t('Gloom {0}, nearest Great Hearth: {1}.', [sel.gloom, game.zones.find((z) => z.id === sel.hearth)?.name ?? ''])} At night the dark takes HP every 5 s outside cities and villages.</p>
          {/if}
        </Info>
        <div class="small muted">{levels(sel)} · {TERRAIN_NAME[terrainOf(sel)]}{#if sky() && sel.open && !sel.water}{@const wt = weatherOf(weatherIn(sel.id))}{' '}· {wt.icon} {wt.name()}{/if}</div>
      </div>
      <div class="owner small" style="--o:{ownerColor(sel)}">
        <span class="muted">{ownerKind(sel)}:</span> <strong class="oname">{ownerLine(sel)}</strong>
        {#if boss}<div class="muted">Their seat: {game.zones.find((z) => z.id === boss.zone_id)?.name}, where you can challenge them (boss, lv {boss.level}).</div>{/if}
        {#if sel.open && !siege.data}<div class="muted">{sel.contestable ? 'This land can be besieged by guilds.' : 'This land cannot be besieged.'}</div>{/if}
      </div>
      {#if sel.continent === 'whalefall'}
        <p class="small">🦴 {__t('Giants live here. Each of them counts as a fight against three heroes, however few you are: come as a party.')}</p>
        {#if beatOpen(sel.beat, beatAt)}<p class="small rich">🫀 {__t('The ground has opened: twice as much is found here for {0}.', [fmt(nextBeat)])}</p>
        {:else}<p class="small muted">🫀 {__t('Next beat of the heart in {0}: then other roads close and the ground opens elsewhere.', [fmt(nextBeat)])}</p>{/if}
      {/if}
      {#if sel.continent === 'sunless'}
        {@const lit = lampOf(sel.id, beatAt)}
        <p class="small">🌑 {__t('Giants live here, and it is always night. Each of them counts as a fight against three heroes, however few you are: come as a party.')}</p>
        {#if lit}<p class="small rich">🏮 {__t('Its lamp burns for {0} more: until then it is day here, and the dark takes nothing.', [fmt(Math.round((Date.parse(lit) - beatAt) / 1000))])}</p>
        {:else}<p class="small muted">🏮 {__t('Its lamp is out. Wood from the Resource Bag lights it, for everybody in the land.')}</p>{/if}
      {/if}
      {#if sel.continent === 'worldsend'}
        <p class="small">⛓ {__t('Giants live here, on the pieces of a broken world. Each of them counts as a fight against three heroes, however few you are: come as a party.')}</p>
        {#if windNow != null}<p class="small muted">🌬️ {windArrow(windNow)} {__t('The wind blows to the {0} for {1} more. Behind you it makes the way over a chain a quarter shorter, in your face a quarter longer. Across a chain nobody can walk.', [windTo(windNow), fmt(windLeft)])}</p>{/if}
        {#if sel.rim != null}
          {#if rimOpen(sel.rim, windNow)}<p class="small rich">🌬️ {__t('It blows in over the edge and throws up what fell off long ago: twice as much is found here for {0}.', [fmt(windLeft)])}</p>
          {:else}<p class="small muted">🌬️ {__t('This land lies at the edge of the world. When the wind blows in from outside, twice as much is found here.')}</p>{/if}
        {/if}
      {/if}
      {#if sel.id !== hereRegion && sel.open}
        {@const path = pathBetween(hereRegion, sel.id)}
        {#if why}<p class="small warn">{why}.</p>{/if}
        {#if risky(sel)}<p class="small bad">⚠ Monsters here are level {sel.min_level} and up, and you are level {c.level}. You may go, at your own risk.</p>{/if}
        {#if path?.length}
          {@const hold = waitSecs(path)}
          {#if hold > 0}<p class="small warn">{#if sel.continent === 'worldsend'}⛓ {__t('The wind blows across a chain on this way. {0} of the time is waiting for it to turn.', [fmt(hold)])}{:else}🫀 {__t('A road on this way is closed. {0} of the time is waiting for the heart to open it.', [fmt(hold)])}{/if}</p>{/if}
          {@const wet = riversOn(path)}
          {#if wet}<p class="small muted">🌊 {__t('Rivers on this way: {0}.', [wet])}</p>{/if}
          {@const ws = writsOn(path)}
          {@const short = wayGold(path) > c.gold}
          {#if ws.length}<p class="small" class:warn={!short} class:bad={short}>⚖ {writLine(ws)}</p>{/if}
          {#if fareOf(path)}<p class="small" class:bad={short}>⛵ Ship passage on this way: {num(fareOf(path))} gold, paid when each ship sails.</p>{/if}
        {/if}
        <div class="row">
          <Why text={why ? null : heldBy() ?? (path?.length ? goldShort(wayGold(path)) : null)}>{#snippet children(by)}<button class="primary" disabled={!!why || busy || (!!path?.length && wayGold(path) > c.gold)} aria-describedby={by} onclick={() => go(sel)}>
            {path && path.length > 1 ? `Set out (${path.length} roads, ${fmt(legSecs(path))})` : rd ? `Set out (${fmt(legSecs([sel.id]))})` : 'Set out'}
          </button>{/snippet}</Why>
          {#if !fogged(sel)}
            <button disabled={stops[stops.length - 1] === sel.id} onclick={() => (stops = [...stops, sel.id])}>
              {stops.length ? '+ Add as next stop' : '+ Plan a route with stops'}
            </button>
          {/if}
          {#if path?.length}<Info label="The way there">
            {#if path.length > 1}<p>Shortest known way: {path.map(nameOf).join(' → ')} ({path.length} roads, about {fmt(legSecs(path))}).</p>{/if}
            <p>Each long road has a {ambushPct}% chance of an ambush{me.mount?.barding ? ' (less thanks to your horse\'s barding)' : ''}.</p>
            {#if sel.entry}<p>The road arrives at {game.zones.find((z) => z.id === sel.entry)?.name}.</p>{/if}
          </Info>{/if}
        </div>
        {#if path?.length && roadNote(sel.entry)}<p class="small muted">{roadNote(sel.entry)}</p>{/if}
      {:else if why && sel.id !== hereRegion}<p class="small warn">{why}.</p>{/if}
      {#if sel.open && !fogged(sel) && focus !== sel.id}
        <button class="open-region" onclick={() => openRegion(sel.id)}>🔍 Open the region map</button>
      {/if}
      <SiegePanel land={sel} />
      {#if sel.open && areaCells.get(sel.id)}
        <Fold id="landplaces" title="Places" note={`${known.length}/${all.length}`} start plain>
          <div class="area-chips">
            {#each [...areaCells.get(sel.id)!, ...(plots.get(sel.id) ?? [])] as x (x.area.key)}
              <button class="chip" onclick={() => pickArea(x)}>{areaIcon(x)} {x.area.name}</button>
            {/each}
          </div>
          {#if all.length > known.length}<p class="small muted">{all.length - known.length} more {all.length - known.length === 1 ? 'place lies' : 'places lie'} unexplored.</p>{/if}
          {#if all.some((z) => z.gather)}
            <p class="small muted">Gathering: {all.filter((z) => z.gather).map((z) => `${GATHER_INFO[z.gather!].icon} ${z.name} (${tierName(z.gather_tier ?? 1)})`).join(', ')}.</p>
          {/if}
        </Fold>
      {/if}
      <SettlementsPanel land={sel} />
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
  .ghost circle { fill: #1d1710; stroke: #9b2d14; stroke-width: 2.5; stroke-dasharray: 4 3; }
  .ghost text { font-size: 11px; text-anchor: middle; }
  .pickbar { margin: 0 0.3rem 0.4rem; padding: 0.35rem 0.6rem; border: 1px dashed var(--accent); border-radius: 8px; }
  svg { display: block; max-width: none; user-select: none; }
  .stage { position: absolute; left: 0; top: 0; transform-origin: 0 0; overflow: visible; pointer-events: none; }
  .stage > :global(*) { pointer-events: auto; }
  .stage.moving { will-change: transform; }
  .map-box { position: relative; }
  /* v0.34.1: the world is one canvas the size of the window. Pulsing rings are real elements on top, so that the
     compositor animates them and the canvas is left alone; the frame's shade stays put while the map moves under it. */
  .frame { flex: 1; min-width: 0; position: relative; overflow: hidden; touch-action: none; cursor: grab; outline: none; border-radius: 10px; background: #1d1710; user-select: none; -webkit-user-select: none; -webkit-touch-callout: none; }
  .frame::after { content: ''; position: absolute; inset: 0; border-radius: inherit; pointer-events: none; box-shadow: inset 0 0 0 1px #6d5734, inset 0 0 70px rgba(24, 15, 6, 0.42); }
  .frame.over { cursor: pointer; }
  .frame.dragging { cursor: grabbing; }
  .frame.picking { cursor: crosshair; }
  .frame:focus-visible::after { box-shadow: inset 0 0 0 2px var(--accent); }
  canvas { position: absolute; left: 0; top: 0; width: 100%; height: 100%; display: block; }
  .beacon { position: absolute; left: 0; top: 0; box-sizing: border-box; border: 3px solid #c9a14a; border-radius: 50%; pointer-events: none; will-change: opacity; animation: beat 1.6s ease-in-out infinite; }
  .beacon.risky { border-color: #b0402f; }
  .beacon.siege { border: 4px solid var(--a); animation-duration: 1.1s; }
  @keyframes beat { 50% { opacity: 0.15; } }
  @media (prefers-reduced-motion: reduce) { .beacon { animation: none; } }
  .sr { position: absolute; width: 1px; height: 1px; padding: 0; margin: -1px; min-height: 0; overflow: hidden; clip-path: inset(50%); border: 0; white-space: nowrap; }
  .owner { border-left: 3px solid var(--o); padding-left: 0.6rem; margin: 0.5rem 0; }
  .owner .oname { color: var(--o); }
  .route ol { margin: 0.3rem 0 0.4rem 1.2rem; padding: 0; }
  .route li { margin: 0.1rem 0; }
  .detail { border-left: 4px solid var(--c); }
  .detail p { margin: 0.35rem 0; }
  .detail .name { font-size: 1.1rem; color: var(--c); }
  .warn { color: var(--muted); }
  .rich { color: var(--good); }
  /* v0.12.6: the unified map fills the screen; the panel sits beside it (a sheet under it on phones). */
  .umap { display: flex; height: 100%; min-height: 0; gap: 0.6rem; }
  .map-col { flex: 1; min-width: 0; display: flex; flex-direction: column; min-height: 0; }
  .umap .map-box { flex: 1; min-height: 0; position: relative; display: flex; }
  .ov { position: absolute; z-index: 3; }
  .ov.crumbs { left: 0.6rem; top: 0.6rem; display: flex; gap: 0.45rem; align-items: center; padding: 0.35rem 0.7rem;
    background: rgba(29, 26, 22, 0.94); border: 1px solid var(--line); border-radius: 10px; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.45); max-width: calc(100% - 5rem); }
  .ov.crumbs button, .ov.crumbs span { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .ov.tools { right: 0.6rem; top: 50%; transform: translateY(-50%); display: flex; flex-direction: column; gap: 0.35rem; }
  .ov.tools button { width: 2.3rem; height: 2.3rem; padding: 0; background: rgba(29, 26, 22, 0.94); box-shadow: 0 4px 12px rgba(0, 0, 0, 0.45); }
  .ov.floats { left: 0.6rem; top: 3.4rem; width: min(360px, calc(100% - 4.5rem)); display: flex; flex-direction: column; gap: 0.4rem; pointer-events: none; }
  .ov.floats > :global(*) { pointer-events: auto; }
  /* v0.27.5: on a wide screen the docked chat sits over the bottom-left of the map: the floating panels stop above it and scroll. */
  :global(.layout.mapmode:has(aside:not(.folded))) .umap:not(.narrow) .ov.floats { max-height: calc(100% - 3.4rem - min(34vh, 320px) - 0.75rem); overflow-y: auto; overscroll-behavior: contain; pointer-events: auto; }
  .float { box-shadow: 0 4px 16px rgba(0, 0, 0, 0.5); background: rgba(29, 26, 22, 0.96); padding: 0.55rem 0.7rem; margin: 0; }
  .side { width: 410px; flex: none; padding: 0; margin: 0; display: flex; flex-direction: column; min-height: 0; overflow: hidden; }
  .side.room { width: clamp(640px, 65%, 900px); }   /* v0.42.1: never with a transition: every step of it would draw the map anew */
  .land-side { overflow-y: auto; padding: 0.2rem; }
  .land-side .detail { border: none; border-left: 4px solid var(--c); box-shadow: none; margin: 0; }
  .sea-plan { padding: 0.8rem 0.9rem; }
  .sea-plan h2 { margin: 0; font-size: 1.25rem; }
  .open-region { width: 100%; margin: 0.5rem 0; }
  .area-chips { display: flex; flex-wrap: wrap; gap: 0.3rem; margin: 0.3rem 0; }
  .area-chips .chip { font-size: max(0.78rem, var(--fs-min)); padding: 0.15rem 0.55rem; border-radius: 999px; }
  .grab-row { position: relative; flex: none; }
  .grab { display: block; width: 100%; background: none; border: none; padding: 0.75rem 0 0.55rem; touch-action: none; min-height: 0; }
  .grow-btn { position: absolute; z-index: 1; right: 0; top: 0; min-width: 44px; height: 44px; margin-bottom: -44px; font-size: 1.15rem; }   /* v0.40.3: it was 9 by 24 */
  .grab i { display: block; width: 44px; height: 5px; border-radius: 3px; background: #4a4236; margin: 0 auto; }
  .umap.narrow { flex-direction: column; gap: 0; position: relative; }
  .umap.narrow .side { position: absolute; left: 0; right: 0; bottom: 0; width: auto; height: 62%; z-index: 5; border-radius: 16px 16px 0 0;
    box-shadow: 0 -6px 24px rgba(0, 0, 0, 0.55); transition: height 0.2s; }
  .umap.narrow .side:not(.open) { height: 4.6rem; }
  .umap.narrow .grab { height: 40px; margin-bottom: -14px; padding: 11px 0 24px; }   /* v0.42.1: 40 px for a thumb: the head under it lets a touch beside its buttons through */
  .umap.narrow .side > .siege-card { flex: none; max-height: 54%; overflow-y: auto; overscroll-behavior: contain; padding: 0 0.5rem 0.4rem; }
  .umap.narrow .side.full { height: calc(100% - 0.5rem); }
  .umap.narrow .ov.tools { top: auto; bottom: calc(62% + 0.5rem); transform: none; }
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
  .umap.narrow .ov.crumbs { font-size: 0.9rem; padding: 0.1rem 0.4rem; }
  .umap.narrow.folded .ov.tools { bottom: 5.1rem; }   /* v0.40.3: clear of the folded sheet */
  .hint { white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  /* areas */
  /* Lines keep their width on screen at any zoom (the stage is scaled, so widths are divided by the zoom: --k). */
  .area-line { fill: none; stroke: #4a3220; stroke-opacity: 0.4; stroke-width: calc(1.1px * var(--k)); stroke-dasharray: calc(3px * var(--k)) calc(3px * var(--k)); pointer-events: none; }
  .area-line.hot { stroke-opacity: 0.9; stroke: #3b2814; stroke-width: calc(1.8px * var(--k)); }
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
  .anode:focus-visible .disc { stroke: var(--text); }
  .aname { font-weight: 700; fill: #1a120a; paint-order: stroke; stroke: #d8c49a; font-family: Georgia, serif; }
  .asub { fill: #3d2e1c; paint-order: stroke; stroke: #d8c49a; }
  .spelled { pointer-events: none; }
  .spelled text { stroke-linejoin: round; }
  .badge { fill: #1d1a16; stroke: #7d6024; }
  .badge-t { fill: #e9e2d4; }
  .campout { opacity: 0.45; }
</style>
