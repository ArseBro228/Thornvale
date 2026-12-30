// v0.34.1: draws one square tile of the world map: ground, water, terrain symbols, borders and fog. The same code
// runs in the map's worker (maptiles.worker.ts) and, in browsers without canvases in workers, on the page itself.
//
// A tile holds everything on the map that stays put. What the player points at (markers, names, roads) is drawn
// over the tiles every frame by mapdraw.ts, so a zoom or a drag only moves finished pictures around.

import { GRAIN } from './maplay';

export type Box = [x0: number, y0: number, x1: number, y1: number];
/** A line or an outline: x,y pairs in map units, and the box around them. */
export type Shape = { p: Float32Array; b: Box };
/** Fog over a land: 0 seen, 1 heard of (veiled), 2 unknown, 3 a far land that is only a shape in the mist (v0.36.6). */
export type Fog = 0 | 1 | 2 | 3;
export type BorderGroup = { kind: 'kingdom' | 'realm'; band: string; line: string; edges: Shape[] };

/** What never changes while the game runs: the shape of the world and its symbols. */
export type TileWorld = {
  box: { x0: number; y0: number; w: number; h: number };
  outline: Shape;
  /** Lands, in the order `fog` below lists them (open sea is not in it). */
  lands: Shape[];
  /** The boxes of the open water's cells: only tiles that touch one draw water. */
  seas: Box[];
  coast: Shape[];
  /** v0.45.4: the rivers between the kingdoms, and the bridges and fords over them (`dir`: the way the water runs). */
  rivers: Shape[];
  mouths: [number, number][];
  over: { x: number; y: number; dir: number; kind: 'bridge' | 'ford' }[];
  /** Pieces of the world's edge. */
  edge: Shape[];
  /** Every symbol in drawing order, five numbers each: kind, x, y, x scale (negative: mirrored), y scale. */
  syms: Float32Array;
  /** Kinds that are landmarks: still drawn, and bigger, when the map is far out. */
  landmarks: number[];
};
/** What depends on the player and on who rules what. */
export type TileInk = { fog: Fog[]; groups: BorderGroup[] };
export type TileAssets = {
  sheet: CanvasImageSource;
  sheetW: number;
  sheetH: number;
  /** Per kind: x, y, width, height of its cell on the sheet, then where its anchor is in the cell. */
  rects: Float32Array;
  sheetScale: number;
  paper: CanvasImageSource | null;
  wash: CanvasImageSource | null;
  grain: CanvasImageSource | null;
};
/** One tile: `size` pixels square, showing the map from x0,y0 at `scale` pixels per map unit; `dpr` pixels are one screen pixel. */
export type TileJob = { x0: number; y0: number; scale: number; size: number; dpr: number };

type Canvas = OffscreenCanvas | HTMLCanvasElement;
type Ctx = OffscreenCanvasRenderingContext2D | CanvasRenderingContext2D;

const INK = '#120c06';
const CELL = 512;

const meets = (a: Box, b: Box) => a[0] <= b[2] && a[2] >= b[0] && a[1] <= b[3] && a[3] >= b[1];
const grow = (b: Box, by: number): Box => [b[0] - by, b[1] - by, b[2] + by, b[3] + by];

function add(g: Ctx, s: Shape, close = false) {
  const p = s.p;
  g.moveTo(p[0], p[1]);
  for (let i = 2; i < p.length; i += 2) g.lineTo(p[i], p[i + 1]);
  if (close) g.closePath();
}

export class Tiler {
  private assets: TileAssets | null = null;
  private world: TileWorld | null = null;
  private ink: TileInk = { fog: [], groups: [] };
  /** The sheet again at half, a quarter... of its size, so far-out tiles shrink from a picture near their own size. */
  private mips: { img: CanvasImageSource; k: number }[] = [];
  /** Symbols by square of the map, as indexes into world.syms. */
  private cells = new Map<string, number[]>();
  private layer: Canvas | null = null;

  constructor(private make: (w: number, h: number) => Canvas) {}

