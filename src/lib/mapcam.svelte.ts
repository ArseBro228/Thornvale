// v0.34.1: the world map's camera (since v0.45.2 the skill tree's too). It moves in one place, once per frame: dragging, two fingers, the mouse wheel,
// the buttons and flights to a land all go through here, and everything on the map (the canvas, the region's
// drawing, the pulsing rings) follows the same `at` in the same frame, so nothing slides against anything else.
import type { Cam } from './mapdraw';

const reduced = () => typeof matchMedia !== 'undefined' && matchMedia('(prefers-reduced-motion: reduce)').matches;
/** Milliseconds in which a wheel zoom covers about two thirds of the way left. */
const EASE = 55;
/** How long a thrown map keeps sliding. */
const GLIDE = 300;

export class MapCam {
  /** Where the camera is right now. */
  at = $state.raw<Cam>({ x: 0, y: 0, z: 1 });
  /** The zoom it last came to rest at (or is flying to): sizes that need working out follow this one, not every frame. */
  zoom = $state(1);
  /** True while it moves by itself or under a hand. */
  moving = $state(false);
  w = $state(0);
  h = $state(0);
  max = 8;
  /** The farthest out: the whole world in view, with a little room around it. */
  min = $derived.by(() => (this.w && this.box().w ? Math.min(0.25, Math.min((this.w - this.side()) / this.box().w, (this.h - this.low()) / this.box().h) * 0.96) : 0.25));

  private raf = 0;
  private last = 0;
  private rest: ReturnType<typeof setTimeout> | undefined;
  private zoomTo: { z: number; sx: number; sy: number } | null = null;
  private flight: { from: Cam; to: Cam; t: number; ms: number } | null = null;
  private slide: { vx: number; vy: number } | null = null;
  private next: Cam | null = null;
  private held = false;

  /** `low`: how much of the frame's lower part is covered (the panel sheet on a phone); `side`: how much of its right part (the card of the skill tree). */
  constructor(private box: () => { x0: number; y0: number; w: number; h: number }, private low = () => 0, private side = () => 0) {}

  /** Inside the zoom range, and over the world: close up any point can come to the middle of the screen, and the
      farther out it is, the nearer the world stays to the middle, until all of it is in view. */
  private keep(c: Cam): Cam {
    const b = this.box(), z = Math.min(this.max, Math.max(this.min, c.z));
    const near = (v: number, from: number, size: number, screen: number) => {
      const reach = (size / 2) * Math.min(1, Math.max(0, ((size * z) / (screen || 1) - 0.98) / 0.8)), mid = from + size / 2;
      return Math.min(mid + reach, Math.max(mid - reach, v));
    };
    const low = this.low(), up = low / 2 / z, side = this.side(), left = side / 2 / z;
    return { x: near(c.x - left, b.x0, b.w, this.w - side) + left, y: near(c.y - up, b.y0, b.h, this.h - low) + up, z };
  }

  private run() {
    this.moving = true;
    clearTimeout(this.rest);
    if (this.raf) return;
    this.last = performance.now();
    this.raf = requestAnimationFrame(this.frame);
  }

  private frame = (now: number) => {
    this.raf = 0;
    const dt = Math.min(64, Math.max(1, now - this.last));
    this.last = now;
    let c = this.next ?? this.at;
    this.next = null;
    if (this.flight) {
      const f = this.flight;
      f.t += dt;
      const t = Math.min(1, f.t / f.ms), e = t < 0.5 ? 4 * t ** 3 : 1 - (-2 * t + 2) ** 3 / 2;
      const z = f.from.z * (f.to.z / f.from.z) ** e;
      // The way over the map goes with the zoom, so the target grows from where it is on the screen.
      const p = Math.abs(f.to.z / f.from.z - 1) < 0.02 ? e : (1 / f.from.z - 1 / z) / (1 / f.from.z - 1 / f.to.z);
      c = { x: f.from.x + (f.to.x - f.from.x) * p, y: f.from.y + (f.to.y - f.from.y) * p, z };
      if (t >= 1) {
        c = f.to;
        this.flight = null;
      }
    } else if (this.zoomTo) {
      const t = this.zoomTo, close = Math.abs(Math.log(t.z / c.z)) < 0.004;
      c = this.scaled(c, close ? t.z : c.z * (t.z / c.z) ** (1 - Math.exp(-dt / EASE)), t.sx, t.sy);
      if (close) this.zoomTo = null;
    } else if (this.slide) {
      const s = this.slide, k = Math.exp(-dt / GLIDE);
      c = { ...c, x: c.x - (s.vx * dt) / c.z, y: c.y - (s.vy * dt) / c.z };
      s.vx *= k;
      s.vy *= k;
      if (Math.hypot(s.vx, s.vy) < 0.02) this.slide = null;
    }
    this.at = this.keep(c);
    if (this.flight || this.zoomTo || this.slide) this.raf = requestAnimationFrame(this.frame);
    else if (!this.held) this.settle();
  };

