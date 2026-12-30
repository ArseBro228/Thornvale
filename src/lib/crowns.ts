// v0.34.9: the look of every subclass tree: the colour, the leaves and the sign of each crown, and how the wood is painted.
// The wood and the leaves are drawn once on a canvas that lies under the nodes (thousands of leaves would be far too much SVG).
export type Leaf = 'scale' | 'petal' | 'rune' | 'blade' | 'thorn' | 'drop' | 'bone' | 'bolt' | 'flame' | 'frost' | 'star' | 'eye' | 'leaf' | 'glass' | 'feather' | 'paw' | 'moon' | 'fang' | 'note' | 'wave';

/** specialization: [colour, leaves, sign]. The same looks are in scripts/branchtrees/crowns.mjs and scripts/newclass (a test compares them). */
export const CROWNS: Record<string, [string, Leaf, string]> = {
  bulwark: ['#8fb4dc', 'scale', 'shield'],
  oathkeeper: ['#f2cf6b', 'petal', 'flag'],
  runewarden: ['#6fd3ff', 'rune', 'rune'],
  sentinel: ['#c7cdd6', 'blade', 'sword'],
  thornguard: ['#d8607a', 'thorn', 'thorn'],
  blademaster: ['#dfe7ee', 'blade', 'sword'],
  bloodsworn: ['#e2413f', 'drop', 'drop'],
  giantslayer: ['#d9a566', 'bone', 'skull'],
  stormhammer: ['#f3dc57', 'bolt', 'bolt'],
  warbringer: ['#f08a4c', 'flame', 'flag'],
  emberwright: ['#ff8a4a', 'flame', 'flame'],
  frostbinder: ['#8ed4f6', 'frost', 'frost'],
  stormcaller: ['#f3da62', 'bolt', 'bolt'],
  starcaller: ['#dd8ff0', 'star', 'star'],
  prismatist: ['#7fe3c4', 'rune', 'eye'],
  hexweaver: ['#b06fe0', 'eye', 'eye'],
  bonecaller: ['#e4dcc4', 'bone', 'bone'],
  rootcaller: ['#7fc46a', 'leaf', 'leaf'],
  mirrorweaver: ['#9fc4f0', 'scale', 'mask'],
  chronomancer: ['#e3c587', 'glass', 'glass'],
  sharpshooter: ['#f0d27a', 'feather', 'eye'],
  ironshot: ['#b9c0c9', 'blade', 'arrow'],
  beastmaster: ['#c98f5a', 'paw', 'paw'],
  spellfletcher: ['#ff9ecf', 'star', 'arrow'],
  trapper: ['#a3b86c', 'thorn', 'gear'],
  shadowstalker: ['#8d84c9', 'moon', 'moon'],
  venomfang: ['#9bd45b', 'fang', 'drop'],
  windrunner: ['#a8e6e0', 'feather', 'wind'],
  headhunter: ['#e8b04f', 'scale', 'coin'],
  wildheart: ['#e07b4f', 'paw', 'paw'],
  lightbringer: ['#ffe28a', 'petal', 'star'],
  lifebinder: ['#f58aa0', 'drop', 'heart'],
  oracle: ['#c9b6ff', 'eye', 'eye'],
  hymnist: ['#f0b45c', 'note', 'lute'],
  spiritcaller: ['#8fe0c8', 'moon', 'bone'],
  inquisitor: ['#ff7a3d', 'flame', 'flame'],
  shadowpriest: ['#9a6fe0', 'moon', 'moon'],
  exorcist: ['#e9e2b8', 'rune', 'rune'],
  zealot: ['#f6f0da', 'blade', 'sword'],
  penitent: ['#c9543f', 'thorn', 'thorn'],
  iron_fist: ['#d9b48a', 'scale', 'palm'],
  tiger_claw: ['#f09a3e', 'fang', 'paw'],
  thunder_leg: ['#f7e463', 'bolt', 'bolt'],
  shadow_palm: ['#7f77b8', 'moon', 'palm'],
  ember_ascetic: ['#ff7f5c', 'flame', 'flame'],
  lotus_sage: ['#f6a8cf', 'petal', 'heart'],
  staffmaster: ['#c9a06a', 'leaf', 'gear'],
  stone_hermit: ['#a9a294', 'scale', 'shield'],
  cloud_dancer: ['#cfe3f7', 'feather', 'wind'],
  tide_disciple: ['#5fb4e6', 'wave', 'wave'],
  gravelord: ['#d8d2b0', 'bone', 'skull'],
  fleshweaver: ['#e07a86', 'drop', 'heart'],
  lichborn: ['#8fd9ef', 'frost', 'frost'],
  wraithbinder: ['#a5b4e8', 'moon', 'mask'],
  deathknight: ['#8a7fd0', 'blade', 'sword'],
  pestilent: ['#a6c94c', 'drop', 'drop'],
  rotcaller: ['#8f9a4a', 'feather', 'skull'],
  sanguinist: ['#d8344a', 'drop', 'drop'],
  hexdoctor: ['#c98fe0', 'eye', 'mask'],
  soulreaver: ['#77c9b4', 'blade', 'skull'],
  ursine: ['#a9794f', 'paw', 'paw'],
  packrunner: ['#b7bfca', 'fang', 'paw'],
  moonfang: ['#b8b2f0', 'moon', 'moon'],
  thunderhoof: ['#f0d95e', 'bolt', 'bolt'],
  feralbond: ['#d98a5c', 'paw', 'heart'],
  bloomcaller: ['#f3a5c4', 'petal', 'leaf'],
  ancient: ['#8fae72', 'leaf', 'sprout'],
  thornweaver: ['#7fa85a', 'thorn', 'thorn'],
  sporemother: ['#c6a3d8', 'star', 'sprout'],
  stormwarden: ['#7fc7ea', 'bolt', 'bolt'],
  warchanter: ['#e06a4f', 'note', 'flag'],
  bladesinger: ['#f2c1d8', 'blade', 'sword'],
  battledrummer: ['#d99a4a', 'scale', 'gear'],
  hearthsinger: ['#ffb27a', 'petal', 'flame'],
  lorekeeper: ['#9fb6e8', 'rune', 'star'],
  siren: ['#5fc6d8', 'wave', 'wave'],
  enchanter: ['#f08fd0', 'petal', 'mask'],
  dissonant: ['#d15fae', 'bolt', 'lute'],
  jester: ['#f2d250', 'star', 'mask'],
  mummer: ['#c9b48f', 'eye', 'mask'],
  // v0.35.0: the Mimic
  stonehide: ['#a9a08c', 'scale', 'shield'],
  wyrmblood: ['#ef7a3c', 'flame', 'flame'],
  packlord: ['#b59a76', 'paw', 'paw'],
  gorger: ['#d2504a', 'fang', 'drop'],
  broodmother: ['#9ccf57', 'drop', 'drop'],
  copycat: ['#d66aa8', 'eye', 'mask'],
  facestealer: ['#c7a2e6', 'petal', 'mask'],
  understudy: ['#f0c987', 'feather', 'heart'],
  nullblade: ['#aeb7c4', 'blade', 'sword'],
  echoer: ['#7fd0d8', 'wave', 'wave'],
  // v0.35.2: the Oathsworn
  judge: ['#d9c07a', 'rune', 'rune'],
  pilgrim: ['#8fc58a', 'leaf', 'heart'],
  silentiary: ['#a8b9d6', 'feather', 'moon'],
  martyr: ['#d86a5a', 'drop', 'drop'],
  gatewarden: ['#8ea2b8', 'scale', 'shield'],
  perjurer: ['#b48ad6', 'eye', 'mask'],
  turncoat: ['#d9a15f', 'feather', 'wind'],
  avenger: ['#e0533f', 'flame', 'flame'],
  renegade: ['#e2c14c', 'bolt', 'sword'],
  blackguard: ['#7d74a8', 'blade', 'skull'],
  // v0.35.4: the Marshal
  banneret: ['#e0484f', 'feather', 'wind'],
  lancer: ['#f0a24a', 'blade', 'arrow'],
  shieldcaptain: ['#9db0c4', 'scale', 'shield'],
  drillmaster: ['#e2c65a', 'thorn', 'sword'],
  quartermaster: ['#c9a05a', 'leaf', 'coin'],
  strategist: ['#7fb4e6', 'rune', 'links'],
  feinter: ['#c78be0', 'eye', 'mask'],
  skirmisher: ['#9ecb63', 'blade', 'wind'],
  spymaster: ['#6f7fb8', 'moon', 'eye'],
  signaller: ['#f2d06b', 'flame', 'flame'],
  // v0.35.5: the Hourkeeper
  mainspring: ['#d9b26a', 'glass', 'gear'],
  archivist: ['#b9a58a', 'rune', 'rune'],
  bellringer: ['#e8c34a', 'note', 'bolt'],
  nostalgist: ['#e59ab0', 'petal', 'heart'],
  sandman: ['#8f9be0', 'moon', 'moon'],
  early_bird: ['#f3b35a', 'feather', 'wind'],
  procrastinator: ['#9bc2b0', 'leaf', 'glass'],
  defaulter: ['#c96a5a', 'thorn', 'coin'],
  time_thief: ['#7d74c9', 'eye', 'mask'],
  centenarian: ['#a8c686', 'bone', 'shield'],
  // v0.35.6: the Augur
  nightreader: ['#7566c4', 'moon', 'eye'],
  stargazer: ['#8fb4e8', 'star', 'star'],
  bonecaster: ['#d8cfb4', 'bone', 'bone'],
  doomsayer: ['#e0623c', 'flame', 'flame'],
  hexturner: ['#7fae8a', 'thorn', 'shield'],
  gambler: ['#e2bd4a', 'scale', 'coin'],
  croupier: ['#4fa583', 'leaf', 'palm'],
  highroller: ['#b88ad0', 'petal', 'glass'],
  trickhand: ['#d66f8c', 'feather', 'mask'],
  weirdkeeper: ['#8fc9c4', 'wave', 'heart'],
  // v0.35.7: the Deathless
  digger: ['#b08a5c', 'blade', 'skull'],
  bogbody: ['#7a9a4a', 'drop', 'drop'],
  patchwork: ['#c96f6f', 'petal', 'heart'],
  headless: ['#f0913c', 'flame', 'flame'],
  scarecrow: ['#d8c06a', 'feather', 'feather'],
  tollkeeper: ['#e0b93f', 'scale', 'coin'],
  riverman: ['#7cc3dd', 'wave', 'drop'],
  mourner: ['#8f86b8', 'petal', 'eye'],
  candlemaker: ['#ffc46b', 'flame', 'star'],
  coffinmaker: ['#9a7b5b', 'leaf', 'shield'],
  // v0.35.9: the Unwritten
  epitaphist: ['#a9adb8', 'bone', 'skull'],
  lullabist: ['#9fb4e8', 'note', 'moon'],
  wallscribbler: ['#f28a4b', 'bolt', 'pencil'],
  love_letterist: ['#f27fa5', 'petal', 'heart'],
  nonsensist: ['#c7e05a', 'star', 'eye'],
  footnoter: ['#8fd0c8', 'rune', 'links'],
  censor: ['#8b84a0', 'eye', 'mask'],
  lexicographer: ['#d8b25a', 'leaf', 'quill'],
  formfiller: ['#c9c2a8', 'scale', 'shield'],
  plagiarist: ['#b59be0', 'feather', 'mask'],
  // v0.35.8: the Tidecaller
  harpooner: ['#c9d3dc', 'blade', 'arrow'],
  castaway: ['#c9a46a', 'leaf', 'flag'],
  crabber: ['#e2694a', 'scale', 'shield'],
  smuggler: ['#8a86c2', 'moon', 'mask'],
  pearldiver: ['#d9e6ea', 'drop', 'coin'],
  fogkeeper: ['#aebfc6', 'feather', 'wind'],
  lightkeeper: ['#ffd873', 'star', 'star'],
  jellyherd: ['#e59ad8', 'drop', 'drop'],
  deepspeaker: ['#4b6fb8', 'eye', 'eye'],
  saltmender: ['#f2f0e6', 'petal', 'heart'],
  // v0.35.3: the Twinsoul
  lamplighter: ['#f0b44a', 'flame', 'flame'],
  gardener: ['#8fc46a', 'petal', 'leaf'],
  gobetween: ['#d98fb0', 'feather', 'links'],
  nightporter: ['#7f97c9', 'scale', 'shield'],
  dreamer: ['#a48fe0', 'star', 'moon'],
  firebrand: ['#ef6a3a', 'flame', 'flame'],
  rival: ['#e8cf5a', 'blade', 'sword'],
  quarreller: ['#c96bd0', 'bolt', 'links'],
  cutthroat: ['#8c5ad0', 'fang', 'skull'],
  lodger: ['#5fa39a', 'eye', 'glass'],
  // v0.35.1: the Artificer
  turretmaster: ['#c9a26b', 'bolt', 'arrow'],
  ironclad: ['#93a3b5', 'scale', 'shield'],
  clockmaker: ['#e6c25a', 'moon', 'gear'],
  saboteur: ['#d9644a', 'thorn', 'thorn'],
  boilermaker: ['#ef7b45', 'flame', 'flame'],
  bombardier: ['#ff8a4a', 'flame', 'flame'],
  distiller: ['#8fd6c2', 'drop', 'drop'],
  mutagenist: ['#a6d85a', 'eye', 'eye'],
  smokemaker: ['#a5a0b8', 'wave', 'wind'],
  gilder: ['#f3cf5b', 'scale', 'coin'],
};
export const crownColor = (spec: string | null | undefined, fallback = '#c9a14a') => CROWNS[spec ?? '']?.[0] ?? fallback;

