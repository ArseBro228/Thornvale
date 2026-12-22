// v0.34.1: the map's tiles are drawn here, away from the page (see maptiledraw.ts for the drawing itself).
import { Tiler, type TileAssets, type TileInk, type TileJob, type TileWorld } from './maptiledraw';

export type ToWorker = { assets: TileAssets } | { world: TileWorld } | { ink: TileInk } | { id: number; job: TileJob };
export type FromWorker = { id: number; bitmap: ImageBitmap | null };

const ctx = self as unknown as { onmessage: ((e: MessageEvent<ToWorker>) => void) | null; postMessage: (m: FromWorker, t?: Transferable[]) => void };
const tiler = new Tiler((w, h) => new OffscreenCanvas(w, h));

ctx.onmessage = (e) => {
  const d = e.data;
  if ('assets' in d) tiler.setAssets(d.assets);
  else if ('world' in d) tiler.setWorld(d.world);
  else if ('ink' in d) tiler.setInk(d.ink);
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
