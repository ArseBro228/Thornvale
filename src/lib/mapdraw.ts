// v0.34.1: draws the world map on its canvas, once per frame: the finished tiles (maptiles.ts), then everything you
// can point at: roads, places, lands with their names. Only what is on screen is drawn, and names and markers are
// small ready-made pictures, so a frame takes a few milliseconds at any zoom.
//
// Markers and names have sizes on the screen, not on the map: they shrink gently as the map goes far out and never
// grow huge up close, and a name that would run into a more important one is left out until there is room.
import { roomForNames, spanOf, tierFor, tilesIn, TIERS, TILE, type Room, type TileAt, type View } from './mapfit';
import type { TileStore } from './maptiles';

/** The point of the map in the middle of the screen, and screen pixels per map unit. */
export type Cam = { x: number; y: number; z: number };
export type Pt2 = readonly [number, number];

export type LandMark = {
  id: string; x: number; y: number; prov: boolean; name: string; sub: string;
  kind: 'capital' | 'town' | 'wild'; seen: boolean; sealed: boolean; here: boolean; next: boolean; risky: boolean;
  /** How dangerous the land is, as a colour. */
  tone: string;
  pic: string | null; quest: boolean; stop: boolean; selected: boolean;
  /** The colour of the guild or hero who holds it. */
  owner: string | null; ownerGlyph: string;
  war: 'war' | 'allied' | null; claimed: boolean;
  banner: { color: string; charter: boolean } | null;
  event: string | null; siege: string | null;
  /** A guild building stands right under the marker, so the name goes above it. */
  built: boolean;
};
export type PlaceMark = { key: string; x: number; y: number; fill: string; pic: string | null; icon: string; known: boolean };
export type RoadLine = { a: string; b: string; pts: Pt2[]; ship: boolean; sealed: boolean; /** Closed until the next beat of the heart (v0.38.2), or until the wind turns. */ shut?: boolean; /** v0.38.8: no road but a chain. */ chain?: boolean; hot: 'mine' | 'planned' | 'going' | null; quiet: boolean; label: string | null };
export type BigName = { text: string; x: number; y: number; kind: 'kingdom' | 'continent' | 'isles' | 'sea' | 'realm' | 'bridge'; color: string };
export type Scene = {
  box: { x0: number; y0: number; w: number; h: number };
  lands: LandMark[];
  roads: RoadLine[];
  names: BigName[];
  /** Outlines drawn over the borders: the land you are in and the one you picked. */
  outlines: { path: Path2D; color: string; wide: number }[];
  places: (land: string, busy: boolean) => PlaceMark[] | null;
  /** The land opened in the region view (everything else is dimmed, and its places are drawn by the page). */
  focus: Path2D | null;
  /** Your way along the road you are on, 0 to 1, with your portrait. */
  walker: { pts: Pt2[]; t: number; pic: string | null } | null;
};

const SERIF = "Georgia, 'Times New Roman', serif";
const SANS = "system-ui, -apple-system, 'Segoe UI', Roboto, 'Noto Sans', sans-serif";
const GLYPH = "'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif";
const DARK = '#1d1710', GOLD = '#c9a14a', LIGHT = '#f0d890', HALO = '#0f0b07', TEXT = '#e4d5b0';

/** How big markers are drawn at a zoom, against their size at zoom 1. */
/** On a phone the whole world is smaller than a thumb is long (v0.36.6): there the dots shrink further and the event badges wait. */
const TINY = 0.03;
export const markScale = (z: number) => (z < 1 ? Math.max(0.2 * Math.max(0.45, Math.min(1, z / TINY)), z ** 0.62) : Math.min(1.45, z ** 0.35));
export const landRadius = (l: { prov: boolean; kind: string }, z: number) => (l.kind === 'capital' ? 30 : l.kind === 'town' ? 25 : l.prov ? 21 : 25) * markScale(z);
export const placeRadius = (z: number) => 10.5 * markScale(z);
/** The badge of a land's world event sits this far above its marker. */
const EVENT_UP = 10;
/** Places inside lands fade in between these zooms. */
const PLACES: Pt2 = [0.58, 0.78];
export const placesShown = (z: number) => z > PLACES[0];
/** The zoom from which a land's own name is shown. */
const NAMES = { all: 0.4, towns: 0.2, capitals: 0.1 };
/** From far out only towns and what concerns you keep a marker; the other lands' fade in between these zooms. */
const WILDS: Pt2 = [0.16, 0.24];

// --- Pictures and small ready-made drawings --------------------------------------------------------

type Pic = { img: HTMLImageElement; ok: boolean };
const pics = new Map<string, Pic>();
let onPicture = () => {};
/** Called when a picture the map asked for has arrived. */
export const whenPicture = (f: () => void) => (onPicture = f);
function pic(url: string): HTMLImageElement | null {
  let p = pics.get(url);
  if (!p) {
    const img = new Image();
    pics.set(url, (p = { img, ok: false }));
    const mine = p;
    img.onload = () => {
      mine.ok = true;
      onPicture();
    };
    img.src = url;
  }
  return p.ok ? p.img : null;
}

