// v0.38.0 (from forgeart.ts): the tools the drawings of gear are made with (forgeart.ts, shapeart.ts).
// A picture is a list of strokes with a color role each: b body, t temper, w shaft or grip, k dark, c cord and paper.
// "+" is the lit side, "-" the shaded one. ForgeArt.svelte turns the roles into colors. The canvas is 400 by 400.
export type Role = 'b' | 'b+' | 'b-' | 'b--' | 't' | 't+' | 't-' | 'w' | 'w+' | 'w-' | 'k' | 'c' | 'c-';
export interface Stroke { d: string; fill?: Role; line?: Role; width?: number; turn?: string }
export interface Picture { tilt: number; shapes: Stroke[]; /** x, y, scale: brings a big drawing back onto the canvas */ fit?: [number, number, number] }

export const f = (fill: Role, d: string, turn?: string): Stroke => ({ d, fill, turn });
export const l = (line: Role, width: number, d: string): Stroke => ({ d, line, width });
export const square = (x: number, y: number, w: number, h: number) => ['M' + x, y + 'h' + w + 'v' + h + 'h' + -w + 'z'].join(' ');
export const rounded = (x: number, y: number, w: number, h: number, r: number) => { const q = (dx: number, dy: number) => ['a' + r, r, 0, 0, 1, dx, dy].join(' '); return ['M' + (x + r), y + 'h' + (w - 2 * r) + q(r, r) + 'v' + (h - 2 * r) + q(-r, r) + 'h' + (2 * r - w) + q(-r, -r) + 'v' + (2 * r - h) + q(r, -r) + 'z'].join(' '); };
export const box = (x: number, y: number, w: number, h: number, r = 0) => (r ? rounded(x, y, w, h, r) : square(x, y, w, h));
export const disc = (x: number, y: number, r: number) => `M${x - r} ${y}a${r} ${r} 0 1 0 ${2 * r} 0a${r} ${r} 0 1 0 ${-2 * r} 0z`;

/** A round pole or grip, lit from the left. */
export const pole = (x: number, y0: number, y1: number, r = 7, m: 'w' | 'b' = 'w'): Stroke[] => [
  f(m, box(x - r, y0, 2 * r, y1 - y0, Math.min(r, 6))), f(`${m}-` as Role, box(x + r * 0.2, y0 + 3, r * 0.8, y1 - y0 - 6)), f(`${m}+` as Role, box(x - r * 0.7, y0 + 4, r * 0.4, y1 - y0 - 8)),
];
export const band = (x: number, y: number, r: number, h = 12): Stroke[] => [f('t', box(x - r, y, 2 * r, h, 3)), f('t-', box(x + r * 0.15, y + 1, r * 0.8, h - 2)), f('t+', box(x - r * 0.75, y + 2, r * 0.35, h - 4))];
export const wrap = (x: number, y0: number, y1: number, r = 9): Stroke[] => {
  const out: Stroke[] = [];
  for (let y = y0; y < y1; y += 15) out.push(l('t', 4, `M${x - r} ${y + 7}l${2 * r} -8`));
  return out;
};
export const gem = (x: number, y: number, r: number): Stroke[] => [f('k', `M${x} ${y - r - 3}L${x + r} ${y}L${x} ${y + r + 3}L${x - r} ${y}Z`), f('t', `M${x} ${y - r}L${x + r * 0.75} ${y}L${x} ${y + r}L${x - r * 0.75} ${y}Z`), f('t+', `M${x} ${y - r}L${x - r * 0.75} ${y}H${x}Z`)];
/** A straight blade with the temper in its fuller. */
export const blade = (x: number, w: number, y0: number, y1: number, tip = 44): Stroke[] => [
  f('b', `M${x - w} ${y1}V${y0 + tip}L${x} ${y0}L${x + w} ${y0 + tip}V${y1}Z`), f('b-', `M${x} ${y0}L${x + w} ${y0 + tip}V${y1}H${x}Z`),
  f('b+', `M${x - w} ${y1}V${y0 + tip}L${x} ${y0}L${x - w * 0.68} ${y0 + tip + 3}V${y1}Z`),
  f('t', `M${x - w * 0.3} ${y1 - 6}V${y0 + tip + 16}L${x} ${y0 + tip - 6}L${x + w * 0.3} ${y0 + tip + 16}V${y1 - 6}Z`), f('t-', `M${x} ${y0 + tip - 6}L${x + w * 0.3} ${y0 + tip + 16}V${y1 - 6}H${x}Z`),
];
export const guard = (x: number, w: number, y: number): Stroke[] => [
  f('b-', `M${x - w} ${y}Q${x} ${y - 16} ${x + w} ${y}L${x + w + 4} ${y + 18}Q${x} ${y + 6} ${x - w - 4} ${y + 18}Z`), f('b+', `M${x - w} ${y}Q${x} ${y - 16} ${x + w} ${y}L${x + w + 1} ${y + 5}Q${x} ${y - 10} ${x - w - 1} ${y + 5}Z`),
];
export const pommel = (x: number, y: number, r: number): Stroke[] => [f('b-', disc(x, y, r)), l('b+', 3, `M${x - r * 0.65} ${y - r * 0.4}a${r * 0.8} ${r * 0.8} 0 0 1 ${r} -${r * 0.3}`)];
export const flip = (s: Stroke[], turn: string): Stroke[] => s.map((x) => ({ ...x, turn }));