// ------------------------------------------------------------------ where the wood runs (the same numbers as scripts/branchtrees/build.mjs)
export type Pt = [number, number];
export type Curve = [Pt, Pt, Pt, Pt];
// v0.45.2: the places come with the nodes (crownsAt in treeart.ts): the crowns stand further apart now, and a long shoot carries the small one.
/** The bough from the top of the trunk to crown i. */
export function bough(i: number, at: Pt[]): Curve {
  const [x, y] = at[i];
  return [[Math.sign(x) * 34, 400], [x * 0.18, 180 + Math.abs(i - 2) * 60], [x * 0.8, y + 205 + 330 - (Math.abs(i - 2) === 2 ? 120 : 0)], [x, y + 154]];
}
export const on = (p: Curve, t: number): Pt => {
  const u = 1 - t;
  return [0, 1].map((k) => u * u * u * p[0][k] + 3 * u * u * t * p[1][k] + 3 * u * t * t * p[2][k] + t * t * t * p[3][k]) as Pt;
};
/** The piece of a curve from t0 to t1. */
export function part(p: Curve, t0: number, t1: number): Curve {
  const d = (t: number): Pt => { const u = 1 - t; return [0, 1].map((k) => 3 * u * u * (p[1][k] - p[0][k]) + 6 * u * t * (p[2][k] - p[1][k]) + 3 * t * t * (p[3][k] - p[2][k])) as Pt; };
  const a = on(p, t0), b = on(p, t1), da = d(t0), db = d(t1), h = (t1 - t0) / 3;
  return [a, [a[0] + da[0] * h, a[1] + da[1] * h], [b[0] - db[0] * h, b[1] - db[1] * h], b];
}
/** The sheet a subclass tree is painted on: its crowns and its roots. `up` = how far the named node of a small crown stands over the middle of the big one. */
export function woodBox(at: Pt[], up: number) {
  const x = Math.min(-1010, ...at.map((p) => p[0])) - 425, y = Math.min(...at.map((p) => p[1])) - up - 420;
  return { x, y, w: -2 * x, h: 1590 - y };
}

