// v0.34.1: the world map's background as square tiles (512 pixels), drawn in a worker and kept as finished pictures.
//
// Before, the background was a page of SVG pictures and live SVG borders that the browser drew again at every step
// of a zoom. Now the map is one canvas the size of the screen (WorldMap.svelte): every frame puts the tiles it has
// where the camera wants them, which takes a few milliseconds however big the world is. Tiles that are still being
// drawn are covered by coarser or finer ones that are ready, so the map is never blank and never waits.
import { keep, kept } from './localstore';
import { bakeSvg, hashOf } from './bake';
import type { Box, Tiler, TileAssets, TileInk, TileJob } from './maptiledraw';
import type { Borders, Laid, Lay } from './maplay';
import { putShape } from './geocache';
import { TIERS, TILE, spanOf, type TileAt } from './mapfit';
import type { FromWorker, ToWorker } from './maptiles.worker';
import type { Wish } from './mapshapes';

const keyOf = (t: number, i: number, j: number) => `${t}:${i},${j}`;

type Pic = ImageBitmap | HTMLCanvasElement;
type Kept = { pic: Pic; sig: string; used: number };
/** Tiles kept in memory at most (1 MB each). */
const MAX = typeof matchMedia !== 'undefined' && matchMedia('(max-width: 860px)').matches ? 90 : 150;
/** Tiles asked of the worker at a time: few, so a new view never waits behind an old one. */
const FLIGHT = 2;

export class TileStore {
  private worker: Worker | null = null;
  /** The page draws the tiles itself: only where the worker can't. Its code is a file of its own. */
  private local: Promise<Tiler> | null = null;
  private assets: (() => Promise<TileAssets | null>) | null = null;
  /** Where the map begins and the box around each dry land, once the tiles' world is there to draw from. */
  private world: { box: Lay['box']; lands: Box[] } | null = null;
  /** What was asked of the worker and is not answered yet. */
  private asked = new Map<number, { wish: Wish; done: (got: unknown) => void }>();
  private ink: TileInk = { fog: [], groups: [] };
  /** Per land: everything the ink of its square depends on, as text. A tile is drawn again only when this changes. */
  private codes: string[] = [];
  private sigs = new Map<string, string>();
  private tiles = new Map<string, Kept>();
  private flying = new Map<number, { key: string; sig: string }>();
  private failed = new Map<string, string>();
  private wanted: TileAt[] = [];
  private nextId = 1;
  private clock = 0;
  private ready = false;
  private gone = false;

  /** `changed` is called whenever a new tile is there to show. */
  constructor(private dpr: number, private changed: () => void) {
    if (typeof Worker !== 'undefined' && typeof OffscreenCanvas !== 'undefined' && typeof createImageBitmap !== 'undefined') {
      try {
        const w = new Worker(new URL('./maptiles.worker.ts', import.meta.url), { type: 'module' });
        w.onmessage = (e: MessageEvent<FromWorker>) => {
          const d = e.data;
          if ('bitmap' in d) return this.landed(d.id, d.bitmap);
          const a = this.asked.get(d.id);
          this.asked.delete(d.id);
          if (a) a.done(d.got ?? this.here(a.wish));
        };
        w.onerror = () => this.withoutWorker();
        this.worker = w;
        return;
      } catch {
        /* drawn on the page below */
      }
    }
    this.local = this.pageTiler();
  }

  private pageTiler() {
    return import('./maptiledraw').then(({ Tiler }) => new Tiler((w, h) => {
      const c = document.createElement('canvas');
      c.width = w;
      c.height = h;
      return c;
    }));
  }
  /** What the worker would have answered, worked out on the page. */
  private async here(wish: Wish): Promise<unknown> {
    const { answer } = await import('./mapshapes');
    return answer(wish, { setWorld: (w) => void this.local?.then((t) => t.setWorld(w)) });
  }
  private ask(wish: Wish): Promise<unknown> {
    if (!this.worker) return this.here(wish);
    const id = this.nextId++;
    this.tell({ id, wish });
    return new Promise((done) => this.asked.set(id, { wish, done }));
  }

