// v0.43.6: pistols, muskets and blunderbusses: the plain drawing of each and one for every shape (lib/artkit.ts has the tools).
// Each stands with its muzzle up; the stock is wood (w), the metal is b, the temper t.
import { band, box, disc, f, gem, l, wrap, type Picture, type Stroke } from './artkit';

const pic = (tilt: number, ...shapes: Stroke[][]): (() => Picture) => () => ({ tilt, shapes: shapes.flat() });

/** A straight barrel, lit from the left. */
const barrel = (x: number, y0: number, y1: number, r: number): Stroke[] => [f('b', box(x - r, y0, 2 * r, y1 - y0, 5)), f('b-', box(x + r * 0.15, y0 + 2, r * 0.78, y1 - y0 - 4, 3)), f('b+', box(x - r * 0.75, y0 + 5, r * 0.32, y1 - y0 - 10, 2))];
/** The flint lock on the side of the stock: plate, cock and pin. */
const lock = (x: number, y: number): Stroke[] => [f('b', `M${x} ${y}Q${x + 38} ${y + 4} ${x + 34} ${y + 38}Q${x + 26} ${y + 58} ${x + 2} ${y + 50}Z`), f('b-', `M${x + 24} ${y + 8}Q${x + 42} ${y - 18} ${x + 62} ${y - 8}L${x + 56} ${y + 6}Q${x + 44} ${y} ${x + 36} ${y + 22}Z`), ...gem(x + 14, y + 28, 8)];
const guardAt = (x: number, y: number): Stroke[] => [l('t', 7, `M${x} ${y}Q${x - 28} ${y + 28} ${x + 6} ${y + 42}Q${x + 24} ${y + 50} ${x + 36} ${y + 38}`), l('b', 5, `M${x + 8} ${y + 4}Q${x + 2} ${y + 20} ${x + 12} ${y + 28}`)];
/** The bent grip of a pistol, its butt cap and the binding where the hand goes. */
const grip = (y: number): Stroke[] => [
  f('w', `M184 ${y}H226Q236 ${y + 48} 270 ${y + 82}Q296 ${y + 108} 282 ${y + 132}Q262 ${y + 156} 236 ${y + 134}Q198 ${y + 94} 184 ${y + 34}Z`),
  f('w-', `M214 ${y + 2}H226Q236 ${y + 48} 270 ${y + 82}Q296 ${y + 108} 282 ${y + 132}Q272 ${y + 144} 260 ${y + 144}Q278 ${y + 116} 252 ${y + 90}Q224 ${y + 60} 214 ${y + 2}Z`),
  ...wrap(238, y + 62, y + 106, 22), f('t', `M236 ${y + 134}Q262 ${y + 156} 282 ${y + 132}L292 ${y + 142}Q268 ${y + 172} 228 ${y + 144}Z`),
];
/** The long stock of a musket or a blunderbuss, from its top down to the butt plate. */
const stock = (top: number, r: number): Stroke[] => [
  f('w', `M${200 - r} ${top}H${200 + r}L${200 + r + 4} 262Q${200 + r + 6} 292 246 318L272 384Q238 400 200 394L184 318Q${200 - r - 2} 296 ${200 - r} 262Z`),
  f('w-', `M206 ${top}H${200 + r}L${200 + r + 4} 262Q${200 + r + 6} 292 246 318L272 384Q256 392 238 394L214 318Q206 296 206 262Z`),
  f('t', 'M196 385Q238 398 276 379L279 390Q240 408 196 397Z'),
];
/** The mouth of a wide barrel: dark, with a ring round it. */
const mouth = (y: number, r: number): Stroke[] => [f('k', `M${200 - r} ${y}Q200 ${y - 20} ${200 + r} ${y}Q200 ${y + 20} ${200 - r} ${y}Z`), l('t', 9, `M${200 - r - 6} ${y}Q200 ${y - 28} ${200 + r + 6} ${y}`)];
/** A barrel that opens like a bell from y1 up to y0; w: half of the mouth, r: half of the narrow end. */
const bell = (y0: number, y1: number, w: number, r: number): Stroke[] => [
  f('b', `M${200 - w} ${y0}H${200 + w}Q${200 + r + 6} ${y0 + 28} ${200 + r} ${y0 + 72}L${200 + r - 4} ${y1}H${200 - r + 4}L${200 - r} ${y0 + 72}Q${200 - r - 6} ${y0 + 28} ${200 - w} ${y0}Z`),
  f('b-', `M200 ${y0}H${200 + w}Q${200 + r + 6} ${y0 + 28} ${200 + r} ${y0 + 72}L${200 + r - 4} ${y1}H200Z`),
  f('b+', `M${200 - w} ${y0}Q${200 - r - 6} ${y0 + 28} ${200 - r} ${y0 + 72}L${200 - r + 4} ${y1}H${200 - r + 14}L${200 - r + 10} ${y0 + 72}Q${200 - r + 2} ${y0 + 30} ${200 - w + 16} ${y0 + 2}Z`),
];
const trigger = (): Stroke[] => guardAt(188, 290);
const hand = (): Stroke[] => wrap(214, 312, 356, 20);

export const PISTOL = pic(38, barrel(200, 46, 236, 20), band(200, 38, 24, 16), band(200, 150, 22, 10), [f('w', 'M178 190H222L228 262H184Z')], grip(232), lock(214, 184), guardAt(192, 262));
export const MUSKET = pic(36, stock(118, 26), barrel(200, 8, 268, 13), band(200, 8, 16, 14), band(200, 120, 28, 12), band(200, 190, 28, 10), [l('w-', 5, 'M168 34V128'), l('t', 7, 'M168 24v14')], lock(210, 232), trigger(), hand());
export const BLUNDERBUSS = pic(36, stock(196, 22), bell(30, 240, 60, 22), mouth(30, 54), band(200, 108, 26, 14), band(200, 194, 23, 10), lock(210, 228), trigger(), hand());

