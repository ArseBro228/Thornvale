<script lang="ts">
  // v0.34.7: the skill tree itself. Drag to move, wheel or pinch to zoom, tap a node.
  // v0.45.0: it is one canvas, a little bigger than the window (treedraw.ts paints it). Moving only shifts that canvas and zooming stretches it,
  // which costs next to nothing; it is painted anew when its edge comes into sight, when something about the tree changes, and at rest.
  import { onDestroy, tick, untrack, type Snippet } from 'svelte';
  import NavIcon from './NavIcon.svelte';
  import type { Wood } from '../lib/crowns';
  import { MapCam } from '../lib/mapcam.svelte';
  import { openFog } from '../lib/treeart';
  import { FAR, forget, namedIn, nodeAt, paintTree, prepare, rimsOf, type TreeFonts, type TreeNow, type TreeScene } from '../lib/treedraw';
  import { WIDE } from '../lib/treespace';

  let {
    scene, wood = null, graft = null, own, open, route, off, lit, grown, selected, startId, backdrop, big = $bindable(false), hand = false, tools, onpick,
  }: {
    scene: TreeScene;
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

  const map = $derived(scene.map), web = $derived(map.view === 'web');
  const fogOpen = $derived(web ? openFog(map, startId ? [startId, ...own] : own) : new Set<number>());
  /** The server answers often, and mostly with the same tree: what is as it was is not painted again. */
  const alike = (a: TreeNow, b: TreeNow) => (Object.keys(b) as (keyof TreeNow)[]).every((k) => {
    const x: unknown = a[k], y: unknown = b[k];
    return x === y || (x instanceof Set && y instanceof Set ? x.size === y.size && [...y].every((i) => x.has(i)) : JSON.stringify(x) === JSON.stringify(y));
  });
  let last: TreeNow | null = null;
  const now: TreeNow = $derived.by(() => {
    const n: TreeNow = { own, open, route, off, lit, grown, selected, startId, graft, fog: fogOpen, wood };
    return last && alike(last, n) ? last : (last = n);
  });

  // ------------------------------------------------------------------ where it is seen from
  // v0.43.5: on a phone a card lies over the lower part of the window (on its side: the right part). The rest is the free part: what is
  // shown "in the middle" is shown in the middle of that.
  let under = $state(0), beside = $state(0);
  const world = $derived({ x0: map.box.x, y0: map.box.y, w: map.box.w, h: map.box.h });
  const cam: MapCam = new MapCam(() => world, () => under, () => beside);
  $effect.pre(() => { cam.max = web ? 1.5 : 2; });
  /** The zoom the shared tree opens with: names can be read, and a phone still shows your crest with the circles around it. */
  const near = $derived(cam.w < 600 ? 0.345 : 0.42);
  const freeW = () => cam.w - beside, freeH = () => cam.h - under;
  function look(x: number, y: number, z: number, fly = true) { cam.goTo({ x: x + beside / 2 / z, y: y + under / 2 / z, z }, fly); }
  /** What "Whole tree" shows: the shared tree without the land that still lies in the fog, so that the rest is bigger. */
  const inView = $derived.by(() => {
    if (!web) return map.box;
    let [l, t, r, b] = [0, 0, 0, 0];
    for (const i of scene.items) if (i.sec < 0 || fogOpen.has(i.sec)) { l = Math.min(l, i.x); r = Math.max(r, i.x); t = Math.min(t, i.y); b = Math.max(b, i.y); }
    return { x: l - 160, y: t - 160, w: r - l + 320, h: b - t + 320 };
  });
  export function whole(fly = true) { look(inView.x + inView.w / 2, inView.y + inView.h / 2, Math.min(1.1, Math.min(freeW() / inView.w, freeH() / inView.h) * 0.99), fly); }
  export function centreOn(id: string | null | undefined, z?: number) {
    const p = id ? map.at[id] : null;
    if (p) look(p.x, p.y, z ?? Math.max(cam.target.z, web ? near : 0.5)); else whole();
  }
  /** How much the card covers. The chosen node is brought out if it lies under it. */
  export function cover(bottom: number, right: number, id: string | null) {
    under = bottom; beside = right;
    const p = id ? map.at[id] : null, c = cam.target;
    if (!p || cam.moving || !(bottom || right)) return;
    const x = (p.x - c.x) * c.z + cam.w / 2, y = (p.y - c.y) * c.z + cam.h / 2, m = 36;
    if (x < m || x > freeW() - m || y < m || y > freeH() - m) look(p.x, p.y, c.z);
  }
  let frame = $state<HTMLDivElement>();
  let fonts: TreeFonts = { body: 'sans-serif', title: 'serif' };
  $effect(() => {
    const el = frame;
    if (!el) return;
    const css = getComputedStyle(el);
    fonts = { body: css.fontFamily, title: css.getPropertyValue('--font-title') || 'Georgia, serif' };
    const size = () => untrack(() => { if (el.clientWidth) { cam.w = el.clientWidth; cam.h = el.clientHeight; } });
    size();
    const ro = new ResizeObserver(size);
    ro.observe(el);
    el.addEventListener('wheel', wheel, { passive: false });   // the page must not scroll with it
    return () => { ro.disconnect(); el.removeEventListener('wheel', wheel); };
  });
  let quiet: ReturnType<typeof setTimeout> | undefined;
  onDestroy(() => { cam.destroy(); clearTimeout(quiet); });
  $effect(() => { const s = scene; return () => forget(s); });
  // First look at a tree: the shared one from your crest, a branch as a whole.
  let looked = '';
  $effect(() => {
    const key = `${map.view}:${map.nodes.length}:${startId ?? ''}`;
    if (!cam.w || !map.nodes.length || looked === key) return;
    looked = key;
    untrack(() => { const p = web && startId ? map.at[startId] : null; if (p) look(p.x, p.y, near, false); else whole(false); });
  });

  // ------------------------------------------------------------------ the canvas
  let sheet = $state<HTMLDivElement>(), canvas = $state<HTMLCanvasElement>(), glow = $state<HTMLDivElement>();
  const mouse = matchMedia('(hover: hover)').matches, calm = matchMedia('(prefers-reduced-motion: reduce)').matches;
  /** How far the canvas reaches over each edge of the window, in px: at rest, and while the zoom goes on. The most pixels it may have. */
  const MARGIN = mouse ? 220 : 100, SOME = 40, MOST = 14e6;
  /** What is on the canvas: what it was painted from, the point in its middle, its size in px, and whether it is as sharp as it can be. */
  let done: { scene: TreeScene; now: TreeNow; x: number; y: number; z: number; w: number; h: number; dpr: number; fine: boolean } | null = null;
  /** This device was too slow for a whole painting between two pictures: so many of them are painted with fewer pixels before it tries again. */
  let slow = 0;
  /** The named nodes in sight, for the Tab key and for screen readers: invisible buttons over the picture. */
  let spots = $state.raw<{ id: string; text: string; x: number; y: number; r: number }[]>([]);
  $effect(() => {
    void [cam.at, cam.moving, cam.w, cam.h, scene, now];
    if (sheet && canvas && glow && cam.w && looked) untrack(follow);
  });
  function follow() {
    const at = cam.at;
    if (due()) paint(cam.moving ? ahead(at, cam.target) : at);
    const d = done!, k = at.z / d.z, whole = (v: number) => (k === 1 ? Math.round(v * d.dpr) / d.dpr : v);
    sheet!.style.transform = `translate(${whole(cam.w / 2 + (d.x - at.x) * at.z)}px, ${whole(cam.h / 2 + (d.y - at.y) * at.z)}px) scale(${k})`;
    if (cam.moving) return;
    spots = namedIn(scene, at, fogOpen, cam.w, cam.h).map((q) => ({ ...q, x: q.x + (at.x - d.x) * d.z, y: q.y + (at.y - d.y) * d.z }));
    clearTimeout(quiet);
    quiet = setTimeout(() => prepare(scene, now), 400);
  }
  /** Is it time to paint again? */
  function due(): boolean {
    const d = done, at = cam.at;
    if (!d || d.scene !== scene || d.now !== now) return true;
    const k = at.z / d.z, x = (d.w * k - cam.w) / 2 - Math.abs(d.x - at.x) * at.z, y = (d.h * k - cam.h) / 2 - Math.abs(d.y - at.y) * at.z;   // what is left of the margin
    return cam.moving ? k > 1.7 || x < 0 || y < 0 : !d.fine || k !== 1 || Math.min(x, y) < MARGIN / 2 || Math.max(d.w - cam.w, d.h - cam.h) > MARGIN * 2 + 1;
  }
  /** While it moves, it is painted for where it is going to be in a moment, so that one painting lasts longer. */
  function ahead(at: typeof cam.at, to: typeof cam.at) {
    const d = done, sure = Math.abs(to.z / at.z - 1) > 1e-6;
    // Two fingers do not tell how far they are going to zoom: on, as they did until now.
    const on = sure ? to.z / at.z : !d || Math.abs(at.z / d.z - 1) < 0.01 ? 1 : at.z > d.z ? 1.5 : Math.min(1, cam.min / at.z);
    if (on !== 1) {
      const z = at.z * Math.min(1 + (2 * SOME) / Math.max(cam.w, cam.h), Math.max(0.65, on)), t = sure && on < 1 ? (1 / at.z - 1 / z) / (1 / at.z - 1 / to.z) : 0;
      return { x: at.x + (to.x - at.x) * t, y: at.y + (to.y - at.y) * t, z };
    }
    const far = d ? Math.hypot(at.x - d.x, at.y - d.y) * at.z : 0;
    if (!d || d.z !== at.z || far < 1 || far > MARGIN * 3) return at;
    const lead = (MARGIN * 0.6) / far;
    return { x: at.x + (at.x - d.x) * lead, y: at.y + (at.y - d.y) * lead, z: at.z };
  }
  function paint(to: typeof cam.at) {
    const fine = !cam.moving || Math.abs(to.z / cam.zoom - 1) < 1e-6, from = performance.now();
    // While the zoom goes on, a painting is seen only for a moment: it is smaller then, and on a slow device it has fewer pixels.
    const less = fine || !slow ? 1 : 0.6, margin = fine ? MARGIN : SOME, w = Math.ceil(cam.w) + margin * 2, h = Math.ceil(cam.h) + margin * 2;
    const dpr = less * Math.min(devicePixelRatio || 1, mouse ? 2 : 2.5, Math.sqrt(MOST / w / h)), W = Math.round((w * dpr) / 2) * 2, H = Math.round((h * dpr) / 2) * 2, k = to.z * dpr;
    // The middle lies on a whole pixel: two paintings at the same zoom then fit each other to the pixel.
    const d = done, next = { scene, now, x: Math.round(to.x * k) / k, y: Math.round(to.y * k) / k, z: to.z, w, h, dpr, fine }, eye = { ...next, wide: cam.w, rough: !fine };
    const g = canvas!.getContext('2d')!, still = !mouse || calm, dx = d ? Math.round((d.x - next.x) * k) : W, dy = d ? Math.round((d.y - next.y) * k) : H;
    if (d?.fine && fine && d.scene === scene && d.now === now && d.z === next.z && d.w === w && d.h === h && d.dpr === dpr && Math.abs(dx) < W && Math.abs(dy) < H) {
      // It has only moved: what is there is pushed over, and what comes free is painted.
      g.globalCompositeOperation = 'copy'; g.drawImage(canvas!, dx, dy); g.globalCompositeOperation = 'source-over';
      if (dx) paintTree(g, scene, eye, now, fonts, still, { x: dx > 0 ? 0 : W + dx, y: 0, w: Math.abs(dx), h: H });
      if (dy) paintTree(g, scene, eye, now, fonts, still, { x: Math.max(dx, 0), y: dy > 0 ? 0 : H + dy, w: W - Math.abs(dx), h: Math.abs(dy) });
    } else {
      if (canvas!.width !== W || canvas!.height !== H) { canvas!.width = W; canvas!.height = H; }
      canvas!.style.cssText = `left:${-W / 2 / dpr}px; top:${-H / 2 / dpr}px; width:${W / dpr}px; height:${H / dpr}px`;
      paintTree(g, scene, eye, now, fonts, still);
      requestAnimationFrame(() => { const ms = performance.now() - from; slow = ms > 20 && ms / less ** 2 > 32 ? 8 : Math.max(0, slow - 1); });
    }
    done = next;
    glow!.innerHTML = still ? '' : rimsOf(scene, eye, now).filter((q) => Math.abs(q.x) < w / 2 && Math.abs(q.y) < h / 2)
      .map((q) => { const r = q.r + q.w / 2, px = (v: number) => `${v.toFixed(1)}px`; return `<i${q.dim ? ' class="dim"' : ''} style="left:${px(q.x - r)};top:${px(q.y - r)};width:${px(r * 2)};height:${px(r * 2)};border-width:${px(q.w)}"></i>`; }).join('');
  }

  // ------------------------------------------------------------------ hands
  const place = (e: { clientX: number; clientY: number }) => { const b = frame!.getBoundingClientRect(); return [e.clientX - b.left, e.clientY - b.top] as const; };
  const nodeOn = (x: number, y: number, slack = 0) => nodeAt(scene, cam.at, fogOpen, x - cam.w / 2, y - cam.h / 2, slack);
  /** Fingers and the mouse button on the tree now, by pointer. */
  const hands = new Map<number, { x: number; y: number }>();
  let start: { x: number; y: number } | null = null, finger: readonly [number, number] | null = null;   // where a finger came down: the browser moves the click
  let dragging = $state(false), over = $state(false);
  /** The last moments of a drag, to throw the tree on when it ends. */
  let lately: { t: number; x: number; y: number }[] = [];
  function down(e: PointerEvent) {
    const [x, y] = place(e);
    finger = e.pointerType === 'mouse' ? null : [x, y];
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    hands.set(e.pointerId, { x, y });
    cam.hold();
    if (hands.size === 1) { start = { x, y }; dragging = false; }
    lately = [];
  }
  function move(e: PointerEvent) {
    const [x, y] = place(e), was = hands.get(e.pointerId);
    if (!was) { if (e.pointerType === 'mouse' && !hands.size && !cam.moving) over = !!nodeOn(x, y); return; }
    const others = [...hands].filter(([id]) => id !== e.pointerId).map(([, h]) => h);
    if (!dragging) {
      if (!others.length && start && Math.hypot(x - start.x, y - start.y) < (e.pointerType === 'touch' ? 9 : 5)) return;
      dragging = true;   // from here on it is a drag, not a tap
      for (const id of hands.keys()) frame!.setPointerCapture?.(id);
    }
    hands.set(e.pointerId, { x, y });
    if (others.length === 1) {
      const o = others[0], d0 = Math.hypot(was.x - o.x, was.y - o.y), d1 = Math.hypot(x - o.x, y - o.y);
      cam.drag((x - was.x) / 2, (y - was.y) / 2, d0 > 4 ? d1 / d0 : 1, (x + o.x) / 2, (y + o.y) / 2);
    } else if (!others.length) {
      cam.drag(x - was.x, y - was.y);
      lately.push({ t: e.timeStamp, x, y });
      if (lately.length > 8) lately.shift();
    }
  }
  function up(e: PointerEvent) {
    if (!hands.delete(e.pointerId)) return;
    if (hands.size) { lately = []; return; }
    const recent = lately.filter((q) => e.timeStamp - q.t < 90), a = recent[0], b = recent[recent.length - 1], dt = a && b ? b.t - a.t : 0;
    cam.release(dt > 8 ? (b.x - a.x) / dt : 0, dt > 8 ? (b.y - a.y) / dt : 0);
    if (dragging) setTimeout(() => (dragging = false), 0);   // the click that follows a drag is none
  }
  function wheel(e: WheelEvent) {
    e.preventDefault();
    const [x, y] = place(e), size = e.deltaMode === 1 ? 18 : e.deltaMode === 2 ? 400 : 1;
    if (e.shiftKey) { cam.drag(-(e.deltaX || e.deltaY) * size, 0); return; }
    cam.zoomBy(Math.exp(-Math.max(-300, Math.min(300, e.deltaY * size)) * (e.ctrlKey ? 0.009 : 0.0017)), x, y);   // (with Ctrl: two fingers on a touchpad)
  }
  function click(e: MouseEvent) {
    if (dragging) return;
    const spot = (e.target as Element).closest<HTMLElement>('[data-i]')?.dataset.i;   // Enter on one of the invisible buttons
    if (spot) return onpick(spot);
    // A finger means the node whose middle is nearest. Seen from far away it can hardly tell them apart: go there.
    const [x, y] = finger ?? place(e), small = hand && cam.at.z < FAR, id = nodeOn(x, y, finger ? 6 : 0);
    if (!id) {
      if (hand) onpick(null);
      const to = { x: cam.at.x + (x - cam.w / 2) / cam.at.z, y: cam.at.y + (y - cam.h / 2) / cam.at.z };
      if (small && web && Math.hypot(to.x, to.y) < map.edge * WIDE) look(to.x, to.y, near);
      return;
    }
    onpick(id);
    if (small) void tick().then(() => centreOn(id, near));
  }
  function key(e: KeyboardEvent) {
    const step = { ArrowLeft: [-90, 0], ArrowRight: [90, 0], ArrowUp: [0, -90], ArrowDown: [0, 90] }[e.key];
    if (step) { const c = cam.target; cam.goTo({ ...c, x: c.x + step[0] / c.z, y: c.y + step[1] / c.z }); }
    else if (e.key === '+' || e.key === '=') zoom(1.4);
    else if (e.key === '-' || e.key === '_') zoom(1 / 1.4);
    else if (e.key === '0') whole();
    else if (e.key === 'Escape' && big) big = false;
    else return;
    e.preventDefault();
  }
  const zoom = (k: number) => cam.zoomBy(k, freeW() / 2, freeH() / 2);
  const home = () => centreOn(startId, web ? near : 0.55);
</script>

<div class="stage" class:hand class:art={!!backdrop} class:branch={!web} style={backdrop ? `--bg:url("${backdrop}")` : undefined}>
  <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions, a11y_click_events_have_key_events -->
  <div class="view" class:grabbing={dragging} class:over bind:this={frame} tabindex="0" role="region" aria-label="Skill tree: drag to move, wheel or pinch to zoom, + and − keys"
    onpointerdown={down} onpointermove={move} onpointerup={up} onpointercancel={up} onkeydown={key} onclick={click}>
    <div class="sheet" bind:this={sheet}>
      <canvas bind:this={canvas} aria-hidden="true"></canvas>
      <div class="glow" bind:this={glow} aria-hidden="true"></div>
      {#each spots as q (q.id)}<button data-i={q.id} aria-label={q.text} aria-pressed={q.id === selected} style="left:{q.x - q.r}px; top:{q.y - q.r}px; width:{q.r * 2}px; height:{q.r * 2}px"></button>{/each}
    </div>
  </div>
  <div class="keys" class:hand style="margin-bottom:{under}px; margin-right:{beside}px">
    {#if hand}
      {@render tools?.()}
      <button class="ik" onclick={() => whole()} aria-label="Whole tree" title="Whole tree"><NavIcon name="fit" size={22} /></button>
      <button class="ik" onclick={home} aria-label="My start" title="My start"><NavIcon name="aim" size={22} /></button>
    {:else}
      <button class="z" onclick={() => zoom(1 / 1.4)} aria-label="Zoom out" title="Zoom out (−)">−</button>
      <button class="z" onclick={() => zoom(1.4)} aria-label="Zoom in" title="Zoom in (+)">+</button>
      <button onclick={() => whole()} title="See the whole tree (0)">Whole tree</button>
      <button onclick={home} title="Back to your start">My start</button>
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
  .view { position: relative; overflow: hidden; overflow: clip; flex: 1; min-width: 0; min-height: 0; cursor: grab; touch-action: none; outline: none; user-select: none; -webkit-user-select: none; }
  .view:focus-visible { box-shadow: inset 0 0 0 2px var(--accent); }
  .view.over { cursor: pointer; }
  .view.grabbing { cursor: grabbing; }
  .sheet { position: absolute; left: 0; top: 0; width: 0; height: 0; transform-origin: 0 0; will-change: transform; }
  canvas { position: absolute; }
  .sheet button { position: absolute; padding: 0; min-height: 0; border: 0; border-radius: 50%; background: none; pointer-events: none; }
  .sheet button:focus-visible { outline: 2px solid #fff3c9; }

  /* What you can learn now has a bright rim that breathes. All of them are one layer: the browser only changes how much of it shows. */
  .glow { position: absolute; left: 0; top: 0; pointer-events: none; animation: tree-breathe 2s steps(8) infinite; will-change: opacity; }
  .glow :global(i) { position: absolute; box-sizing: border-box; border: solid #fff0b8; border-radius: 50%; }
  .glow :global(.dim) { opacity: 0.16; }
  .view.grabbing .glow { animation-play-state: paused; }
  @keyframes -global-tree-breathe { 50% { opacity: 0.25; } }

  .keys { position: absolute; left: 0.6rem; bottom: 0.6rem; right: 0.6rem; display: flex; flex-wrap: wrap; justify-content: flex-end; gap: 0.35rem; pointer-events: none; }
  .keys button { pointer-events: auto; min-height: 2.4rem; min-width: 2.4rem; padding: 0 0.75rem; border-radius: 10px; border: 1px solid var(--line); background: rgba(29, 26, 22, 0.92); color: var(--text); }
  .keys button:hover { border-color: var(--accent); }
  /* v0.43.5: on a phone: round buttons in a column under the right thumb, above the card when one is open. */
  .keys.hand { left: auto; right: 0.55rem; bottom: 0.55rem; flex-direction: column; flex-wrap: nowrap; align-items: center; gap: 0.5rem; }
  .keys.hand :global(button) { pointer-events: auto; position: relative; display: grid; place-items: center; width: 3rem; height: 3rem; min-height: 0; padding: 0; border-radius: 50%;
    border: 1px solid var(--line); background: rgba(29, 26, 22, 0.94); color: var(--text); box-shadow: 0 4px 12px rgba(0, 0, 0, 0.5); }
  .keys.hand :global(button.on) { border-color: var(--accent); color: var(--accent); }
</style>
