// v0.34.1: the map's tiles are drawn here, away from the page (see maptiledraw.ts for the drawing itself), and the shapes of the world are
// worked out here (mapshapes.ts).
import { Tiler, type TileAssets, type TileInk, type TileJob } from './maptiledraw';
import { answer, type Wish } from './mapshapes';

export type ToWorker = { assets: TileAssets } | { ink: TileInk } | { id: number; job: TileJob } | { id: number; wish: Wish };
export type FromWorker = { id: number; bitmap: ImageBitmap | null } | { id: number; got: unknown };

const ctx = self as unknown as { onmessage: ((e: MessageEvent<ToWorker>) => void) | null; postMessage: (m: FromWorker, t?: Transferable[]) => void };
const tiler = new Tiler((w, h) => new OffscreenCanvas(w, h));

ctx.onmessage = (e) => {
  const d = e.data;
  if ('assets' in d) tiler.setAssets(d.assets);
  else if ('ink' in d) tiler.setInk(d.ink);
  // An answer of null (something went wrong here) makes the page work it out itself.
  else if ('wish' in d) void answer(d.wish, tiler).catch(() => null).then((got) => ctx.postMessage({ id: d.id, got }));
  else {
    let bitmap: ImageBitmap | null = null;
    try {
      bitmap = (tiler.draw(d.job) as OffscreenCanvas | null)?.transferToImageBitmap() ?? null;
    } catch {
      /* answered with nothing: the page keeps showing what it has */
    }
    ctx.postMessage({ id: d.id, bitmap }, bitmap ? [bitmap] : []);
  }
};