// ------------------------------------------------------------------ leaves (points around the middle, tip up)
const LEAVES: Record<Leaf, number[]> = {
  scale: [0, -18, 11, -9, 12, 3, 0, 17, -12, 3, -11, -9],
  petal: [0, -22, 8, -13, 10, -2, 6, 10, 0, 18, -6, 10, -10, -2, -8, -13],
  rune: [0, -20, 16, 12, -16, 12],
  blade: [0, -27, 5, -12, 5, 14, 0, 20, -5, 14, -5, -12],
  thorn: [0, -26, 5, -4, 12, 14, 0, 8, -8, 14, -4, -4],
  drop: [0, -23, 6, -9, 10, 4, 7, 13, 0, 17, -7, 13, -10, 4, -6, -9],
  bone: [-3, -14, -7, -20, -1, -22, 0, -18, 2, -22, 7, -20, 3, -14, 3, 14, 7, 20, 1, 22, 0, 18, -2, 22, -7, 20, -3, 14],
  bolt: [5, -24, -10, 4, -1, 3, -5, 24, 11, -5, 2, -4],
  flame: [0, -24, 7, -10, 11, 3, 7, 13, 0, 17, -7, 13, -11, 3, -6, -8],
  frost: [0, -24, 8, 0, 0, 24, -8, 0],
  star: [0, -21, 5, -5, 21, 0, 5, 5, 0, 21, -5, 5, -21, 0, -5, -5],
  eye: [-20, 0, -10, -8, 0, -11, 10, -8, 20, 0, 10, 8, 0, 11, -10, 8],
  leaf: [0, -24, 9, -12, 13, 0, 8, 11, 2, 16, 1, 25, -1, 25, -2, 16, -8, 11, -13, 0, -9, -12],
  glass: [-3, -22, 12, -8, 7, 16, -9, 20, -11, -4],
  feather: [0, -28, 6, -14, 8, -2, 5, 0, 8, 6, 4, 14, 1, 16, 0, 26, -2, 16, -6, 12, -7, 0, -5, -14],
  paw: [-9, -18, -4, -20, -4, -10, 0, -21, 4, -20, 5, -9, 11, -14, 13, -9, 9, 0, 9, 9, 0, 15, -9, 9, -9, 0, -13, -6],
  moon: [6, -20, -5, -17, -12, -7, -12, 6, -5, 16, 7, 20, -1, 9, -4, 0, -1, -10],
  fang: [-9, -16, 0, -13, 9, -16, 8, -2, 3, 12, 0, 24, -4, 11, -8, -2],
  note: [2, -24, 5, -24, 13, -12, 11, -8, 5, -14, 5, 12, 0, 18, -8, 17, -9, 10, -3, 6, 2, 7],
  wave: [-22, 4, -13, -7, -3, -9, 6, -2, 12, -3, 13, -10, 21, 0, 14, 8, 4, 9, -5, 2, -13, 3],
};
/** Leaves that hang straight, that turn any way they like, that lie flat; all others point away from the middle. */
const HANG = new Set<Leaf>(['flame', 'drop', 'fang', 'paw', 'note']), FREE = new Set<Leaf>(['rune', 'star', 'moon', 'glass', 'bone']), FLAT = new Set<Leaf>(['eye', 'wave']);

