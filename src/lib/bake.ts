// v0.21.0: bake costly, blurry SVG layers of the map (paper noise, colour washes) into bitmaps once.
// v0.22.4: the bitmaps are also kept on the device (see localstore.ts), so the next visit draws none of them again.
// SVG filters such as feTurbulence and feGaussianBlur over the whole 6,000+ pixel map were rasterised again on
// every zoom step and every repaint, which made the map crawl. A bitmap of the same picture is just scaled.

import { keep, kept } from './localstore';

/** Bitmaps made this session, by key (the same world gives the same pictures, so a second map opens at once). */
const cache = new Map<string, Promise<string | null>>();

/** A short pause that lets the browser draw a frame and answer a tap before the next piece of work. */
const idle = () =>
  new Promise<void>((res) => {
    const ric = (globalThis as { requestIdleCallback?: (f: () => void, o?: { timeout: number }) => number }).requestIdleCallback;
    if (ric) ric(() => res(), { timeout: 50 });
    else setTimeout(res, 16);
  });

type Box = { x0: number; y0: number; w: number; h: number };

/**
 * Draws `inner` (SVG markup in the map's own coordinates) into a bitmap `scale` pixels per map unit and returns
 * an object URL of it, or null if the browser can't. `key` must change whenever the picture would (put a hash of
 * the markup in it): a picture already kept on this device under the same key is used as it is.
 *
 * The markup can also be given in parts, each with its own box inside `box` (v0.22.4): the parts are drawn one
 * after another with a pause between them, so a big picture is many short jobs and a slow phone never freezes for
 * long. One part is drawn in horizontal strips for the same reason.
 */
export function bakeSvg(
  key: string,
  box: Box,
  inner: string | (() => { box: Box; inner: string }[]),
  scale: number,
  type: 'image/png' | 'image/webp' = 'image/png',
): Promise<string | null> {
  const hit = cache.get(key);
  if (hit) return hit;
  const job = (async () => {
    if (typeof document === 'undefined') return null;
    const old = await kept<Blob>('pics', key);
    if (old instanceof Blob && old.size) return URL.createObjectURL(old);
    const W = Math.max(1, Math.round(box.w * scale)), H = Math.max(1, Math.round(box.h * scale));
    const canvas = document.createElement('canvas');
    canvas.width = W;
    canvas.height = H;
    const g = canvas.getContext('2d');
    if (!g) return null;
    try {
      for (const part of typeof inner === 'string' ? [{ box, inner }] : inner()) {
        if (!part.inner) continue;
        const b = part.box;
        const x = Math.round((b.x0 - box.x0) * scale), y = Math.round((b.y0 - box.y0) * scale);
        const w = Math.max(1, Math.round(b.w * scale)), h = Math.max(1, Math.round(b.h * scale));
        const src = `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="${b.x0} ${b.y0} ${b.w} ${b.h}" width="${w}" height="${h}" preserveAspectRatio="none">${part.inner}</svg>`;
        const url = URL.createObjectURL(new Blob([src], { type: 'image/svg+xml' }));
        try {
          const img = new Image();
          img.src = url;
          await img.decode();
          const strip = 256;
          for (let sy = 0; sy < h; sy += strip) {
            await idle();
            const sh = Math.min(strip, h - sy);
            g.drawImage(img, 0, sy, w, sh, x, y + sy, w, sh);
          }
        } finally {
          URL.revokeObjectURL(url);
        }
      }
      const blob = await new Promise<Blob | null>((res) => canvas.toBlob(res, type, 0.85));
      if (!blob) return null;
      void keep('pics', key, blob);
      return URL.createObjectURL(blob);
    } catch {
      return null;
    } finally {
      canvas.width = canvas.height = 0;
    }
  })();
  cache.set(key, job);
  return job;
}

/** A cheap stable hash of a long string, for cache keys. */
export function hashOf(s: string): string {
  let h = 2166136261 >>> 0;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619) >>> 0;
  return `${s.length.toString(36)}-${h.toString(36)}`;
}