type Sprite = { c: HTMLCanvasElement; w: number; h: number };
const sprites = new Map<string, Sprite>();
/** A small drawing made once: `w` x `h` screen pixels, drawn around its middle by `paint`. */
function sprite(key: string, dpr: number, size: () => [number, number], paint: (g: CanvasRenderingContext2D) => void): Sprite {
  let s = sprites.get(key);
  if (s) return s;
  if (sprites.size > 1600) sprites.clear();
  const [w, h] = size();
  const c = document.createElement('canvas');
  c.width = Math.ceil(w * dpr);
  c.height = Math.ceil(h * dpr);
  const g = c.getContext('2d')!;
  g.setTransform(dpr, 0, 0, dpr, c.width / 2, c.height / 2);
  g.textAlign = 'center';
  g.lineJoin = g.lineCap = 'round';
  paint(g);
  sprites.set(key, (s = { c, w: c.width / dpr, h: c.height / dpr }));
  return s;
}
let ruler: CanvasRenderingContext2D | null = null;
const widths = new Map<string, number>();
function widthOf(text: string, font: string, spacing = 0): number {
  const k = font + '|' + spacing + '|' + text;
  let w = widths.get(k);
  if (w === undefined) {
    ruler ??= document.createElement('canvas').getContext('2d')!;
    ruler.font = font;
    if (widths.size > 6000) widths.clear();
    widths.set(k, (w = ruler.measureText(text).width + spacing * text.length));
  }
  return w;
}

type Ink = { font: string; size: number; fill: string; halo: string; wide: number; spacing?: number };
function word(g: CanvasRenderingContext2D, dpr: number, text: string, x: number, y: number, k: Ink, alpha = 1) {
  const s = sprite(`t|${dpr}|${k.font}|${k.fill}|${k.halo}|${k.wide}|${text}`, dpr, () => [widthOf(text, k.font, k.spacing) + k.wide * 2 + 4, k.size * 1.5 + k.wide * 2], (c) => {
    c.font = k.font;
    c.textBaseline = 'middle';
    if (k.spacing && 'letterSpacing' in c) (c as unknown as { letterSpacing: string }).letterSpacing = `${k.spacing}px`;
    c.strokeStyle = k.halo;
    // A soft halo: a wide faint stroke under a narrower strong one.
    c.globalAlpha = 0.35;
    c.lineWidth = k.wide * 2;
    c.strokeText(text, 0, 0);
    c.globalAlpha = 0.85;
    c.lineWidth = k.wide * 1.1;
    c.strokeText(text, 0, 0);
    c.globalAlpha = 1;
    c.fillStyle = k.fill;
    c.fillText(text, 0, 0);
  });
  if (alpha < 1) g.globalAlpha = alpha;
  stamp(g, dpr, s, x, y);
  if (alpha < 1) g.globalAlpha = 1;
}
/** Puts a ready-made drawing on whole pixels, so it stays sharp. */
function stamp(g: CanvasRenderingContext2D, dpr: number, s: Sprite, x: number, y: number) {
  g.drawImage(s.c, Math.round((x - s.w / 2) * dpr) / dpr, Math.round((y - s.h / 2) * dpr) / dpr, s.w, s.h);
}
function disc(g: CanvasRenderingContext2D, x: number, y: number, r: number) {
  g.beginPath();
  g.arc(x, y, r, 0, Math.PI * 2);
}

/** Radii markers are made ready at; a size between two is the bigger one, drawn smaller. */
const SIZES = [6, 8, 11, 15, 20, 26, 34, 46];
const sizeFor = (r: number) => SIZES.find((s) => s >= r) ?? SIZES[SIZES.length - 1];

