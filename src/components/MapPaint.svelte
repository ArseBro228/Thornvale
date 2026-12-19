<script lang="ts">
  // The painted background of the world map (v0.4.3): aged parchment, a ring of mountains around the
  // valley, each land's terrain drawn as little ink-and-wash symbols (trees, reeds, hills, dead trees,
  // peaks, fog), the river Lisle, a title cartouche and a compass. Everything is generated from the
  // land shapes with a fixed seed, so it looks the same for everyone and follows any new land.
  import { untrack } from 'svelte';
  import type { Region, Terrain } from '../lib/types';
  import { inside, rng, seedOf, smoothPath, type Pt } from '../lib/mapgeo';
  import { bakeSvg, hashOf } from '../lib/bake';
  import { drawTile, initSprites, tilesSupported } from '../lib/terraintiles';
  import { geoCached } from '../lib/geocache';

  type Land = { r: Region; poly: Pt[]; d: string };
  let {
    box,
    lands,
    outline,
    outlinePath,
    coast = '',
    step,
    zoom = 1,
    view = null,
  }: {
    box: { x0: number; y0: number; w: number; h: number };
    lands: Land[];
    outline: Pt[];
    outlinePath: string;
    coast?: string;
    step: number;
    zoom?: number;
    /** The part of the map on screen (map units, with a margin): only the terrain pieces inside it are drawn. */
    view?: { x0: number; y0: number; x1: number; y1: number } | null;
  } = $props();

  // v0.29.8: the map is painted like the game's icons and art: ink and muted gouache on old, smoke-darkened vellum,
  // with antique gold as the only bright colour. Each land's wash is a quiet earth tone, not a bright paint.
  const TINT: Record<Terrain, string> = {
    meadow: '#6f7a4c', fen: '#4f6a60', highland: '#76744a', ash: '#7c5a3e', wither: '#5c4d5a', mountain: '#6e6456', fog: '#8a8780',
    fungal: '#4b5440', coast: '#4b6670', volcano: '#6a2e1e', desert: '#9c8250', ice: '#93a3a6', cavern: '#5d5246', storm: '#4c5062', crystal: '#655a78',
  };
  /** The vellum, a warm umber-grey: darker than fresh parchment so the gold and the painted icons stand out on it. */
  const PAPER = '#a8916a';
  /** Open water: deep, cold slate, the gloom off the coasts. */
  const SEA = '#1f3238';
  const terrainOf = (r: Region): Terrain => r.terrain ?? 'meadow';
  const nodes = $derived(lands.filter((l) => !l.r.water).map((l) => [l.r.x * step, l.r.y * step] as Pt));

  // Corners kept clear for the title and the compass.
  const cart = $derived({ x: box.x0 + 22, y: box.y0 + 20, w: 214, h: 58 });
  const comp = $derived({ x: box.x0 + box.w - 62, y: box.y0 + box.h - 62 });

  /** True where a symbol would sit on a land node, its name, the title or the compass. */
  // v0.21.0: nodes bucketed in a grid, so each candidate symbol checks the few nodes near it, not all 300+.
  const GRID = 100;
  const nodeGrid = $derived.by(() => {
    const m = new Map<string, Pt[]>();
    for (const n of nodes) {
      const k = `${Math.floor(n[0] / GRID)},${Math.floor(n[1] / GRID)}`;
      const a = m.get(k);
      if (a) a.push(n);
      else m.set(k, [n]);
    }
    return m;
  });
  function blocked(p: Pt): boolean {
    const gx = Math.floor(p[0] / GRID), gy = Math.floor(p[1] / GRID);
    for (let i = gx - 1; i <= gx + 1; i++)
      for (let j = gy - 1; j <= gy + 1; j++)
        for (const [nx, ny] of nodeGrid.get(`${i},${j}`) ?? []) {
          const dx = p[0] - nx, dy = p[1] - ny;
          if (Math.hypot(dx, dy) < 50) return true;
          if (Math.abs(dx) < 92 && dy > 20 && dy < 74) return true;
        }
    if (p[0] < cart.x + cart.w + 14 && p[1] < cart.y + cart.h + 14) return true;
    if (Math.hypot(p[0] - comp.x, p[1] - comp.y) < 52) return true;
    return false;
  }

  type Sym = { k: string; x: number; y: number; s: number; f: boolean };
  const KINDS: Record<Terrain, [string, number][]> = {
    meadow: [['trees', 7], ['field', 2], ['tree', 4]],
    fen: [['reeds', 5], ['pool', 3], ['tree', 1]],
    highland: [['hill', 5], ['thorn', 3], ['trees', 1]],
    ash: [['dune', 5], ['stump', 3]],
    wither: [['dead', 6], ['crack', 2]],
    mountain: [['peak', 8], ['snowpeak', 3]],
    fog: [['fog', 6], ['peak', 1]],
    fungal: [['mushroom', 5], ['darktree', 5], ['web', 1]],
    coast: [['wave', 8], ['rock', 2], ['ship', 1]],
    volcano: [['vent', 3], ['lavacrack', 4], ['smoke', 2], ['blackrock', 3]],
    desert: [['sanddune', 7], ['pillar', 1], ['bones', 1], ['palm', 1]],
    ice: [['icepeak', 4], ['snowpine', 4], ['icecrack', 2]],
    cavern: [['cave', 2], ['boulder', 5], ['stalag', 3]],
    storm: [['darkpeak', 5], ['stormcloud', 3]],
    crystal: [['crystal', 7], ['shard', 3]],
  };
  // One big landmark per land, so each one reads at a glance.
  const LANDMARK: Partial<Record<Terrain, string>> = {
    volcano: 'volcano', desert: 'temple', ice: 'glacier', cavern: 'cavemouth', storm: 'thunderpeak', crystal: 'spire',
    fungal: 'bigshroom', coast: 'lighthouse',
  };
  function pick(r: () => number, list: [string, number][]): string {
    const total = list.reduce((a, [, w]) => a + w, 0);
    let x = r() * total;
    for (const [k, w] of list) if ((x -= w) < 0) return k;
    return list[0][0];
  }

  const symbols = $derived.by(() => {
    const out: Sym[] = [];
    for (const l of lands) {
      const t = terrainOf(l.r);
      const r = rng(seedOf(l.r.id + t));
      const xs = l.poly.map((p) => p[0]), ys = l.poly.map((p) => p[1]);
      const [x0, x1, y0, y1] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
      // Jittered grid, so symbols spread evenly but not in rows.
      // v0.21.4: the open sea (ids starting with ~) gets only a few waves: it is most of the map.
      const gap = l.r.id.startsWith('~') ? 150 : t === 'fog' || t === 'storm' ? 40 : t === 'meadow' || t === 'fen' || t === 'fungal' || t === 'coast' ? 27 : 31;
      for (let y = y0 + gap / 2; y < y1; y += gap)
        for (let x = x0 + gap / 2; x < x1; x += gap) {
          const p: Pt = [x + (r() - 0.5) * gap * 0.8, y + (r() - 0.5) * gap * 0.8];
          if (r() < 0.15) continue;
          const margin = 13;
          if (![p, [p[0] + margin, p[1]], [p[0] - margin, p[1]], [p[0], p[1] + margin], [p[0], p[1] - margin]].every((q) => inside(q as Pt, l.poly)))
            continue;
          if (blocked(p)) continue;
          out.push({ k: pick(r, KINDS[t]), x: p[0], y: p[1], s: 0.75 + r() * 0.5, f: r() < 0.5 });
        }
    }
    // Draw the ones further down last, so they overlap the ones behind them like on a painted map.
    return out.sort((a, b) => a.y - b.y);
  });

  const landmarks = $derived.by(() => {
    const out: Sym[] = [];
    for (const l of lands) {
      const k = LANDMARK[terrainOf(l.r)];
      if (!k || l.r.parent || l.r.water) continue; // provinces (v0.4.9) share their land's landmark
      // Try spots around the land's node, furthest first, and take the first one that is clear and inside.
      const r = rng(seedOf(l.r.id + 'landmark'));
      const [nx, ny] = [l.r.x * step, l.r.y * step];
      let best: Pt | null = null;
      for (let i = 0; i < 40 && !best; i++) {
        const a = r() * Math.PI * 2, d = 95 + r() * 60;
        const p: Pt = [nx + Math.cos(a) * d, ny + Math.sin(a) * d];
        const pad = 34;
        if ([p, [p[0] + pad, p[1]], [p[0] - pad, p[1]], [p[0], p[1] + pad * 0.6], [p[0], p[1] - pad]].every((q) => inside(q as Pt, l.poly)) && !blocked(p))
          best = p;
      }
      if (best) out.push({ k, x: best[0], y: best[1], s: 1, f: false });
    }
    return out;
  });
  /** True inside open water (v0.5.2): no mountains along the map's edge there, so the sea runs off the map. */
  const wet = (p: Pt) => lands.some((l) => l.r.water && inside(p, l.poly));
  // v0.22.4: landmarks bucketed like the nodes (each of ~28,000 symbols was checked against every landmark).
  const landmarkGrid = $derived.by(() => {
    const m = new Map<string, Sym[]>();
    for (const l of landmarks) {
      const k = `${Math.floor(l.x / GRID)},${Math.floor(l.y / GRID)}`;
      const a = m.get(k);
      if (a) a.push(l);
      else m.set(k, [l]);
    }
    return m;
  });
  const nearLandmark = (p: Pt) => {
    const gx = Math.floor(p[0] / GRID), gy = Math.floor(p[1] / GRID);
    for (let i = gx - 1; i <= gx + 1; i++)
      for (let j = gy - 1; j <= gy + 1; j++)
        for (const m of landmarkGrid.get(`${i},${j}`) ?? []) if (Math.hypot(m.x - p[0], m.y - p[1]) < 46) return true;
    return false;
  };

  // A ring of mountains just inside the edge of the valley.
  const ring = $derived.by(() => {
    const out: Sym[] = [];
    const r = rng(1234);
    for (let i = 0; i < outline.length; i++) {
      const a = outline[i], b = outline[(i + 1) % outline.length];
      const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
      const n = Math.floor(len / 30);
      for (let k = 0; k < n; k++) {
        const t = (k + r() * 0.6) / n;
        // Step inward, toward the centre of the map.
        const cx = box.x0 + box.w / 2, cy = box.y0 + box.h / 2;
        let x = a[0] + (b[0] - a[0]) * t, y = a[1] + (b[1] - a[1]) * t;
        const d = Math.hypot(cx - x, cy - y) || 1;
        const inward = 16 + r() * 10;
        x += ((cx - x) / d) * inward;
        y += ((cy - y) / d) * inward;
        if (blocked([x, y]) || wet([x, y])) continue;
        out.push({ k: r() < 0.35 ? 'snowpeak' : 'peak', x, y, s: 0.75 + r() * 0.35, f: r() < 0.5 });
      }
    }
    return out.sort((p, q) => p.y - q.y);
  });

  // The river Lisle: from the hills under the Withered Reach, past Thornspire, into the Fens' lake.
  const byId = $derived(Object.fromEntries(lands.map((l) => [l.r.id, l.r])));
  const river = $derived.by(() => {
    const w = byId['withered_reach'], h = byId['thornspire_heights'], f = byId['lisle_fens'];
    if (!w || !h || !f) return null;
    const S = step;
    const pts: Pt[] = [
      [(w.x + 0.9) * S, (w.y + 0.55) * S],
      [(h.x + 0.95) * S, (h.y - 0.35) * S],
      [((h.x + f.x) / 2 + 0.55) * S, ((h.y + f.y) / 2 - 0.15) * S],
      [(f.x + 0.25) * S, (f.y - 0.72) * S],
      [(f.x + 0.95) * S, (f.y - 0.25) * S],
    ];
    const lake = { x: (f.x + 1.05) * S, y: (f.y + 0.05) * S };
    return { d: smoothPath(pts), lake };
  });

  // v0.21.0: the paper texture, the grain and the soft colour washes were SVG filters over the whole map, redrawn on
  // every zoom step. They are baked into bitmaps once (same picture, a fraction of the work) and drawn as images.
  /** Pixels per map unit for the baked layers: the washes and the paper's noise are soft, so a coarse bitmap looks the same. */
  const bakeScale = $derived(Math.min(0.32, 2400 / Math.max(box.w, box.h)));
  const clipDef = (d: string) => `<clipPath id="c"><path d="${d}"/></clipPath>`;
  let paperUrl = $state<string | null>(null);
  let washUrl = $state<string | null>(null);
  let grainUrl = $state<string | null>(null);
  $effect(() => {
    if (!outlinePath) return;
    const b = { ...box }, sc = bakeScale;
    const src =
      `<defs><filter id="p" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.011" numOctaves="4" seed="7"/>` +
      `<feColorMatrix values="0 0 0 0 0.22  0 0 0 0 0.15  0 0 0 0 0.07  0 0 0 0.85 -0.18"/></filter>${clipDef(outlinePath)}</defs>` +
      `<path d="${outlinePath}" fill="${PAPER}"/><g clip-path="url(#c)"><rect x="${b.x0}" y="${b.y0}" width="${b.w}" height="${b.h}" filter="url(#p)"/></g>`;
    let live = true;
    void bakeSvg('paper3:' + hashOf(src) + sc, b, src, sc, 'image/webp').then((u) => live && (paperUrl = u));
    return () => (live = false);
  });
  $effect(() => {
    if (!outlinePath || !lands.length) return;
    const b = { ...box }, sc = bakeScale;
    const src =
      `<defs><filter id="w"><feGaussianBlur stdDeviation="9"/></filter>${clipDef(outlinePath)}</defs>` +
      `<g clip-path="url(#c)"><g filter="url(#w)" opacity="0.62">${lands.map((l) => `<path d="${l.d}" fill="${l.r.water ? SEA : TINT[terrainOf(l.r)]}"/>`).join('')}</g></g>`;
    let live = true;
    void bakeSvg('wash3:' + hashOf(src) + sc, b, src, sc, 'image/webp').then((u) => live && (washUrl = u));
    return () => (live = false);
  });
  /** Every symbol kind that can appear, drawn once in <defs>. */
  const SYM_KINDS = [...new Set(['peak', 'snowpeak', ...Object.values(KINDS).flatMap((l) => l.map(([k]) => k)), ...Object.values(LANDMARK)])] as string[];
  /**
   * v0.21.0: the ~20,000 terrain symbols were ~75,000 live SVG elements: seconds to build on a phone, a slow first
   * layout, and every repaint of the map walked them all. Each kind of symbol is drawn once and the map places
   * copies of it (<use>) in SVG pictures shown as images, which the browser treats as one thing each.
   *
   * v0.22.4: one picture of the whole world (28,000 symbols after the continents) made every scrolled-in strip of
   * the map walk all of them: nine tenths of the drawing time. The symbols are now cut into square pieces, each its
   * own small picture, and only the pieces on screen exist. Zoomed out, bigger pieces are used so there are never
   * many at once.
   */
  let shapes = $state<SVGGElement>();
  let symLowUrl = $state<string | null>(null);
  /** Far enough out that a screen pixel covers more map than a pixel of the baked bitmap: use the bitmap. */
  const useLow = $derived(!!symLowUrl && zoom * (typeof devicePixelRatio === 'number' ? devicePixelRatio : 1) <= bakeScale * 1.1);
  const useOf = (s: Sym) =>
    `<use href="#tvs-${s.k}" transform="translate(${s.x.toFixed(1)} ${s.y.toFixed(1)}) scale(${(s.f ? -s.s : s.s).toFixed(3)} ${s.s.toFixed(3)})"/>`;
  const BIG = new Set(Object.values(LANDMARK) as string[]);
  /** Every symbol in drawing order: the mountain ring, the terrain, then the landmarks on top. */
  // v0.26.4: placing them is a lot of geometry, and the same world always gives the same places: kept on the device.
  const drawn = $derived.by((): Sym[] => {
    const key = hashOf(
      `${step}|${box.x0},${box.y0},${box.w},${box.h}|${outline.map((q) => `${q[0].toFixed(1)},${q[1].toFixed(1)}`).join(';')}|` +
        lands.map((l) => `${l.r.id}:${terrainOf(l.r)}:${l.r.water ? 1 : 0}:${l.r.parent ?? ''}:${l.r.x}:${l.r.y}:${l.poly.length}`).join(';'),
    );
    return geoCached<Sym[]>(
      'terrain',
      key,
      () => [...ring, ...symbols.filter((s) => !nearLandmark([s.x, s.y])), ...landmarks],
      (v) => {
        const kinds = [...new Set(v.map((s) => s.k))];
        const at = new Map(kinds.map((k, i) => [k, i]));
        const nums = new Float32Array(v.length * 5);
        v.forEach((s, i) => nums.set([at.get(s.k)!, s.x, s.y, s.s, s.f ? 1 : 0], i * 5));
        return { kinds, nums };
      },
      (raw) => {
        const { kinds, nums } = raw as { kinds: string[]; nums: Float32Array };
        if (!Array.isArray(kinds) || !(nums instanceof Float32Array)) return null;
        const out: Sym[] = new Array(nums.length / 5);
        for (let i = 0; i < out.length; i++) {
          const o = i * 5;
          out[i] = { k: kinds[nums[o]], x: nums[o + 1], y: nums[o + 2], s: nums[o + 3], f: nums[o + 4] === 1 };
        }
        return out;
      },
    );
  });
  /** How far a symbol can reach from its anchor, its soft glow included. */
  const reach = (s: Sym) => (BIG.has(s.k) ? 90 : 52) * s.s;
  /** Side of one piece in map units. */
  const PIECE = 640;
  /** Every bitmap tile is this many pixels across. */
  const TILE = 1024;
  type Piece = { kinds: Set<string>; uses: string[]; idx: number[] };
  /** The symbols of each piece. A symbol on an edge is in every piece it reaches into. */
  const pieces = $derived.by(() => {
    const out = new Map<string, Piece>();
    drawn.forEach((s, n) => {
      const u = useOf(s);
      const r = reach(s);
      const i0 = Math.floor((s.x - r - box.x0) / PIECE), i1 = Math.floor((s.x + r - box.x0) / PIECE);
      const j0 = Math.floor((s.y - r - box.y0) / PIECE), j1 = Math.floor((s.y + r - box.y0) / PIECE);
      for (let i = i0; i <= i1; i++)
        for (let j = j0; j <= j1; j++) {
          const k = `${i},${j}`;
          let p = out.get(k);
          if (!p) out.set(k, (p = { kinds: new Set(), uses: [], idx: [] }));
          p.kinds.add(s.k);
          p.uses.push(u);
          p.idx.push(n);
        }
    });
    return out;
  });
  /** The markup of each symbol kind, read once from the <defs> below. */
  const shapeMarkup = $derived.by(() => {
    const m = new Map<string, string>();
    if (shapes) for (const g of Array.from(shapes.children)) m.set(g.id.replace('tvs-', ''), g.outerHTML);
    return m;
  });
  const SOFT = '<filter id="tv-soft"><feGaussianBlur stdDeviation="5"/></filter>';
  const pieceBox = (i: number, j: number, n = 1) => ({ x0: box.x0 + i * PIECE, y0: box.y0 + j * PIECE, w: PIECE * n, h: PIECE * n });
  /** The drawing of one piece, as SVG markup in map coordinates. */
  function pieceInner(i: number, j: number): string {
    const p = pieces.get(`${i},${j}`);
    return p ? `<defs>${SOFT}${[...p.kinds].map((k) => shapeMarkup.get(k) ?? '').join('')}</defs>${p.uses.join('')}` : '';
  }
  /** Picture URLs made so far, by piece; a new world (or new symbol shapes) starts an empty list. */
  const pieceUrls = $derived.by(() => {
    void pieces;
    void shapeMarkup;
    return new Map<string, string>();
  });
  $effect(() => {
    const mine = pieceUrls;
    return () => setTimeout(() => mine.forEach((u) => URL.revokeObjectURL(u)), 5000);
  });
  function pieceUrl(i: number, j: number): string | null {
    if (!pieces.has(`${i},${j}`) || !shapeMarkup.size) return null;
    const key = `${i},${j}`;
    let url = pieceUrls.get(key);
    if (!url) {
      const b = pieceBox(i, j);
      const src = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${b.x0} ${b.y0} ${b.w} ${b.h}" width="${b.w}" height="${b.h}">${pieceInner(i, j)}</svg>`;
      url = URL.createObjectURL(new Blob([src], { type: 'image/svg+xml' }));
      pieceUrls.set(key, url);
    }
    return url;
  }

  // v0.26.4: the terrain is shown as bitmap tiles at every zoom up to quite close (see lib/terraintiles.ts). A worker
  // draws them from one sheet of the symbol kinds, so nothing is parsed or redrawn on the page while zooming or
  // scrolling. Each step of zoom has its own tiles, all TILE pixels across: the farther out, the more map one covers.
  // Closer than the last step the symbols are drawn as SVG pieces as before (only a few are on screen there).
  /** Pixels per map unit of each step: 0.4 and 0.8 are the old zoomed-out blocks, 1.6 one tile per piece, 3.2 a quarter. */
  const TIERS = [0.4, 0.8, 1.6, 3.2] as const;
  const tileSize = (t: number) => (t < 0 ? PIECE : TILE / TIERS[t]);
  let spriteIdx = $state.raw<Map<string, number> | null>(null);
  let tilesOff = $state(!tilesSupported());
  $effect(() => {
    if (!shapeMarkup.size || tilesOff) return;
    const m = shapeMarkup;
    let live = true;
    void initSprites(m, SOFT).then((idx) => {
      if (!live) return;
      if (idx) spriteIdx = idx;
      else tilesOff = true;
    });
    return () => (live = false);
  });

  /**
   * How the terrain is shown at this zoom (a step of TIERS, or -1 for the SVG pieces). A tile is used while it has at
   * least about as many pixels as the screen shows. Where the worker can't run, only the two far steps are bitmaps
   * (baked the old way, kept on the device) and the rest are SVG pieces.
   */
  const dpr = typeof devicePixelRatio === 'number' ? devicePixelRatio : 1;
  /** Set if this browser can't make the bitmaps: then the pieces are drawn at every zoom, as before. */
  let noBitmaps = $state(false);
  const level = $derived.by(() => {
    const d = zoom * dpr;
    const last = spriteIdx ? TIERS.length - 1 : noBitmaps ? -1 : 1;
    for (let t = 0; t <= last; t++) if (d <= TIERS[t] * 1.15) return t;
    return -1;
  });
  /** Bitmap tiles made so far, by `step:i,j` (null: nothing to draw there, or it failed). */
  let bitmaps = $state.raw<Record<string, string | null>>({});
  const tilesOf = $derived.by(() => {
    void pieces;
    void shapeMarkup;
    void spriteIdx;
    return {};
  });
  $effect(() => {
    void tilesOf;
    const old = untrack(() => bitmaps);
    bitmaps = {};
    return () => setTimeout(() => Object.values(old).forEach((u) => u && URL.revokeObjectURL(u)), 5000);
  });
  /** True if any piece lies in the square of `size` map units at x,y (relative to the map's corner). */
  function anyPiece(x: number, y: number, size: number): boolean {
    const i0 = Math.floor(x / PIECE), i1 = Math.floor((x + size - 0.01) / PIECE);
    const j0 = Math.floor(y / PIECE), j1 = Math.floor((y + size - 0.01) / PIECE);
    for (let i = i0; i <= i1; i++) for (let j = j0; j <= j1; j++) if (pieces.has(`${i},${j}`)) return true;
    return false;
  }
  /** Pieces and tiles kept a while after they scroll away (not rebuilt when the player comes straight back), newest last. */
  let recent = new Map<string, { i: number; j: number }>();
  let recentOf: unknown = null;
  const KEEP = 36;
  type Shown = { key: string; lv: number; i: number; j: number; x: number; y: number; size: number; url: string | null; near: boolean };
  const shown = $derived.by((): Shown[] => {
    // (Until the map has measured what is on screen there is nothing to show: never the whole world at once.)
    if (useLow || !shapeMarkup.size || !view) return [];
    const lv = level, size = tileSize(lv);
    if (recentOf !== pieceUrls || !recent.keys().next().value?.startsWith(lv + ':')) recent = new Map();
    recentOf = pieceUrls;
    const v = view;
    const i0 = Math.max(0, Math.floor((v.x0 - box.x0) / size)), i1 = Math.min(Math.ceil(box.w / size) - 1, Math.floor((v.x1 - box.x0) / size));
    const j0 = Math.max(0, Math.floor((v.y0 - box.y0) / size)), j1 = Math.min(Math.ceil(box.h / size) - 1, Math.floor((v.y1 - box.y0) / size));
    const near = new Set<string>();
    for (let j = j0; j <= j1; j++)
      for (let i = i0; i <= i1; i++) {
        if (!anyPiece(i * size, j * size, size)) continue;
        const key = `${lv}:${i},${j}`;
        near.add(key);
        recent.delete(key);
        recent.set(key, { i, j });
      }
    for (const key of recent.keys()) {
      if (recent.size <= Math.max(KEEP, near.size)) break;
      if (!near.has(key)) recent.delete(key);
    }
    const out: Shown[] = [];
    for (const [key, { i, j }] of recent)
      out.push({ key, lv, i, j, x: box.x0 + i * size, y: box.y0 + j * size, size, url: lv >= 0 ? bitmaps[key] ?? null : pieceUrl(i, j), near: near.has(key) });
    return out.sort((a, b) => (a.key < b.key ? -1 : 1));
  });
  /**
   * v0.26.4: while the tiles of a new zoom step are being drawn, the ones of other steps that are already made stay
   * under them, so zooming shows a slightly soft map for a moment instead of bare paper.
   */
  const under = $derived.by(() => {
    const out = new Map<string, { key: string; x: number; y: number; size: number; url: string }>();
    for (const p of shown) {
      if (p.url || !p.near || p.lv < 0 || bitmaps[p.key] === null) continue;
      const x0 = p.x - box.x0, y0 = p.y - box.y0;
      for (let t = 0; t < TIERS.length; t++) {
        if (t === p.lv) continue;
        const sz = tileSize(t);
        for (let j = Math.floor(y0 / sz); j <= Math.floor((y0 + p.size - 0.01) / sz); j++)
          for (let i = Math.floor(x0 / sz); i <= Math.floor((x0 + p.size - 0.01) / sz); i++) {
            const key = `${t}:${i},${j}`, url = bitmaps[key];
            if (url && !out.has(key)) out.set(key, { key, x: box.x0 + i * sz, y: box.y0 + j * sz, size: sz, url });
          }
      }
    }
    // Coarse ones first, so finer ones lie on top.
    return [...out.values()].sort((a, b) => b.size - a.size);
  });
  /** The symbols of a square of the map, five numbers each (kind, x, y, x scale, y scale), in drawing order. */
  function tileSyms(x0: number, y0: number, size: number, idx: Map<string, number>): Float32Array {
    const set = new Set<number>();
    const rx = x0 - box.x0, ry = y0 - box.y0;
    for (let i = Math.floor(rx / PIECE); i <= Math.floor((rx + size - 0.01) / PIECE); i++)
      for (let j = Math.floor(ry / PIECE); j <= Math.floor((ry + size - 0.01) / PIECE); j++) for (const n of pieces.get(`${i},${j}`)?.idx ?? []) set.add(n);
    const list = [...set].sort((a, b) => a - b);
    const out = new Float32Array(list.length * 5);
    let o = 0;
    for (const n of list) {
      const s = drawn[n], r = reach(s), k = idx.get(s.k);
      if (k === undefined || s.x + r < x0 || s.x - r > x0 + size || s.y + r < y0 || s.y - r > y0 + size) continue;
      out.set([k, s.x, s.y, s.f ? -s.s : s.s, s.s], o);
      o += 5;
    }
    return out.subarray(0, o);
  }
  // Tiles for the squares on screen: a few at a time from the worker, or (without one) baked the old way.
  let inflight = new Set<string>();
  let baked = $state(0);
  $effect(() => {
    void baked;
    const mine = tilesOf, idx = spriteIdx;
    const want = shown.filter((p) => p.lv >= 0 && p.near && bitmaps[p.key] === undefined && !inflight.has(p.key));
    for (const p of want.slice(0, Math.max(0, (idx ? 4 : 1) - inflight.size))) {
      inflight.add(p.key);
      const done = (u: string | null) => {
        inflight.delete(p.key);
        if (mine !== tilesOf) {
          if (u) URL.revokeObjectURL(u);
        } else {
          if (!u && !idx) noBitmaps = true;
          bitmaps = { ...bitmaps, [p.key]: u };
          pruneTiles();
        }
        baked++;
      };
      if (idx) {
        const syms = tileSyms(p.x, p.y, p.size, idx);
        if (!syms.length) {
          queueMicrotask(() => done(null));
          continue;
        }
        void drawTile(p.x, p.y, TILE, TILE, TIERS[p.lv], syms.slice()).then((b) => done(b ? URL.createObjectURL(b) : null));
      } else {
        const n = p.size / PIECE;
        const parts: { box: ReturnType<typeof pieceBox>; inner: string }[] = [];
        for (let a = 0; a < n; a++) for (let b = 0; b < n; b++) parts.push({ box: pieceBox(p.i * n + a, p.j * n + b), inner: pieceInner(p.i * n + a, p.j * n + b) });
        const key = `piece:${TILE}:${p.key}:${hashOf(parts.map((q) => q.inner).join('|'))}`;
        void bakeSvg(key, pieceBox(p.i * n, p.j * n, n), () => parts, TILE / (PIECE * n), 'image/webp').then(done);
      }
    }
  });
  /** Keeps at most this many tiles in memory, dropping the ones not on screen. */
  const MAX_TILES = 140;
  function pruneTiles() {
    const keys = Object.keys(bitmaps);
    if (keys.length <= MAX_TILES) return;
    const keepKeys = new Set([...shown.map((p) => p.key), ...under.map((u) => u.key)]);
    const next: Record<string, string | null> = {};
    const drop: string[] = [];
    let n = keys.length;
    for (const k of keys) {
      if (n > MAX_TILES && !keepKeys.has(k)) {
        n--;
        const u = bitmaps[k];
        if (u) drop.push(u);
      } else next[k] = bitmaps[k];
    }
    bitmaps = next;
    setTimeout(() => drop.forEach((u) => URL.revokeObjectURL(u)), 2000);
  }
  // Zoomed out as far as it goes on an ordinary screen, the whole world is in view: one small bitmap of all of it
  // (the blocks above would be 25 big pictures at once). Made the first time the player zooms out that far, piece
  // by piece. (Only where it can be used: on sharp phone screens even the farthest zoom needs the blocks.)
  /** A scale at which a piece is a whole number of pixels, so the pieces meet exactly. */
  const lowScale = $derived(Math.max(1, Math.floor(bakeScale * PIECE)) / PIECE);
  const lowWanted = $derived(dpr * 0.25 <= bakeScale * 1.1 && zoom * dpr <= bakeScale * 1.3);
  let lowStarted = false;
  $effect(() => {
    if (!shapeMarkup.size || !outlinePath || !(lowWanted || lowStarted)) return;
    lowStarted = true;
    const b = { ...box }, sc = lowScale, idx = spriteIdx;
    let live = true;
    if (idx) {
      const syms = tileSyms(b.x0, b.y0, Math.max(b.w, b.h), idx);
      void drawTile(b.x0, b.y0, Math.max(1, Math.round(b.w * sc)), Math.max(1, Math.round(b.h * sc)), sc, syms.slice()).then((bl) => {
        if (live && bl) symLowUrl = URL.createObjectURL(bl);
      });
      return () => (live = false);
    }
    if (tilesSupported() && !tilesOff) return; // wait for the worker
    const ni = Math.ceil(b.w / PIECE), nj = Math.ceil(b.h / PIECE);
    const parts: { box: ReturnType<typeof pieceBox>; inner: string }[] = [];
    for (let j = 0; j < nj; j++) for (let i = 0; i < ni; i++) if (pieces.has(`${i},${j}`)) parts.push({ box: pieceBox(i, j), inner: pieceInner(i, j) });
    void bakeSvg(`sym:${sc}:${hashOf(parts.map((q) => q.inner).join('|'))}`, b, () => parts, sc).then((u) => live && (symLowUrl = u));
    return () => (live = false);
  });
  const lake = $derived(river ? { ...river.lake, d: river.d } : null);

  // v0.22.4: the coast and the map's edge were each one line around the whole world, and the browser walked all of
  // it (and worked out every dash of the dotted edge) for each strip of map scrolled in. Cut into short lines, only
  // the ones near the screen are drawn. Same ink, same place.
  const coastParts = $derived.by(() => {
    const by = new Map<string, string>();
    for (const sub of coast.split('M')) {
      if (!sub) continue;
      const [x, y] = sub.split(/[ L]/, 2).map(Number);
      const k = `${Math.floor(x / 480)},${Math.floor(y / 480)}`;
      by.set(k, (by.get(k) ?? '') + 'M' + sub);
    }
    return [...by.values()];
  });
  const edgeParts = $derived.by(() => {
    const pts = outlinePath.replace(/^M|Z$/g, '').split('L');
    if (pts.length < 3) return [];
    pts.push(pts[0]);
    const out: string[] = [];
    for (let i = 0; i < pts.length - 1; i += 24) out.push('M' + pts.slice(i, i + 25).join('L'));
    return out;
  });
  // The fine grain is one seamless tile (stitchTiles) repeated as a pattern.
  const GRAIN = 256;
  $effect(() => {
    const src =
      `<filter id="g" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="3" stitchTiles="stitch"/>` +
      `<feColorMatrix values="0 0 0 0 0.16  0 0 0 0 0.11  0 0 0 0 0.06  0 0 0 0.3 0"/></filter><rect width="${GRAIN}" height="${GRAIN}" filter="url(#g)"/>`;
    let live = true;
    void bakeSvg('grain:2', { x0: 0, y0: 0, w: GRAIN, h: GRAIN }, src, 2).then((u) => live && (grainUrl = u));
    return () => (live = false);
  });