export const GUN_PICTURES: Record<string, () => Picture> = {
  // ---- pistols
  duelling: pic(38, barrel(200, 18, 236, 13), band(200, 12, 17, 12), [f('t', 'M196 12L200 -2L204 12Z'), f('w', 'M184 160H216L224 262H186Z')], band(200, 160, 19, 8), grip(232), lock(212, 184), guardAt(192, 262)),
  wheellock: pic(38, barrel(200, 46, 236, 19), band(200, 38, 23, 16), [f('w', 'M178 180H222L228 262H184Z'), f('b', disc(246, 214, 36)), f('b-', 'M246 178a36 36 0 0 1 0 72z'), l('t', 6, disc(246, 214, 26))],
    Array.from({ length: 8 }, (_, i) => l('t', 4, `M246 214L${Math.round(246 + 22 * Math.cos((i * Math.PI) / 4))} ${Math.round(214 + 22 * Math.sin((i * Math.PI) / 4))}`)), grip(232), [f('b', disc(264, 392, 24)), f('b-', 'M264 368a24 24 0 0 1 0 48z'), l('t', 5, disc(264, 392, 14))], guardAt(192, 262)),
  pepperbox: pic(38, barrel(168, 60, 214, 15), barrel(232, 60, 214, 15), barrel(200, 50, 214, 17), [...[[168, 60], [200, 50], [232, 60]].map(([x, y]) => f('k', disc(x, y, 9)))], band(200, 118, 50, 14), band(200, 190, 50, 14), [f('b--', box(172, 212, 56, 26, 6)), f('w', 'M180 232H228L232 262H184Z')], grip(236), lock(218, 214), guardAt(192, 262)),
  // ---- muskets
  carbine: pic(36, stock(132, 25), barrel(200, 56, 268, 15), band(200, 52, 19, 15), band(200, 132, 29, 12), band(200, 200, 28, 10), [l('t', 6, disc(160, 236, 13)), l('t', 5, 'M172 236H184')], lock(210, 232), trigger(), hand()),
  longmusket: pic(36, stock(108, 24), barrel(200, -18, 268, 11), band(200, -4, 14, 10), [f('b', 'M212 20L226 -34L232 26L214 44Z'), f('b+', 'M212 20L226 -34L220 24Z'), f('b--', box(195, 60, 10, 14, 2))], band(200, 70, 15, 8), band(200, 130, 26, 12), band(200, 196, 26, 10), [f('t', box(214, 214, 22, 14, 3))], lock(210, 232), trigger(), hand()),
  handcannon: pic(36, stock(196, 17), barrel(200, 44, 236, 40), mouth(44, 34), band(200, 62, 46, 18), band(200, 130, 46, 14), band(200, 214, 46, 18), [l('c', 4, 'M240 232Q290 214 284 262'), f('t', disc(284, 266, 8)), ...gem(200, 172, 14)], trigger(), wrap(214, 300, 372, 22)),
  // ---- blunderbusses
  dragongun: pic(36, stock(196, 22), bell(52, 240, 52, 22), [
    f('b', 'M148 52Q120 10 152 -8L164 26L182 6L192 34L208 34L218 6L236 26L248 -8Q280 10 252 52Q228 68 200 62Q172 68 148 52Z'), f('b-', 'M200 62Q228 68 252 52Q280 10 248 -8L236 26L218 6L208 34H200Z'), f('k', 'M166 46Q200 30 234 46Q200 66 166 46Z'),
    ...[176, 192, 208, 224].map((x) => f('c', `M${x - 6} 40L${x} 56L${x + 6} 40Z`)), f('t', disc(168, 84, 9)), f('t', disc(232, 84, 9)), f('k', disc(168, 84, 4)), f('k', disc(232, 84, 4))], band(200, 120, 27, 14), band(200, 194, 23, 10), lock(210, 228), trigger(), hand()),
  scattergun: pic(36, stock(188, 30), [...[-1, 1].flatMap((s) => [f('b', `M${200 + s * 4} 34H${200 + s * 46}L${200 + s * 30} 120L${200 + s * 28} 240H${200 + s * 4}Z`), f(s < 0 ? 'b+' : 'b-', `M${200 + s * 34} 40H${200 + s * 44}L${200 + s * 28} 120L${200 + s * 26} 232H${200 + s * 18}L${200 + s * 20} 118Z`), f('k', `M${200 + s * 6} 34Q${200 + s * 25} 20 ${200 + s * 44} 34Q${200 + s * 25} 48 ${200 + s * 6} 34Z`), l('t', 7, `M${200 + s * 4} 34Q${200 + s * 25} 14 ${200 + s * 48} 34`)])], band(200, 126, 33, 14), band(200, 208, 31, 12), lock(216, 228), trigger(), hand()),
  boardinggun: pic(36, stock(196, 22), [f('b--', 'M170 120Q96 128 78 66Q108 98 172 92Z'), f('b+', 'M78 66Q108 98 172 92L170 100Q104 108 78 66Z')], bell(52, 240, 74, 22), mouth(52, 68), band(200, 122, 28, 16), band(200, 194, 23, 10), [l('t', 4, 'M216 138Q262 176 226 212')], lock(210, 228), trigger(), hand()),
};