  setAssets(a: TileAssets) {
    this.assets = a;
    this.mips = [{ img: a.sheet, k: 1 }];
    let from: CanvasImageSource = a.sheet, w = a.sheetW, h = a.sheetH;
    for (let k = 0.5; k >= 0.0625; k /= 2) {
      const nw = Math.max(1, Math.ceil(a.sheetW * k)), nh = Math.max(1, Math.ceil(a.sheetH * k));
      const c = this.make(nw, nh);
      const g = c.getContext('2d') as Ctx | null;
      if (!g) break;
      g.imageSmoothingQuality = 'high';
      g.drawImage(from, 0, 0, w, h, 0, 0, w * 0.5, h * 0.5);
      this.mips.push({ img: c, k });
      [from, w, h] = [c, nw, nh];
    }
    this.index();
  }

  setWorld(w: TileWorld) {
    this.world = w;
    this.index();
  }

  setInk(i: TileInk) {
    this.ink = i;
  }

  get ready() {
    return !!this.assets && !!this.world;
  }

  /** Puts every symbol into each square it can reach into, so a tile only looks at the ones near it. */
  private index() {
    const w = this.world, a = this.assets;
    this.cells = new Map();
    if (!w || !a) return;
    for (let o = 0; o < w.syms.length; o += 5) {
      const r = w.syms[o] * 6, s = w.syms[o + 4];
      const reach = (Math.max(a.rects[r + 2], a.rects[r + 3]) / a.sheetScale) * s;
      const x = w.syms[o + 1], y = w.syms[o + 2];
      for (let i = Math.floor((x - reach) / CELL); i <= Math.floor((x + reach) / CELL); i++)
        for (let j = Math.floor((y - reach) / CELL); j <= Math.floor((y + reach) / CELL); j++) {
          const k = `${i},${j}`, c = this.cells.get(k);
          if (c) c.push(o);
          else this.cells.set(k, [o]);
        }
    }
  }

  draw(job: TileJob): Canvas | null {
    const w = this.world, a = this.assets;
    if (!w || !a) return null;
    const c = this.make(job.size, job.size);
    const g = c.getContext('2d', { alpha: false }) as Ctx | null;
    if (!g) return null;
    const { x0, y0, scale, size } = job;
    const span = size / scale;
    const at: Box = [x0, y0, x0 + span, y0 + span];
    /** Screen pixels per map unit at this tile's own zoom. */
    const css = scale / job.dpr;
    /** `n` screen pixels, in map units; lines get a little thinner when the map is far out. */
    const px = (n: number) => (n * Math.min(1.25, Math.max(0.4, css ** 0.4))) / css;
    const map = (t: Ctx) => t.setTransform(scale, 0, 0, scale, -x0 * scale, -y0 * scale);

    g.fillStyle = '#15120e';
    g.fillRect(0, 0, size, size);
    map(g);
    g.lineJoin = g.lineCap = 'round';
    g.imageSmoothingEnabled = true;
    g.imageSmoothingQuality = 'high';

    // The ground: old vellum, each land's wash of colour, and the paper's grain.
    g.save();
    g.beginPath();
    add(g, w.outline, true);
    g.clip();
    g.fillStyle = '#5e4e37';
    g.fillRect(x0, y0, span, span);
    for (const img of [a.paper, a.wash]) if (img) g.drawImage(img, w.box.x0, w.box.y0, w.box.w, w.box.h);
    if (a.grain && css >= 0.1) {
      g.globalCompositeOperation = 'overlay';
      g.globalAlpha = 0.62;
      for (let x = Math.floor(x0 / GRAIN) * GRAIN; x < x0 + span; x += GRAIN)
        for (let y = Math.floor(y0 / GRAIN) * GRAIN; y < y0 + span; y += GRAIN) g.drawImage(a.grain, x, y, GRAIN, GRAIN);
      g.globalAlpha = 1;
      g.globalCompositeOperation = 'source-over';
    }
    // Smoke over all of it, so that no colour shouts.
    g.fillStyle = 'rgba(38,32,25,0.3)';
    g.fillRect(x0, y0, span, span);
    this.water(g, job, at, css);
    this.symbols(g, job, at, css);
    g.restore();
    map(g);
    this.borders(g, at, css, px);
    this.rivers(g, at, css);
    this.fog(g, at);
    this.edge(g, at, css);
    return c;
  }

