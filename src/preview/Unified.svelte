<script lang="ts">
  // DESIGN PREVIEW ONLY: the unified map (world map first, a region layer inside each land, area panel,
  // fights as popups). Uses the real lands, roads, places, monsters, loot and Hearthmoor buildings from
  // public/preview/data.json (dumped from a database with every migration). Players are made up.
  import MapPaint from '../components/MapPaint.svelte';
  import { cells, groupBorder, valleyOutline, wobblyPath, type Pt } from '../lib/mapgeo';
  import type { Region } from '../lib/types';

  const P = new URLSearchParams(location.search);
  const view = P.get('view') ?? 'world'; // world | whole | region
  const PHONE = innerWidth < 600;
  const landId = P.get('land') ?? 'hearthmoor_vale';
  const areaKey = P.get('area');
  const modal = P.get('modal'); // info | fight | auto
  const tab = P.get('tab') ?? 'monsters';
  const monPick = P.get('mon');
  const youLand = P.get('you') ?? 'hearthmoor_vale';

  type Z = { id: string; name: string; region: string; min_level: number; city: boolean; gather: string | null; settlement: number | null; description: string };
  type M = { id: string; zone: string; name: string; level: number; hp: number; atk: number; kind: string; flavor: string | null; dmg: string | null; resist: Record<string, number> | null; reach: number; move: number };
  type Area = { key: string; land: string; name: string; type: 'hunt' | 'lair' | 'gather' | 'city'; zone?: Z; mons: M[]; spots?: any[]; lv: number; gather?: string };
  let D = $state<any>(null);
  fetch('/preview/data.json').then((r) => r.json()).then((d) => (D = d));

  const STEP = 120, RL = 30, RP = 22;
  const GI: Record<string, [string, string, string]> = { mine: ['⛏', 'Mine', 'ore, sometimes gems'], forest: ['🌲', 'Timberwood', 'logs'], herbs: ['🌿', 'Herb glade', 'herbs'] };
  const CITY: Record<string, string> = { town: 'Town square', market: 'Market Row', class_hall: 'Class halls' };
  const hash = (s: string) => { let h = 2166136261; for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619); return h >>> 0; };

  const regions = $derived<Region[]>(D?.regions ?? []);
  const byId = $derived(Object.fromEntries(regions.map((r) => [r.id, r])));
  const box = $derived.by(() => {
    const xs = regions.map((r) => r.x), ys = regions.map((r) => r.y);
    const x0 = (Math.min(...xs) - 1.0) * STEP, y0 = (Math.min(...ys) - 0.55) * STEP;
    return { x0, y0, w: (Math.max(...xs) + 1.0) * STEP - x0, h: (Math.max(...ys) + 0.85) * STEP - y0 };
  });
  const outline = $derived(regions.length ? valleyOutline(box.x0 + 6, box.y0 + 6, box.x0 + box.w - 6, box.y0 + box.h - 6, 38) : []);
  const terr = $derived.by(() => {
    if (!regions.length) return [];
    const cs = cells(regions.map((r) => [r.x * STEP, r.y * STEP] as Pt), outline);
    return regions.map((r, i) => ({ r, poly: cs[i], d: wobblyPath(cs[i], 7) }));
  });
  const valleyPath = $derived(outline.length ? wobblyPath(outline, 7) : '');
  const realmKey = (r: Region) => (!r.open || !r.owner_kind || r.owner_kind === 'none' ? null : `${r.owner_kind}:${r.owner_ref ?? r.owner_name}`);
  const realms = $derived.by(() => {
    const keys = terr.map((t) => (t.r.water ? '~' : realmKey(t.r)));
    const polys = terr.map((t) => t.poly);
    const g = new Map<string, Region[]>();
    terr.forEach((t, i) => { const k = keys[i]; if (k && k !== '~') g.set(k, [...(g.get(k) ?? []), t.r]); });
    return [...g.entries()].filter(([, rs]) => rs.length > 1).map(([key, rs]) => ({ key, color: rs[0].owner_color ?? '#c9a14a', d: groupBorder(polys, keys, key, 7) }));
  });
  function ink(r: Region) { const t = Math.min(1, (r.min_level - 1) / 30); return r.open ? `hsl(${110 - t * 105} 50% 30%)` : '#6b5d4d'; }
  function lvColor(lv: number) { const t = Math.min(1, (lv - 1) / 30); return `hsl(${110 - t * 105} 45% 55%)`; }

  // ---- Areas: every land split into the places it already has ----------------------------------
  const zonesIn = (id: string): Z[] => (D?.zones ?? []).filter((z: Z) => z.region === id && !z.settlement);
  const monsIn = (zid: string): M[] => (D?.monsters ?? []).filter((m: M) => m.zone === zid && m.name !== 'Settlement guards');
  function areasOf(id: string): Area[] {
    const out: Area[] = [];
    for (const z of zonesIn(id)) {
      if (z.city) {
        for (const a of ['town', 'market', 'class_hall'])
          out.push({ key: `${z.id}:${a}`, land: id, name: CITY[a], type: 'city', zone: z, mons: [], spots: D.spots.filter((s: any) => s.area === a), lv: 1 });
      } else if (z.gather) {
        out.push({ key: z.id, land: id, name: z.name, type: 'gather', zone: z, mons: [], lv: z.min_level, gather: z.gather });
      } else {
        const ms = monsIn(z.id);
        const boss = ms.filter((m) => m.kind === 'boss');
        out.push({ key: z.id, land: id, name: z.name, type: 'hunt', zone: z, mons: ms.filter((m) => m.kind !== 'boss'), lv: z.min_level });
        if (boss.length) out.push({ key: `${z.id}:lair`, land: id, name: boss.length === 1 ? `${boss[0].name.replace(/^The /, '')}'s Lair` : `${z.name}: Lairs`, type: 'lair', zone: z, mons: boss, lv: Math.min(...boss.map((b) => b.level)) });
      }
    }
    return out;
  }
  function centroid(p: Pt[]): Pt { let x = 0, y = 0; p.forEach((q) => { x += q[0]; y += q[1]; }); return [x / p.length, y / p.length]; }
  /** Area cells inside each land: a small Voronoi split of the land's own (convex) cell. */
  const split = $derived.by(() => {
    const m = new Map<string, { a: Area; poly: Pt[]; d: string; c: Pt }[]>();
    for (const t of terr) {
      if (t.r.water || !t.r.open) continue;
      const as = areasOf(t.r.id);
      if (!as.length) continue;
      const c = centroid(t.poly);
      const sites: Pt[] = as.map((a, i) => {
        if (as.length === 1) return c;
        const ang = (hash(t.r.id) % 628) / 100 + (i * Math.PI * 2) / as.length;
        // stay well inside the cell: step out from the centre until 60% of the way to the edge
        let rr = 4;
        while (rr < 300 && insidePoly([c[0] + Math.cos(ang) * rr, c[1] + Math.sin(ang) * rr], t.poly)) rr += 3;
        return [c[0] + Math.cos(ang) * rr * 0.55, c[1] + Math.sin(ang) * rr * 0.55];
      });
      let sub = as.length === 1 ? [t.poly] : cells(sites, t.poly);
      for (let it = 0; it < 12 && as.length > 1; it++) {
        sub.forEach((q, i) => { if (q.length > 2) sites[i] = centroid(q); });
        sub = cells(sites, t.poly);
      }
      m.set(t.r.id, as.map((a, i) => ({ a, poly: sub[i], d: wobblyPath(sub[i], 2.2, 7), c: sub[i].length ? centroid(sub[i]) : sites[i] })));
    }
    return m;
  });
  function insidePoly(p: Pt, poly: Pt[]) { let c = false; for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) { const [xi, yi] = poly[i], [xj, yj] = poly[j]; if (yi > p[1] !== yj > p[1] && p[0] < ((xj - xi) * (p[1] - yi)) / (yj - yi) + xi) c = !c; } return c; }

  // ---- Camera -----------------------------------------------------------------------------------
  let cw = $state(innerWidth), ch = $state(innerHeight);
  const panelW = PHONE ? 0 : 430;
  const cam = $derived.by(() => {
    if (!regions.length) return { x: 0, y: 0, z: 1 };
    if (view === 'whole') { const z = Math.min(cw / box.w, ch / box.h) * 0.98; return { x: box.x0 + box.w / 2, y: box.y0 + box.h / 2, z }; }
    if (view === 'world') { const r = byId[P.get('center') ?? youLand]; return { x: r.x * STEP + (PHONE ? 0 : 60), y: r.y * STEP + (PHONE ? 40 : 20), z: +(P.get('z') ?? (PHONE ? 0.75 : 1)) }; }
    const t = terr.find((t) => t.r.id === landId)!;
    const xs = t.poly.map((p) => p[0]), ys = t.poly.map((p) => p[1]);
    const bw = Math.max(...xs) - Math.min(...xs), bh = Math.max(...ys) - Math.min(...ys);
    const availW = cw - (areaKey ? panelW : 0) - 40, availH = PHONE ? (areaKey ? ch * 0.36 : ch - 200) : ch - 130;
    const z = PHONE ? Math.min(availW / (bw * 0.92), availH / (bh * 0.85)) : Math.min(availW / (bw * 1.25), availH / (bh * 1.2));
    const cx = (Math.max(...xs) + Math.min(...xs)) / 2, cy = (Math.max(...ys) + Math.min(...ys)) / 2;
    const offX = areaKey && !PHONE ? panelW / 2 / z : 0;
    const offY = PHONE ? (areaKey ? (ch * 0.5 - ch * 0.2 - 60) / z : -10 / z) : -10 / z;
    return { x: cx + offX, y: cy + offY, z };
  });
  const vb = $derived(`${cam.x - cw / 2 / cam.z} ${cam.y - ch / 2 / cam.z} ${cw / cam.z} ${ch / cam.z}`);
  const k = $derived(1 / cam.z); // screen px -> map units
  const regionView = view === 'region';
  const land = $derived(byId[landId]);
  const areas = $derived(split.get(landId) ?? []);
  const sel = $derived(areas.find((x) => x.a.key === areaKey) ?? null);

  // ---- Made-up players --------------------------------------------------------------------------
  const heroesAt = (key: string) => key === areaKey ? 5 : [0, 0, 1, 2, 3, 0, 5, 1, 7, 2, 0, 4][hash(key) % 12];
  const landHeroes = (id: string) => (split.get(id) ?? []).reduce((a, x) => a + heroesAt(x.a.key), 0);
  const NAMES = [['Brannoc', 7, 'Warden · Thornguard', 'THRN', '#c9a14a'], ['Ysolde', 6, 'Priest · Lightbearer', '', '#7fb069'], ['Corin', 5, 'Ranger', 'THRN', '#5b9bd5'], ['Maelis', 8, 'Arcanist · Ember', 'ASH', '#b07cd8'], ['Thane', 6, 'Monk', '', '#d0644f'], ['Kaida', 5, 'Ranger · Beastcaller', '', '#e8973a'], ['Edda', 4, 'Classless', '', '#9cb6c4']] as const;

  // ---- Monsters, loot ---------------------------------------------------------------------------
  const ICON: [RegExp, string][] = [[/wolf|hound|jackal/i, '🐺'], [/spider|weaver|web/i, '🕷'], [/bandit|brigand|captain|highway|smuggler|cutthroat|raider/i, '🗡'], [/ghost|shade|wisp|wraith|spirit|ghast|phantom/i, '👻'], [/boar/i, '🐗'], [/beetle|crawler|tick|scarab/i, '🪲'], [/bear|owlbear/i, '🐻'], [/stag|elk|deer/i, '🦌'], [/lynx|cat|panther/i, '🐈'], [/serpent|wyrm|snake|eel|drake|dragon/i, '🐍'], [/troll|ogre|giant|colossus|golem/i, '🗿'], [/bat/i, '🦇'], [/rat/i, '🐀'], [/crab/i, '🦀'], [/imp|demon|fiend/i, '😈'], [/sprite|pixie|fae/i, '🧚'], [/hag|witch|acolyte|cultist|priest|monk/i, '🧙'], [/bird|crow|raven|harpy|gull/i, '🐦‍⬛'], [/mushroom|fungal|spore|mycel/i, '🍄'], [/skeleton|bone|dead|ghoul|zombie|drowned|corpse/i, '💀'], [/leech|swarm|fly|wasp/i, '🦟'], [/thorn|briar|bramble|vine|root|reed/i, '🌿'], [/elemental|ember|flame|fire|ash|cinder/i, '🔥'], [/ice|frost|snow/i, '❄️'], [/crystal|glass|shard/i, '💎'], [/storm|thunder/i, '⚡'], [/scorpion/i, '🦂'], [/fish|shark/i, '🦈']];
  const iconOf = (m: M) => ICON.find(([re]) => re.test(m.name))?.[1] ?? (m.kind === 'boss' ? '👑' : '⚔');
  const wins = (m: M) => [0, 3, 12, 20, 23, 41][hash(m.id) % 6];
  function drops(m: M) {
    if (m.kind === 'boss') {
      const l = D.mloot.filter((x: any) => x.m === m.id);
      return l.map((x: any) => ({ name: x.name, rarity: x.rarity, slot: x.slot, pct: 100 / l.length }));
    }
    const mul = m.kind === 'aggressive' ? 3 : 1;
    return D.zloot.filter((x: any) => x.zone === m.zone).map((x: any) => ({ name: x.name, rarity: x.rarity, slot: x.slot, pct: Math.min(90, x.chance * 100 * mul) })).sort((a: any, b: any) => b.pct - a.pct);
  }
  const pctFmt = (p: number) => (p >= 10 ? Math.round(p) : p >= 1 ? p.toFixed(1) : p.toFixed(2)) + '%';
  const RAR: Record<string, string> = { trash: 'Junk', common: 'Common', uncommon: 'Uncommon', rare: 'Rare', epic: 'Epic', legendary: 'Legendary', mythical: 'Mythical' };
  const monOpen = $derived(sel ? (sel.a.mons.find((m) => m.id === monPick) ?? sel.a.mons.find((m) => m.kind === 'aggressive') ?? sel.a.mons[0]) : null);

  function walkPaths(id: string) {
    const as = split.get(id) ?? [];
    const at = (zid: string) => as.find((x) => x.a.zone?.id === zid && x.a.type !== 'lair');
    const out: { a: Pt; b: Pt; s: number }[] = [];
    for (const p of D.paths) {
      const A = at(p.a), B = at(p.b);
      if (A && B && A !== B) out.push({ a: A.c, b: B.c, s: p.seconds });
    }
    for (const x of as) if (x.a.type === 'lair') { const h = at(x.a.zone!.id); if (h) out.push({ a: h.c, b: x.c, s: 60 }); }
    const city = as.filter((x) => x.a.type === 'city');
    for (let i = 1; i < city.length; i++) out.push({ a: city[0].c, b: city[i].c, s: 30 });
    // every area should be reachable: link loners to the nearest other area
    for (const x of as) if (!out.some((e) => e.a === x.c || e.b === x.c)) {
      let best: any = null, bd = 1e9;
      for (const y of as) if (y !== x) { const d = Math.hypot(y.c[0] - x.c[0], y.c[1] - x.c[1]); if (d < bd) [best, bd] = [y, d]; }
      if (best) out.push({ a: x.c, b: best.c, s: Math.round(bd * 3) });
    }
    return out;
  }
  const fmtS = (s: number) => (s >= 3600 ? `${Math.floor(s / 3600)}h ${Math.round((s % 3600) / 60)}m` : s >= 60 ? `${Math.round(s / 60)}m` : `${s}s`);
  const exits = $derived(regionView && D ? D.roads.filter((r: any) => r.a === landId || r.b === landId).map((r: any) => ({ to: byId[r.a === landId ? r.b : r.a], s: r.seconds })).filter((e: any) => e.to) : []);
  function exitFrom(to: Region): { from: Pt; at: Pt } {
    const entry = areas.find((x) => x.a.zone?.id === land.entry) ?? areas[0];
    let best = entry;
    let bd = 1e9;
    for (const x of areas) { const d = Math.hypot(x.c[0] - to.x * STEP, x.c[1] - to.y * STEP); if (d < bd) [best, bd] = [x, d]; }
    const t = terr.find((t) => t.r.id === landId)!;
    // where the road leaves the land: walk from the area towards the other land until outside
    let f = 0;
    const dx = to.x * STEP - best.c[0], dy = to.y * STEP - best.c[1];
    while (f < 1 && insidePoly([best.c[0] + dx * f, best.c[1] + dy * f], t.poly)) f += 0.01;
    return { from: best.c, at: [best.c[0] + dx * f, best.c[1] + dy * f] };
  }
  const typeIcon = (a: Area) => (a.type === 'city' ? (a.key.endsWith('market') ? '⚖' : a.key.endsWith('class_hall') ? '🏛' : '🏰') : a.type === 'gather' ? GI[a.gather!][0] : a.type === 'lair' ? '☠' : '⚔');
  const typeFill = (a: Area) => (a.type === 'city' ? '#d9b25a' : a.type === 'gather' ? '#7d9b56' : a.type === 'lair' ? '#9b2d14' : lvColor(a.lv));
  const youArea = $derived(landId === youLand ? areas.find((x) => x.a.type === 'hunt')?.a.key : null);
  const crumbs = $derived(view === 'region' ? [land?.name, sel?.a.name].filter(Boolean) : []);
  const zoneMax = (id: string) => Math.max(byId[id].min_level, ...zonesIn(id).map((z) => z.min_level));
  const lvText = (r: Region) => (zoneMax(r.id) > r.min_level ? `Lv ${r.min_level}-${zoneMax(r.id)}` : `Lv ${r.min_level}+`);
  const pick = P.get('pick');
  /** Shortest road route from where you are to the picked land. */
  const route = $derived.by(() => {
    if (!D || !pick) return [] as { a: string; b: string; s: number }[];
    const dist = new Map<string, number>([[youLand, 0]]), prev = new Map<string, { a: string; s: number }>(), done = new Set<string>();
    while (true) {
      let u: string | null = null, best = Infinity;
      for (const [kk, d] of dist) if (!done.has(kk) && d < best) [u, best] = [kk, d];
      if (u === null || u === pick) break;
      done.add(u);
      for (const x of D.roads) {
        const v = x.a === u ? x.b : x.b === u ? x.a : null;
        if (!v || done.has(v) || !byId[v]?.open) continue;
        if (best + x.seconds < (dist.get(v) ?? Infinity)) { dist.set(v, best + x.seconds); prev.set(v, { a: u, s: x.seconds }); }
      }
    }
    const out: { a: string; b: string; s: number }[] = [];
    for (let kk: string = pick; prev.has(kk); kk = prev.get(kk)!.a) out.unshift({ a: prev.get(kk)!.a, b: kk, s: prev.get(kk)!.s });
    return out;
  });
  const onRoute = (a: string, b: string) => route.find((x) => (x.a === a && x.b === b) || (x.a === b && x.b === a));