</script>

<defs>
  {#if grainUrl}
    <pattern id="tv-grain-tile" patternUnits="userSpaceOnUse" width={GRAIN} height={GRAIN}>
      <image href={grainUrl} width={GRAIN} height={GRAIN} />
    </pattern>
  {/if}
  <!-- The symbol shapes, only read (as markup) to build the symbols picture below. -->
  <g bind:this={shapes}>{#each SYM_KINDS as k (k)}<g id="tvs-{k}">{@render shape(k)}</g>{/each}</g>
  <clipPath id="tv-valley-clip"><path d={outlinePath} /></clipPath>
  <marker id="tv-thorn" viewBox="-6 -12 12 14" markerWidth="12" markerHeight="14" markerUnits="userSpaceOnUse" orient="auto">
    <path d="M-4 0 Q-1 -4 3 -11 Q1 -4 3 0 Z" fill="#2a1f14" />
    <path d="M-1 0 Q2 3 6 5" stroke="#2a1f14" stroke-width="1.4" fill="none" />
  </marker>
  <radialGradient id="tv-vignette" cx="50%" cy="50%" r="65%">
    <stop offset="45%" stop-color="#1a120a" stop-opacity="0" />
    <stop offset="82%" stop-color="#1a120a" stop-opacity="0.35" />
    <stop offset="100%" stop-color="#0e0a06" stop-opacity="0.8" />
  </radialGradient>
</defs>

<!-- Parchment with its paper texture (baked) -->
{#if paperUrl}
  <image href={paperUrl} x={box.x0} y={box.y0} width={box.w} height={box.h} preserveAspectRatio="none" />
{:else}
  <path d={outlinePath} fill={PAPER} />
{/if}
<g clip-path="url(#tv-valley-clip)">
  {#if grainUrl}<rect x={box.x0} y={box.y0} width={box.w} height={box.h} fill="url(#tv-grain-tile)" />{/if}

  <!-- Soft washes of colour for each land, blurred so the lands bleed into each other like paint (baked) -->
  {#if washUrl}<image href={washUrl} x={box.x0} y={box.y0} width={box.w} height={box.h} preserveAspectRatio="none" />{/if}
  <!-- v0.21.4: the coasts of the round world and the continents, inked over the washes -->
  {#if coast}
    <g opacity="0.22" fill="none" stroke="#2c3c40" stroke-width="14" stroke-linejoin="round" stroke-linecap="round">
      {#each coastParts as d, i (i)}<path {d} />{/each}
    </g>
    <g opacity="0.85" fill="none" stroke="#1f2a2c" stroke-width="2.6" stroke-linejoin="round" stroke-linecap="round">
      {#each coastParts as d, i (i)}<path {d} />{/each}
    </g>
  {/if}

</g>
<!-- River, lake, then mountains, terrain symbols and landmarks (pictures of the pieces on screen, see `pieces`), then the vignette. -->
<g clip-path="url(#tv-valley-clip)">
  {#if lake}
    <ellipse cx={lake.x} cy={lake.y} rx="46" ry="22" fill="#4b6266" stroke="#263436" stroke-width="2" opacity="0.85" />
    <ellipse cx={lake.x - 8} cy={lake.y - 4} rx="26" ry="9" fill="#7f9294" opacity="0.45" />
    <path d={lake.d} fill="none" stroke="#263436" stroke-width="7" stroke-linecap="round" opacity="0.55" />
    <path d={lake.d} fill="none" stroke="#5e7779" stroke-width="4" stroke-linecap="round" />
  {/if}
  {#each under as u (u.key)}<image href={u.url} x={u.x} y={u.y} width={u.size} height={u.size} />{/each}
  {#each shown as p (p.key)}
    {#if p.url}<image href={p.url} x={p.x} y={p.y} width={p.size} height={p.size} />{/if}
  {/each}
  {#if useLow && symLowUrl}<image href={symLowUrl} x={box.x0} y={box.y0} width={box.w} height={box.h} preserveAspectRatio="none" />{/if}
  <rect x={box.x0} y={box.y0} width={box.w} height={box.h} fill="url(#tv-vignette)" />
</g>
<g fill="none" stroke="#0e0a06" stroke-width="9" stroke-opacity="0.85" stroke-linecap="round">
  {#each edgeParts as d, i (i)}<path {d} />{/each}
</g>
<g fill="none" stroke="#c9a14a" stroke-width="1.6" stroke-dasharray="14 4 2 4" opacity="0.55">
  {#each edgeParts as d, i (i)}<path {d} />{/each}
</g>
<!-- v0.29.8: a bramble of thorns around the edge of the world, the vale's namesake -->
<g fill="none" stroke="#2a1f14" stroke-width="3" stroke-linecap="round" marker-mid="url(#tv-thorn)" opacity="0.95">
  {#each edgeParts as d, i (i)}<path {d}/>{/each}
</g>

<!-- Title cartouche: a dark plate with a gold rim, like the game's icons -->
<g class="cart" transform="translate({cart.x} {cart.y})">
  <path
    d="M10 6 H{cart.w - 10} Q{cart.w} 6 {cart.w} 16 V{cart.h - 10} Q{cart.w} {cart.h} {cart.w - 10} {cart.h} H10 Q0 {cart.h} 0 {cart.h - 10} V16 Q0 6 10 6 Z"
    fill="#1d1710" fill-opacity="0.92" stroke="#c9a14a" stroke-width="2"
  />
  <path d="M8 12 H{cart.w - 8} M8 {cart.h - 6} H{cart.w - 8}" stroke="#7d6024" stroke-width="1" />
  {#each [4, cart.w - 4] as x (x)}
    <circle cx={x} cy={cart.h / 2 + 3} r="7" fill="#2a2117" stroke="#c9a14a" stroke-width="1.5" />
    <path d="M{x - 3.5} {cart.h / 2 + 3} l3.5 -3.5 l3.5 3.5 l-3.5 3.5 Z" fill="#c9a14a" />
  {/each}
  <text x={cart.w / 2} y="36" class="title">Thornvale</text>
  <text x={cart.w / 2} y="51" class="sub">the valley and its lands</text>
</g>

<!-- Compass rose in gold on soot -->
<g class="compass" transform="translate({comp.x} {comp.y})">
  <circle r="34" fill="#1d1710" fill-opacity="0.85" stroke="#c9a14a" stroke-width="1.6" />
  <circle r="27" fill="none" stroke="#7d6024" stroke-width="0.8" stroke-dasharray="2 3" />
  {#each [0, 90, 180, 270] as a (a)}
    <g transform="rotate({a})">
      <polygon points="0,-30 5,-5 0,0" fill="#8a6a2c" />
      <polygon points="0,-30 -5,-5 0,0" fill="#e0c27a" />
    </g>
  {/each}
  {#each [45, 135, 225, 315] as a (a)}
    <g transform="rotate({a})">
      <polygon points="0,-19 3,-3 0,0" fill="#5e4a24" />
      <polygon points="0,-19 -3,-3 0,0" fill="#a8843e" />
    </g>
  {/each}
  <circle r="3" fill="#c9a14a" />
  <text y="-38" class="north">N</text>
</g>

{#snippet shape(k: string)}
    {#if k === 'tree'}
      <ellipse cx="2" cy="7" rx="7" ry="2.5" fill="#493d2e" opacity="0.25" />
      <path d="M0 7 V1" stroke="#514437" stroke-width="2" />
      <circle cy="-2" r="6.5" fill="#5e644b" stroke="#454a36" stroke-width="1.2" />
      <circle cx="-2" cy="-4" r="2.5" fill="#757b5f" opacity="0.7" />
    {:else if k === 'trees'}
      <ellipse cx="1" cy="9" rx="14" ry="3" fill="#493d2e" opacity="0.25" />
      {#each [[-7, 1, 6], [6, 2, 6.5], [0, -4, 7]] as [x, y, r] (x)}
        <circle cx={x} cy={y} r={r} fill="#596147" stroke="#434834" stroke-width="1.2" />
        <circle cx={x - 2} cy={y - 2} r={r * 0.4} fill="#757b5f" opacity="0.7" />
      {/each}
    {:else if k === 'field'}
      <g transform="rotate(-14)">
        <rect x="-11" y="-6" width="22" height="12" fill="#857653" stroke="#4f4430" stroke-width="1" opacity="0.7" />
        <path d="M-9 -2 H9 M-9 2 H9" stroke="#5c5038" stroke-width="0.8" />
      </g>
    {:else if k === 'pool'}
      <ellipse rx="13" ry="6" fill="#737f7d" stroke="#566160" stroke-width="1.3" opacity="0.85" />
      <path d="M-6 -1 h6" stroke="#959d99" stroke-width="1" />
    {:else if k === 'reeds'}
      <path d="M-5 6 Q-6 -2 -8 -7 M0 6 V-9 M5 6 Q6 -1 8 -6 M-9 6 H9" stroke="#5b624f" stroke-width="1.4" fill="none" stroke-linecap="round" />
      <ellipse cy="-9" rx="1.4" ry="3" fill="#635443" />
    {:else if k === 'hill'}
      <path d="M-16 6 Q-4 -12 14 6 Z" fill="#89856b" stroke="#5e5945" stroke-width="1.3" />
      <path d="M-2 -3 Q4 -1 9 5" stroke="#6e6952" stroke-width="1" fill="none" />
    {:else if k === 'thorn'}
      <path d="M0 8 V-6 M0 -1 L-6 -7 M0 -3 L6 -9 M0 2 L5 -2 M-3 -4 l-2 -1 M3 -6 l2 -1" stroke="#4c4337" stroke-width="1.5" fill="none" stroke-linecap="round" />
    {:else if k === 'dune'}
      <path d="M-14 4 Q-4 -5 8 4 M-4 9 Q6 2 15 9" stroke="#6c5748" stroke-width="1.5" fill="none" />
    {:else if k === 'stump'}
      <path d="M0 7 V-5 M0 -1 L-4 -5 M0 -3 L3 -7" stroke="#42362c" stroke-width="1.8" fill="none" stroke-linecap="round" />
      <ellipse cx="0" cy="7.5" rx="6" ry="1.8" fill="#524439" opacity="0.4" />
      <circle cx="-7" cy="4" r="1" fill="#8e6959" opacity="0.8" />
    {:else if k === 'dead'}
      <path d="M0 9 V-4 M0 -1 L-6 -8 M0 -4 L5 -10 M-3 -5 L-7 -6 M3 -7 L7 -6 M0 3 L5 -1" stroke="#4f464b" stroke-width="1.5" fill="none" stroke-linecap="round" />
      <ellipse cx="1" cy="9" rx="7" ry="2" fill="#493d2e" opacity="0.2" />
    {:else if k === 'crack'}
      <path d="M-12 -2 L-4 2 L1 -3 L8 3 L13 0 M1 -3 L3 -8" stroke="#5f5558" stroke-width="1.1" fill="none" />
    {:else if k === 'peak' || k === 'snowpeak'}
      <polygon points="-17,10 0,-15 17,10" fill="#9a9081" stroke="#54493c" stroke-width="1.3" stroke-linejoin="round" />
      <polygon points="0,-15 17,10 3,10" fill="#7a6f61" />
      {#if k === 'snowpeak'}<polygon points="-5,-7.5 0,-15 5,-7.5 2,-9 0,-7 -2,-9" fill="#c2b9ab" />{/if}
    {:else if k === 'mushroom'}
      <path d="M-1.5 8 V0 M1.5 8 V0" stroke="#b7ae9c" stroke-width="2" />
      <path d="M-9 1 Q0 -12 9 1 Z" fill="#7c687e" stroke="#4d414a" stroke-width="1.2" />
      <circle cx="-3" cy="-3" r="1.3" fill="#adb38d" /><circle cx="3" cy="-1.5" r="1" fill="#adb38d" />
    {:else if k === 'darktree'}
      <ellipse cx="1" cy="9" rx="9" ry="2.5" fill="#39332a" opacity="0.3" />
      <path d="M0 9 V2" stroke="#41392f" stroke-width="2" />
      <polygon points="0,-12 -8,3 8,3" fill="#4a4f3f" stroke="#3b3d30" stroke-width="1.2" />
      <polygon points="0,-16 -6,-4 6,-4" fill="#505543" stroke="#3b3d30" stroke-width="1" />
    {:else if k === 'web'}
      <path d="M-9 -9 L9 9 M9 -9 L-9 9 M0 -11 V11 M-11 0 H11" stroke="#bfb7a9" stroke-width="0.7" opacity="0.8" />
      <circle r="4" fill="none" stroke="#bfb7a9" stroke-width="0.7" opacity="0.8" /><circle r="8" fill="none" stroke="#bfb7a9" stroke-width="0.7" opacity="0.7" />
    {:else if k === 'wave'}
      <path d="M-12 2 q3 -4 6 0 t6 0 t6 0 t6 0" stroke="#4d5b5e" stroke-width="1.5" fill="none" stroke-linecap="round" />
    {:else if k === 'rock'}
      <path d="M-7 5 L-4 -3 L2 -5 L7 4 Z" fill="#6b665e" stroke="#4a443c" stroke-width="1.2" />
      <path d="M-11 7 q4 -2 8 0 t8 0 t8 0" stroke="#bbbeb9" stroke-width="1" fill="none" opacity="0.8" />
    {:else if k === 'ship'}
      <path d="M-11 3 H11 L7 8 H-7 Z" fill="#635242" stroke="#493b2e" stroke-width="1.2" />
      <path d="M0 3 V-13" stroke="#493b2e" stroke-width="1.3" />
      <path d="M1 -12 Q9 -6 1 0 Z" fill="#bdb3a1" stroke="#655b4d" stroke-width="0.8" />
    {:else if k === 'vent'}
      <polygon points="-10,7 -3,-5 3,-5 10,7" fill="#4a3e37" stroke="#392f27" stroke-width="1.2" />
      <path d="M-3 -5 Q0 -2 3 -5" fill="#d28148" stroke="#a64e33" stroke-width="1" />
      <path d="M0 -6 q-3 -5 0 -9 q3 -4 0 -8" stroke="#6a625a" stroke-width="2" fill="none" opacity="0.5" />
    {:else if k === 'lavacrack'}
      <path d="M-12 -1 L-5 2 L0 -2 L6 3 L12 0" stroke="#49352b" stroke-width="3.5" fill="none" stroke-linecap="round" />
      <path d="M-12 -1 L-5 2 L0 -2 L6 3 L12 0" stroke="#d0763f" stroke-width="1.6" fill="none" stroke-linecap="round" />
    {:else if k === 'smoke'}
      <ellipse rx="14" ry="6" fill="#5e5751" opacity="0.4" filter="url(#tv-soft)" />
    {:else if k === 'blackrock'}
      <polygon points="-8,6 -6,-4 1,-8 8,-2 7,6" fill="#423b35" stroke="#342c25" stroke-width="1" />
      <path d="M-2 -6 L1 -1" stroke="#6a625b" stroke-width="1" />
    {:else if k === 'sanddune'}
      <path d="M-15 5 Q-3 -6 13 5 Z" fill="#c1a873" stroke="#7b6a50" stroke-width="1.1" />
      <path d="M-3 -1 Q5 1 11 4" stroke="#89775c" stroke-width="0.9" fill="none" />
    {:else if k === 'pillar'}
      <rect x="-3.5" y="-10" width="7" height="17" fill="#a69982" stroke="#6b5d49" stroke-width="1.1" />
      <rect x="-5.5" y="-12" width="11" height="3" fill="#9c8e76" stroke="#6b5d49" stroke-width="1" />
      <path d="M-10 8 Q0 3 10 8" fill="#c1a873" stroke="#7b6a50" stroke-width="1" />
    {:else if k === 'bones'}
      <path d="M-8 2 Q0 -6 8 2 M-5 -1 v4 M-1 -3 v4 M3 -2 v4" stroke="#beb5a5" stroke-width="1.4" fill="none" stroke-linecap="round" />
    {:else if k === 'palm'}
      <path d="M0 8 Q2 0 0 -8" stroke="#635242" stroke-width="1.8" fill="none" />
      <path d="M0 -8 Q-7 -10 -10 -5 M0 -8 Q7 -10 10 -5 M0 -8 Q-4 -14 -8 -13 M0 -8 Q4 -14 8 -13" stroke="#596147" stroke-width="1.8" fill="none" stroke-linecap="round" />
    {:else if k === 'icepeak'}
      <polygon points="-15,9 0,-14 15,9" fill="#b9bdbc" stroke="#606769" stroke-width="1.3" stroke-linejoin="round" />
      <polygon points="0,-14 15,9 4,9" fill="#98a1a3" />
    {:else if k === 'snowpine'}
      <path d="M0 9 V4" stroke="#493f34" stroke-width="2" />
      <polygon points="0,-12 -8,5 8,5" fill="#51584e" stroke="#3e433a" stroke-width="1" />
      <polygon points="0,-12 -4,-4 4,-4" fill="#c1c1be" /><path d="M-7 3 h14" stroke="#c1c1be" stroke-width="1.5" />
    {:else if k === 'icecrack'}
      <path d="M-12 0 L-4 -3 L2 2 L10 -1 M2 2 L4 7" stroke="#768083" stroke-width="1.2" fill="none" />
    {:else if k === 'cave'}
      <path d="M-14 8 Q-12 -10 0 -11 Q12 -10 14 8 Z" fill="#7b7267" stroke="#4b4339" stroke-width="1.3" />
      <path d="M-6 8 Q-6 -3 0 -3 Q6 -3 6 8 Z" fill="#373028" />
    {:else if k === 'boulder'}
      <path d="M-8 6 Q-10 -2 -3 -6 Q5 -8 8 -1 Q10 6 2 7 Z" fill="#847b70" stroke="#534a40" stroke-width="1.2" />
      <path d="M-3 -3 Q1 -5 4 -2" stroke="#9f9589" stroke-width="1" fill="none" />
    {:else if k === 'stalag'}
      <polygon points="-7,8 -5,-6 -3,8" fill="#7d7469" stroke="#534a40" stroke-width="1" />
      <polygon points="-1,8 2,-10 5,8" fill="#8a8075" stroke="#534a40" stroke-width="1" />
      <polygon points="6,8 8,-2 10,8" fill="#7d7469" stroke="#534a40" stroke-width="1" />
    {:else if k === 'darkpeak'}
      <polygon points="-17,10 0,-15 17,10" fill="#787475" stroke="#454042" stroke-width="1.3" stroke-linejoin="round" />
      <polygon points="0,-15 17,10 3,10" fill="#5f5b5f" />
    {:else if k === 'stormcloud'}
      <ellipse cx="0" cy="-4" rx="16" ry="7" fill="#666367" opacity="0.75" />
      <ellipse cx="-7" cy="-7" rx="8" ry="6" fill="#726e72" opacity="0.8" />
      <path d="M2 1 L-2 8 L2 8 L-1 15" stroke="#c9a14a" stroke-width="1.8" fill="none" stroke-linejoin="round" />
    {:else if k === 'crystal'}
      <polygon points="-6,8 -4,-6 -1,-10 1,8" fill="#a796b0" stroke="#594c5e" stroke-width="1" />
      <polygon points="1,8 3,-13 7,-6 7,8" fill="#92a5a8" stroke="#4d5a5d" stroke-width="1" />
      <polygon points="-11,8 -9,-1 -6,8" fill="#b6a4c0" stroke="#594c5e" stroke-width="0.8" />
    {:else if k === 'shard'}
      <polygon points="-2,6 0,-7 3,6" fill="#b2a4b8" stroke="#594c5e" stroke-width="0.9" />
    {:else if k === 'volcano'}
      <ellipse cx="0" cy="30" rx="58" ry="8" fill="#40332b" opacity="0.3" />
      <polygon points="-56,28 -14,-26 14,-26 56,28" fill="#5a4a40" stroke="#3d3027" stroke-width="2" stroke-linejoin="round" />
      <polygon points="0,-26 14,-26 56,28 12,28" fill="#4b3d34" />
      <path d="M-14 -26 Q0 -18 14 -26" fill="#d28148" stroke="#9f4732" stroke-width="1.5" />
      <path d="M-4 -22 L-10 -4 L-4 8 L-12 26" stroke="#d0763f" stroke-width="3" fill="none" stroke-linejoin="round" />
      <path d="M6 -22 L10 0 L18 26" stroke="#d0763f" stroke-width="2.4" fill="none" />
      <ellipse cx="0" cy="-42" rx="22" ry="10" fill="#544d46" opacity="0.55" filter="url(#tv-soft)" />
      <ellipse cx="8" cy="-58" rx="16" ry="8" fill="#544d46" opacity="0.4" filter="url(#tv-soft)" />
    {:else if k === 'temple'}
      <path d="M-44 22 Q0 6 44 22 Z" fill="#c1a873" stroke="#7b6a50" stroke-width="1.2" />
      <polygon points="-26,14 0,-28 26,14" fill="#a69982" stroke="#635644" stroke-width="1.6" stroke-linejoin="round" />
      <polygon points="0,-28 26,14 8,14" fill="#90836c" />
      <path d="M-16 -2 H16 M-21 6 H21 M-10 -12 H10" stroke="#746652" stroke-width="1" />
      <rect x="-4" y="4" width="8" height="10" fill="#493d30" />
    {:else if k === 'glacier'}
      <polygon points="-50,22 -26,-24 -6,4 10,-34 34,0 50,22" fill="#bdc1bf" stroke="#606769" stroke-width="1.8" stroke-linejoin="round" />
      <polygon points="10,-34 34,0 50,22 22,22" fill="#9fa7a9" />
      <polygon points="-26,-24 -6,4 -14,22 -30,22" fill="#adb3b3" />
    {:else if k === 'cavemouth'}
      <path d="M-46 24 Q-44 -22 -8 -30 Q30 -32 46 24 Z" fill="#7b7267" stroke="#4b4339" stroke-width="1.8" />
      <path d="M-18 24 Q-18 -8 0 -10 Q18 -8 18 24 Z" fill="#342d25" />
      <polygon points="-12,-6 -9,4 -6,-6" fill="#7b7267" /><polygon points="4,-8 7,2 10,-8" fill="#7b7267" />
    {:else if k === 'thunderpeak'}
      <polygon points="-40,24 0,-30 40,24" fill="#787475" stroke="#454042" stroke-width="1.8" stroke-linejoin="round" />
      <polygon points="0,-30 40,24 8,24" fill="#5f5b5f" />
      <ellipse cx="0" cy="-38" rx="36" ry="12" fill="#5d595e" opacity="0.85" />
      <ellipse cx="-14" cy="-44" rx="16" ry="10" fill="#6a666b" opacity="0.9" />
      <path d="M6 -28 L-2 -12 L6 -12 L-4 6" stroke="#c9a14a" stroke-width="2.6" fill="none" stroke-linejoin="round" />
    {:else if k === 'spire'}
      <polygon points="-10,24 -4,-40 4,-48 10,24" fill="#a796b0" stroke="#594c5e" stroke-width="1.6" />
      <polygon points="4,-48 10,24 2,24" fill="#8c7c94" />
      <polygon points="-26,24 -20,-12 -14,24" fill="#92a5a8" stroke="#4d5a5d" stroke-width="1.2" />
      <polygon points="16,24 22,-18 28,24" fill="#b6a4c0" stroke="#594c5e" stroke-width="1.2" />
      <circle cx="0" cy="-40" r="10" fill="#c0b0c4" opacity="0.35" filter="url(#tv-soft)" />
    {:else if k === 'bigshroom'}
      <path d="M-5 26 Q-7 0 -4 -6 H4 Q7 0 5 26 Z" fill="#b7ae9c" stroke="#655b4d" stroke-width="1.4" />
      <path d="M-34 -4 Q0 -44 34 -4 Q0 4 -34 -4 Z" fill="#7c687e" stroke="#4d414a" stroke-width="1.8" />
      <circle cx="-14" cy="-16" r="4" fill="#adb38d" /><circle cx="6" cy="-22" r="3" fill="#adb38d" /><circle cx="18" cy="-10" r="3.5" fill="#adb38d" />
      <circle cx="0" cy="-14" r="28" fill="#a2ad7b" opacity="0.12" filter="url(#tv-soft)" />
    {:else if k === 'lighthouse'}
      <path d="M-30 26 Q-20 14 -6 16 Q10 12 30 26 Z" fill="#726c63" stroke="#4a443c" stroke-width="1.4" />
      <polygon points="-7,16 -4,-22 4,-22 7,16" fill="#bdb3a1" stroke="#52473b" stroke-width="1.4" />
      <path d="M-6 6 H6 M-5 -6 H5" stroke="#95503c" stroke-width="4" />
      <rect x="-5" y="-30" width="10" height="8" fill="#d8b25e" stroke="#52473b" stroke-width="1.2" />
      <polygon points="-7,-30 0,-37 7,-30" fill="#95503c" stroke="#52473b" stroke-width="1" />
      <circle cx="0" cy="-26" r="18" fill="#e0c27a" opacity="0.25" filter="url(#tv-soft)" />
    {:else if k === 'fog'}
      <ellipse rx="26" ry="8" fill="#cac2b5" opacity="0.8" filter="url(#tv-soft)" />
      <path d="M-18 0 q6 -4 12 0 t12 0 t12 0" stroke="#817b7d" stroke-width="1.2" fill="none" opacity="0.6" />
    {/if}
{/snippet}

<style>
  .title { text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 25px; font-style: italic; font-weight: 700; fill: #e0c27a; letter-spacing: 0.04em; }
  .sub { text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 10px; fill: #b8a27a; letter-spacing: 0.12em; text-transform: uppercase; }
  .north { text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 13px; font-weight: 700; fill: #e0c27a; paint-order: stroke; stroke: #1d1710; stroke-width: 3px; }
  .cart, .compass { pointer-events: none; }
</style>