  /** Open water: nearly black, a little paler where it grows shallow, and one thin line of surf along the coast. */
  private water(g: Ctx, job: TileJob, at: Box, css: number) {
    const w = this.world!;
    // By the rim of the world there may be sea past the last cell: a tile with no land in it is all water.
    if (!w.seas.length || (!w.seas.some((b) => meets(b, at)) && w.lands.some((l) => meets(l.b, at)))) return;
    const near = w.coast.filter((s) => meets(s.b, grow(at, 60)));
    const { size, scale, x0, y0 } = job;
    const c = (this.layer ??= this.make(size, size));
    if (c.width !== size) c.width = c.height = size;
    const t = c.getContext('2d') as Ctx | null;
    if (!t) return;
    t.setTransform(scale, 0, 0, scale, -x0 * scale, -y0 * scale);
    t.globalCompositeOperation = 'source-over';
    t.fillStyle = '#121d20';
    t.fillRect(at[0], at[1], at[2] - at[0], at[3] - at[1]);
    t.lineJoin = t.lineCap = 'round';
    t.beginPath();
    for (const s of near) add(t, s);
    // Many faint strokes one inside the other make a soft slope of light, without steps.
    t.strokeStyle = 'rgba(74,104,104,0.052)';
    for (let wide = 150; wide > 8; wide -= css < 0.2 ? 24 : 9) {
      t.lineWidth = wide;
      t.stroke();
    }
    if (css >= 0.3) {
      t.strokeStyle = 'rgba(150,170,160,0.22)';
      t.lineWidth = 15;
      t.stroke();
      t.strokeStyle = '#2a3d3d';
      t.lineWidth = 12.6;
      t.stroke();
    }
    // Only on the water: the land side is cleared.
    t.globalCompositeOperation = 'destination-out';
    t.fillStyle = '#000';
    t.beginPath();
    for (const l of w.lands) if (meets(l.b, at)) add(t, l, true);
    t.fill();
    g.save();
    g.setTransform(1, 0, 0, 1, 0, 0);
    g.drawImage(c, 0, 0);
    g.restore();
    g.beginPath();
    for (const s of near) add(g, s);
    g.strokeStyle = 'rgba(8,8,6,0.4)';
    g.lineWidth = 12;
    g.stroke();
    g.strokeStyle = 'rgba(22,24,22,0.92)';
    g.lineWidth = Math.max(2.4, 1.2 / css);
    g.stroke();
  }

  /** Trees, hills, peaks and landmarks, stamped from the sheet. Far out only the landmarks stay, drawn bigger. */
  private symbols(g: Ctx, job: TileJob, at: Box, css: number) {
    const w = this.world!, a = this.assets!;
    const { x0, y0, scale } = job;
    const far = css < 0.16;
    const big = new Set(w.landmarks);
    const boost = css < 0.45 ? Math.min(2.2, (0.45 / css) ** 0.6) : 1;
    const set = new Set<number>();
    for (let i = Math.floor(at[0] / CELL); i <= Math.floor(at[2] / CELL); i++)
      for (let j = Math.floor(at[1] / CELL); j <= Math.floor(at[3] / CELL); j++) for (const o of this.cells.get(`${i},${j}`) ?? []) set.add(o);
    const small = Math.min(1, 0.35 + css * 1.3) * 0.92;
    for (const o of [...set].sort((p, q) => p - q)) {
      const kind = w.syms[o], land = big.has(kind);
      if (far && !land) continue;
      const r = kind * 6, sw = a.rects[r + 2], sh = a.rects[r + 3];
      if (!sw || !sh) continue;
      const s = land ? boost : 1;
      const kx = ((w.syms[o + 3] * scale) / a.sheetScale) * s, ky = ((w.syms[o + 4] * scale) / a.sheetScale) * s;
      // The smallest copy of the sheet that still has a pixel for each of the tile's.
      let m = 0;
      while (m + 1 < this.mips.length && this.mips[m + 1].k >= ky) m++;
      const { img, k } = this.mips[m];
      g.globalAlpha = land ? 1 : small;
      g.setTransform(kx, 0, 0, ky, (w.syms[o + 1] - x0) * scale, (w.syms[o + 2] - y0) * scale);
      g.drawImage(img, a.rects[r] * k, a.rects[r + 1] * k, sw * k, sh * k, -a.rects[r + 4], -a.rects[r + 5], sw, sh);
    }
    g.globalAlpha = 1;
  }