function landSprite(l: LandMark, r: number, dpr: number): { s: Sprite; k: number } {
  const R = sizeFor(r);
  const img = !l.sealed && l.seen && l.pic && R > 8 ? pic(l.pic) : null;
  const small = R <= 8;
  const key = `l|${dpr}|${R}|${l.kind}|${l.seen}|${l.sealed}|${l.here}|${l.next}|${l.risky}|${l.selected}|${img ? l.pic : l.tone}`;
  const s = sprite(key, dpr, () => [R * 2.9, R * 2.9], (g) => {
    const rim = l.here ? LIGHT : l.selected ? LIGHT : l.risky && l.seen ? '#a8492c' : GOLD;
    g.globalAlpha = l.sealed ? 0.75 : 1;
    // A soft shadow lifts the marker off the paper.
    const sh = g.createRadialGradient(0, R * 0.14, R * 0.7, 0, R * 0.14, R * 1.35);
    sh.addColorStop(0, 'rgba(20,12,4,0.55)');
    sh.addColorStop(1, 'rgba(20,12,4,0)');
    g.fillStyle = sh;
    g.fillRect(-R * 1.45, -R * 1.45, R * 2.9, R * 2.9);
    if (l.sealed) {
      g.rotate(Math.PI / 4);
      g.fillStyle = DARK;
      g.strokeStyle = GOLD;
      g.lineWidth = Math.max(1, R * 0.08);
      g.setLineDash([R * 0.2, R * 0.14]);
      const q = R * 0.72;
      g.fillRect(-q, -q, q * 2, q * 2);
      g.strokeRect(-q, -q, q * 2, q * 2);
      g.rotate(-Math.PI / 4);
    } else {
      disc(g, 0, 0, R);
      g.fillStyle = small && l.seen ? l.tone : l.here ? GOLD : l.seen ? DARK : '#2a2218';
      g.fill();
    }
    if (img) {
      g.save();
      disc(g, 0, 0, R * 0.95);
      g.clip();
      g.imageSmoothingQuality = 'high';
      g.drawImage(img, -R * 0.95, -R * 0.95, R * 1.9, R * 1.9);
      g.restore();
    } else if (!small) {
      g.font = `${Math.round(R * 0.85)}px ${GLYPH}`;
      g.textBaseline = 'middle';
      g.fillStyle = l.here ? DARK : l.tone;
      g.fillText(l.sealed ? '✕' : l.here ? '⌂' : !l.seen ? '?' : l.risky ? '⚠' : '◉', 0, R * 0.06);
    }
    if (!l.sealed) {
      if (!l.seen) g.setLineDash([R * 0.2, R * 0.16]);
      g.strokeStyle = small ? (l.here || l.selected ? LIGHT : DARK) : rim;
      g.lineWidth = Math.max(1.2, R * (l.here ? 0.15 : l.selected ? 0.13 : l.kind === 'capital' ? 0.11 : 0.075));
      disc(g, 0, 0, R);
      g.stroke();
      g.setLineDash([]);
      if (!small) {
        g.strokeStyle = 'rgba(20,12,4,0.8)';
        g.lineWidth = 1;
        disc(g, 0, 0, R + Math.max(0.6, R * (l.here ? 0.075 : 0.0375)) + 0.5);
        g.stroke();
      }
    }
  });
  return { s, k: r / R };
}

function placeSprite(p: PlaceMark, r: number, dpr: number): { s: Sprite; k: number } {
  const R = sizeFor(r);
  const img = p.pic ? pic(p.pic) : null;
  const s = sprite(`p|${dpr}|${R}|${p.known}|${img ? p.pic : p.icon + p.fill}`, dpr, () => [R * 2.6, R * 2.6], (g) => {
    g.globalAlpha = p.known ? 1 : 0.8;
    disc(g, 0, R * 0.12, R * 1.08);
    g.fillStyle = 'rgba(20,12,4,0.3)';
    g.fill();
    disc(g, 0, 0, R);
    g.fillStyle = img ? DARK : p.fill;
    g.fill();
    if (img) {
      g.save();
      disc(g, 0, 0, R * 0.96);
      g.clip();
      g.imageSmoothingQuality = 'high';
      g.drawImage(img, -R * 0.96, -R * 0.96, R * 1.92, R * 1.92);
      g.restore();
    } else {
      g.font = `${Math.round(R * 0.9)}px ${GLYPH}`;
      g.textBaseline = 'middle';
      g.fillStyle = '#e0c27a';
      g.fillText(p.icon, 0, R * 0.06);
    }
    g.strokeStyle = p.known ? '#a9863f' : '#7d6a46';
    g.lineWidth = Math.max(0.9, R * 0.1);
    disc(g, 0, 0, R);
    g.stroke();
  });
  return { s, k: r / R };
}

// --- Names that make room for each other ------------------------------------------------------------

const nameSize = (l: LandMark, z: number) => z < TINY ? 10.5 : (l.prov && l.kind === 'wild' ? 12.5 : 14) + (z >= 1.6 ? 2 : z >= 0.9 ? 1 : 0) + (l.kind === 'capital' ? 1.5 : 0);
const subShown = (z: number) => z >= 0.62;
function bigSize(n: BigName, z: number): number {
  const base = n.kind === 'continent' ? 40 : n.kind === 'kingdom' ? 32 : n.kind === 'sea' || n.kind === 'isles' ? 24 : n.kind === 'bridge' ? 13 : 15;
  const low = n.kind === 'realm' || n.kind === 'bridge' ? 11.5 : z < TINY ? 8.5 : z < 0.08 ? 10.5 : n.kind === 'sea' || n.kind === 'isles' ? 13 : 14;
  // In whole steps, so the ready-made word is never drawn at an odd size.
  return Math.round(Math.max(low, Math.min(base, base * z ** 0.5)));
}
/** The big names step back as you come closer, and the realms' only show at middle distances. */
function bigAlpha(n: BigName, z: number): number {
  const ramp = (a: number, b: number) => Math.max(0, Math.min(1, (z - a) / (b - a)));
  if (n.kind === 'realm') return ramp(0.32, 0.42) * (1 - ramp(1.5, 2.2));
  if (n.kind === 'bridge') return ramp(0.42, 0.55);
  return 1 - ramp(1.1, 1.9);
}
const bigInk = (n: BigName, size: number): Ink => ({
  font: `${n.kind === 'sea' || n.kind === 'realm' || n.kind === 'bridge' ? 'italic ' : ''}700 ${size}px ${SERIF}`, size,
  fill: n.color, halo: n.kind === 'bridge' ? DARK : n.kind === 'sea' || n.kind === 'continent' || n.kind === 'isles' ? '#1a2a2d' : HALO, wide: Math.max(3, size * 0.16), spacing: Math.round(size * (n.kind === 'sea' ? 0.24 : 0.14)),
});
const bigText = (n: BigName) => (n.kind === 'sea' || n.kind === 'bridge' ? n.text : n.text.toUpperCase());

