// v0.34.1: the soft layers under everything on the map's tiles (maptiledraw.ts): the paper, the lands' colour washes and the grain, baked
// into small bitmaps once and kept on the device.
import { bakeSvg, hashOf } from './bake';
import { GRAIN, washKey, type Lay } from './maplay';
import type { TileAssets } from './maptiledraw';
import { tileAssets } from './maptiles';

/** The vellum, a warm umber-grey: darker than fresh parchment so the gold and the painted icons stand out on it. */
const PAPER = '#a8916a';
const SOFT = '<filter id="tv-soft" x="-1" y="-2" width="3" height="5"><feGaussianBlur stdDeviation="5"/></filter>';

/** `wash` draws the lands' colours as SVG (washOf in mapshapes.ts). It is only asked when they are not kept yet. */
export function bakedAssets(shapes: Map<string, string>, lay: Lay, outlinePath: string, wash: () => Promise<Blob>): Promise<TileAssets | null> {
  const b = lay.box;
  /** Pixels per map unit: these layers are soft, so a coarse bitmap looks the same. */
  const sc = Math.min(0.32, 2400 / Math.max(b.w, b.h));
  const paper =
    `<defs><filter id="p" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.011" numOctaves="4" seed="7"/>` +
    `<feColorMatrix values="0 0 0 0 0.22  0 0 0 0 0.15  0 0 0 0 0.07  0 0 0 0.85 -0.18"/></filter><clipPath id="c"><path d="${outlinePath}"/></clipPath></defs>` +
    `<path d="${outlinePath}" fill="${PAPER}"/><g clip-path="url(#c)"><rect x="${b.x0}" y="${b.y0}" width="${b.w}" height="${b.h}" filter="url(#p)"/></g>`;
  const grain =
    `<filter id="g" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="3" stitchTiles="stitch"/>` +
    `<feColorMatrix values="0 0 0 0 0.16  0 0 0 0 0.11  0 0 0 0 0.06  0 0 0 0.3 0"/></filter><rect width="${GRAIN}" height="${GRAIN}" filter="url(#g)"/>`;
  return tileAssets(shapes, SOFT, () => Promise.all([
    bakeSvg('paper3:' + hashOf(paper) + sc, b, paper, sc, 'image/webp'),
    bakeSvg('wash5:' + washKey(lay) + sc, b, wash, sc, 'image/webp'),
    bakeSvg('grain:2', { x0: 0, y0: 0, w: GRAIN, h: GRAIN }, grain, 2),
  ]), typeof createImageBitmap !== 'undefined');
}