  /** Land borders as one fine ink line; a realm and a kingdom also get a band of their colour. */
  private borders(g: Ctx, at: Box, css: number, px: (n: number) => number) {
    const w = this.world!;
    const near = grow(at, 20);
    g.beginPath();
    w.lands.forEach((l, i) => {
      if (this.ink.fog[i] < 2 && meets(l.b, near)) add(g, l, true);
    });
    g.strokeStyle = INK;
    g.globalAlpha = css < 0.3 ? 0.4 : 0.55;
    g.lineWidth = px(1.3);
    g.stroke();
    for (const kind of ['kingdom', 'realm'] as const)
      for (const gr of this.ink.groups) {
        if (gr.kind !== kind) continue;
        const es = gr.edges.filter((e) => meets(e.b, near));
        if (!es.length) continue;
        g.beginPath();
        for (const e of es) add(g, e);
        const wide = kind === 'kingdom' ? 1 : 0.55;
        g.strokeStyle = gr.band;
        g.globalAlpha = 0.13;
        g.lineWidth = px(20 * wide);
        g.stroke();
        g.globalAlpha = 0.2;
        g.lineWidth = px(10 * wide);
        g.stroke();
        g.strokeStyle = gr.line;
        g.globalAlpha = 0.8;
        g.lineWidth = px(kind === 'kingdom' ? 2.6 : 1.7);
        g.stroke();
      }
    g.globalAlpha = 1;
  }

  /** The rivers: dark banks, deep water, a thread of light where the current runs. Then what leads across. */
  private rivers(g: Ctx, at: Box, css: number) {
    const w = this.world!, near = grow(at, 40), rs = w.rivers.filter((r) => meets(r.b, near));
    /** Far out a river stays at least a hair wide. */
    const k = Math.max(1, 0.19 / css);
    if (rs.length) {
      g.beginPath();
      for (const r of rs) add(g, r);
      for (const [colour, wide] of [['rgba(8,7,5,0.3)', 38], ['#0d0c09', 20], ['#14211f', 15.5], ['#1f3332', 9], ['rgba(140,166,158,0.2)', 1.3]] as const) {
        if (wide < 12 && css < 0.2) continue;
        g.strokeStyle = colour;
        g.lineWidth = wide * k;
        g.stroke();
      }
      for (const [x, y] of w.mouths) {
        if (!meets([x - 20, y - 20, x + 20, y + 20], at)) continue;
        const m = g.createRadialGradient(x, y, 4, x, y, 17 * k);
        m.addColorStop(0, '#24383a');
        m.addColorStop(0.55, 'rgba(36,56,58,0.85)');
        m.addColorStop(1, 'rgba(36,56,58,0)');
        g.fillStyle = m;
        g.fillRect(x - 17 * k, y - 17 * k, 34 * k, 34 * k);
      }
    }
    if (css < 0.1) return;
    for (const o of w.over) {
      if (!meets([o.x - 60, o.y - 60, o.x + 60, o.y + 60], at)) continue;
      const s = Math.max(1.25, Math.min(3, 0.5 / css));
      g.save();
      g.translate(o.x, o.y);
      g.rotate(o.dir + Math.PI / 2);   // along the road now
      g.scale(s, s);
      if (o.kind === 'bridge') {
        g.fillStyle = 'rgba(8,8,6,0.45)';
        g.fillRect(-25, -3, 50, 14);
        g.fillStyle = '#7b6d54';
        g.strokeStyle = '#17120c';
        g.lineWidth = 1.6;
        g.beginPath();
        g.rect(-25, -7.5, 50, 15);
        g.fill();
        g.stroke();
        g.strokeStyle = 'rgba(23,18,12,0.55)';
        g.lineWidth = 0.8;
        g.beginPath();
        for (let x = -20; x <= 20; x += 5) { g.moveTo(x, -5); g.lineTo(x, 5); }
        g.stroke();
        g.strokeStyle = '#c2ad80';
        g.lineWidth = 2;
        g.beginPath();
        g.moveTo(-25, -6.2); g.lineTo(25, -6.2); g.moveTo(-25, 6.2); g.lineTo(25, 6.2);
        g.stroke();
        g.fillStyle = '#a6946d';
        g.strokeStyle = '#17120c';
        g.lineWidth = 1.2;
        for (const x of [-26, 26]) for (const y of [-7, 7]) { g.beginPath(); g.rect(x - 4, y - 4, 8, 8); g.fill(); g.stroke(); }
      } else {
        g.fillStyle = '#a39a80';
        g.strokeStyle = '#17150f';
        g.lineWidth = 1.1;
        for (const [x, y, r] of [[-11, 1.5, 3.4], [-4.5, -2.2, 2.7], [1.5, 2, 3], [7.5, -1.4, 2.6], [12.5, 1.6, 3.1]]) { g.beginPath(); g.ellipse(x, y, r, r * 0.8, 0, 0, 7); g.fill(); g.stroke(); }
      }
      g.restore();
    }
  }