  /** The worker can't run here (an old browser, a blocked script): the page draws the tiles itself, one per frame. */
  private withoutWorker() {
    if (this.local || this.gone) return;
    this.worker?.terminate();
    this.worker = null;
    this.flying.clear();
    const local = (this.local = this.pageTiler());
    void local.then((t) => t.setInk(this.ink));
    for (const a of this.asked.values()) a.done(this.here(a.wish));
    this.asked.clear();
    if (this.lastWorld) void this.setWorld(...this.lastWorld);
    if (this.assets) void this.load(this.assets);
  }

  private tell(m: ToWorker) {
    this.worker?.postMessage(m);
  }

  /** The pictures tiles are made from. `make` may be called a second time, if the worker turns out not to work. */
  async load(make: () => Promise<TileAssets | null>) {
    this.assets = make;
    const a = await make();
    if (!a || this.gone || this.assets !== make) return;
    if (this.local) await this.local.then((t) => t.setAssets(a));
    else {
      try {
        // v0.39.8: handed over, not copied (the page has no use for them afterwards; withoutWorker() makes new ones).
        const own = [a.sheet, a.paper, a.wash, a.grain].filter((p): p is ImageBitmap => typeof ImageBitmap !== 'undefined' && p instanceof ImageBitmap);
        this.worker?.postMessage({ assets: a } satisfies ToWorker, own);
      } catch {
        this.withoutWorker();
        return;
      }
    }
    this.ready = true;
    this.forget();
    this.pump();
  }

  /** Has the shapes of these lands made, away from the page, and puts them where the map looks for them (geocache.ts). */
  async shapes(l: Lay): Promise<void> {
    const { laid, borders } = (await this.ask({ shapes: l })) as { laid: Laid; borders: Borders };
    putShape('lands', l.key, laid);
    putShape('borders', l.borders, borders);
  }

  /** The lands' colours as SVG. */
  wash(l: Lay): Promise<Blob> {
    return this.ask({ wash: l }) as Promise<Blob>;
  }

  private lastWorld: [Lay, string[], Box[]] | null = null;
  /** The world the tiles show. `kinds`: the drawings there are; `lands`: the box around each dry land. */
  async setWorld(l: Lay, kinds: string[], lands: Box[]) {
    const mine = (this.lastWorld = [l, kinds, lands]);
    await this.ask({ world: l, kinds });
    if (this.lastWorld !== mine || this.gone) return;
    this.world = { box: l.box, lands };
    this.sigs.clear();
    this.forget();
    this.pump();
  }

  setInk(ink: TileInk, codes: string[]) {
    this.ink = ink;
    this.codes = codes;
    this.sigs.clear();
    void this.local?.then((t) => t.setInk(ink));
    this.tell({ ink });
    this.pump();
  }

  /** A new world or new symbols: every tile is out of date (the old ones stay up until theirs is ready). */
  private forget() {
    for (const k of this.tiles.values()) k.sig = '';
    this.failed.clear();
  }

  private sigOf(a: TileAt): string {
    const key = keyOf(a.t, a.i, a.j);
    let s = this.sigs.get(key);
    if (s === undefined) {
      // 45: how far the ink of a land reaches past its outline; 7: how far that outline strays from the box of its corners.
      const w = this.world!, span = spanOf(a.t), m = 45 + 7;
      const x0 = w.box.x0 + a.i * span - m, y0 = w.box.y0 + a.j * span - m, x1 = x0 + span + 2 * m, y1 = y0 + span + 2 * m;
      const near: string[] = [];
      w.lands.forEach((b, i) => {
        if (b[0] <= x1 && b[2] >= x0 && b[1] <= y1 && b[3] >= y0) near.push(this.codes[i] ?? '');
      });
      this.sigs.set(key, (s = 's' + hashOf(near.join('|'))));
    }
    return s;
  }