  /** It has stopped: a moment later the sizes that wait for it are worked out again. */
  private settle() {
    clearTimeout(this.rest);
    this.rest = setTimeout(() => {
      this.moving = false;
      this.zoom = this.at.z;
    }, 90);
  }

  /** The camera after zooming to `z` with the map point under sx, sy (screen) staying there. */
  private scaled(c: Cam, z: number, sx: number, sy: number): Cam {
    z = Math.min(this.max, Math.max(this.min, z));
    const dx = sx - this.w / 2, dy = sy - this.h / 2;
    return { x: c.x + dx / c.z - dx / z, y: c.y + dy / c.z - dy / z, z };
  }

  /** Stops whatever it is doing, where it is. */
  stop() {
    this.flight = this.zoomTo = this.slide = null;
  }

  /** A hand is on the map: it follows the hand and does not come to rest until it lets go. A flight goes on until
      the hand moves (the second press of a double click must not stop the flight the first one began). */
  hold() {
    this.held = true;
    this.zoomTo = this.slide = null;
    clearTimeout(this.rest);
  }

  release(vx = 0, vy = 0) {
    this.held = false;
    if (Math.hypot(vx, vy) > 0.15 && !reduced()) this.slide = { vx, vy };
    if (this.moving) this.run();
  }

  /** Moves by a drag of dx, dy screen pixels and zooms `by` around sx, sy. */
  drag(dx: number, dy: number, by = 1, sx = 0, sy = 0) {
    this.stop();
    let c = this.next ?? this.at;
    c = { ...c, x: c.x - dx / c.z, y: c.y - dy / c.z };
    if (by !== 1) c = this.scaled(c, c.z * by, sx, sy);
    this.next = this.keep(c);
    this.run();
  }

  /** Eases the zoom by a factor around a point of the screen (its middle if none is given). */
  zoomBy(f: number, sx = this.w / 2, sy = this.h / 2) {
    this.flight = this.slide = null;
    const z = Math.min(this.max, Math.max(this.min, (this.zoomTo?.z ?? this.at.z) * f));
    this.zoomTo = { z, sx, sy };
    this.run();
  }

  /** Where it is going to be: tiles are asked for there. */
  get target(): Cam {
    return this.flight?.to ?? (this.zoomTo ? this.scaled(this.at, this.zoomTo.z, this.zoomTo.sx, this.zoomTo.sy) : this.at);
  }

  /** Flies to a point, or is there at once. */
  goTo(to: Cam, fly = true) {
    this.stop();
    this.next = null;
    to = this.keep(to);
    if (!fly || !this.w || reduced()) {
      this.at = to;
      this.zoom = to.z;
      return;
    }
    const far = Math.hypot(to.x - this.at.x, to.y - this.at.y) * Math.min(to.z, this.at.z), turns = Math.abs(Math.log2(to.z / this.at.z));
    if (far < 1 && turns < 0.01) return;
    this.zoom = to.z;
    this.flight = { from: this.at, to, t: 0, ms: Math.min(620, 220 + far * 0.18 + turns * 90) };
    this.run();
  }

  /** The part you can see has changed (the sheet was folded): the world goes back to its middle if it was held there. */
  refit() {
    const to = this.keep(this.at);
    if (!this.held && Math.hypot(to.x - this.at.x, to.y - this.at.y) * to.z > 2) this.goTo(to);
  }

  destroy() {
    cancelAnimationFrame(this.raf);
    clearTimeout(this.rest);
  }
}