type Shown = { names: Set<unknown>; z: number; of: Scene; above: Map<string, boolean> };
let shown: Shown | null = null;
/** The names there is room for. Worked out for the whole map at once, so dragging never makes one blink. */
function namesAt(s: Scene, zoom: number): Set<unknown> {
  // Zooming asks again only every few percent.
  if (shown && shown.of === s && Math.abs(Math.log(shown.z / zoom)) < 0.05) return shown.names;
  const z = zoom, list: { v: unknown; rank: number; box: Room }[] = [];
  for (const n of s.names) {
    if (bigAlpha(n, z) <= 0) continue;
    const size = bigSize(n, z), w = widthOf(bigText(n), bigInk(n, size).font, bigInk(n, size).spacing);
    list.push({ v: n, rank: n.kind === 'realm' ? 1 : n.kind === 'bridge' ? 35 : z < 0.42 ? 90 : 15, box: { x0: n.x * z - w / 2 - 10, x1: n.x * z + w / 2 + 10, y0: n.y * z - size * 0.6, y1: n.y * z + size * 0.6 } });
  }
  for (const l of s.lands) {
    const own = l.here || l.selected || l.stop;
    if (!own && z < (l.kind === 'capital' ? NAMES.capitals : l.kind === 'town' ? NAMES.towns : NAMES.all)) continue;
    const size = nameSize(l, z), r = landRadius(l, z), w = widthOf(l.name, `600 ${size}px ${SERIF}`);
    const x = l.x * z, y = l.y * z + r + 3;
    list.push({
      v: l, rank: l.here ? 100 : l.selected ? 99 : l.stop ? 98 : l.kind === 'capital' ? 60 : l.kind === 'town' ? 40 : l.quest ? 30 : l.next ? 28 : l.seen ? 20 : 10,
      box: { x0: x - w / 2 - 3, x1: x + w / 2 + 3, y0: y, y1: y + size + (subShown(z) ? 15 : 3) },
    });
  }
  const names = roomForNames(list);
  shown = { names, z, of: s, above: new Map() };
  return names;
}
/** A land's name goes above its marker where one of its places would sit under the name (and there is nothing up there). */
function nameAbove(s: Scene, l: LandMark, z: number, tall: number): boolean {
  if (l.event || z < PLACES[0]) return false;
  if (l.built) return true;
  if (!l.seen || l.siege || l.banner || l.owner || l.quest || l.claimed) return false;
  let up = shown?.above.get(l.id);
  if (up === undefined) {
    const list = s.places(l.id, true);
    if (!list) return false;
    const r = landRadius(l, z), q = placeRadius(z), half = widthOf(l.name, `600 ${nameSize(l, z)}px ${SERIF}`) / 2 + q;
    const hits = (from: number, to: number) => list.some((p) => {
      const dx = (p.x - l.x) * z, dy = (p.y - l.y) * z;
      return Math.hypot(dx, dy) >= r + q * 0.7 && Math.abs(dx) < half && dy > from - q && dy < to + q;
    });
    up = hits(r + 4, r + 4 + tall) && !hits(-r - 4 - tall, -r - 4);
    shown?.above.set(l.id, up);
  }
  return up;
}

// --- A frame ----------------------------------------------------------------------------------------

export function viewOf(cam: Cam, w: number, h: number, margin = 0): View {
  const a = (w / 2 + margin) / cam.z, b = (h / 2 + margin) / cam.z;
  return { x0: cam.x - a, y0: cam.y - b, x1: cam.x + a, y1: cam.y + b };
}

/** The tiles to have ready: the coarsest step (it stands in for everything), what is on screen where the zoom is heading, then what lies just outside. */
export function tilesWanted(box: Scene['box'], cam: Cam, w: number, h: number, dpr: number, moving: boolean): TileAt[] {
  const t = tierFor(cam.z * dpr);
  const all: View = { x0: box.x0, y0: box.y0, x1: box.x0 + box.w, y1: box.y0 + box.h };
  const low = tilesIn(all, box, 0), now = tilesIn(viewOf(cam, w, h), box, t);
  if (moving) return [...low, ...now];
  const have = new Set(now.map((a) => `${a.i},${a.j}`));
  const next = tilesIn(viewOf(cam, w, h, 220), box, t).filter((a) => !have.has(`${a.i},${a.j}`));
  // One step further out, so zooming out starts on a sharp picture.
  return [...low, ...now, ...next, ...(t > 1 ? tilesIn(viewOf(cam, w, h, 300), box, t - 1) : [])];
}