  get(t: number, i: number, j: number): Pic | null {
    const k = this.tiles.get(keyOf(t, i, j));
    if (!k) return null;
    k.used = ++this.clock;
    return k.pic;
  }

  /** What the map would like to have, most urgent first. */
  want(list: TileAt[]) {
    this.wanted = list;
    this.pump();
  }

  /** True once nothing on the last wanted list is missing or out of date. */
  get settled() {
    return this.ready && !this.flying.size && !this.next();
  }

  private next(): { a: TileAt; key: string; sig: string } | null {
    for (const a of this.wanted) {
      const key = keyOf(a.t, a.i, a.j), sig = this.sigOf(a);
      if (this.tiles.get(key)?.sig === sig || this.failed.get(key) === sig) continue;
      let busy = false;
      for (const f of this.flying.values()) if (f.key === key && f.sig === sig) busy = true;
      if (!busy) return { a, key, sig };
    }
    return null;
  }

  private pump() {
    if (!this.ready || !this.world || this.gone) return;
    while (this.flying.size < (this.local ? 1 : FLIGHT)) {
      const n = this.next();
      if (!n) return;
      const id = this.nextId++, span = spanOf(n.a.t);
      const job: TileJob = { x0: this.world.box.x0 + n.a.i * span, y0: this.world.box.y0 + n.a.j * span, scale: TIERS[n.a.t], size: TILE, dpr: this.dpr };
      this.flying.set(id, { key: n.key, sig: n.sig });
      const page = this.local;
      if (page) void page.then((t) => requestAnimationFrame(() => this.landed(id, t.draw(job) as HTMLCanvasElement | null)));
      else this.tell({ id, job });
    }
  }

  private landed(id: number, pic: Pic | null) {
    const f = this.flying.get(id);
    this.flying.delete(id);
    if (!f || this.gone) {
      drop(pic);
      return;
    }
    if (pic) {
      drop(this.tiles.get(f.key)?.pic);
      this.tiles.set(f.key, { pic, sig: f.sig, used: ++this.clock });
      this.trim();
      this.changed();
    } else this.failed.set(f.key, f.sig);
    this.pump();
  }

  /** Lets go of the tiles not shown for longest. The coarsest step always stays: it stands in for any other. */
  private trim() {
    if (this.tiles.size <= MAX) return;
    const old = [...this.tiles].filter(([k]) => !k.startsWith('0:') && !k.startsWith('1:')).sort((a, b) => a[1].used - b[1].used);
    for (const [k, v] of old.slice(0, this.tiles.size - MAX)) {
      drop(v.pic);
      this.tiles.delete(k);
    }
  }

  destroy() {
    this.gone = true;
    this.worker?.terminate();
    for (const k of this.tiles.values()) drop(k.pic);
    this.tiles.clear();
  }
}

function drop(p: Pic | null | undefined) {
  if (!p) return;
  if ('close' in p) p.close();
  else p.width = p.height = 0;
}

// --- The pictures tiles are made from -----------------------------------------------------------

/** Pixels per map unit on the symbol sheet: sharp enough for the closest tiles. */
const SHEET_SCALE = 4;
/** The widest the sheet may be, in pixels. */
const SHEET_W = 2048;

type Sheet = { url: string; rects: Float32Array };

async function picture(url: string): Promise<HTMLImageElement> {
  const img = new Image();
  img.src = url;
  await img.decode();
  return img;
}

/** v0.39.8: a bitmap made from the file itself is unpacked off the page's thread; one made from an <img> froze it for about a second at every start. */
async function bitmapOf(url: string): Promise<ImageBitmap> {
  try {
    return await createImageBitmap(await (await fetch(url)).blob());
  } catch {
    return createImageBitmap(await picture(url));
  }
}