</script>

<svelte:window bind:innerWidth={cw} bind:innerHeight={ch} />

{#if D}
<div class="stage" class:phone={PHONE}>
  <svg viewBox={vb} width={cw} height={ch} class="map">
    <MapPaint {box} lands={terr} {outline} outlinePath={valleyPath} step={STEP} />
    {#each terr.filter((t) => !t.r.water) as t (t.r.id)}
      <path d={t.d} class="border" style="--o:{t.r.owner_color ?? '#c9a14a'}" stroke-width={2 * Math.max(1, k * 0.6)} />
    {/each}
    {#each realms as rm (rm.key)}
      <path d={rm.d} class="realm-band" style="--o:{rm.color}" stroke-width={11 * Math.max(1, k * 0.5)} />
      <path d={rm.d} class="realm-line" style="--o:{rm.color}" stroke-width={2.6 * Math.max(1, k * 0.6)} />
    {/each}
    <!-- area borders inside every land -->
    {#each [...split.entries()] as [id, as] (id)}
      {#if as.length > 1}
        {#each as as x (x.a.key)}
          <path d={x.d} class="area-line" class:hot={regionView && id === landId} stroke-width={(regionView && id === landId ? 1.6 : view === 'whole' ? 1.6 : 1.1) * k} />
        {/each}
      {/if}
    {/each}

    {#if !regionView}
      {#each D.roads as e (e.a + e.b)}
        {@const a = byId[e.a]}{@const b = byId[e.b]}
        {#if a && b}
          {@const planned = onRoute(e.a, e.b)}
          <line x1={a.x * STEP} y1={a.y * STEP} x2={b.x * STEP} y2={b.y * STEP} class="road" class:planned stroke-width={(planned ? 5 : 3.5) * Math.max(1, k * 0.5)} />
          {#if planned}<text class="road-time" x={((a.x + b.x) / 2) * STEP} y={((a.y + b.y) / 2) * STEP - 8}>{fmtS(e.seconds)}</text>{/if}
        {/if}
      {/each}
      <!-- small area marks inside each land -->
      {#if view === 'world'}
        {#each [...split.values()].flat() as x (x.a.key)}
          {@const r = byId[x.a.land]}
          {#if Math.hypot(x.c[0] - r.x * STEP, x.c[1] - r.y * STEP) > 34}
            <g transform="translate({x.c[0]} {x.c[1]})" class="amark"><circle r="7.5" style="fill:{typeFill(x.a)}" /><text dy="0.36em">{typeIcon(x.a)}</text></g>
          {/if}
        {/each}
      {/if}
      {#each regions.filter((r) => !r.water) as r (r.id)}
        {@const R = r.parent ? RP : RL}
        {@const here = r.id === youLand}
        {@const n = landHeroes(r.id)}
        <g class="node" class:here class:sel={pick === r.id} class:sealed={!r.open} style="--c:{ink(r)}" transform="translate({r.x * STEP} {r.y * STEP}) scale({Math.max(1, k * (view === 'whole' ? 0.45 : 0.85))})">
          {#if r.open}<circle class="shape" r={R} />{:else}<rect class="shape" x={-R * 0.8} y={-R * 0.8} width={R * 1.6} height={R * 1.6} rx="6" transform="rotate(45)" />{/if}
          {#if r.owner_kind && r.owner_kind !== 'none'}
            <g class="banner" transform="translate({-R * 0.95} {-R * 0.95})" style="--o:{r.owner_color ?? '#c9a14a'}"><path d="M-9 -10 h18 v9 q0 8 -9 12 q-9 -4 -9 -12 Z" /><text dy="0.3em" y="-1">{r.owner_kind === 'monster' ? '☠' : r.owner_kind === 'faction' ? '⚑' : r.owner_kind === 'guild' ? '⚔' : '★'}</text></g>
          {/if}
          <text class="glyph" dy="0.36em">{here ? '⌂' : !r.open ? '✕' : '◉'}</text>
          {#if n && r.open && view === 'world'}<g transform="translate({R * 0.55} {-R - 6})"><rect class="badge" x="0" y="-9" rx="8" width={n > 9 ? 36 : 30} height="17" /><text class="badge-t" x="5" y="4">👥{n}</text></g>{/if}
          <text class="name" class:prov={!!r.parent} y={R + 18}>{r.name}</text>
          {#if view === 'world'}<text class="lv" y={R + 34}>{here ? 'you are here' : r.open ? lvText(r) : 'Sealed'}</text>{/if}
        </g>
      {/each}
    {:else}
      <!-- region layer: everything outside this land is dimmed -->
      {#each terr.filter((t) => t.r.id !== landId) as t (t.r.id)}<path d={t.d} class="dim" />{/each}
      {#each areas as x (x.a.key)}<path d={x.d} class="wash" />{/each}
      {#each areas as x (x.a.key)}<path d={x.d} class="area-fill" style="fill:{typeFill(x.a)}" class:on={x.a.key === areaKey} />{/each}
      {#each areas as x (x.a.key)}<path d={x.d} class="area-line hot" stroke-width={1.8 * k} />{/each}
      {#each exits as e (e.to.id)}
        {@const ex = exitFrom(e.to)}
        <line x1={ex.from[0]} y1={ex.from[1]} x2={e.to.x * STEP} y2={e.to.y * STEP} class="road exit" stroke-width={4 * k} stroke-dasharray="{10 * k} {6 * k}" />
        <g transform="translate({ex.at[0]} {ex.at[1]})">
          <circle r={6 * k} class="gate" />
          <text class="exit-t" y={(ex.at[1] > ex.from[1] ? 20 : -22) * k} style="font-size:{13 * k}px;stroke-width:{4 * k}px">➜ {e.to.name}</text>
          <text class="exit-s" y={(ex.at[1] > ex.from[1] ? 34 : -8) * k} style="font-size:{11 * k}px;stroke-width:{3 * k}px">road · {fmtS(e.s)}</text>
        </g>
      {/each}
      {#each walkPaths(landId) as p, i (i)}
        <line x1={p.a[0]} y1={p.a[1]} x2={p.b[0]} y2={p.b[1]} class="walk" stroke-width={2.5 * k} stroke-dasharray="{4 * k} {5 * k}" />
        {#if !PHONE}<text class="walk-t" x={(p.a[0] + p.b[0]) / 2} y={(p.a[1] + p.b[1]) / 2 - 5 * k} style="font-size:{11.5 * k}px;stroke-width:{3.5 * k}px">{fmtS(p.s)}</text>{/if}
      {/each}
      {#each areas as x (x.a.key)}
        {@const n = heroesAt(x.a.key)}
        {@const you = landId === youLand && x.a.key === (areaKey ?? youArea)}
        {@const rr = (PHONE ? 15 : 19) * k}
        <g transform="translate({x.c[0]} {x.c[1]})" class="anode" class:you class:on={x.a.key === areaKey}>
          {#if x.a.key === areaKey}<circle r={rr + 7 * k} class="ring" />{/if}
          <circle r={rr} class="disc" style="stroke:{x.a.type === 'lair' ? '#9b2d14' : '#5a4b33'}" stroke-width={2.5 * k} />
          <text dy="0.36em" font-size={(PHONE ? 13 : 17) * k}>{you ? '🧝' : typeIcon(x.a)}</text>
          {#if n}<g transform="translate({rr - 4 * k} {-rr - 3 * k})"><rect class="badge" x="0" y={-9 * k} rx={8 * k} width={(n > 9 ? 36 : 30) * k} height={17 * k} /><text class="badge-t" x={5 * k} y={4 * k} style="font-size:{11 * k}px">👥{n}</text></g>{/if}
          <text class="aname" y={rr + 16 * k} font-size={(PHONE ? 12.5 : 14.5) * k} stroke-width={4 * k}>{x.a.name}</text>
          {#if !PHONE}<text class="asub" y={rr + 30 * k} font-size={(PHONE ? 10.5 : 11.5) * k} stroke-width={3.5 * k}>
            {x.a.type === 'city' ? `${x.a.spots?.length} buildings` : x.a.type === 'gather' ? `${GI[x.a.gather!][1]} · ${GI[x.a.gather!][2]}` : `Lv ${x.a.lv}${x.a.mons.length ? ` · ${x.a.mons.length} ${x.a.type === 'lair' ? 'boss' : 'monsters'}` : ''}`}
          </text>{/if}
        </g>
      {/each}
      
    {/if}
  </svg>

  <!-- HUD -->
  <div class="hud">
    <div class="card hero">
      <div class="top"><b>Tester</b><span class="muted">Lv 6 Ranger</span><span style="color:var(--accent)">1,240 g</span></div>
      <div class="bar hp"><i style="width:82%"></i><b>148/180</b></div><div class="bar mp"><i style="width:64%"></i><b>58/90</b></div><div class="bar xp"><i style="width:40%"></i></div>
    </div>
    <div class="card crumbs">
      <span class:link={crumbs.length > 0}>🌍 World</span>
      {#each crumbs as c, i (i)}<span class="muted">›</span><span class:link={i < crumbs.length - 1}>{c}</span>{/each}
      {#if !crumbs.length}<span class="muted small">{view === 'whole' ? '83 lands · every land split into its areas' : 'tap a land to open its region map'}</span>{/if}
    </div>
    {#if !PHONE}<div class="right"><span class="btn">? Guide</span><span class="btn">⚙</span></div>{/if}
  </div>
  {#if !(PHONE && sel)}
    <div class="zoom"><span class="card btn">＋</span><span class="card btn">－</span><span class="card btn" style="font-size:13px">⛶</span></div>
  {/if}
  {#if !sel || !PHONE}
    {#if !sel}
    <div class="card dock">
      {#each [['🗺️', 'Map'], ['🧝', 'Hero'], ['🎒', 'Bag'], ['✨', 'Skills'], ['📜', 'Quests'], ['🛡️', 'Guild'], ['💬', 'Chat']] as d (d[1])}<div class="d" class:on={d[1] === 'Map'}><span>{d[0]}</span>{d[1]}</div>{/each}
    </div>
    {/if}
    {#if !PHONE}
    <div class="card chat"><h4><span>WORLD CHAT</span><span>Area · Guild · Party</span></h4><p><b>Ysolde:</b> LFG Old Mother Bramble, need a healer</p><p><b>Brannoc:</b> lynx drops are cursed today lol</p><p><b>System:</b> Thornguard took Briarcross from the Watch.</p></div>
    {/if}
  {/if}
  {#if view === 'whole' && !PHONE}
    <div class="card legend">
      <b>Every land, split into its areas</b><br />
      <span class="lg" style="background:#d9b25a">🏰</span> city quarter &nbsp; <span class="lg" style="background:hsl(80 45% 55%)">⚔</span> hunting ground (colour = level)<br />
      <span class="lg" style="background:#9b2d14">☠</span> boss lair &nbsp; <span class="lg" style="background:#7d9b56">⛏</span> mine, timberwood or herb glade
    </div>
  {/if}

  {#if view === 'world' && pick}
    {@const r = byId[pick]}
    {@const tot = route.reduce((a, x) => a + x.s, 0)}
    {@const as = split.get(pick) ?? []}
    <div class="card selcard" style={PHONE ? '' : `left:${cw / 2 + (r.x * STEP - cam.x) * cam.z + 70}px; top:${ch / 2 + (r.y * STEP - cam.y) * cam.z + 10}px`}>
      <div class="row"><h3 class="grow">{r.name}</h3><span class="muted">{lvText(r)}</span></div>
      <div class="small muted">{r.description}</div>
      <div class="chips">
        {#each as as x (x.a.key)}<span class="chip">{typeIcon(x.a)} {x.a.name}</span>{/each}
        <span class="chip y">👥 {landHeroes(pick)} heroes</span>
      </div>
      <div class="small">Route: {[youLand, ...route.map((x) => x.b)].map((id) => byId[id].name).join(' → ')} · <b>{fmtS(tot)}</b> on foot · <span style="color:#b8e0a0">about {fmtS(Math.round(tot / 10))} on your horse</span></div>
      <div class="row" style="margin-top:10px"><span class="btn pri grow">🧭 Travel there</span><span class="btn">🔍 Open region</span></div>
    </div>
  {/if}

  {#if sel}
    {@const a = sel.a}
    {@const n = heroesAt(a.key)}
    <div class="card panel" class:sheet={PHONE}>
      {#if PHONE}<div class="grab"></div>{/if}
      <div class="ph">
        <div class="row"><h2 class="grow">{a.name}</h2>{#if landId === youLand}<span class="chip g">● you are here</span>{:else}<span class="btn sm pri">🚶 Walk here</span>{/if}</div>
        <div class="small muted">{land.name} · {a.type === 'city' ? 'Hearthmoor, the starting city' : `Lv ${a.lv}`}{a.zone?.description && a.type !== 'city' ? ` · ${a.zone.description}` : ''}</div>
        <div class="tabs">
          {#if a.type === 'city'}<div class:on={tab === 'monsters'}>Buildings <span class="muted small">{a.spots?.length}</span></div>
          {:else if a.type === 'gather'}<div class:on={tab === 'monsters'}>Gather</div>
          {:else}<div class:on={tab === 'monsters'}>Monsters <span class="muted small">{a.mons.length}</span></div>{/if}
          <div class:on={tab === 'here'}>Here now <span class="muted small">{n}</span></div>
          <div class:on={tab === 'ground'}>Ground <span class="muted small">{hash(a.key) % 4}</span></div>
        </div>
      </div>
      <div class="pb">
        {#if tab === 'here'}
          {#each NAMES.slice(0, Math.max(n, 3)) as p, i (p[0])}
            {@const fighting = i === 0 ? (a.mons.find((m) => m.kind === 'aggressive') ?? a.mons[0]) : null}
            <div class="pl">
              <div class="pa" style="background:{p[4]}">{p[0].slice(0, 2)}</div>
              <div class="grow">
                <div><b>{p[0]}</b> <span class="muted">lv {p[1]}</span> {#if p[3]}<span class="gt">[{p[3]}]</span>{/if}</div>
                <div class="small muted">{p[2]} · {#if fighting}<span style="color:#f0a090">fighting {fighting.name} (64%)</span>{:else if i === 1}<span style="color:var(--accent)">looking for party</span>{:else if i === 2}<span style="color:#a8d890">gathering</span>{:else}idle{/if}</div>
              </div>
              {#if fighting}<span class="btn pri sm">⚔ Join fight</span>{:else}<span class="muted">›</span>{/if}
            </div>
            {#if i === 1}
              <div class="pexp">
                <div class="acts"><span class="btn">👋 Wave</span><span class="btn pri">➕ Invite to party</span><span class="btn">✉ Whisper</span></div>
                <div class="acts"><span class="btn">🔍 Inspect</span><span class="btn">🤝 Trade</span><span class="btn" style="color:#f0a090">🗡 Duel</span></div>
              </div>
            {/if}
          {/each}
          <div class="small muted" style="margin-top:8px">When you are in a fight, “📣 Call for help” puts a Join button next to your name here.</div>
        {:else if a.type === 'city'}
          {#each a.spots ?? [] as s (s.id)}
            <div class="mon"><div class="mt"><div class="av">{({ gate: '🚪', quests: '📜', trainer: '🎓', shop: '🛒', smith: '⚒', inn: '🍺', tavern: '🍺', bank: '🏦', stable: '🐎', auction: '⚖', guild: '🛡', temple: '⛪', apothecary: '🧪', workshop: '🔨' } as Record<string, string>)[s.kind] ?? '🏠'}</div>
              <div class="grow"><div class="name">{s.name}</div><div class="small muted">{s.blurb ?? ''}</div></div><span class="btn sm">Enter</span></div></div>
          {/each}
        {:else if a.type === 'gather'}
          <div class="mon"><div class="mt"><div class="av">{GI[a.gather!][0]}</div><div class="grow"><div class="name">{a.name}</div><div class="small muted">{GI[a.gather!][1]}: {GI[a.gather!][2]} · tier for Lv {a.lv}+ · needs a {a.gather === 'mine' ? 'pickaxe' : a.gather === 'forest' ? 'wood axe' : 'sickle'}</div></div></div>
            <div class="acts"><span class="btn pri">{GI[a.gather!][0]} Gather</span><span class="btn sec">⟳ Auto-gather</span></div></div>
        {:else}
          {#each a.mons as m (m.id)}
            {@const w = wins(m)}
            <div class="mon cmp" class:sel2={modal && m.id === monOpen?.id}>
              <div class="av">{iconOf(m)}</div>
              <div class="grow"><div><span class="name">{m.name}</span> <span class="muted">lv {m.level}</span>{#if m.kind === 'aggressive'}<span class="tag ag">aggr.</span>{:else if m.kind === 'boss'}<span class="tag boss">boss</span>{/if}</div>
                <div class="small muted">{w} wins{w >= 20 ? '' : ' · auto at 20'}</div></div>
              <span class="btn pri sm">⚔ Fight</span><span class="btn sec sm" class:dis={w < 20}>⟳ Auto</span><span class="btn sm">ⓘ</span>
            </div>
          {/each}
        {/if}
      </div>
    </div>
  {/if}

  {#if modal && monOpen}
    {@const m = monOpen}
    <div class="shade"></div>
    {#if modal === 'info'}
      {@const dr = drops(m)}
      <div class="card modal">
        <div class="mh"><div class="av big">{iconOf(m)}</div><div class="grow"><h2>{m.name} <span class="muted" style="font-size:15px">lv {m.level}</span>{#if m.kind !== 'normal'}<span class="tag {m.kind === 'boss' ? 'boss' : 'ag'}">{m.kind}</span>{/if}</h2>
          <div class="small muted">{sel?.a.name}, {land.name}{m.flavor ? ` · ${m.flavor}` : ''}</div></div><span class="btn ghost">✕</span></div>
        <div class="mb">
          <div class="stats"><div>HP<b>{m.hp}</b></div><div>Attack<b>{m.atk}</b></div><div>Reach / move<b>{m.reach} / {m.move}</b></div><div>Your record<b>{wins(m)} – 1</b></div></div>
          <div class="chips"><span class="chip">⚔ deals {m.dmg ?? 'physical'}</span>{#each Object.entries(m.resist ?? {}) as [t, v] (t)}<span class="chip {v < 0 ? 'r' : 'g'}">{v < 0 ? `weak to ${t} ${Math.round(-v * 100)}%` : `resists ${t} ${Math.round(v * 100)}%`}</span>{/each}</div>
          <table>
            <thead><tr><th>Possible drops</th><th>Rarity</th><th class="n">Chance</th></tr></thead>
            <tbody>
              <tr><td>🪙 Gold and XP</td><td>—</td><td class="n">every win</td></tr>
              {#each dr.slice(0, PHONE ? 6 : 8) as d (d.name)}
                <tr><td>{d.name} <span class="muted small">{d.slot}</span></td><td style="color:var(--{d.rarity})">{RAR[d.rarity] ?? d.rarity}</td><td class="n"><span class="pct" style="width:{Math.max(3, Math.min(60, d.pct * 2))}px"></span>{pctFmt(d.pct)}</td></tr>
              {/each}
            </tbody>
          </table>
          <div class="small muted" style="margin-top:6px">{m.kind === 'boss' ? 'A boss always drops one of these.' : `Real numbers from this area's loot table${m.kind === 'aggressive' ? ' (aggressive monsters drop 3× as often)' : ''}. At most one item per win. ${dr.length > 8 ? `${dr.length - 8} more in the full list.` : ''}`}</div>
          <div class="row" style="margin-top:12px"><span class="btn pri grow">⚔ Fight</span><span class="btn sec grow">⟳ Auto-Battle</span></div>
        </div>
      </div>
    {:else if modal === 'fight'}
      <div class="card modal">
        <div class="mh"><div class="av">{iconOf(m)}</div><div class="grow"><h2>{m.name} <span class="muted" style="font-size:15px">lv {m.level}</span></h2><div class="small muted">{sel?.a.name}, {land.name} · Turn 3</div></div><span class="btn ghost">▁ Hide to map</span>{#if !PHONE}<span class="btn ghost">✕</span>{/if}</div>
        <div class="mb">
          <div class="bar big red"><i style="width:56%"></i><b>{m.name}</b><em>{Math.round(m.hp * 0.56)} / {m.hp}</em></div>
          <div class="row" style="margin-top:8px"><div class="bar big hp grow"><i style="width:82%"></i><b>HP</b><em>148 / 180</em></div><div class="bar big mp grow"><i style="width:64%"></i><b>Mana</b><em>58 / 90</em></div></div>
          <div class="dist">You · reach 6 <i class="h"></i><i></i><i></i><i class="m"></i><i></i><i></i> {m.name}</div>
          <span class="btn pri attack">Attack</span>
          <div class="grid5"><span class="btn">Skills</span><span class="btn">Defend</span><span class="btn">Bandage (18)</span><span class="btn">Dewdrop Vial (9)</span><span class="btn">Fall back</span><span class="btn">📣 Call for help</span></div>
          <div class="log"><div class="t">TURN 3</div><span class="y">Your arrow hits the {m.name} for 24.</span><br /><span class="r">The {m.name} closes in (2 steps).</span><br /><span class="g">Brannoc joined your fight from “Here now”.</span></div>
        </div>
      </div>
    {/if}
  {/if}
  {#if P.get('label')}<div class="optlabel">{P.get('label')}</div>{/if}
</div>
{/if}

<style>
  :global(body) { margin: 0; overflow: hidden; }
  .stage { position: fixed; inset: 0; background: #15120e; font-size: 15px; }
  .map { position: absolute; inset: 0; display: block; }
  .border { fill: none; stroke: var(--o); stroke-opacity: 0.75; stroke-dasharray: 8 5; filter: brightness(0.6); }
  .realm-band { fill: none; stroke: var(--o); stroke-opacity: 0.38; stroke-linejoin: round; }
  .realm-line { fill: none; stroke: var(--o); filter: brightness(0.55); }
  .area-line { fill: none; stroke: #4a3220; stroke-opacity: 0.45; stroke-dasharray: 3 3; }
  .area-line.hot { stroke-opacity: 0.9; stroke: #3b2814; }
  .dim { fill: #15120e; fill-opacity: 0.62; }
  .wash { fill: #eadcb6; fill-opacity: 0.5; }
  .area-fill { fill-opacity: 0.18; }
  .area-fill.on { fill-opacity: 0.34; }
  .road { stroke: #5a3d22; stroke-opacity: 0.55; stroke-linecap: round; stroke-dasharray: 2 9; }
  .road.planned { stroke: #9b2d14; stroke-opacity: 1; stroke-dasharray: 12 6; }
  .road.exit { stroke: #7a3b12; stroke-opacity: 0.9; }
  .road-time { font-size: 13px; font-weight: 600; fill: #3b2a1a; text-anchor: middle; paint-order: stroke; stroke: #ead9b3; stroke-width: 4px; }
  .walk { stroke: #4a3220; stroke-opacity: 0.85; stroke-linecap: round; }
  .walk-t { fill: #3b2a1a; text-anchor: middle; font-weight: 600; paint-order: stroke; stroke: #ead9b3; }
  .gate { fill: #7a3b12; }
  .exit-t { text-anchor: middle; font-weight: 700; fill: #f1e4c2; paint-order: stroke; stroke: #1d1a16; }
  .exit-s { text-anchor: middle; fill: #cbbd9c; paint-order: stroke; stroke: #1d1a16; }
  .amark circle { stroke: #3b2814; stroke-width: 1.2; fill-opacity: 0.95; }
  .amark text { font-size: 8.5px; text-anchor: middle; }
  .node .shape { fill: #efe0bb; stroke: var(--c); stroke-width: 2.5; }
  .node.here .shape { fill: #c9a14a; stroke: #6b3f12; stroke-width: 4; }
  .node.sel .shape { stroke: #9b2d14; stroke-width: 4; }
  .node.sealed { opacity: 0.65; }
  .node .glyph { text-anchor: middle; font-size: 22px; fill: var(--c); font-family: 'DejaVu Sans', system-ui, sans-serif; }
  .node.here .glyph { fill: #17130d; }
  .node .name { text-anchor: middle; font-size: 15px; font-weight: 600; fill: #2b1d10; font-family: Georgia, serif; paint-order: stroke; stroke: #ead9b3; stroke-width: 4px; }
  .node .name.prov { font-size: 13px; }
  .node .lv { text-anchor: middle; font-size: 12px; fill: #5b4630; paint-order: stroke; stroke: #ead9b3; stroke-width: 4px; }
  .banner path { fill: var(--o); stroke: #17130d; stroke-width: 1.5; }
  .banner text { text-anchor: middle; font-size: 11px; fill: #17130d; }
  .badge { fill: #1d1a16; stroke: #7d6024; stroke-width: 1; }
  .badge-t { fill: #e9e2d4; font-size: 11px; }
  .anode .disc { fill: #efe0bb; }
  .anode.you .disc { fill: #c9a14a; }
  .anode .ring { fill: rgba(201, 161, 74, 0.35); stroke: #c9a14a; stroke-width: 0.6; }
  .anode text { text-anchor: middle; }
  .aname { font-weight: 700; fill: #2b1d10; paint-order: stroke; stroke: #ead9b3; font-family: Georgia, serif; }
  .asub { fill: #5b4630; paint-order: stroke; stroke: #ead9b3; }
  .land-title { text-anchor: middle; font-weight: 700; letter-spacing: 0.3em; fill: #f1e4c2; paint-order: stroke; stroke: #1d1a16; font-family: Georgia, serif; }

  .card { background: rgba(29, 26, 22, 0.95); border: 1px solid var(--line); border-radius: 12px; box-shadow: 0 6px 24px rgba(0, 0, 0, 0.45); }
  .muted { color: var(--muted); } .small { font-size: 12px; } .grow { flex: 1; }
  .row { display: flex; gap: 8px; align-items: center; }
  .link { color: var(--accent); }
  .hud { position: absolute; left: 12px; right: 12px; top: 10px; display: flex; gap: 10px; align-items: flex-start; }
  .hero { padding: 8px 12px; min-width: 300px; }
  .hero .top { display: flex; justify-content: space-between; font-size: 14px; gap: 10px; }
  .bar { height: 12px; border-radius: 6px; background: #0d0c0a; border: 1px solid #000; overflow: hidden; margin-top: 5px; position: relative; }
  .bar i { display: block; height: 100%; }
  .bar b { position: absolute; left: 6px; top: -1px; font-size: 10px; color: #fff; text-shadow: 0 1px 1px #000; }
  .bar em { position: absolute; right: 8px; top: 2px; font-size: 12px; font-style: normal; color: #fff; text-shadow: 0 1px 1px #000; }
  .bar.big { height: 22px; } .bar.big b { font-size: 12px; top: 2px; left: 8px; }
  .hp i { background: linear-gradient(#8fd06f, #5b9a45); } .mp i { background: linear-gradient(#6fb0f0, #3a76bd); } .xp i { background: linear-gradient(#e0c070, #a8812f); }
  .red i { background: linear-gradient(#e0705a, #a8412f); }
  .xp { height: 5px; }
  .crumbs { padding: 9px 14px; display: flex; gap: 8px; align-items: center; font-size: 14px; }
  .right { margin-left: auto; display: flex; gap: 8px; }
  .btn { display: inline-block; background: var(--panel-2); border: 1px solid var(--line); color: var(--text); border-radius: 9px; padding: 7px 12px; font-size: 14px; white-space: nowrap; text-align: center; }
  .btn.pri { background: linear-gradient(#d8b25a, #b88d36); color: #1b160d; border-color: #7d6024; font-weight: 700; }
  .btn.sec { border-color: #5b7d47; color: #b8e0a0; }
  .btn.ghost { background: transparent; } .btn.dis { opacity: 0.45; } .btn.sm { padding: 5px 9px; font-size: 13px; }
  .zoom { position: absolute; right: 12px; top: 50%; transform: translateY(-50%); display: flex; flex-direction: column; gap: 6px; }
  .zoom .btn { width: 38px; height: 38px; padding: 0; line-height: 36px; font-size: 18px; }
  .dock { position: absolute; left: 50%; bottom: 12px; transform: translateX(-50%); display: flex; gap: 4px; padding: 6px; }
  .dock .d { display: flex; flex-direction: column; align-items: center; font-size: 11px; color: var(--muted); padding: 4px 10px; border-radius: 8px; min-width: 58px; }
  .dock .d span { font-size: 20px; line-height: 24px; } .dock .d.on { background: #2f2a21; color: var(--accent); }
  .chat { position: absolute; left: 12px; bottom: 12px; width: 330px; padding: 10px 12px; font-size: 13px; }
  .chat h4 { margin: 0 0 6px; font-size: 11px; letter-spacing: 0.12em; color: var(--muted); display: flex; justify-content: space-between; }
  .chat p { margin: 3px 0; color: #d8c08a; font-style: italic; } .chat p b { font-style: normal; color: var(--text); }
  .legend { position: absolute; left: 12px; top: 92px; padding: 10px 14px; font-size: 13px; color: var(--muted); line-height: 1.9; }
  .lg { display: inline-block; width: 18px; height: 18px; border-radius: 50%; text-align: center; font-size: 10px; line-height: 18px; border: 1px solid #3b2814; }
  .selcard { position: absolute; width: 360px; padding: 14px; }
  .selcard h3 { margin: 0; font-size: 19px; }
  .chips { display: flex; flex-wrap: wrap; gap: 6px; margin: 8px 0; }
  .chip { border: 1px solid var(--line); border-radius: 999px; padding: 2px 9px; font-size: 12px; color: var(--muted); background: #221e18; }
  .chip.g { color: #a8d890; border-color: #4b6b3c; } .chip.r { color: #f0a090; border-color: #7a3d31; } .chip.y { color: #e9c879; border-color: #7d6024; }
  .panel { position: absolute; right: 12px; top: 84px; bottom: 12px; width: 420px; display: flex; flex-direction: column; overflow: hidden; }
  .ph { padding: 14px 16px 0; } .ph h2 { margin: 0; font-size: 22px; }
  .tabs { display: flex; gap: 2px; margin-top: 10px; border-bottom: 1px solid var(--line); }
  .tabs div { padding: 8px 12px; font-size: 14px; color: var(--muted); border-bottom: 2px solid transparent; }
  .tabs div.on { color: var(--accent); border-color: var(--accent); }
  .pb { padding: 10px 12px; overflow: hidden; flex: 1; }
  .mon { border: 1px solid var(--line); background: var(--panel-2); border-radius: 10px; padding: 9px 10px; margin-bottom: 8px; }
  .mon.cmp { display: flex; align-items: center; gap: 6px; padding: 7px 8px; margin-bottom: 6px; }
  .mon.cmp .av { width: 36px; height: 36px; font-size: 19px; margin-right: 2px; }
  .mon.cmp .btn.sm { padding: 6px 8px; }
  .mon.sel2 { border-color: #7d6024; box-shadow: 0 0 0 1px #7d6024 inset; }
  .mt { display: flex; align-items: center; gap: 10px; }
  .av { width: 40px; height: 40px; border-radius: 10px; background: #141210; border: 1px solid var(--line); display: grid; place-items: center; font-size: 22px; flex: none; }
  .av.big { width: 48px; height: 48px; font-size: 26px; }
  .name { font-weight: 700; }
  .acts { display: flex; gap: 6px; margin-top: 8px; } .acts .btn { flex: 1; padding: 7px 6px; font-size: 13px; } .acts .btn.i { flex: 0 0 74px; }
  .tag { font-size: 11px; padding: 1px 7px; border-radius: 999px; border: 1px solid; margin-left: 6px; }
  .tag.ag { color: #f0a090; border-color: #7a3d31; } .tag.boss { color: #e8973a; border-color: #8a5a20; }
  .pl { display: flex; align-items: center; gap: 10px; padding: 8px 4px; border-bottom: 1px solid #2e2922; }
  .pa { width: 34px; height: 34px; border-radius: 50%; display: grid; place-items: center; font-weight: 700; color: #1b160d; flex: none; }
  .gt { color: var(--accent); font-size: 12px; }
  .pexp { background: #221e18; border: 1px solid #7d6024; border-radius: 10px; padding: 0 8px 8px; margin: 6px 0; }
  .pexp .acts .btn { font-size: 12.5px; }
  .shade { position: absolute; inset: 0; background: rgba(8, 7, 5, 0.62); }
  .modal { position: absolute; left: 50%; top: 50%; transform: translate(-50%, -50%); width: 680px; max-height: calc(100% - 40px); overflow: hidden; }
  .mh { display: flex; align-items: center; gap: 10px; padding: 12px 16px; border-bottom: 1px solid var(--line); } .mh h2 { margin: 0; font-size: 21px; }
  .mb { padding: 14px 16px; }
  .stats { display: grid; grid-template-columns: repeat(4, 1fr); gap: 6px; margin-bottom: 6px; }
  .stats div { background: #141210; border: 1px solid var(--line); border-radius: 8px; padding: 6px 8px; font-size: 12px; color: var(--muted); }
  .stats b { display: block; font-size: 16px; color: var(--text); }
  table { width: 100%; border-collapse: collapse; font-size: 14px; }
  td, th { padding: 6px; border-bottom: 1px solid #2e2922; text-align: left; }
  th { font-size: 11px; color: var(--muted); letter-spacing: 0.08em; font-weight: 400; text-transform: uppercase; }
  .n { text-align: right; font-variant-numeric: tabular-nums; white-space: nowrap; }
  .pct { display: inline-block; height: 6px; border-radius: 3px; background: var(--accent); vertical-align: middle; margin-right: 6px; }
  .dist { display: flex; gap: 4px; align-items: center; margin: 10px 0 2px; font-size: 12px; color: var(--muted); }
  .dist i { flex: 1; height: 7px; border-radius: 3px; background: #3a3125; } .dist i.h { background: var(--good); } .dist i.m { background: var(--bad); }
  .attack { display: block; width: 100%; padding: 13px; font-size: 18px; margin-top: 10px; box-sizing: border-box; }
  .grid5 { display: grid; grid-template-columns: repeat(6, 1fr); gap: 6px; margin-top: 6px; } .grid5 .btn { padding: 9px 4px; font-size: 13px; }
  .log { background: #141210; border: 1px solid var(--line); border-radius: 8px; padding: 8px 10px; margin-top: 10px; font-size: 13px; line-height: 1.55; }
  .log .t { color: var(--muted); font-size: 11px; letter-spacing: 0.1em; } .log .y { color: #e5c378; } .log .g { color: #a8d890; } .log .r { color: #f0a090; }
  .optlabel { position: absolute; left: 50%; transform: translateX(-50%); top: 64px; background: #c9a14a; color: #1b160d; font-weight: 700; padding: 6px 16px; border-radius: 999px; font-size: 14px; box-shadow: 0 4px 18px rgba(0, 0, 0, 0.6); white-space: nowrap; }
  /* phone */
  .phone .hud { left: 8px; right: 8px; top: 8px; flex-direction: column; gap: 6px; }
  .phone .hero { min-width: 0; align-self: stretch; padding: 7px 10px; }
  .phone .crumbs { align-self: stretch; padding: 6px 10px; font-size: 13px; }
  .phone .dock { left: 0; right: 0; bottom: 0; transform: none; border-radius: 14px 14px 0 0; justify-content: space-around; padding: 4px 2px 10px; }
  .phone .dock .d { min-width: 0; padding: 4px; }
  .phone .zoom { top: auto; bottom: 90px; transform: none; right: 8px; }
  .phone .panel.sheet { left: 0; right: 0; bottom: 0; top: auto; width: auto; height: 60%; border-radius: 16px 16px 0 0; }
  .grab { width: 44px; height: 5px; border-radius: 3px; background: #4a4236; margin: 8px auto 2px; }
  .phone .selcard { left: 8px; right: 8px; width: auto; bottom: 78px; }
  .phone .modal { width: auto; left: 8px; right: 8px; top: auto; bottom: 8px; transform: none; }
  .phone .stats { grid-template-columns: repeat(2, 1fr); }
  .phone .grid5 { grid-template-columns: repeat(3, 1fr); }
  .phone .optlabel { top: 118px; font-size: 12.5px; }
</style>
