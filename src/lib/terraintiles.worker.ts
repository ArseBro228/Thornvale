// v0.26.4: draws the map's terrain pictures away from the page, so zooming and scrolling never wait for them.
// The page sends one sheet of every symbol (trees, hills, peaks...) drawn once, then asks for square tiles of the
// map: each is a list of symbols (which one, where, how big, mirrored or not) stamped from the sheet onto a canvas.

type Init = { sheet: ImageBitmap; rects: Float32Array; scale: number };
type Job = { id: number; w: number; h: number; scale: number; x0: number; y0: number; syms: Float32Array; type: string };

let sheet: ImageBitmap | null = null;
/** Per symbol kind: x, y, width, height of its cell on the sheet (pixels), then where its anchor is in the cell. */
let rects: Float32Array = new Float32Array(0);
/** Pixels per map unit on the sheet. */
let sheetScale = 4;

const ctx = self as unknown as { onmessage: ((e: MessageEvent) => void) | null; postMessage: (m: unknown) => void };

ctx.onmessage = async (e: MessageEvent<Init | Job>) => {
  const d = e.data;
  if ('sheet' in d) {
    sheet = d.sheet;
    rects = d.rects;
    sheetScale = d.scale;
    return;
  }
  const { id, w, h, scale, x0, y0, syms, type } = d;
  try {
    if (!sheet) throw new Error('no sheet');
    const canvas = new OffscreenCanvas(w, h);
    const g = canvas.getContext('2d');
    if (!g) throw new Error('no 2d');
    g.imageSmoothingEnabled = true;
    g.imageSmoothingQuality = 'high';
    const k = scale / sheetScale;
    for (let i = 0; i + 4 < syms.length; i += 5) {
      const r = syms[i] * 6;
      const sw = rects[r + 2], sh = rects[r + 3];
      if (!sw || !sh) continue;
      const sx = syms[i + 3] * k, sy = syms[i + 4] * k;
      g.setTransform(sx, 0, 0, sy, (syms[i + 1] - x0) * scale, (syms[i + 2] - y0) * scale);
      g.drawImage(sheet, rects[r], rects[r + 1], sw, sh, -rects[r + 4], -rects[r + 5], sw, sh);
    }
    const blob = await canvas.convertToBlob({ type, quality: 0.92 });
    ctx.postMessage({ id, blob });
  } catch (err) {
    ctx.postMessage({ id, blob: null, error: String(err) });
  }
};
