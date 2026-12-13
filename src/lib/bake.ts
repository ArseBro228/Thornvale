// v0.21.0: bake costly, blurry SVG layers of the map (paper noise, colour washes) into bitmaps once.
// SVG filters such as feTurbulence and feGaussianBlur over the whole 6,000+ pixel map were rasterised again on
// every zoom step and every repaint, which made the map crawl. A bitmap of the same picture is just scaled.

/** Bitmaps made this session, by key (the same world gives the same pictures, so a second map opens at once). */
const cache = new Map<string, Promise<string | null>>();

const idle = () =>
  new Promise<void>((res) => {
    const ric = (globalThis as { requestIdleCallback?: (f: () => void, o?: { timeout: number }) => number }).requestIdleCallback;
    if (ric) ric(() => res(), { timeout: 200 });
    else setTimeout(res, 16);
  });

/**
 * Draws `inner` (SVG markup in the map's own coordinates) into a bitmap `scale` pixels per map unit and returns
 * an object URL of it, or null if the browser can't. Drawn in horizontal strips with a pause between them, so a
 * slow phone never freezes for long.
 */
export function bakeSvg(
  key: string,
  box: { x0: number; y0: number; w: number; h: number },
  inner: string,
  scale: number,
): Promise<string | null> {
  const hit = cache.get(key);
  if (hit) return hit;
  const job = (async () => {
    if (typeof document === 'undefined') return null;
    const W = Math.max(1, Math.round(box.w * scale)), H = Math.max(1, Math.round(box.h * scale));
    const src = `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="${box.x0} ${box.y0} ${box.w} ${box.h}" width="${W}" height="${H}" preserveAspectRatio="none">${inner}</svg>`;
    const url = URL.createObjectURL(new Blob([src], { type: 'image/svg+xml' }));
    try {
      const img = new Image();
      img.src = url;
      await img.decode();
      const canvas = document.createElement('canvas');
      canvas.width = W;
      canvas.height = H;
      const g = canvas.getContext('2d');
      if (!g) return null;
      const strip = 256;
      for (let y = 0; y < H; y += strip) {
        await idle();
        const h = Math.min(strip, H - y);
        g.drawImage(img, 0, y, W, h, 0, y, W, h);
      }
      const blob = await new Promise<Blob | null>((res) => canvas.toBlob(res, 'image/png'));
      canvas.width = canvas.height = 0;
      return blob ? URL.createObjectURL(blob) : null;
    } catch {
      return null;
    } finally {
      URL.revokeObjectURL(url);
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