type At = [number, number];
const num = (x: number) => String(Math.round(x * 10) / 10);
const poly = (p: At[]) => `M${p.map(([x, y]) => `${num(x)} ${num(y)}`).join('L')}`;
/** Points along a smooth line through the ones given (Catmull-Rom); every number of a point is smoothed, so a width goes along. */
export function smooth(pts: number[][], steps = 7): number[][] {
  const out: number[][] = [];
  for (let i = 0; i < pts.length - 1; i++) {
    const [p, a, b, q] = [pts[Math.max(0, i - 1)], pts[i], pts[i + 1], pts[Math.min(pts.length - 1, i + 2)]];
    for (let s = 0; s < steps; s++) {
      const t = s / steps;
      out.push(a.map((_, k) => 0.5 * (2 * a[k] + (b[k] - p[k]) * t + (2 * p[k] - 5 * a[k] + 4 * b[k] - q[k]) * t * t + (3 * a[k] - p[k] - 3 * b[k] + q[k]) * t ** 3)));
    }
  }
  out.push(pts[pts.length - 1]);
  return out;
}
/** A smooth open line. */
export const through = (pts: At[]): string => poly(smooth(pts) as At[]);
/** A curved blade, horn or branch: a line of points with half a width each. It is lit on its left (going along the points). */
export function sweep(pts: [number, number, number][], m: 'b' | 't' | 'w' | 'c' = 'b'): Stroke[] {
  const s = smooth(pts);
  const side = (k: number) => s.map(([x, y, w], i): At => {
    const a = s[Math.max(0, i - 1)], b = s[Math.min(s.length - 1, i + 1)], dx = b[0] - a[0], dy = b[1] - a[1], d = Math.hypot(dx, dy) || 1, h = Math.max(0, w) * k;
    return [x + (dy / d) * h, y - (dx / d) * h];
  });
  const L = side(1), R = side(-1), closed = (p: At[], q: At[]) => `${poly([...p, ...[...q].reverse()])}Z`;
  return [f(m, closed(L, R)), f(`${m}-` as Role, closed(side(0), R)), ...(m === 'c' ? [] : [f(`${m}+` as Role, closed(L, side(0.55)))])];
}
/** The same on both sides of x: the right half is given from top to bottom, as distances from x. */
export function sym(x: number, half: At[], round = false, m: 'b' | 't' | 'w' = 'b'): Stroke[] {
  const h = (round ? smooth(half) : half) as At[], at = (k: number) => h.map(([dx, y]): At => [x + dx * k, y]);
  return [f(m, `${poly([...at(1), ...at(-1).reverse()])}Z`), f(`${m}-` as Role, `${poly([...at(1), ...at(0).reverse()])}Z`), f(`${m}+` as Role, `${poly([...at(-1), ...at(-0.76).reverse()])}Z`)];
}
/** The head of an axe on one side of a shaft: dir 1 to the right, -1 to the left; w how far, h how tall its edge is. */
export function axe(x: number, y: number, dir: 1 | -1, w: number, h: number): Stroke[] {
  const X = (k: number) => num(x + dir * k), e = h / 2;
  const edge = `L${X(w)} ${num(y - e)}Q${X(w + h * 0.24)} ${y} ${X(w)} ${num(y + e)}`;
  return [f('b', `M${X(4)} ${num(y - e * 0.5)}Q${X(w * 0.55)} ${num(y - e * 0.5)} ${X(w)} ${num(y - e)}${edge.slice(edge.indexOf('Q'))}Q${X(w * 0.55)} ${num(y + e * 0.5)} ${X(4)} ${num(y + e * 0.5)}Z`),
    f(dir > 0 ? 'b-' : 'b--', `M${X(4)} ${y}H${X(w + h * 0.1)}Q${X(w + h * 0.1)} ${num(y + e * 0.6)} ${X(w)} ${num(y + e)}Q${X(w * 0.55)} ${num(y + e * 0.5)} ${X(4)} ${num(y + e * 0.5)}Z`),
    f('b+', `M${X(w)} ${num(y - e)}Q${X(w + h * 0.24)} ${y} ${X(w)} ${num(y + e)}Q${X(w + h * 0.1)} ${y} ${X(w)} ${num(y - e)}Z`), l('t', 5, `M${X(w * 0.72)} ${num(y - e * 0.52)}Q${X(w * 0.72 + h * 0.13)} ${y} ${X(w * 0.72)} ${num(y + e * 0.52)}`)];
}
/** A ball with spikes all around. */
export const spikeball = (x: number, y: number, r: number, len: number, n = 10): Stroke[] => [
  ...Array.from({ length: n }, (_, i) => { const a = (i * 2 * Math.PI) / n - Math.PI / 2, c = Math.cos(a), s = Math.sin(a), w = r * 0.24;
    return f(c + s * 0.4 < 0.1 ? 'b+' : 'b--', `M${num(x + c * r * 0.8 - s * w)} ${num(y + s * r * 0.8 + c * w)}L${num(x + c * (r + len))} ${num(y + s * (r + len))}L${num(x + c * r * 0.8 + s * w)} ${num(y + s * r * 0.8 - c * w)}Z`); }),
  ...ball(x, y, r),
];
export const ball = (x: number, y: number, r: number, m: 'b' | 't' = 'b'): Stroke[] => [f(m, disc(x, y, r)), f(`${m}-` as Role, `M${x} ${y - r}a${r} ${r} 0 0 1 0 ${2 * r}Q${num(x + r * 0.6)} ${y} ${x} ${y - r}z`), f(`${m}+` as Role, disc(num1(x - r * 0.4), num1(y - r * 0.42), num1(r * 0.2)))];
const num1 = (x: number) => Math.round(x * 10) / 10;
/** Rings along a smooth line: a chain. */
export function links(pts: At[], r = 9, m: Role = 't', width = 5): Stroke[] {
  const s = smooth(pts, 24) as At[], out: Stroke[] = [];
  let last: At | null = null;
  for (const p of s) if (!last || Math.hypot(p[0] - last[0], p[1] - last[1]) >= r * 1.7) { out.push(l(m, width, disc(num1(p[0]), num1(p[1]), r))); last = p; }
  return out;
}
/** Things along a smooth line, turned with it: at each of n places what(x, y, angle, i). */
export function along(pts: At[], n: number, what: (x: number, y: number, a: number, i: number) => Stroke[]): Stroke[] {
  const s = smooth(pts, 24) as At[], len = [0];
  for (let i = 1; i < s.length; i++) len.push(len[i - 1] + Math.hypot(s[i][0] - s[i - 1][0], s[i][1] - s[i - 1][1]));
  return Array.from({ length: n }, (_, i) => {
    const d = (len[len.length - 1] * i) / Math.max(1, n - 1), k = Math.min(s.length - 2, Math.max(0, len.findIndex((x) => x >= d) - 1));
    return what(num1(s[k + 1][0]), num1(s[k + 1][1]), num1((Math.atan2(s[k + 1][1] - s[k][1], s[k + 1][0] - s[k][0]) * 180) / Math.PI), i);
  }).flat();
}
/** Moves and turns strokes made around 0, 0. */
export const put = (s: Stroke[], x: number, y: number, turn = 0, scale = 1): Stroke[] => s.map((o) => ({ ...o, turn: `translate(${x} ${y})${turn ? ` rotate(${turn})` : ''}${scale !== 1 ? ` scale(${scale})` : ''}${o.turn ? ` ${o.turn}` : ''}` }));
/** Grip, wrap and pommel under a guard. */
export const hilt = (y0: number, y1: number, r = 8, p = 13): Stroke[] => [...pole(200, y0, y1, r), ...wrap(200, y0 + 6, y1 - 4, r + 1), ...pommel(200, y1 + p - 3, p)];
/** An eight-pointed or four-pointed star. */
export const star = (x: number, y: number, r: number, n = 4, m: Role = 't', inner = 0.36): Stroke => f(m, `${poly(Array.from({ length: n * 2 }, (_, i): At => { const a = (i * Math.PI) / n - Math.PI / 2, k = i % 2 ? r * inner : r; return [x + Math.cos(a) * k, y + Math.sin(a) * k]; }))}Z`);
/** A moon lying on its back, horns up (turn it for other ways). */
export const crescent = (x: number, y: number, r: number, m: 'b' | 't' = 'b', depth = 0.62): Stroke[] => {
  const a = num(x - r), b = num(x + r), q = (k: number) => `${num(x)} ${num(y + r * k)}`;
  return [f(m, `M${a} ${y}A${r} ${r} 0 0 0 ${b} ${y}Q${q(depth * 1.5)} ${a} ${y}Z`), f(`${m}-` as Role, `M${x} ${num(y + r)}A${r} ${r} 0 0 0 ${b} ${y}Q${num(x + r * 0.5)} ${num(y + r * depth * 0.75)} ${x} ${num(y + r * depth * 0.75)}Z`),
    f(`${m}+` as Role, `M${a} ${y}A${r} ${r} 0 0 0 ${num(x - r * 0.7)} ${num(y + r * 0.714)}Q${num(x - r * 0.86)} ${num(y + r * 0.4)} ${a} ${y}Z`)];
};