function drawTiles(g: CanvasRenderingContext2D, s: Scene, cam: Cam, w: number, h: number, dpr: number, q: number, store: TileStore) {
  const { box } = s, v = viewOf(cam, w, h), t = tierFor(cam.z * dpr);
  // Tiles are placed on whole pixels of the screen, so no seams show between them.
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.imageSmoothingEnabled = true;
  const z = cam.z * q, ox = Math.round((w / 2) * q - (cam.x - box.x0) * z), oy = Math.round((h / 2) * q - (cam.y - box.y0) * z);
  const span = spanOf(t);
  for (const { i, j } of tilesIn(v, box, t)) {
    const x0 = Math.round(ox + i * span * z), y0 = Math.round(oy + j * span * z);
    const x1 = Math.round(ox + (i + 1) * span * z), y1 = Math.round(oy + (j + 1) * span * z);
    const pic = store.get(t, i, j);
    if (pic) {
      g.drawImage(pic, x0, y0, x1 - x0, y1 - y0);
      continue;
    }
    // Not there yet: finer ones already there (zooming out), over the part of the nearest coarser tile that covers it.
    const fine = [0, 1, 2, 3].map((n) => (t + 1 < TIERS.length ? (store.get(t + 1, i * 2 + (n & 1), j * 2 + (n >> 1)) ?? undefined) : undefined));
    if (!fine.every(Boolean))
      for (let c = t - 1; c >= 0; c--) {
        const f = TIERS[t] / TIERS[c], ci = Math.floor(i / f), cj = Math.floor(j / f), up = store.get(c, ci, cj);
        if (!up) continue;
        const part = TILE / f;
        g.drawImage(up, (i - ci * f) * part, (j - cj * f) * part, part, part, x0, y0, x1 - x0, y1 - y0);
        break;
      }
    fine.forEach((f, n) => {
      if (!f) return;
      const a = n & 1, b = n >> 1;
      const fx = Math.round(ox + (i + a / 2) * span * z), fy = Math.round(oy + (j + b / 2) * span * z);
      g.drawImage(f, fx, fy, Math.round(ox + (i + (a + 1) / 2) * span * z) - fx, Math.round(oy + (j + (b + 1) / 2) * span * z) - fy);
    });
  }
}

function along(pts: Pt2[], t: number): { at: Pt2; i: number } {
  let len = 0;
  for (let i = 1; i < pts.length; i++) len += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
  let left = len * Math.max(0, Math.min(1, t));
  for (let i = 1; i < pts.length; i++) {
    const [a, b] = [pts[i - 1], pts[i]], d = Math.hypot(b[0] - a[0], b[1] - a[1]);
    if (left <= d || i === pts.length - 1) return { at: [a[0] + (b[0] - a[0]) * (left / (d || 1)), a[1] + (b[1] - a[1]) * (left / (d || 1))], i };
    left -= d;
  }
  return { at: pts[0], i: 1 };
}

/** Draws the map. `busy` while the camera moves: work that can wait (placing more small marks) waits. The canvas has
    `q` pixels to a screen pixel: `dpr`, or fewer while it moves on a slow device. */
