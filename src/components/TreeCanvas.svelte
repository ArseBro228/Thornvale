<script lang="ts">
  // v0.34.7: the skill tree itself: a painted sheet inside a scroller. Drag to move, wheel or pinch to zoom, tap a node.
  // The picture is one string (treeart.ts); what changes while you play is a class on a node or the layer of gold vines.
  // While you zoom, the sheet is only stretched (cheap, also on phones); it is drawn anew when you stop.
  import { flushSync, tick, untrack, type Snippet } from 'svelte';
  import NavIcon from './NavIcon.svelte';
  import { CREST_DEFS } from '../lib/crests';
  import { GROW_RING, dotted, gateLink, goldVine, lightOf, nodeColor, openFog, type Bit, type TreeMap, type TreePicture } from '../lib/treeart';
  import { paintWood, type Wood } from '../lib/crowns';
  import { WIDE } from '../lib/treespace';

  let {
    map, picture, wood = null, graft = null, own, open, route, off, lit, grown, selected, startId, backdrop, big = $bindable(false), hand = false, tools, onpick,
  }: {
    map: TreeMap; picture: TreePicture;
    /** A subclass tree has a trunk and leaves under its nodes. */
    wood?: Wood | null;
    /** The graft and the node it holds. */
    graft?: [string, string] | null;
    /** Ids: what the hero has, can learn now, the road to the chosen node, and what is closed for good (the other half of a fork, a second gate). */
    own: Set<string>; open: Set<string>; route: Set<string>; off: Set<string>;
    /** What a filter found; null when no filter is on. */
    lit: Set<string> | null;
    /** Growing nodes: how far each is (0 to 1). */
    grown: Record<string, number>;
    selected: string | null; startId: string | null; backdrop: string | null; big?: boolean;
    /** v0.43.5: on a phone the tree is the whole screen: a column of small buttons, and a tap on nothing lets the chosen node go. */
    hand?: boolean;
    /** More buttons for that column. */
    tools?: Snippet;
    onpick: (id: string | null) => void;
  } = $props();

  let scroller = $state<HTMLDivElement>();
  let sheet = $state<HTMLDivElement>();
  let zoom = $state(0.5);
  let wide = $state(1000);
  const web = $derived(map.view === 'web');
  const box = $derived(map.box);
  const ZMIN = $derived(web ? Math.min(0.035, 330 / box.w) : 0.06), ZMAX = $derived(web ? 1.5 : 2);
  /** v0.45.0: from this far away the small nodes are dots (treeart.ts), and the named ones grow into the space of their circles. */
  const FAR = 0.27;
  /** The zoom the shared tree opens with: names can be read, and a phone still shows your crest with the circles around it. */
  const near = $derived(wide < 600 ? 0.345 : 0.42);

  // Names and crests keep a readable size when the tree gets small; small things disappear.
  const crest = $derived(Math.min(web ? 2.2 * WIDE : 1.35, Math.max(1, (web ? 21 : 24) / (88 * zoom))));
  const names = $derived(Math.max(17, 12.5 / zoom));
  const crestNames = $derived(Math.max(30, (wide < 600 ? 12 : 15) / zoom));
  // v0.36.3: the shared tree is spread out (treeart.ts); from far away its nodes grow a little into the free space, so they stay easy to see.
  const node = $derived(!web ? 1 : zoom < FAR ? Math.min(1.7, 0.29 / zoom) : Math.min(1.45, Math.max(1, 0.3 / zoom)));
  const lod = $derived(`${zoom < FAR ? 'far' : zoom < (web ? 0.34 : 0.42) ? 'mid' : 'near'}${web ? ' web' : ''}${zoom < (wide < 700 ? (web ? 0.105 : 0.17) : web ? 0.085 : 0) ? ' tiny' : ''}`);

  // ------------------------------------------------------------------ what changes while you play
  const fogOpen = $derived(web ? openFog(map, startId ? [startId, ...own] : own) : new Set<number>());
  const has = (id: string) => own.has(id) || id === startId;
  const gold = $derived.by(() => {
    const mine = map.edges.filter((e) => has(e.a) && has(e.b));
    let s = '';
    for (const c of map.circles) {
      if (c.ids.filter((id) => own.has(id)).length < c.need) continue;
      s += `<circle cx="${c.x}" cy="${c.y}" r="${c.r}" fill="${c.color}" fill-opacity=".26"/><circle cx="${c.x}" cy="${c.y}" r="${c.r * 1.9}" fill="${lightOf(c.color)}" opacity=".75"/><circle cx="${c.x}" cy="${c.y}" r="${c.r + 31}" fill="none" stroke="#ffe39a" stroke-width="3"/><circle class="spin" style="transform-origin:${c.x}px ${c.y}px" cx="${c.x}" cy="${c.y}" r="${c.r + 41}" fill="none" stroke="${c.color}" stroke-width="8" stroke-dasharray="3 15"/>`;
    }
    for (const p of map.nodes) {
      if (p.kind !== 'gate' || !p.gate || !own.has(p.id) || p.id > p.gate) continue;
      const d = gateLink(map.at[p.id], map.at[p.gate]), c = nodeColor(p, '');
      s += `<g fill="none" stroke="${c}" stroke-linecap="round"><path d="${d}" stroke-width="46" stroke-opacity=".12"/><path d="${d}" stroke-width="16" stroke-opacity=".3"/><path d="${d}" stroke="#fff" stroke-width="5" stroke-opacity=".8" stroke-dasharray="2 26"/></g>`;
    }
    if (graft && map.at[graft[0]] && map.at[graft[1]]) {
      const d = gateLink(map.at[graft[0]], map.at[graft[1]]);
      s += `<g fill="none" stroke="#9fe07f" stroke-linecap="round"><path d="${d}" stroke-width="26" stroke-opacity=".16"/><path d="${d}" stroke-width="8" stroke-opacity=".55"/><path d="${d}" stroke="#f4ffe9" stroke-width="3" stroke-dasharray="3 15"/></g>`;
    }
    if (mine.length) s += goldVine(mine.map((e) => e.d).join(''), mine.map((e) => e.thorn).join(''));
    if (route.size) {
      const way = map.edges.filter((e) => (route.has(e.a) || has(e.a)) && (route.has(e.b) || has(e.b)) && (route.has(e.a) || route.has(e.b)));
      const d = way.map((e) => e.d).join('');
      s += `<path d="${d}" fill="none" stroke="#1b2a12" stroke-width="15" stroke-linecap="round"/><path d="${d}" fill="none" stroke="#a6dd8c" stroke-width="7" stroke-linecap="round" stroke-dasharray="16 13"/>`;
    }
    return s;
  });

  /** The small nodes of the hero, and those a filter found, as dots. */
  const myDots = $derived(web ? dotted(map, map.nodes.filter((p) => own.has(p.id)), () => '#ffe39a', 52) : '');
  const litDots = $derived(web && lit ? dotted(map, map.nodes.filter((p) => lit.has(p.id) && (map.sec[p.id] < 0 || fogOpen.has(map.sec[p.id]))), () => '#fff6d8', 78) : '');

  let els: { id: string; bit: Bit; node: SVGGElement; base: string; name: SVGGElement | null; now: string }[] = [];
  let hidden: { el: SVGGElement; sec: number; fog: boolean }[] = [];
  // v0.42.3: the shared tree has 1,100 nodes, ten elements each, and a phone shows thirty of them. A node is put on the sheet when the window
  // comes near it: those in sight at once, those around them in the frames after that. With a mouse the named ones follow while nothing else is to be done, so that
  // the Tab key and the search of the browser find them all.
  // v0.45.0: 4,000 nodes now. Seen from far away the small ones are only dots, and of what was drawn on the way at most MOST stay on the sheet.
  const NEAR = 260, AT_ONCE = 140, A_FRAME = 50, MOST = 1000;   // px around the window; nodes in sight, and nodes at its margin, that are drawn in one go
  let layers: (SVGGElement | undefined)[] = $state([]);
  let waiting: Bit[] = [];
  let later = 0, idle = 0;
  const lazy = 'requestIdleCallback' in globalThis;   // (not in Safari)
  const calm = () => { cancelAnimationFrame(later); if (lazy) cancelIdleCallback(idle); else clearTimeout(idle); later = idle = 0; };
  const sectors = (from: ParentNode) => { for (const el of from.querySelectorAll<SVGGElement>('[data-sec], [data-fog]')) hidden.push({ el, sec: Number(el.dataset.sec ?? el.dataset.fog), fog: 'fog' in el.dataset }); };
  $effect(() => {
    const all = picture.bits;
    if (!sheet || layers.length < 4) return;
    untrack(() => {
      calm();
      for (const l of layers) l!.textContent = '';
      els = []; hidden = [];
      sectors(sheet!);
      lift();
      waiting = all.slice();
      if (shown) fill();   // the first look goes to its place, and fills it (look)
    });
    return calm;
  });
  /** Puts nodes on the sheet: the nearest to the middle of the window first. */
  function put(list: Bit[]) {
    if (!list.length) return;
    const now = new Set(list), had = layers.map((l) => l!.childElementCount);
    waiting = waiting.filter((b) => !now.has(b));
    for (const on of [0, 1, 2]) layers[on]!.insertAdjacentHTML('beforeend', list.map((b) => (b.on === on ? b.html : '')).join(''));
    layers[3]!.insertAdjacentHTML('beforeend', list.map((b) => b.sign).join(''));
    const fresh = (i: number) => [...layers[i]!.children].slice(had[i]) as SVGGElement[];
    const names = new Map(fresh(3).map((g) => [g.dataset.n!, g])), bits = new Map(list.map((b) => [b.id, b]));
    for (const node of [0, 1, 2].flatMap(fresh)) els.push({ id: node.dataset.i!, bit: bits.get(node.dataset.i!)!, node, base: node.getAttribute('class')!, name: names.get(node.dataset.i!) ?? null, now: '' });
    for (const g of [0, 1, 2, 3].flatMap(fresh)) if (g.dataset.sec) hidden.push({ el: g, sec: Number(g.dataset.sec), fog: false });
    dress(); lift();
  }
  /** Takes the nodes furthest from the middle of the window (in the units of the tree) off the sheet again. */
  function thin(x: number, y: number) {
    if (els.length <= MOST) return;
    const far = (e: (typeof els)[number]) => Math.hypot(e.bit.x - x, e.bit.y - y) - (e.bit.on === 2 ? 4000 : 0);
    els.sort((a, b) => far(a) - far(b));
    for (const e of els.splice(MOST - 200)) { e.node.remove(); e.name?.remove(); waiting.push(e.bit); }
    hidden = hidden.filter((h) => h.el.isConnected);
  }
  function fill() {
    if (!scroller || !sheet || !waiting.length) return;
    calm();
    const s = live ?? { x: 0, y: 0, s: 1 }, z = zoom * s.s, w = scroller.clientWidth, h = scroller.clientHeight;
    const l = scroller.scrollLeft - sheet.offsetLeft - s.x, t = scroller.scrollTop - sheet.offsetTop - s.y;
    const near: { b: Bit; d: number }[] = [];
    let seen = 0;
    for (const b of waiting) {
      if (web && z < FAR && b.on < 2 && b.id !== selected) continue;
      const x = (b.x - box.x) * z - l, y = (b.y - box.y) * z - t, out = Math.max(-x, x - w, -y, y - h);   // px outside the window
      if (out > NEAR) continue;
      if (out < 40) seen++;
      near.push({ b, d: out < 40 ? Math.hypot(x - w / 2, y - h / 2) / 1e6 : out });   // what is in sight comes first, from the middle on
    }
    const now = seen ? Math.min(seen, AT_ONCE) : A_FRAME;
    put(near.sort((a, b) => a.d - b.d).slice(0, now).map((n) => n.b));
    if (near.length > now) { later = requestAnimationFrame(fill); return; }
    thin((l + w / 2) / z + box.x, (t + h / 2) / z + box.y);
    if (matchMedia('(hover: hover)').matches) {
      const named = () => waiting.filter((b) => b.on === 2 || !web);
      const rest = () => { idle = 0; put(named().slice(0, 60)); if (named().length) idle = soon(rest); };
      if (named().length) idle = soon(rest);
    }
  }
  const soon = (f: () => void): number => (lazy ? requestIdleCallback(f, { timeout: 3000 }) : window.setTimeout(f, 200));
  const scrolled = () => { if (waiting.length && !later) later = requestAnimationFrame(() => { later = 0; fill(); }); };
  function dress() {
    for (const e of els) {
      const hit = lit ? lit.has(e.id) : false;
      const c = `${e.base}${has(e.id) ? ' own' : open.has(e.id) ? ' open' : ''}${e.id === selected ? ' sel' : ''}${route.has(e.id) ? ' route' : ''}${off.has(e.id) ? ' off' : ''}${lit ? (hit ? ' lit' : ' dim') : ''}`;
      if (c === e.now) continue;
      e.now = c;
      e.node.setAttribute('class', c);
      e.name?.setAttribute('class', `lg${has(e.id) ? ' own' : ''}${lit ? (hit ? ' lit' : ' dim') : ''}`);
      const ring = e.node.querySelector('.grown');
      if (ring) ring.setAttribute('stroke-dasharray', `${GROW_RING * (grown[e.id] ?? 0)} ${GROW_RING}`);
    }
  }
  function lift() {
    for (const h of hidden) h.el.style.display = fogOpen.has(h.sec) === h.fog ? 'none' : '';
  }
  $effect(() => { void [own, open, route, off, lit, selected, startId, grown]; untrack(dress); });
  $effect(() => { void fogOpen; untrack(lift); });
  $effect(() => { void wide; untrack(() => { if (shown) fill(); }); });

  // The wood is painted once and only stretched after that. A look at the shared tree takes the canvas away: the new one is painted again.
  let canvas = $state<HTMLCanvasElement>();
  let painted: { on: HTMLCanvasElement; key: string } | null = null;
  $effect(() => {
    if (!canvas || !wood) return;
    const key = JSON.stringify(wood);
    if (painted?.on === canvas && painted.key === key) return;
    painted = { on: canvas, key };
    const k = matchMedia('(hover: none)').matches ? 0.5 : 0.85, cv = canvas, w = wood;
    cv.width = Math.round(box.w * k); cv.height = Math.round(box.h * k);
    const ctx = cv.getContext('2d');
    if (!ctx) return;
    ctx.setTransform(k, 0, 0, k, -box.x * k, -box.y * k);
    paintWood(ctx, w);
  });

  // ------------------------------------------------------------------ move and zoom
  let live: { x: number; y: number; s: number } | null = null;
  let settle: ReturnType<typeof setTimeout> | undefined;
  // v0.43.5: on a phone a card lies over the lower part of the window (on its side: the right part). The rest is the free part: what is
  // shown "in the middle" is shown in the middle of that.
  let under = 0, beside = 0;
  let keys = $state<HTMLDivElement>();
  const freeW = () => scroller!.clientWidth - beside, freeH = () => scroller!.clientHeight - under;
  /** How much the card covers. The sheet gets as much room to be moved out from under it, and the chosen node is brought out if it is there. */
  export function cover(bottom: number, right: number, id: string | null) {
    if (!scroller || !sheet) return;
    under = bottom; beside = right;
    scroller.style.paddingBottom = `${bottom}px`; scroller.style.paddingRight = `${right}px`;
    if (keys) { keys.style.marginBottom = `${bottom}px`; keys.style.marginRight = `${right}px`; }
    const p = id ? map.at[id] : null;
    if (!p || live || !(bottom || right)) return;
    const x = (p.x - box.x) * zoom + sheet.offsetLeft - scroller.scrollLeft, y = (p.y - box.y) * zoom + sheet.offsetTop - scroller.scrollTop, m = 36;
    if (x > m && x < freeW() - m && y > m && y < freeH() - m) return;
    look(p.x, p.y, zoom, true);
  }
  /** Zoom by k around a point of the window; the sheet is stretched now and drawn anew a moment later. */
  function zoomBy(k: number, vx?: number, vy?: number, wait = 140) {
    if (!scroller || !sheet) return;
    live ??= { x: 0, y: 0, s: 1 };
    const to = Math.max(ZMIN, Math.min(ZMAX, zoom * live.s * k));
    k = to / (zoom * live.s);
    const u = scroller.scrollLeft + (vx ?? freeW() / 2) - sheet.offsetLeft, v = scroller.scrollTop + (vy ?? freeH() / 2) - sheet.offsetTop;
    live = { x: u - (u - live.x) * k, y: v - (v - live.y) * k, s: live.s * k };
    sheet.style.willChange = 'transform';
    sheet.style.transform = `translate(${live.x}px, ${live.y}px) scale(${live.s})`;
    clearTimeout(settle);
    // v0.45.0: a sheet shrunk to less than half would have to be painted far bigger than it is seen: it is drawn anew on the way.
    if (wait && live.s > 0.45) settle = setTimeout(draw, wait); else draw();
    if (k < 1) scrolled();   // more of the tree comes into sight
  }
  function draw() {
    clearTimeout(settle);
    if (!live || !scroller || !sheet) return;
    const x = (scroller.scrollLeft - sheet.offsetLeft - live.x) / live.s / zoom, y = (scroller.scrollTop - sheet.offsetTop - live.y) / live.s / zoom;
    const z = zoom * live.s;
    live = null;
    sheet.style.transform = sheet.style.willChange = '';
    flushSync(() => (zoom = z));
    scroller.scrollLeft = x * z + sheet.offsetLeft;
    scroller.scrollTop = y * z + sheet.offsetTop;
    fill();
  }
  /** What "Whole tree" shows: the shared tree without the land that still lies in the fog, so that the rest is bigger. */
  const inView = $derived.by(() => {
    if (!web) return box;
    let [l, t, r, b] = [0, 0, 0, 0];
    for (const p of map.nodes) if (map.sec[p.id] < 0 || fogOpen.has(map.sec[p.id])) { const { x, y } = map.at[p.id]; l = Math.min(l, x); r = Math.max(r, x); t = Math.min(t, y); b = Math.max(b, y); }
    return { x: l - 160, y: t - 160, w: r - l + 320, h: b - t + 320 };
  });
  const fitZoom = () => (scroller ? Math.max(ZMIN, Math.min(1.1, Math.min(freeW() / inView.w, freeH() / inView.h) * 0.99)) : 0.3);
  function look(x: number, y: number, z: number, smooth = false) {
    draw();
    const same = Math.abs(z - zoom) < 0.001;
    flushSync(() => (zoom = z));
    if (!scroller || !sheet) return;
    scroller.scrollTo({ left: (x - box.x) * z + sheet.offsetLeft - freeW() / 2, top: (y - box.y) * z + sheet.offsetTop - freeH() / 2,
      behavior: smooth && same && !matchMedia('(prefers-reduced-motion: reduce)').matches ? 'smooth' : 'instant' });
    fill();
  }
  export function whole() { look(inView.x + inView.w / 2, inView.y + inView.h / 2, fitZoom()); }
  export function centreOn(id: string | null | undefined, z?: number) {
    const p = id ? map.at[id] : null;
    if (!p) return whole();
    look(p.x, p.y, z ?? Math.max(zoom, web ? near : 0.5), true);
  }
  // First look at a tree: the shared one from your crest, a branch as a whole.
  let shown = '';
  $effect(() => {
    const key = `${map.view}:${map.nodes.length}:${startId ?? ''}`;
    if (!scroller || !sheet || !map.nodes.length || shown === key) return;
    shown = key;
    void tick().then(() => { const p = web && startId ? map.at[startId] : null; if (p) look(p.x, p.y, near); else whole(); });
  });
  let wasBig = false;
  $effect(() => {
    if (big === wasBig) return;
    wasBig = big;
    void tick().then(() => { const p = selected ? map.at[selected] : startId ? map.at[startId] : null; if (p) look(p.x, p.y, zoom); else whole(); });
  });

  const pointers = new Map<number, { x: number; y: number }>();
  let drag: { x: number; y: number; sl: number; st: number; moved: boolean } | null = null;
  let grabbing = $state(false);
  let gap = 0;
  let dragged = false, finger: PointerEvent | null = null;   // where it came down: the browser moves the click itself to what it takes for the target
  function onDown(e: PointerEvent) {
    finger = e.pointerType === 'mouse' ? null : e;
    if (!scroller || (e.pointerType === 'mouse' && e.button !== 0) || (e.target as Element).closest('.keys')) return;
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.size === 1) { draw(); drag = { x: e.clientX, y: e.clientY, sl: scroller.scrollLeft, st: scroller.scrollTop, moved: false }; }
    else { const [a, b] = [...pointers.values()]; gap = Math.hypot(a.x - b.x, a.y - b.y); drag = null; dragged = true; }
  }
  function onMove(e: PointerEvent) {
    if (!scroller || !pointers.has(e.pointerId)) return;
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.size >= 2) {
      const [a, b] = [...pointers.values()], d = Math.hypot(a.x - b.x, a.y - b.y), r = scroller.getBoundingClientRect();
      if (gap > 0) zoomBy(d / gap, (a.x + b.x) / 2 - r.left, (a.y + b.y) / 2 - r.top, 400);
      gap = d;
      return;
    }
    if (!drag) return;
    const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    if (!drag.moved) {
      if (Math.hypot(dx, dy) < 6) return;
      drag.moved = grabbing = true;
      scroller.setPointerCapture?.(e.pointerId);
    }
    scroller.scrollLeft = drag.sl - dx;
    scroller.scrollTop = drag.st - dy;
  }
  function onUp(e: PointerEvent) {
    if (!pointers.delete(e.pointerId)) return;
    if (pointers.size < 2 && gap) { gap = 0; draw(); }
    if (drag?.moved) dragged = true;
    if (pointers.size === 0) { drag = null; grabbing = false; setTimeout(() => (dragged = false), 0); }
  }
  function onWheel(e: WheelEvent) {
    if (e.shiftKey || !scroller) return;
    e.preventDefault();
    const r = scroller.getBoundingClientRect();
    zoomBy(Math.exp(-Math.max(-120, Math.min(120, e.deltaY)) * 0.0016), e.clientX - r.left, e.clientY - r.top);
  }
  /** A finger means the node whose middle is nearest, for its size: your crest would take the taps of the small nodes around it. */
  function touched(e: PointerEvent): string | undefined {
    const r = sheet!.getBoundingClientRect();
    let best = 1, id: string | undefined;
    for (const n of els) {
      const p = map.at[n.id];
      if (Math.hypot((p.x - box.x) * zoom + r.left - e.clientX, (p.y - box.y) * zoom + r.top - e.clientY) > 160) continue;
      const h = n.node.querySelector('.hit')!.getBoundingClientRect(), far = Math.hypot(h.x + h.width / 2 - e.clientX, h.y + h.height / 2 - e.clientY) / (h.width / 2 + 6);
      if (h.width && far < best) { best = far; id = n.id; }
    }
    return id;
  }
  /** v0.45.0: whoever points at a dot means the node nearest to it. */
  function dotAt(x: number, y: number): string | undefined {
    let best = 11 / zoom, id: string | undefined;
    for (const p of map.nodes) {
      if (map.sec[p.id] >= 0 && !fogOpen.has(map.sec[p.id])) continue;
      const d = Math.hypot(map.at[p.id].x - x, map.at[p.id].y - y);
      if (d < best) { best = d; id = p.id; }
    }
    return id;
  }
  function onClick(e: MouseEvent) {
    if (dragged) return;
    const small = hand && zoom < FAR;   // seen from far away a finger can hardly tell the nodes apart: go there
    let id = (finger && e.detail && touched(finger)) || (e.target as Element).closest<SVGGElement>('.n[data-i]')?.dataset.i;
    if (!id && web && zoom < FAR && e.detail && !(e.target as Element).closest('.keys')) {
      const r = sheet!.getBoundingClientRect(), x = (e.clientX - r.left) / zoom + box.x, y = (e.clientY - r.top) / zoom + box.y;
      id = dotAt(x, y);
      if (!id && small && Math.hypot(x, y) < map.edge * WIDE) { onpick(null); look(x, y, near); return; }
    }
    if (!id) { if (hand) onpick(null); return; }
    onpick(id);
    if (small) void tick().then(() => centreOn(id, near));
  }
  function onKey(e: KeyboardEvent) {
    if (!scroller) return;
    const g = (e.target as Element).closest<SVGGElement>('.n[data-i]');
    if (g && (e.key === 'Enter' || e.key === ' ')) onpick(g.dataset.i!);
    else if (e.key === '+' || e.key === '=') zoomBy(1.25);
    else if (e.key === '-' || e.key === '_') zoomBy(1 / 1.25);
    else if (e.key === '0') whole();
    else if (e.key === 'ArrowLeft') scroller.scrollLeft -= 80;
    else if (e.key === 'ArrowRight') scroller.scrollLeft += 80;
    else if (e.key === 'ArrowUp') scroller.scrollTop -= 80;
    else if (e.key === 'ArrowDown') scroller.scrollTop += 80;
    else if (e.key === 'Escape' && big) big = false;
    else return;
    e.preventDefault();
  }
  // The wheel must not scroll the page: the listener has to be an active one.
  $effect(() => {
    const el = scroller;
    if (!el) return;
    el.addEventListener('wheel', onWheel, { passive: false });
    return () => { el.removeEventListener('wheel', onWheel); clearTimeout(settle); calm(); };
  });