const mix = (c: string, d: string, t: number) => '#' + [1, 3, 5].map((i) => Math.round(parseInt(c.slice(i, i + 2), 16) * (1 - t) + parseInt(d.slice(i, i + 2), 16) * t).toString(16).padStart(2, '0')).join('');

export interface Wood { crowns: { c: string; leaf: Leaf; dim: boolean; at: Pt }[]; /** see woodBox */ up: number; /** small boughs to what hangs beside the trunk */ twigs: Curve[] }

/** Paints one subclass tree. `ctx` is already moved and scaled so that a unit is a unit of the tree. */
export function paintWood(ctx: CanvasRenderingContext2D, w: Wood): void {
  let seed = 5;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const line = (p: Pt[]) => { ctx.beginPath(); p.forEach(([x, y], i) => (i ? ctx.lineTo(x, y) : ctx.moveTo(x, y))); };
  ctx.lineJoin = ctx.lineCap = 'round';

  function limb(p: Curve, w0: number, w1: number, n = 22) {
    const L: Pt[] = [], R: Pt[] = [];
    for (let i = 0; i <= n; i++) {
      const t = i / n, a = on(p, t), b = on(p, Math.min(1, t + 0.01)), c = on(p, Math.max(0, t - 0.01));
      const dx = b[0] - c[0], dy = b[1] - c[1], d = Math.hypot(dx, dy) || 1, h = ((w0 + (w1 - w0) * Math.pow(t, 0.75)) / 2) * (1 + Math.sin(i * 1.3 + w0) * 0.045);
      L.push([a[0] - (dy / d) * h, a[1] + (dx / d) * h]); R.push([a[0] + (dy / d) * h, a[1] - (dx / d) * h]);
    }
    const all = [...L, ...R], x0 = Math.min(...all.map((q) => q[0])), x1 = Math.max(...all.map((q) => q[0]));
    const g = ctx.createLinearGradient(x0, 0, x1, 0);
    g.addColorStop(0, '#2a1b12'); g.addColorStop(0.6, '#5a3f29'); g.addColorStop(1, '#7a5a3a');
    line([...L, ...R.slice().reverse()]); ctx.closePath();
    ctx.fillStyle = g; ctx.fill(); ctx.strokeStyle = '#0c0806'; ctx.lineWidth = 6; ctx.stroke();
    line(R); ctx.strokeStyle = 'rgba(168,132,87,.5)'; ctx.lineWidth = 3 + w0 * 0.025; ctx.stroke();
    if (w0 > 60) for (let k = -2; k <= 2; k++) {   // the grain
      const u = 0.5 + k * 0.17, q = L.map((l, i): Pt => { const s = u + Math.sin(i * 0.7 + k * 2) * 0.03; return [l[0] * (1 - s) + R[i][0] * s, l[1] * (1 - s) + R[i][1] * s]; });
      line(q.slice(1, k % 2 ? -7 : -3)); ctx.strokeStyle = k % 2 ? 'rgba(12,8,6,.28)' : 'rgba(12,8,6,.45)'; ctx.lineWidth = k % 2 ? 2.5 : 4; ctx.stroke();
    }
  }
  function leaves(x: number, y: number, r: number, c: string, kind: Leaf, dim: boolean) {
    if (dim) c = mix(c, '#1a2030', 0.38);
    const lay: [string, number, number][] = [[mix(c, '#0b0a10', 0.68), 0.95, 1.5], [mix(c, '#0b0a10', 0.4), 0.9, 1.25], [c, 0.92, 1], [mix(c, '#ffffff', 0.55), 0.95, 0.7]];
    const pts = LEAVES[kind], n = Math.round(r * 1.05);
    lay.forEach(([col, o, z], l) => {
      ctx.beginPath();
      for (let i = 0; i < n * [1.1, 1, 0.75, 0.28][l]; i++) {
        const a = rnd() * 2 * Math.PI, q = r * (0.58 + Math.pow(rnd(), 0.9) * (l ? 0.62 : 0.5)), px = x + Math.cos(a) * q, py = y + Math.sin(a) * q, k = z * (0.7 + rnd() * 0.8);
        const t = HANG.has(kind) ? (rnd() - 0.5) * 0.9 : FREE.has(kind) ? rnd() * 2 * Math.PI : FLAT.has(kind) ? (rnd() - 0.5) * 0.8 : a + Math.PI / 2 + (rnd() - 0.5) * 1.2;
        const ct = Math.cos(t) * k, st = Math.sin(t) * k;
        for (let j = 0; j < pts.length; j += 2) {
          const u = px + pts[j] * ct - pts[j + 1] * st, v = py + pts[j] * st + pts[j + 1] * ct;
          if (j) ctx.lineTo(u, v); else ctx.moveTo(u, v);
        }
        ctx.closePath();
      }
      ctx.globalAlpha = o * (dim ? 0.82 : 1); ctx.fillStyle = col; ctx.fill();
    });
    ctx.globalAlpha = 1;
  }

  // The shadow on the ground, the roots, the boughs, the trunk.
  ctx.save(); ctx.scale(1, 1 / 6); const sh = ctx.createRadialGradient(0, 6480, 100, 0, 6480, 940);
  sh.addColorStop(0, 'rgba(7,6,10,.75)'); sh.addColorStop(1, 'rgba(7,6,10,0)'); ctx.fillStyle = sh; ctx.fillRect(-960, 5500, 1920, 1960); ctx.restore();
  for (const [x, y, s] of [[-1180, 1130, 90], [1180, 1130, 90], [-860, 1330, 130], [860, 1330, 130], [-400, 1430, 120], [400, 1430, 120]]) limb([[x * 0.05, 880], [x * 0.16, 1080], [x * 0.6, 1050], [x, y]], s * 1.7, 8);
  limb([[-10, 1010], [-90, 1150], [-330, 1240], [-650, 1302]], 120, 14); limb([[10, 1010], [90, 1150], [320, 1235], [630, 1292]], 120, 14);   // the two that carry nodes
  const places = w.crowns.map((c) => c.at), long = w.up > 300;
  places.forEach(([x, y], i) => { limb(bough(i, places), 118 * [1, 0.95, 1.05, 0.95, 1][i], 40); if (long) limb([[x, y - 120], [x - 34, y - 260], [x + 34, y - 400], [x, y - w.up - 60]], 52, 14, 14); });
  for (const t of w.twigs) limb(t, 58, 15, 14);
  limb([[0, 1075], [-26, 820], [24, 560], [0, 300]], 440, 215, 30);
  // The crowns: a light behind each, the big one and the small one on top of it.
  w.crowns.forEach(({ c, leaf, dim, at: [x, y] }) => {
    const top = y - w.up - (long ? 116 : 94);
    for (const [v, r] of long ? [[y - 30, 430], [top, 300]] : [[y - 30, 430]]) {
      const g = ctx.createRadialGradient(x, v, 0, x, v, r);
      g.addColorStop(0, c + '99'); g.addColorStop(0.5, c + '45'); g.addColorStop(1, c + '00');
      ctx.globalAlpha = dim ? 0.5 : 0.95; ctx.fillStyle = g; ctx.fillRect(x - r, v - r, 2 * r, 2 * r);
    }
    ctx.globalAlpha = 1;
    leaves(x, y, 300, c, leaf, dim);
    leaves(x, top, long ? 195 : 165, c, leaf, dim);
  });
}