export function drawMap(g: CanvasRenderingContext2D, s: Scene, cam: Cam, w: number, h: number, dpr: number, store: TileStore, busy: boolean, q = dpr) {
  const { z } = cam;
  g.setTransform(1, 0, 0, 1, 0, 0);
  g.globalAlpha = 1;
  g.fillStyle = '#15120e';
  g.fillRect(0, 0, w * q, h * q);
  drawTiles(g, s, cam, w, h, dpr, q, store);
  /** Map to screen. */
  const X = (x: number) => (x - cam.x) * z + w / 2, Y = (y: number) => (y - cam.y) * z + h / 2;
  const onMap = () => g.setTransform(z * q, 0, 0, z * q, (w / 2 - cam.x * z) * q, (h / 2 - cam.y * z) * q);
  const onScreen = () => g.setTransform(q, 0, 0, q, 0, 0);
  g.lineJoin = g.lineCap = 'round';

  if (s.focus) {
    const v = viewOf(cam, w, h, 50);
    onMap();
    const rest = new Path2D();
    rest.rect(v.x0, v.y0, v.x1 - v.x0, v.y1 - v.y0);
    rest.addPath(s.focus);
    g.fillStyle = 'rgba(21,18,14,0.62)';
    g.fill(rest, 'evenodd');
    g.fillStyle = 'rgba(190,168,124,0.32)';
    g.fill(s.focus);
    g.strokeStyle = 'rgba(20,12,4,0.55)';
    g.lineWidth = 5 / z;
    g.stroke(s.focus);
    g.strokeStyle = GOLD;
    g.lineWidth = 1.6 / z;
    g.stroke(s.focus);
    onScreen();
    return;
  }

  onMap();
  for (const o of s.outlines) {
    g.strokeStyle = 'rgba(20,12,4,0.55)';
    g.lineWidth = (o.wide + 2.6) / z;
    g.stroke(o.path);
    g.strokeStyle = o.color;
    g.lineWidth = o.wide / z;
    g.stroke(o.path);
  }
  onScreen();

  // Roads: a dark bed with a pale track on it; the ones you can take now are red.
  const seenAt = (x: number, y: number, m: number) => x > -m && x < w + m && y > -m && y < h + m;
  const roads = s.roads.filter((r) => {
    const a = r.pts[0], b = r.pts[r.pts.length - 1];
    const ax = X(a[0]), ay = Y(a[1]), bx = X(b[0]), by = Y(b[1]);
    return Math.max(ax, bx) > -30 && Math.min(ax, bx) < w + 30 && Math.max(ay, by) > -30 && Math.min(ay, by) < h + 30;
  });
  const lay = (list: RoadLine[], color: string, wide: number, dash: number[] = []) => {
    g.strokeStyle = color;
    g.lineWidth = wide;
    g.setLineDash(dash);
    // Up close one stroke per road: a single path of them all is slow to draw where no graphics chip helps. From far
    // out there are hundreds of short straight ones, and there one path is the quick way.
    const one = z < 0.3;
    g.beginPath();
    for (const { pts: p } of list) {
      const n = p.length - 1, [a, b] = [p[0], p[n]];
      if (!one) g.beginPath();
      g.moveTo(X(a[0]), Y(a[1]));
      if (one || n < 2) g.lineTo(X(b[0]), Y(b[1]));
      else {
        // The points lie on one curve: its handle follows from the first of them.
        const t = 1 / n, u = 1 - t, c = (k: 0 | 1) => (p[1][k] - u * u * a[k] - t * t * b[k]) / (2 * u * t);
        g.quadraticCurveTo(X(c(0)), Y(c(1)), X(b[0]), Y(b[1]));
      }
      if (!one) g.stroke();
    }
    if (one) g.stroke();
    g.setLineDash([]);
  };
  const m = markScale(z);
  const plain = roads.filter((r) => !r.ship && !r.hot);
  const open = plain.filter((r) => !r.sealed && !r.shut && !r.chain);
  if (z >= 0.13) {
    lay(open, `rgba(10,7,4,${z < 0.3 ? 0.5 : 0.6})`, z < 0.3 ? 1.1 : 4.4 * m);
    if (z >= 0.3) lay(open, 'rgba(168,146,104,0.66)', 2 * m);
  }
  if (z >= 0.3) {
    lay(plain.filter((r) => r.sealed), 'rgba(38,25,13,0.4)', 1.8 * m, [2, 7]);
    lay(plain.filter((r) => r.shut && !r.sealed), 'rgba(120,30,22,0.75)', 2.4 * m, [2, 6]);
    // The chains of Worldsend: a dark cable with links on it.
    const chains = plain.filter((r) => r.chain && !r.shut && !r.sealed);
    lay(chains, 'rgba(24,26,30,0.75)', 2.2 * m);
    lay(chains, 'rgba(190,196,204,0.9)', 4.6 * m, [6 * m, 5 * m]);
  }
  const ships = roads.filter((r) => r.ship && !r.hot);
  if (z < 0.4) lay(ships.filter((r) => r.quiet), 'rgba(170,190,182,0.13)', 1.2, [5, 6]);
  lay(ships.filter((r) => !r.quiet), 'rgba(176,200,194,0.75)', 2, [9, 7]);
  const hot = roads.filter((r) => r.hot);
  lay(hot.filter((r) => !r.ship), 'rgba(30,16,8,0.7)', Math.max(3, 6.4 * m));
  lay(hot.filter((r) => r.ship), 'rgba(16,28,30,0.7)', Math.max(3, 6 * m));
  lay(hot.filter((r) => r.hot === 'mine' && !r.ship && !r.shut), '#b5532e', Math.max(1.6, 3 * m));
  lay(hot.filter((r) => r.hot === 'mine' && r.shut), '#8a2a20', Math.max(1.6, 2.6 * m), [2, 6]);
  lay(hot.filter((r) => r.hot === 'mine' && r.ship), '#8fb4b0', Math.max(1.4, 2.4 * m), [9, 6]);
  lay(hot.filter((r) => r.hot === 'planned' || r.hot === 'going'), '#e0a050', Math.max(2, 3.6 * m), [10, 6]);

  // The small marks of the places inside lands.
  const small = Math.max(0, Math.min(1, (z - PLACES[0]) / (PLACES[1] - PLACES[0])));
  if (small > 0) {
    const r = placeRadius(z), near = 220 * z;
    g.globalAlpha = small;
    for (const l of s.lands) {
      if (!l.seen || !seenAt(X(l.x), Y(l.y), near)) continue;
      for (const p of s.places(l.id, busy) ?? []) {
        const x = X(p.x), y = Y(p.y);
        if (!seenAt(x, y, r * 2) || Math.hypot(p.x - l.x, p.y - l.y) * z < landRadius(l, z) + r * 0.7) continue;
        const { s: pic, k } = placeSprite(p, r, dpr);
        g.drawImage(pic.c, x - (pic.w * k) / 2, y - (pic.h * k) / 2, pic.w * k, pic.h * k);
      }
    }
    g.globalAlpha = 1;
  }

  const names = namesAt(s, z);
  const big = (over: boolean) => {
    for (const n of s.names) {
      const a = bigAlpha(n, z), x = X(n.x), y = Y(n.y);
      if ((n.kind !== 'realm') !== over || a <= 0 || !names.has(n) || !seenAt(x, y, 400)) continue;
      const size = bigSize(n, z);
      word(g, dpr, bigText(n), x, y, bigInk(n, size), a * (over ? 0.95 : 0.85));
    }
  };
  big(false);

  // Times on the roads you can take.
  if (z >= 0.4)
    for (const r of hot) {
      if (!r.label) continue;
      const { at } = along(r.pts, 0.5), x = X(at[0]), y = Y(at[1]);
      if (seenAt(x, y, 60)) plate(g, dpr, r.label, x, y);
    }

  // Lands: markers, then their names over all of them.
  const lands = s.lands.filter((l) => seenAt(X(l.x), Y(l.y), 90));
  for (const l of lands) {
    const x = X(l.x), y = Y(l.y), r = landRadius(l, z);
    if (l.war) {
      g.strokeStyle = l.war === 'war' ? '#d0463b' : '#4a7fc9';
      g.lineWidth = Math.max(1.5, 3 * m);
      g.setLineDash([7 * m, 5 * m]);
      disc(g, x, y, r * 1.32);
      g.stroke();
      g.setLineDash([]);
    }
    if (l.stop) {
      g.strokeStyle = '#e0a050';
      g.lineWidth = 2.5;
      disc(g, x, y, r * 1.25 + 2);
      g.stroke();
    }
    const { s: pic, k } = landSprite(l, r, dpr);
    const mine = l.kind !== 'wild' || l.here || l.selected || l.stop || l.quest || l.event || l.siege || l.war || l.owner || l.claimed;
    const a = mine ? 1 : Math.max(0, Math.min(1, (z - WILDS[0]) / (WILDS[1] - WILDS[0])));
    if (a > 0) {
      g.globalAlpha = a;
      g.drawImage(pic.c, x - (pic.w * k) / 2, y - (pic.h * k) / 2, pic.w * k, pic.h * k);
      g.globalAlpha = 1;
    }
    if (l.owner && r > 9) shield(g, dpr, l.owner, l.ownerGlyph, x - r * 0.84, y - r * 0.84, Math.max(0.55, m));
    if (l.banner && r > 8) {
      const bx = x + r * 0.7, by = y - r * 1.05, q = Math.max(0.6, m);
      g.strokeStyle = '#2a2118';
      g.lineWidth = 2 * q;
      g.beginPath();
      g.moveTo(bx, by);
      g.lineTo(bx, by + 22 * q);
      g.stroke();
      g.beginPath();
      g.moveTo(bx, by);
      g.lineTo(bx + 15 * q, by + 4 * q);
      g.lineTo(bx, by + 9 * q);
      g.closePath();
      g.fillStyle = l.banner.color;
      g.fill();
      g.strokeStyle = l.banner.charter ? '#e8c25a' : '#2a2118';
      g.lineWidth = l.banner.charter ? 1.8 : 1;
      g.stroke();
    }
    if (r > 9) {
      if (l.risky && l.seen && !l.sealed && l.pic) word(g, dpr, '⚠', x + r * 0.78, y + r * 0.78, { font: `${Math.round(12 + 3 * m)}px ${GLYPH}`, size: 14, fill: '#e0a050', halo: DARK, wide: 2.4 });
      if (l.quest) word(g, dpr, '📜', x + r * 0.8, y - r * 0.72, { font: `${Math.round(9 + 6 * m)}px ${SANS}`, size: 15, fill: TEXT, halo: 'rgba(0,0,0,0)', wide: 1 });
    }
    if (l.claimed) badge(g, dpr, '⚑', x - r * 1.0, y + r * 1.0, '#d0463b', '#e8a39c');
    if (l.event && z > TINY * 0.7) badge(g, dpr, l.event, x, y - r - EVENT_UP, '#b0562e', LIGHT);
    if (l.siege) badge(g, dpr, '⚔', x + r * 1.05, y - r * 1.05, l.siege, '#e0c27a');
  }
  if (s.walker) {
    // Between the two markers, not under them.
    const { pts, t } = s.walker, ends = (28 * m) / (Math.hypot(pts[pts.length - 1][0] - pts[0][0], pts[pts.length - 1][1] - pts[0][1]) * z || 1), off = Math.min(0.4, ends);
    const { at } = along(pts, off + Math.max(0, Math.min(1, t)) * (1 - 2 * off)), x = X(at[0]), y = Y(at[1]);
    if (seenAt(x, y, 40)) {
      const img = s.walker.pic ? pic(s.walker.pic) : null, r = 13;
      disc(g, x, y, r + 1.5);
      g.fillStyle = DARK;
      g.fill();
      g.save();
      disc(g, x, y, r);
      g.clip();
      g.fillStyle = GOLD;
      g.fillRect(x - r, y - r, r * 2, r * 2);
      if (img) g.drawImage(img, x - r, y - r, r * 2, r * 2);
      else word(g, dpr, '🧝', x, y + 0.5, { font: `15px ${SANS}`, size: 15, fill: TEXT, halo: 'rgba(0,0,0,0)', wide: 1 });
      g.restore();
      g.strokeStyle = LIGHT;
      g.lineWidth = 2.2;
      disc(g, x, y, r);
      g.stroke();
    }
  }
  const sub = subShown(z);
  for (const l of lands) {
    if (!names.has(l)) continue;
    const size = nameSize(l, z), x = X(l.x), r = landRadius(l, z), tall = size + (sub ? 15 : 3);
    const y = Y(l.y) + (nameAbove(s, l, z, tall) ? -r - (l.owner ? 9 : 3) - tall + size * 0.5 : r + 5 + size * 0.5);
    word(g, dpr, l.name, x, y, { font: `600 ${size}px ${SERIF}`, size, fill: l.seen ? TEXT : '#a39573', halo: HALO, wide: 2.6 });
    if (sub) word(g, dpr, l.sub, x, y + size * 0.5 + 8, { font: `500 11.5px ${SANS}`, size: 11.5, fill: l.risky ? '#e08a66' : '#b8a884', halo: HALO, wide: 2.4 });
  }
  big(true);
}