// ---- v0.39.0: a drawing as SVG text with its colors worked out, for pictures of a piece on its own (lib/gearlook.ts) and on the mannequin (lib/dollart.ts)
const rgb = (c: string) => [1, 3, 5].map((i) => parseInt(c.slice(i, i + 2), 16));
/** p of a, the rest b. Both as #rrggbb. */
export const mixed = (a: string, b: string, p: number): string => { const y = rgb(b); return `#${rgb(a).map((v, i) => Math.round(v * p + y[i] * (1 - p)).toString(16).padStart(2, '0')).join('')}`; };
/** The three colors of a piece: body, trim, and the rest (wood, the metal of a ring). */
export interface Ink { b: string; t: string; w: string; /** the body is metal, not cloth or leather */ metal?: boolean }
/** Every role in these colors, as ForgeArt.svelte has them. */
export const palette = (i: Ink): Record<Role, string> => ({
  b: i.b, 'b+': mixed(i.b, '#ffffff', 0.58), 'b-': mixed(i.b, '#000000', 0.7), 'b--': mixed(i.b, '#0b0807', 0.46), t: i.t, 't+': mixed(i.t, '#ffffff', 0.5), 't-': mixed(i.t, '#000000', 0.74),
  w: i.w, 'w+': mixed(i.w, '#ffffff', 0.72), 'w-': mixed(i.w, '#000000', 0.62), k: '#120d0a', c: '#e9dcc0', 'c-': '#b8a988',
});
/** How ornate a drawing is: 0 plain, 1 engraved, 2 engraved with a gilded edge, 3 the same, and it shines. */
export type Rich = 0 | 1 | 2 | 3;
/** Scrollwork for the body of fine gear, 76 by 76: small studs for engraved pieces, curls with a leaf for gilded ones. */
const STUDS = 'M19 11L27 19L19 27L11 19ZM57 49L65 57L57 65L49 57Z';
const CURLS = 'M6 30C6 12 30 8 32 22C33 32 20 34 19 26M32 22C34 34 26 40 16 40M44 68C44 50 68 46 70 60C71 70 58 72 57 64M70 60C72 72 64 78 54 78M50 16Q58 8 66 16Q58 24 50 16ZM12 58Q20 50 28 58Q20 66 12 58Z';
const GILT = '#f2cf7c';
/** uid: a name for the patterns of this drawing, unique on the page. rim: the width of the dark (or gilded) line around the whole piece, 0 for none. */
export function inked(p: Picture, ink: Ink, o: { rich?: number; uid?: string; tilt?: boolean; rim?: number; /** false: without the engraving */ fine?: boolean } = {}): string {
  const c = palette(ink), rich = o.rich ?? 0, id = o.uid ?? 'x', rim = o.rim ?? 7, body = p.shapes.filter((s) => s.fill === 'b');
  const path = (s: Stroke, how: string) => `<path d="${s.d}"${s.turn ? ` transform="${s.turn}"` : ''} ${how}/>`;
  const around = (color: string, w: number, op = 1) => `<g fill="none" stroke="${color}" stroke-linejoin="round" stroke-linecap="round"${op < 1 ? ` opacity="${op}"` : ''}>${p.shapes.map((s) => (s.fill ? (/^(b|w|t|c|b--|c-)$/.test(s.fill) ? path(s, `stroke-width="${w}"`) : '') : path(s, `stroke-width="${(s.width ?? 0) + w}"`))).join('')}</g>`;
  const glow = mixed(ink.t, '#ffffff', 0.55);
  return `<g transform="${p.fit ? `translate(${p.fit[0]} ${p.fit[1]}) scale(${p.fit[2]}) ` : ''}${o.tilt === false ? '' : `rotate(${p.tilt} 200 200)`}">${rich > 2 ? around(glow, rim * 5, 0.16) + around(glow, rim * 3, 0.22) : ''}${rim ? around(rich > 1 ? '#1c130b' : mixed(ink.b, '#0b0807', 0.22), rich > 1 ? rim * 1.9 : rim) + (rich > 1 ? around(GILT, rim) : '') : ''}${
    p.shapes.map((s) => path(s, s.fill ? `fill="${c[s.fill]}"` : `fill="none" stroke="${c[s.line!]}" stroke-width="${s.width}" stroke-linecap="round" stroke-linejoin="round"`)).join('')}${
    rich && body.length && o.fine !== false ? `<defs><pattern id="${id}p" width="76" height="76" patternUnits="userSpaceOnUse"><path d="${rich > 1 ? CURLS : STUDS}" fill="none" stroke="${rich > 1 ? GILT : c['b+']}" stroke-width="3.4" stroke-linecap="round" stroke-linejoin="round"/></pattern><clipPath id="${id}c">${body.map((s) => path(s, '')).join('')}</clipPath></defs><rect x="-60" y="-60" width="520" height="520" fill="url(#${id}p)" clip-path="url(#${id}c)" opacity="${rich > 1 ? 0.42 : 0.45}"/>` : ''}</g>`;
}
