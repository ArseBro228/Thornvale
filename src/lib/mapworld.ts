// v0.34.1: the soft layers under everything on the map's tiles (maptiledraw.ts): the paper, the lands' colour washes and the grain, baked
// into small bitmaps once and kept on the device.
import { bakeSvg, hashOf } from './bake';
import { GRAIN, washKey, type Lay } from './maplay';
import type { TileAssets } from './maptiledraw';
import { tileAssets } from './maptiles';

/** The vellum, brown with smoke and age, so that the gold, the names and the painted icons stand out on it. */
const PAPER = '#5e4e37';
const SOFT = '<filter id="tv-soft" x="-1" y="-2" width="3" height="5"><feGaussianBlur stdDeviation="5"/></filter>';

// v0.45.4: hills and hollows in a low light from the north-west, and the tooth of the paper. Laid over the colours, not painted with them.
const GROUND =
  `<filter id="r" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB"><feTurbulence type="fractalNoise" baseFrequency="0.0088" numOctaves="4" seed="11" stitchTiles="stitch"/>` +
  `<feDiffuseLighting surfaceScale="17" diffuseConstant="1.0" lighting-color="#fff"><feDistantLight azimuth="225" elevation="40"/></feDiffuseLighting>` +
  `<feColorMatrix values="1.25 0 0 0 -0.3  1.25 0 0 0 -0.32  1.25 0 0 0 -0.35  0 0 0 0 1"/></filter><rect width="${GRAIN}" height="${GRAIN}" filter="url(#r)"/>`;
export const relief = () => bakeSvg('relief:2', { x0: 0, y0: 0, w: GRAIN, h: GRAIN }, GROUND, 1, 'image/webp');

/** `wash` draws the lands' colours as SVG (washOf in mapshapes.ts). It is only asked when they are not kept yet. */
export function bakedAssets(shapes: Map<string, string>, lay: Lay, outlinePath: string, wash: () => Promise<Blob>): Promise<TileAssets | null> {
  const b = lay.box;
  /** Pixels per map unit: these layers are soft, so a coarse bitmap looks the same. */
  const sc = Math.min(0.32, 2400 / Math.max(b.w, b.h));
  const paper =
    `<defs><filter id="p" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.011" numOctaves="4" seed="7"/>` +
    `<feColorMatrix values="0 0 0 0 0.22  0 0 0 0 0.15  0 0 0 0 0.07  0 0 0 0.85 -0.18"/></filter><clipPath id="c"><path d="${outlinePath}"/></clipPath></defs>` +
    `<path d="${outlinePath}" fill="${PAPER}"/><g clip-path="url(#c)"><rect x="${b.x0}" y="${b.y0}" width="${b.w}" height="${b.h}" filter="url(#p)"/></g>`;
  return tileAssets(shapes, SOFT, () => Promise.all([
    bakeSvg('paper4:' + hashOf(paper) + sc, b, paper, sc, 'image/webp'),
    bakeSvg('wash6:' + washKey(lay) + sc, b, wash, sc, 'image/webp'),
    relief(),
  ]), typeof createImageBitmap !== 'undefined');
}