function plate(g: CanvasRenderingContext2D, dpr: number, text: string, x: number, y: number) {
  const font = `600 12px ${SANS}`;
  const s = sprite(`r|${dpr}|${text}`, dpr, () => [widthOf(text, font) + 16, 21], (c) => {
    const w = widthOf(text, font) + 12, h = 18;
    c.beginPath();
    if (c.roundRect) c.roundRect(-w / 2, -h / 2, w, h, 9);
    else c.rect(-w / 2, -h / 2, w, h);
    c.fillStyle = 'rgba(29,23,16,0.92)';
    c.fill();
    c.strokeStyle = 'rgba(201,161,74,0.65)';
    c.lineWidth = 1;
    c.stroke();
    c.font = font;
    c.textBaseline = 'middle';
    c.fillStyle = '#ead9ae';
    c.fillText(text, 0, 0.7);
  });
  stamp(g, dpr, s, x, y);
}

function badge(g: CanvasRenderingContext2D, dpr: number, glyph: string, x: number, y: number, rim: string, ink: string) {
  stamp(g, dpr, sprite(`b|${dpr}|${glyph}|${rim}`, dpr, () => [27, 27], (c) => {
    disc(c, 0, 0, 11);
    c.fillStyle = DARK;
    c.fill();
    c.strokeStyle = rim;
    c.lineWidth = 2.2;
    c.stroke();
    c.font = `12px ${GLYPH}`;
    c.textBaseline = 'middle';
    c.fillStyle = ink;
    c.fillText(glyph, 0, 0.8);
  }), x, y);
}