</script>

<div class="stage" class:hand class:art={!!backdrop} class:branch={!web} style={backdrop ? `--bg:url("${backdrop}")` : undefined}>
  <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions, a11y_click_events_have_key_events -->
  <div class="scroller" class:grabbing bind:this={scroller} bind:clientWidth={wide} tabindex="0" role="region" aria-label="Skill tree: drag to move, wheel or pinch to zoom, + and − keys"
    onpointerdown={onDown} onpointermove={onMove} onpointerup={onUp} onpointercancel={onUp} onkeydown={onKey} onclick={onClick} onscroll={scrolled}>
    <div class="sheet {lod}" bind:this={sheet} style="width:{box.w * zoom}px; height:{box.h * zoom}px; --cs:{crest.toFixed(3)}; --ns:{node.toFixed(3)}; --ls:{names.toFixed(1)}px; --cl:{crestNames.toFixed(1)}px">
      {#if wood}<canvas class="wood" class:hush={!!lit} bind:this={canvas} aria-hidden="true"></canvas>{/if}
      <svg viewBox="{box.x} {box.y} {box.w} {box.h}" role="group" aria-label="Skill tree">
        <defs>{@html CREST_DEFS}{@html picture.defs}</defs>
        <g class="ground" class:hush={!!lit}>{@html picture.ground}</g>
        {#if web}<g class="dots" class:hush={!!lit}>{@html picture.dots}</g>{/if}
        <g class="ground" class:hush={!!lit}>{@html gold}</g>
        {#if web}<g class="dots mine" class:hush={!!lit}>{@html myDots}</g><g class="dots lit">{@html litDots}</g>{/if}
        {#each [0, 1, 2] as i (i)}<g bind:this={layers[i]}></g>{/each}
        <g class="mist">{@html picture.fog}</g>
        <g bind:this={layers[3]}></g>
      </svg>
    </div>
  </div>
  <div class="keys" class:hand bind:this={keys}>
    {#if hand}
      {@render tools?.()}
      <button class="ik" onclick={whole} aria-label="Whole tree" title="Whole tree"><NavIcon name="fit" size={22} /></button>
      <button class="ik" onclick={() => centreOn(startId, web ? near : 0.55)} aria-label="My start" title="My start"><NavIcon name="aim" size={22} /></button>
    {:else}
      <button class="z" onclick={() => zoomBy(1 / 1.4, undefined, undefined, 0)} aria-label="Zoom out" title="Zoom out (−)">−</button>
      <button class="z" onclick={() => zoomBy(1.4, undefined, undefined, 0)} aria-label="Zoom in" title="Zoom in (+)">+</button>
      <button onclick={whole} title="See the whole tree (0)">Whole tree</button>
      <button onclick={() => centreOn(startId, web ? near : 0.55)} title="Back to your start">My start</button>
      {#if selected && map.at[selected]}<button class="z wide" onclick={() => centreOn(selected)}>Selected</button>{/if}
      <button onclick={() => (big = !big)} title={big ? 'Back to the page (Esc)' : 'Full screen'}>{big ? 'Close' : 'Full screen'}</button>
    {/if}
  </div>
</div>

<style>
  .stage { position: relative; flex: 1; min-height: 0; display: flex; border-radius: 8px; overflow: hidden; background: #0b0a0c; }
  .stage.hand { border-radius: 0; }
  .stage.art { background: radial-gradient(circle, rgba(10, 8, 12, 0.79), rgba(10, 8, 12, 0.56) 60%, rgba(10, 8, 12, 0.44)), var(--bg) center / cover no-repeat; }
  .stage.art.branch { background: linear-gradient(rgba(10, 8, 16, 0.62), rgba(10, 8, 16, 0.5) 60%, rgba(10, 8, 16, 0.7)), var(--bg) center / cover no-repeat; }
  .scroller { position: relative; overflow: auto; flex: 1; min-width: 0; min-height: 0; display: grid; overscroll-behavior: contain; cursor: grab; touch-action: none; outline: none; scrollbar-width: none; }
  .scroller::-webkit-scrollbar { display: none; }
  .scroller:focus-visible { box-shadow: inset 0 0 0 2px var(--accent); }
  .scroller.grabbing { cursor: grabbing; }
  .sheet { position: relative; margin: auto; transform-origin: 0 0; }
  .wood { position: absolute; inset: 0; width: 100%; height: 100%; }
  .wood.hush { opacity: 0.45; }
  svg { position: relative; display: block; width: 100%; height: 100%; overflow: visible; user-select: none; }
  .keys { position: absolute; left: 0.6rem; bottom: 0.6rem; right: 0.6rem; display: flex; flex-wrap: wrap; justify-content: flex-end; gap: 0.35rem; pointer-events: none; }
  .keys button { pointer-events: auto; min-height: 2.4rem; min-width: 2.4rem; padding: 0 0.75rem; border-radius: 10px; border: 1px solid var(--line); background: rgba(29, 26, 22, 0.92); color: var(--text); }
  .keys button:hover { border-color: var(--accent); }

  /* The painted nodes. Colours of a node come from --c. */
  .sheet :global(.n) { cursor: pointer; outline: none; transform: translate(var(--x), var(--y)) scale(var(--ns)); }
  .sheet :global(.k-start) { transform: translate(var(--x), var(--y)); }
  .sheet :global(.cap) { transform: translate(var(--x), var(--y)) rotate(var(--r)) scale(var(--ns)); }
  .sheet :global(.n .hit) { fill: transparent; }
  .sheet :global(.gl) { fill: none; stroke: #d9c9a4; stroke-width: 1.9; stroke-linecap: round; stroke-linejoin: round; }
  .sheet :global(.rim) { fill: none; stroke: url(#tr-bronze); }
  .sheet :global(.rim.dark) { fill: #0f0c09; }
  .sheet :global(.face) { fill: var(--c); fill-opacity: 0.17; }
  .sheet :global(.gem) { fill: var(--c); fill-opacity: 0.42; stroke: var(--c); stroke-opacity: 0.85; stroke-width: 1.5; }
  .sheet :global(.shine) { fill: #fff; fill-opacity: 0.28; }
  .sheet :global(.bead) { fill: #6d5a3e; stroke: #120d08; stroke-width: 2.5; }
  .sheet :global(.spike) { fill: #8b7148; stroke: #120d08; stroke-width: 1.5; }
  .sheet :global(.setting) { fill: url(#tr-bronze); stroke: #120d08; stroke-width: 3; }
  .sheet :global(.aura) { display: none; }
  .sheet :global(.ember) { opacity: 0.55; }
  .sheet :global(.blood) { fill: #ff3b2a; fill-opacity: 0.14; stroke: #e2442f; stroke-width: 2.5; }
  .sheet :global(.arm) { fill: none; stroke-opacity: 0.35; stroke-width: 5; stroke-linecap: round; }
  .sheet :global(.core) { r: 9px; fill-opacity: 0.5; }
  .sheet :global(.light) { opacity: 0.45; }
  .sheet :global(.crest) { color: color-mix(in srgb, var(--c) 65%, #fff); }
  .sheet :global(.cs) { transform: scale(var(--cs)); }
  .sheet :global(.closed .inner) { stroke-dasharray: 4 9; stroke-opacity: 0.7; }
  .sheet :global(.closed .crest) { opacity: 0.55; }
  .sheet :global(.closed .spike) { fill: #5d4f38; }

  .sheet :global(.own .aura) { display: inline; }
  .sheet :global(.own .rim) { stroke: url(#tr-gold); }
  .sheet :global(.own .gem) { fill-opacity: 1; stroke: #fff3c9; }
  .sheet :global(.own .gl) { stroke: #fffaf0; }
  .sheet :global(.own .face) { fill-opacity: 0.55; }
  .sheet :global(.own .shine) { fill-opacity: 0.75; }
  .sheet :global(.own .bead) { fill: #ffdf8a; }
  .sheet :global(.own .spike) { fill: #f0c868; }
  .sheet :global(.own .setting) { fill: url(#tr-gold); }
  .sheet :global(.own .ember) { opacity: 0.95; }
  .sheet :global(.own .blood) { fill-opacity: 0.5; }
  .sheet :global(.own .arm) { stroke-opacity: 0.95; stroke-width: 9; }
  .sheet :global(.own .core) { r: 20px; fill: #fff; fill-opacity: 0.95; }
  .sheet :global(.own .light) { opacity: 1; }
  .sheet :global(.own .crest) { color: #fff8e6; }

  /* What you can learn now has a bright rim that breathes; the road to a chosen node is green. */
  .sheet :global(.open .hit) { stroke: #fff0b8; stroke-width: 3; animation: tree-breathe 2s steps(8) infinite; }
  .sheet :global(.open .gl) { stroke: #fff3d6; }
  .sheet :global(.open .bead) { fill: #b99a63; }
  .sheet :global(.route .hit) { stroke: #a6dd8c; stroke-width: 4; animation: none; }
  .sheet :global(.off) { opacity: 0.42; }
  .sheet :global(.n.sel .hit) { stroke: #fff3c9; stroke-width: 4; stroke-dasharray: 9 7; animation: none; }
  .sheet :global(.n:focus-visible .hit) { stroke: #fff3c9; stroke-width: 4; }
  .sheet :global(.n.dim), .sheet :global(.lg.dim) { opacity: 0.16; }
  .sheet :global(.n.lit .hit) { fill: var(--c); fill-opacity: 0.32; stroke: color-mix(in srgb, var(--c) 40%, #fff6d8); stroke-width: 5; animation: none; }
  .hush { opacity: 0.3; }

  .sheet :global(.lg) { pointer-events: none; }
  .sheet :global(.l) { text-anchor: middle; font-size: var(--ls); fill: #f0e6cf; paint-order: stroke; stroke: #0d0b09; stroke-width: calc(var(--ls) * 0.3); stroke-linejoin: round; }
  .sheet :global(.l.keystone) { fill: #f3cf77; font-weight: 600; }
  .sheet :global(.l.curse) { fill: #ff9d8c; }
  .sheet :global(.l.gate) { fill: #d9c6ff; font-weight: 600; }
  .sheet :global(.l.sigil) { fill: #9fe3da; }
  .sheet :global(.l.crest) { font: 600 var(--cl) / 1 var(--font-title, Georgia, serif); stroke-width: calc(var(--cl) * 0.28); }
  .sheet :global(.l.spec) { font: 600 calc(var(--cl) * 1.05) / 1 var(--font-title, Georgia, serif); stroke-width: calc(var(--cl) * 0.3); }
  .sheet :global(.lg.own .l.small) { fill: #ffe39a; font-weight: 600; }
  .sheet :global(.lg.lit .l) { fill: #fff6d8; font-weight: 600; }
  .mist { pointer-events: none; }

  /* v0.45.0: from far away: dots instead of small nodes. */
  .dots { display: none; fill: none; stroke-linecap: round; stroke-opacity: 0.62; pointer-events: none; }
  .dots.mine, .dots.lit { stroke-opacity: 1; }
  .sheet.far .dots { display: inline; }
  .sheet.far.web :global(.k-minor:not(.sel)), .sheet.far.web :global(.k-travel:not(.sel)) { display: none; }

  /* Smaller = simpler. */
  .sheet.far :global(.l:not(.crest):not(.spec)), .sheet.mid :global(.l.notable), .sheet.mid :global(.l.small), .sheet.mid :global(.l.sigil), .sheet.mid :global(.l.in) { display: none; }
  .sheet.far :global(.lg.lit .l), .sheet.mid :global(.lg.lit .l) { display: inline; }
  .sheet.far :global(.gl:not(.big)), .sheet.far :global(.bead), .sheet.far :global(.shine), .sheet.far :global(.fine) { display: none; }
  .sheet.tiny :global(.lg:not(.own) .l.crest) { display: none; }
  .sheet.far :global(.open .hit) { animation: none; }

  .sheet :global(.own .spin), .sheet :global(.spin:not(g)) { animation: tree-turn 40s steps(400) infinite; }
  .sheet.far :global(.spin) { animation: none; }
  /* On phones nothing moves by itself: every moving bit would make the phone draw the tree again and again. */
  @media (hover: none) { .sheet :global(.own .spin), .sheet :global(.spin:not(g)), .sheet :global(.open .hit) { animation: none; } }
  @media (prefers-reduced-motion: reduce) { .sheet :global(.spin), .sheet :global(.open .hit) { animation: none !important; } }
  @keyframes -global-tree-turn { to { transform: rotate(360deg); } }
  @keyframes -global-tree-breathe { 50% { stroke-opacity: 0.25; } }

  /* v0.43.5: on a phone: round buttons in a column under the right thumb, above the card when one is open. */
  .keys.hand { left: auto; right: 0.55rem; bottom: 0.55rem; flex-direction: column; flex-wrap: nowrap; align-items: center; gap: 0.5rem; }
  .keys.hand :global(button) { pointer-events: auto; position: relative; display: grid; place-items: center; width: 3rem; height: 3rem; min-height: 0; padding: 0; border-radius: 50%;
    border: 1px solid var(--line); background: rgba(29, 26, 22, 0.94); color: var(--text); box-shadow: 0 4px 12px rgba(0, 0, 0, 0.5); }
  .keys.hand :global(button.on) { border-color: var(--accent); color: var(--accent); }
</style>
