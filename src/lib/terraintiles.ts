// v0.26.4: the map's terrain (the ~28,000 little trees, hills, peaks and landmarks) as bitmap tiles drawn in a
// worker. Before, each square piece of the map was a small SVG picture: the page had to read (parse) every new
// piece on its own thread when it scrolled into view, and redraw all the vector symbols at every zoom step, which
// made zooming lag and new areas stutter. Now every kind of symbol is drawn once into one sheet, and a worker
// stamps tiles together from it: the page only shows finished pictures, which the browser scales for free.
//
// Everything here can fail quietly (old browsers without OffscreenCanvas or module workers): callers then keep the
// SVG pieces as before.

import { keep, kept } from './localstore';
import { hashOf } from './bake';

/** Pixels per map unit on the symbol sheet: sharp enough for the closest tile (3.2 px per unit) at symbol size 1.25. */
export const SHEET_SCALE = 4;
/** The widest the sheet may be, in pixels. */
const SHEET_W = 2048;

export function tilesSupported(): boolean {
  return typeof Worker !== 'undefined' && typeof OffscreenCanvas !== 'undefined' && typeof createImageBitmap !== 'undefined' && typeof document !== 'undefined';
}

let worker: Worker | null = null;
let ready: Promise<Map<string, number> | null> | null = null;
let readyKey = '';
let nextId = 1;
const waiting = new Map<number, (b: Blob | null) => void>();

type Measured = { k: string; inner: string; x: number; y: number; w: number; h: number; pad: number };

/** Measures each symbol's drawn box (in its own units) by putting them all, hidden, into the page for a moment. */
function measure(shapes: Map<string, string>, defs: string): Measured[] {
  const ns = 'http://www.w3.org/2000/svg';
  const svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('width', '10');
  svg.setAttribute('height', '10');
  svg.style.cssText = 'position:fixed;left:-10000px;top:0;visibility:hidden;pointer-events:none';
  const list = [...shapes].map(([k, html]) => ({ k, inner: html.replace(/^<g\b[^>]*>/, '').replace(/<\/g>\s*$/, '') }));
  svg.innerHTML = `<defs>${defs}</defs>` + list.map((s) => `<g>${s.inner}</g>`).join('');
  document.body.appendChild(svg);
  try {
    const gs = Array.from(svg.children).slice(1) as SVGGElement[];
    return list.map((s, i) => {
      let b = { x: -20, y: -20, width: 40, height: 40 };
      try {
        const r = gs[i].getBBox();
        if (r.width || r.height) b = r;
      } catch {
        /* keep the default box */
      }
      // Soft glows spread past the shape's box; strokes a little.
      const pad = s.inner.includes('filter=') ? 16 : 3;
      return { k: s.k, inner: s.inner, x: b.x, y: b.y, w: b.width, h: b.height, pad };
    });
  } finally {
    svg.remove();
  }
}

/**
 * Prepares the worker with a sheet of every symbol kind. `shapes` is the markup of each kind (`<g ...>...</g>`, drawn
 * around 0,0) and `defs` anything they refer to (the soft blur). Gives each kind's number for `drawTile`, or null
 * where this browser can't do it. The sheet is kept on the device, so later visits skip drawing it.
 */
export function initSprites(shapes: Map<string, string>, defs: string): Promise<Map<string, number> | null> {
  if (!tilesSupported() || !shapes.size) return Promise.resolve(null);
  const kinds = [...shapes.keys()];
  const key = `sprites:${SHEET_SCALE}:${hashOf(defs + kinds.map((k) => k + shapes.get(k)).join(''))}`;
  if (ready && readyKey === key) return ready;
  readyKey = key;
  ready = (async () => {
    try {
      const S = SHEET_SCALE;
      let rects: Float32Array | null = null;
      let bitmap: ImageBitmap | null = null;
      const [oldPic, oldRects] = await Promise.all([kept<Blob>('pics', key), kept<number[]>('data', key)]);
      if (oldPic instanceof Blob && oldPic.size && Array.isArray(oldRects) && oldRects.length === kinds.length * 6) {
        try {
          bitmap = await createImageBitmap(oldPic);
          rects = new Float32Array(oldRects);
        } catch {
          bitmap = null;
        }
      }
      if (!bitmap || !rects) {
        const m = measure(shapes, defs);
        // Shelf packing: cells left to right, a new row when the row is full.
        rects = new Float32Array(kinds.length * 6);
        let cx = 0, cy = 0, rowH = 0;
        const placed: string[] = [];
        m.forEach((s, i) => {
          const cw = Math.ceil((s.w + s.pad * 2) * S) + 2, ch = Math.ceil((s.h + s.pad * 2) * S) + 2;
          if (cx + cw > SHEET_W) {
            cx = 0;
            cy += rowH;
            rowH = 0;
          }
          // The kind's 0,0 sits this many pixels into its cell.
          const ax = (s.pad - s.x) * S + 1, ay = (s.pad - s.y) * S + 1;
          rects!.set([cx, cy, cw, ch, ax, ay], i * 6);
          placed.push(`<g transform="translate(${((cx + ax) / S).toFixed(3)} ${((cy + ay) / S).toFixed(3)})">${s.inner}</g>`);
          cx += cw;
          rowH = Math.max(rowH, ch);
        });
        const W = SHEET_W, H = Math.max(1, cy + rowH);
        const src = `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W / S} ${H / S}"><defs>${defs}</defs>${placed.join('')}</svg>`;
        const url = URL.createObjectURL(new Blob([src], { type: 'image/svg+xml' }));
        const canvas = document.createElement('canvas');
        try {
          const img = new Image();
          img.src = url;
          await img.decode();
          canvas.width = W;
          canvas.height = H;
          const g = canvas.getContext('2d');
          if (!g) return null;
          g.drawImage(img, 0, 0, W, H);
          bitmap = await createImageBitmap(canvas);
          const r = Array.from(rects);
          canvas.toBlob((b) => {
            if (b) void keep('pics', key, b).then(() => keep('data', key, r));
            canvas.width = canvas.height = 0;
          }, 'image/png');
        } finally {
          URL.revokeObjectURL(url);
        }
      }
      worker?.terminate();
      const w = new Worker(new URL('./terraintiles.worker.ts', import.meta.url), { type: 'module' });
      w.onmessage = (e: MessageEvent<{ id: number; blob: Blob | null }>) => {
        const f = waiting.get(e.data.id);
        waiting.delete(e.data.id);
        f?.(e.data.blob);
      };
      w.onerror = () => {
        for (const f of waiting.values()) f(null);
        waiting.clear();
      };
      w.postMessage({ sheet: bitmap, rects, scale: S }, [bitmap]);
      worker = w;
      return new Map(kinds.map((k, i) => [k, i]));
    } catch {
      return null;
    }
  })();
  return ready;
}

/**
 * One tile: `syms` holds five numbers per symbol (kind number, x, y, x scale (negative = mirrored), y scale) in map
 * units, in drawing order. The tile shows the map from x0,y0 at `scale` pixels per unit and is w x h pixels.
 */
export function drawTile(x0: number, y0: number, w: number, h: number, scale: number, syms: Float32Array): Promise<Blob | null> {
  const wk = worker;
  if (!wk) return Promise.resolve(null);
  const id = nextId++;
  return new Promise((res) => {
    waiting.set(id, res);
    wk.postMessage({ id, w, h, scale, x0, y0, syms, type: 'image/webp' }, [syms.buffer]);
  });
}