function shield(g: CanvasRenderingContext2D, dpr: number, color: string, glyph: string, x: number, y: number, k: number) {
  const s = sprite(`s|${dpr}|${color}|${glyph}`, dpr, () => [24, 28], (c) => {
    c.beginPath();
    c.moveTo(-9, -11);
    c.lineTo(9, -11);
    c.lineTo(9, -2);
    c.quadraticCurveTo(9, 7, 0, 11);
    c.quadraticCurveTo(-9, 7, -9, -2);
    c.closePath();
    c.fillStyle = color;
    c.fill();
    c.strokeStyle = '#17130d';
    c.lineWidth = 1.6;
    c.stroke();
    c.font = `11px ${GLYPH}`;
    c.textBaseline = 'middle';
    c.fillStyle = '#17130d';
    c.fillText(glyph, 0, -1.5);
  });
  g.drawImage(s.c, x - (s.w * k) / 2, y - (s.h * k) / 2, s.w * k, s.h * k);
}

// --- What is under the pointer ------------------------------------------------------------------------

export type Hit = { land: LandMark } | { place: PlaceMark; of: string } | { event: LandMark } | null;
/** The marker at a point of the screen (sx, sy from the canvas's corner), the nearest one if they overlap. */
export function hitAt(s: Scene, cam: Cam, w: number, h: number, sx: number, sy: number, reach: number): Hit {
  const { z } = cam, mx = cam.x + (sx - w / 2) / z, my = cam.y + (sy - h / 2) / z;
  let best: Hit = null, bd = Infinity;
  for (const l of s.lands) {
    const dx = (mx - l.x) * z, dy = (my - l.y) * z;
    if (Math.abs(dx) > 340 * z + 80 || Math.abs(dy) > 340 * z + 80) continue;
    const r = landRadius(l, z);
    if (l.event && z > TINY * 0.7 && Math.hypot(dx, dy + r + EVENT_UP) < 13) return { event: l };
    const d = Math.hypot(dx, dy) - r;
    if (d < reach && d < bd) [best, bd] = [{ land: l }, d];
    if (!placesShown(z) || !l.seen) continue;
    for (const p of s.places(l.id, true) ?? []) {
      if (Math.hypot(p.x - l.x, p.y - l.y) * z < r + placeRadius(z) * 0.7) continue;
      const q = Math.hypot((mx - p.x) * z, (my - p.y) * z) - placeRadius(z);
      if (q < Math.min(reach, 9) && q < bd) [best, bd] = [{ place: p, of: l.id }, q];
    }
  }
  return best;
}