  /** Lands nobody you know has seen are dark, with a soft edge; lands you have only heard of are veiled; far lands are grey in the mist. */
  private fog(g: Ctx, at: Box) {
    const w = this.world!;
    const near = grow(at, 80);
    for (const level of [1, 2, 3] as const) {
      let any = false;
      g.beginPath();
      w.lands.forEach((l, i) => {
        if (this.ink.fog[i] !== level || !meets(l.b, near)) return;
        any = true;
        add(g, l, true);
      });
      if (!any) continue;
      if (level === 1) {
        g.fillStyle = 'rgba(66,55,40,0.62)';
        g.fill();
        continue;
      }
      if (level === 3) {
        // One solid shape without the borders inside it, and mist drifting out over the water.
        g.strokeStyle = 'rgba(150,168,166,0.07)';
        for (const wide of [150, 110, 74, 44]) {
          g.lineWidth = wide;
          g.stroke();
        }
        g.fillStyle = g.strokeStyle = '#46585a';
        g.lineWidth = 3;
        g.fill();
        g.stroke();
        continue;
      }
      g.strokeStyle = 'rgba(20,20,20,0.24)';
      for (const wide of [44, 32, 21, 11]) {
        g.lineWidth = wide;
        g.stroke();
      }
      g.fillStyle = 'rgba(20,20,20,0.95)';
      g.fill();
    }
  }

  /** The edge of the world: a dark rim, a thread of gold and the brambles the vale is named after. */
  private edge(g: Ctx, at: Box, css: number) {
    const near = grow(at, 30);
    const es = this.world!.edge.filter((e) => meets(e.b, near));
    if (!es.length) return;
    g.beginPath();
    for (const e of es) add(g, e);
    const k = Math.max(1, 0.45 / css);
    for (const [colour, alpha, wide] of [['#0e0a06', 0.3, 34], ['#0e0a06', 0.85, 9 * k], ['#c9a14a', 0.55, 4.6 * k], ['#2a1f14', 1, 3 * k]] as const) {
      g.strokeStyle = colour;
      g.globalAlpha = alpha;
      g.lineWidth = wide;
      g.stroke();
    }
    g.globalAlpha = 1;
    if (css < 0.3) return;
    g.fillStyle = '#2a1f14';
    for (const e of es)
      for (let i = 2; i + 3 < e.p.length; i += 2) {
        const x = e.p[i], y = e.p[i + 1], a = Math.atan2(e.p[i + 3] - y, e.p[i + 2] - x);
        const c = Math.cos(a), s = Math.sin(a);
        const q = (u: number, v: number): [number, number] => [x + u * c - v * s, y + u * s + v * c];
        g.beginPath();
        g.moveTo(...q(-4, 0));
        g.quadraticCurveTo(...q(-1, -4), ...q(3, -11));
        g.quadraticCurveTo(...q(1, -4), ...q(3, 0));
        g.fill();
      }
  }
}