/** Measures each symbol's drawn box (in its own units) by putting them all, hidden, into the page for a moment. */
function measure(shapes: Map<string, string>, defs: string) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('width', '10');
  svg.setAttribute('height', '10');
  svg.style.cssText = 'position:fixed;left:-10000px;top:0;visibility:hidden;pointer-events:none';
  const list = [...shapes.values()].map((html) => html.replace(/^<g\b[^>]*>/, '').replace(/<\/g>\s*$/, ''));
  svg.innerHTML = `<defs>${defs}</defs>` + list.map((s) => `<g>${s}</g>`).join('');
  document.body.appendChild(svg);
  try {
    const gs = Array.from(svg.children).slice(1) as SVGGElement[];
    return list.map((inner, i) => {
      let b = { x: -20, y: -20, width: 40, height: 40 };
      try {
        const r = gs[i].getBBox();
        if (r.width || r.height) b = r;
      } catch {
        /* keep the default box */
      }
      // Soft glows spread past the shape's box; strokes a little.
      return { inner, x: b.x, y: b.y, w: b.width, h: b.height, pad: inner.includes('filter=') ? 16 : 3 };
    });
  } finally {
    svg.remove();
  }
}

/** Every kind of symbol drawn once on one sheet (kept on the device, so later visits skip drawing it). */
async function symbolSheet(shapes: Map<string, string>, defs: string): Promise<Sheet> {
  const S = SHEET_SCALE;
  const key = `sprites:${S}:${hashOf(defs + [...shapes].map(([k, v]) => k + v).join(''))}`;
  const n = shapes.size * 6;
  const rows = await kept<number[]>('data', key);
  let rects = Array.isArray(rows) && rows.length === n + 1 ? rows.slice(0, n) : null;
  let H = rects ? rows![n] : 0;
  let inner = '';
  if (!rects || !(await kept<Blob>('pics', key))) {
    rects = [];
    let cx = 0, cy = 0, rowH = 0;
    // Cells left to right, a new row when the row is full.
    for (const s of measure(shapes, defs)) {
      const cw = Math.ceil((s.w + s.pad * 2) * S) + 2, ch = Math.ceil((s.h + s.pad * 2) * S) + 2;
      if (cx + cw > SHEET_W) [cx, cy, rowH] = [0, cy + rowH, 0];
      // The kind's 0,0 sits this many pixels into its cell.
      const ax = (s.pad - s.x) * S + 1, ay = (s.pad - s.y) * S + 1;
      rects.push(cx, cy, cw, ch, ax, ay);
      inner += `<g transform="translate(${((cx + ax) / S).toFixed(3)} ${((cy + ay) / S).toFixed(3)})">${s.inner}</g>`;
      cx += cw;
      rowH = Math.max(rowH, ch);
    }
    H = cy + rowH;
    void keep('data', key, [...rects, H]);
  }
  const url = await bakeSvg(key, { x0: 0, y0: 0, w: SHEET_W / S, h: H / S }, `<defs>${defs}</defs>${inner}`, S);
  if (!url) throw new Error('no symbol sheet');
  return { url, rects: new Float32Array(rects) };
}

/** Collects everything the tiles are painted with. `ground` gives the baked paper, colour washes and grain. */
export async function tileAssets(shapes: Map<string, string>, defs: string, ground: () => Promise<(string | null)[]>, bitmaps: boolean): Promise<TileAssets | null> {
  try {
    const [sheet, urls] = await Promise.all([symbolSheet(shapes, defs), ground()]);
    const make = (u: string): Promise<HTMLImageElement | ImageBitmap> => (bitmaps ? bitmapOf(u) : picture(u));
    const [pic, paper, wash, grain] = await Promise.all([make(sheet.url), ...urls.map((u) => (u ? make(u).catch(() => null) : null))]);
    const [sheetW, sheetH] = 'naturalWidth' in pic! ? [pic.naturalWidth, pic.naturalHeight] : [pic!.width, pic!.height];
    return { sheet: pic!, sheetW, sheetH, rects: sheet.rects, sheetScale: SHEET_SCALE, paper, wash, grain };
  } catch {
    return null;
  }
}
