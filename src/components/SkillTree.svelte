<script lang="ts">
  import { tick } from 'svelte';
  import { game, learnPerk, treeClass } from '../lib/game.svelte';
  import SpecChooser from './SpecChooser.svelte';
  import { EFFECT_GLYPH, SPEC_COLORS, className, describeEffect, type Perk, type PerkEffect } from '../lib/types';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const paths = $derived(game.subclasses.filter((s) => s.class === c.class));
  const mine = $derived(game.subclasses.find((s) => s.id === c.subclass));
  const mine2 = $derived(game.subclasses.find((s) => s.id === c.subclass2));
  const secondAt = $derived(me.second_spec_level ?? 25);
  // v0.9.3: classless heroes of level 25+ grow the hidden Wanderer's Path instead.
  const tc = $derived(treeClass());
  const wanderer = $derived(tc === 'wanderer');
  const tree = $derived(game.perks.filter((p) => p.class === tc));
  const BRANCH_ORDER = $derived([...new Set(tree.filter((p) => p.branch && !p.subclass_id).map((p) => p.branch as string))]);
  const byId = $derived(Object.fromEntries(tree.map((p) => [p.id, p])));
  const spent = $derived(Object.values(me.perks).reduce((a, b) => a + b, 0));
  const points = $derived(me.perk_points);
  const hasSpec = (id: string | null) => !!id && (c.subclass === id || c.subclass2 === id);

  // Undirected neighbours: a node's own links plus every node that links to it.
  const neighbours = $derived.by(() => {
    const n: Record<string, Set<string>> = {};
    for (const p of tree) n[p.id] ??= new Set();
    for (const p of tree)
      for (const l of p.links) {
        n[p.id].add(l);
        (n[l] ??= new Set()).add(p.id);
      }
    return n;
  });
  const edges = $derived(tree.flatMap((p) => p.links.filter((l) => byId[l]).map((l) => [byId[l], p] as const)));

  // Branch colours: each specialization has its own, general branches share gold.
  function color(p: Perk) {
    if (p.kind === 'root') return 'var(--accent)';
    const i = paths.findIndex((s) => s.id === p.subclass_id);
    if (i >= 0) return SPEC_COLORS[i % SPEC_COLORS.length];
    // The Wanderer's branches each get a colour of their own.
    if (wanderer && p.branch) return WANDER_COLORS[BRANCH_ORDER.indexOf(p.branch) % WANDER_COLORS.length];
    return '#c9a14a';
  }

  const WANDER_COLORS = ['#d9784a', '#7fb069', '#a88bd6', '#5fa8c9'];
  const GLYPH = EFFECT_GLYPH;
  const R = { root: 27, keystone: 23, notable: 20, minor: 17 } as const;
  const STEP = 60;
  /** The level-35 apex at the tip of a specialization branch. */
  const apex = (p: Perk) => p.kind === 'keystone' && p.req_level >= 35;
  const rad = (p: Perk) => (apex(p) ? 27 : R[p.kind]);

  const rank = (p: Perk) => me.perks[p.id] ?? 0;
  function connected(p: Perk) {
    return p.kind === 'root' || rank(p) > 0 || [...(neighbours[p.id] ?? [])].some((id) => (me.perks[id] ?? 0) > 0);
  }
  /** Why the hero can't take this node now, or null if they can. Mirrors learn_perk() on the server. */
  function blocker(p: Perk): string | null {
    if (rank(p) >= p.max_rank) return 'Maxed';
    if (c.level < p.req_level) return `Needs level ${p.req_level}`;
    if (p.req_subclass && !hasSpec(p.req_subclass))
      return `Needs the ${game.subclasses.find((s) => s.id === p.req_subclass)?.name ?? ''} specialization`;
    if (!connected(p)) return 'Connect it to a node you own first';
    if (points <= 0) return 'No passive points left';
    return null;
  }
  type NodeState = 'owned' | 'open' | 'reach' | 'locked';
  function nodeState(p: Perk): NodeState {
    if (rank(p) > 0) return 'owned';
    if (!blocker(p)) return 'open';
    if (connected(p)) return 'reach';
    return 'locked';
  }

  let selected = $state<string | null>(null);
  const sel = $derived(selected ? byId[selected] : null);
  // Start with the root picked so new players see what to do.
  $effect(() => {
    if (!selected && tree.length) selected = tree.find((p) => p.kind === 'root')?.id ?? null;
  });

  // One label per branch, just beyond its farthest node along the branch's direction.
  const labels = $derived.by(() => {
    const out: { x: number; y: number; text: string; color: string; mine: boolean }[] = [];
    const groups = new Map<string, Perk[]>();
    for (const p of tree) {
      if (p.kind === 'root') continue;
      const key = p.subclass_id ?? p.branch ?? '';
      groups.set(key, [...(groups.get(key) ?? []), p]);
    }
    for (const [key, nodes] of groups) {
      const sx = nodes.reduce((a, n) => a + n.x, 0), sy = nodes.reduce((a, n) => a + n.y, 0);
      const d = Math.hypot(sx, sy) || 1;
      const far = Math.max(...nodes.map((n) => Math.hypot(n.x, n.y)));
      const name = game.subclasses.find((s) => s.id === key)?.name ?? key;
      // Sideways labels need room for their width.
      const out_ = far + 0.75 + Math.abs(sx / d) * name.length * 0.085;
      out.push({ x: (sx / d) * out_, y: (sy / d) * out_, text: name, color: color(nodes[0]), mine: hasSpec(key) });
    }
    return out;
  });
  // Tight box around the nodes and labels, in pixels of the SVG.
  const box = $derived.by(() => {
    // Labels are about 0.15 steps wide per letter.
    const xs = [...tree.map((p) => p.x), ...labels.flatMap((l) => [l.x - l.text.length * 0.09, l.x + l.text.length * 0.09])];
    const ys = [...tree.map((p) => p.y), ...labels.map((l) => l.y)];
    const pad = 0.6;
    const x0 = (Math.min(0, ...xs) - pad) * STEP, y0 = (Math.min(0, ...ys) - pad) * STEP;
    return { x0, y0, w: (Math.max(0, ...xs) + pad) * STEP - x0, h: (Math.max(0, ...ys) + pad) * STEP - y0 };
  });
  // v0.10.4: a tree you can move around: drag to pan, wheel or pinch to zoom (around the pointer),
  // zoom buttons, Fit, jump to the centre or to your specialization, keyboard (+ - 0 and arrows),
  // and a full-screen view. The scroller keeps native scrolling too.
  let scroller = $state<HTMLDivElement>();
  let zoom = $state(1);
  let big = $state(false);
  const ZMIN = 0.3, ZMAX = 2.5;
  let fitted = false;
  const fitZoom = () => (scroller ? Math.max(ZMIN, Math.min(1.2, Math.min(scroller.clientWidth / box.w, scroller.clientHeight / box.h) * 0.98)) : 1);
  /** Scroll so that tree point (x, y), in SVG units, sits at the scroller's (vx, vy). */
  function placeAt(x: number, y: number, vx?: number, vy?: number) {
    if (!scroller) return;
    const k = (box.w * zoom) / box.w;
    scroller.scrollLeft = (x - box.x0) * k - (vx ?? scroller.clientWidth / 2);
    scroller.scrollTop = (y - box.y0) * k - (vy ?? scroller.clientHeight / 2);
  }
  /** The tree point now under the scroller's (vx, vy). */
  function pointAt(vx: number, vy: number) {
    const k = zoom;
    return { x: box.x0 + (scroller!.scrollLeft + vx) / k, y: box.y0 + (scroller!.scrollTop + vy) / k };
  }
  /** Zoom to z keeping the point under (vx, vy) still. */
  async function zoomTo(z: number, vx?: number, vy?: number) {
    if (!scroller) return;
    const cx = vx ?? scroller.clientWidth / 2, cy = vy ?? scroller.clientHeight / 2;
    const p = pointAt(cx, cy);
    zoom = Math.max(ZMIN, Math.min(ZMAX, Math.round(z * 100) / 100));
    await tick();
    placeAt(p.x, p.y, cx, cy);
  }
  async function fit() {
    zoom = fitZoom();
    await tick();
    placeAt(box.x0 + box.w / 2, box.y0 + box.h / 2);
  }
  async function centreOn(id: string | null | undefined) {
    const p = id ? byId[id] : tree.find((n) => n.kind === 'root');
    if (!p) return;
    if (zoom < 0.8) zoom = 0.8;
    await tick();
    placeAt(p.x * STEP, p.y * STEP);
  }
  /** Middle of a specialization's branch. */
  function specCentre(spec: string | null | undefined) {
    const ns = tree.filter((n) => n.subclass_id === spec);
    if (!ns.length) return null;
    const mx = ns.reduce((a, n) => a + n.x, 0) / ns.length, my = ns.reduce((a, n) => a + n.y, 0) / ns.length;
    return ns.reduce((b, n) => (Math.hypot(n.x - mx, n.y - my) < Math.hypot(b.x - mx, b.y - my) ? n : b)).id;
  }
  // First time: fit the whole tree, then centre on the root.
  $effect(() => {
    if (fitted || !scroller || !tree.length) return;
    fitted = true;
    zoom = Math.max(0.6, fitZoom());
    void tick().then(() => placeAt(0, 0));
  });
  // Full screen changes the room: fit again.
  $effect(() => {
    void big;
    if (scroller && fitted) void tick().then(fit);
  });

  // Drag to pan (mouse and one finger), pinch to zoom (two fingers).
  const pointers = new Map<number, { x: number; y: number }>();
  let drag = $state<{ x: number; y: number; sl: number; st: number; moved: boolean } | null>(null);
  let pinch: { d: number; z: number } | null = null;
  let justDragged = false;
  function local(e: PointerEvent | WheelEvent) {
    const r = scroller!.getBoundingClientRect();
    return { x: e.clientX - r.left, y: e.clientY - r.top };
  }
  function onDown(e: PointerEvent) {
    if (!scroller || (e.pointerType === 'mouse' && e.button !== 0)) return;
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pointers.size === 1) drag = { x: e.clientX, y: e.clientY, sl: scroller.scrollLeft, st: scroller.scrollTop, moved: false };
    if (pointers.size === 2) {
      const [a, b] = [...pointers.values()];
      pinch = { d: Math.hypot(a.x - b.x, a.y - b.y), z: zoom };
      drag = null;
    }
  }
  function onMove(e: PointerEvent) {
    if (!scroller || !pointers.has(e.pointerId)) return;
    pointers.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pinch && pointers.size >= 2) {
      const [a, b] = [...pointers.values()];
      const r = scroller.getBoundingClientRect();
      void zoomTo(pinch.z * (Math.hypot(a.x - b.x, a.y - b.y) / Math.max(1, pinch.d)), (a.x + b.x) / 2 - r.left, (a.y + b.y) / 2 - r.top);
      return;
    }
    if (!drag) return;
    const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    if (!drag.moved && Math.hypot(dx, dy) < 6) return;
    if (!drag.moved) {
      drag.moved = true;
      scroller.setPointerCapture?.(e.pointerId);
    }
    scroller.scrollLeft = drag.sl - dx;
    scroller.scrollTop = drag.st - dy;
  }
  function onUp(e: PointerEvent) {
    pointers.delete(e.pointerId);
    if (pointers.size < 2) pinch = null;
    if (drag?.moved) {
      justDragged = true;
      setTimeout(() => (justDragged = false), 0);
    }
    if (pointers.size === 0) drag = null;
  }
  function onWheel(e: WheelEvent) {
    // Plain wheel zooms (the tree is a map); Shift+wheel scrolls sideways as usual.
    if (e.shiftKey || !scroller) return;
    e.preventDefault();
    const p = local(e);
    void zoomTo(zoom * (e.deltaY < 0 ? 1.12 : 1 / 1.12), p.x, p.y);
  }
  function onKey(e: KeyboardEvent) {
    if (!scroller) return;
    const step = 80;
    if (e.key === '+' || e.key === '=') void zoomTo(zoom * 1.2);
    else if (e.key === '-' || e.key === '_') void zoomTo(zoom / 1.2);
    else if (e.key === '0') void fit();
    else if (e.key === 'ArrowLeft') scroller.scrollLeft -= step;
    else if (e.key === 'ArrowRight') scroller.scrollLeft += step;
    else if (e.key === 'ArrowUp') scroller.scrollTop -= step;
    else if (e.key === 'ArrowDown') scroller.scrollTop += step;
    else if (e.key === 'Escape' && big) big = false;
    else return;
    e.preventDefault();
  }
  function pick(id: string) {
    if (justDragged) return;
    selected = id;
  }

  // Total bonus per effect from the tree and the masteries you wear.
  const worn = $derived(game.masteries.filter((m) => (me.masteries ?? []).includes(m.id)));
  const totals = $derived.by(() => {
    const t = new Map<PerkEffect, number>();
    for (const p of tree) if (rank(p)) t.set(p.effect, (t.get(p.effect) ?? 0) + p.per_rank * rank(p));
    for (const m of worn) for (const [k, v] of Object.entries(m.effects)) t.set(k as PerkEffect, (t.get(k as PerkEffect) ?? 0) + (v ?? 0));
    return [...t.entries()].filter(([, v]) => Math.abs(v) > 1e-9);
  });
  const nodesOwned = $derived(tree.filter((p) => rank(p) > 0).length);

  function branchName(p: Perk) {
    if (p.kind === 'root') return wanderer ? "The Wanderer's root" : `${className(c.class)} root`;
    if (p.subclass_id) return `${game.subclasses.find((s) => s.id === p.subclass_id)?.name} branch`;
    return `${p.branch} branch`;
  }
</script>

<div class="stack">
  <div class="panel stack">
    <div class="spread">
      <h2>Skill tree</h2>
      <span class="pts" class:good={points > 0}>{points} passive point{points === 1 ? '' : 's'}</span>
    </div>
    <p class="small muted">
      You get <strong>1 passive point every level, plus 1 bonus point every 5 levels</strong> (48 by level 40). Start at the
      centre and grow outward: you can take any node that touches one you already own, in any branch.
      {#if !wanderer}Each specialization branch ends in a <strong>capstone</strong> (level 20) and an <strong>apex</strong> (level 35) that need that specialization.{/if}
    </p>
    {#if mine || spent > 0}
      <div class="spread">
        <span class="small">
          {#if mine}Specialized in <strong>{mine.name}</strong>{#if mine2} and <strong>{mine2.name}</strong>{/if} · {/if}{spent} point{spent === 1 ? '' : 's'} spent · {nodesOwned} of {tree.length} nodes
        </span>
        <span class="small muted">Reset at {wanderer ? 'any class trainer' : `your ${className(c.class)} trainer`} ({c.level * 25}g)</span>
      </div>
    {/if}
  </div>

  {#if wanderer}
    <div class="panel stack wander">
      <h3>🜁 The Wanderer's Path</h3>
      <p class="small muted">
        You never swore to a trainer, and the road noticed. This hidden tree belongs only to heroes without a class:
        four branches (Scrapper, Survivor, Trickster, Road) joined in a ring, with keystones at level 30 and apexes at level 38.
        Every passive point you earned while classless is waiting here. Joining a class closes the path and refunds it.
      </p>
    </div>
  {:else if !c.class}
    <div class="panel stack">
      <h3>No class yet</h3>
      <p class="small muted">
        Every class has its own tree. Travel to Hearthmoor, walk to the class hall and finish a trainer's initiation quest
        to become a Warden, Arcanist, Ranger, Priest or Monk. Your passive points wait for you until then.
      </p>
    </div>
  {:else if !mine}
    <SpecChooser />
  {:else if !mine2 && c.level >= secondAt && me.spec_level === undefined}
    <SpecChooser second />
  {/if}

  <div class="panel tree-panel" class:big>
    {#if !tc}
      <p class="muted">Your tree appears once you join a class.</p>
    {:else if tree.length === 0}
      <p class="muted">The skill tree arrives with the next update.</p>
    {:else}
      <div class="nav small">
        <div class="grp">
          <button class="tiny" onclick={() => zoomTo(zoom / 1.25)} aria-label="Zoom out" title="Zoom out (−)">−</button>
          <input type="range" min={ZMIN} max={ZMAX} step="0.05" value={zoom} aria-label="Zoom" oninput={(e) => zoomTo(Number((e.target as HTMLInputElement).value))} />
          <button class="tiny" onclick={() => zoomTo(zoom * 1.25)} aria-label="Zoom in" title="Zoom in (+)">+</button>
          <span class="muted pct">{Math.round(zoom * 100)}%</span>
        </div>
        <div class="grp">
          <button class="tiny" onclick={fit} title="See the whole tree (0)">⤢ Fit</button>
          <button class="tiny" onclick={() => centreOn(null)} title="Back to the centre">◎ Centre</button>
          {#if mine}<button class="tiny" onclick={() => centreOn(specCentre(mine.id))} title="Go to your specialization's branch">★ {mine.name}</button>{/if}
          {#if mine2}<button class="tiny" onclick={() => centreOn(specCentre(mine2.id))} title="Go to your second specialization's branch">★ {mine2.name}</button>{/if}
          {#if sel}<button class="tiny" onclick={() => centreOn(sel.id)} title="Go to the selected node">◉ Selected</button>{/if}
          <button class="tiny" onclick={() => (big = !big)} title={big ? 'Back to the page (Esc)' : 'Full screen'}>{big ? '✕ Close' : '⛶ Full screen'}</button>
        </div>
      </div>
      <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
      <div class="scroller" class:grabbing={!!drag?.moved} bind:this={scroller} tabindex="0" role="region" aria-label="Skill tree: drag to move, wheel or pinch to zoom, + and − keys"
        onpointerdown={onDown} onpointermove={onMove} onpointerup={onUp} onpointercancel={onUp} onwheel={onWheel} onkeydown={onKey}>
      <svg
        style="width:{box.w * zoom}px"
        viewBox="{box.x0} {box.y0} {box.w} {box.h}"
        role="group"
        aria-label="Passive skill tree"
      >
        <defs>
          <radialGradient id="tv-glow">
            <stop offset="0%" stop-color="#c9a14a" stop-opacity="0.18" />
            <stop offset="100%" stop-color="#c9a14a" stop-opacity="0" />
          </radialGradient>
        </defs>
        <circle r={Math.max(box.w, box.h) * 0.45} fill="url(#tv-glow)" />
        {#each edges as [a, b] (a.id + b.id)}
          {@const lit = rank(a) > 0 && rank(b) > 0}
          {@const half = !lit && (rank(a) > 0 || rank(b) > 0)}
          <line
            x1={a.x * STEP} y1={a.y * STEP} x2={b.x * STEP} y2={b.y * STEP}
            class="edge" class:lit class:half
            style="--c:{color(b)}"
          />
        {/each}
        {#each labels as l (l.text)}
          <text x={l.x * STEP} y={l.y * STEP} class="branch-label" class:mine={l.mine} fill={l.color}>{l.mine ? '★ ' : ''}{l.text}</text>
        {/each}
        {#each tree as p (p.id)}
          {@const st = nodeState(p)}
          {@const r = rank(p)}
          <g
            class="node {st} {p.kind}"
            class:selected={selected === p.id}
            style="--c:{color(p)}"
            transform="translate({p.x * STEP} {p.y * STEP})"
            role="button"
            tabindex="0"
            aria-label="{p.name} {r}/{p.max_rank}"
            onclick={() => pick(p.id)}
            onkeydown={(e) => (e.key === 'Enter' || e.key === ' ') && (selected = p.id)}
          >
            <circle class="hit" r={rad(p) + 10} />
            {#if apex(p)}
              <rect class="halo" x={-rad(p) - 5} y={-rad(p) - 5} width={(rad(p) + 5) * 2} height={(rad(p) + 5) * 2} rx="7" transform="rotate(45)" />
            {/if}
            {#if p.kind === 'keystone'}
              <rect class="shape" x={-rad(p)} y={-rad(p)} width={rad(p) * 2} height={rad(p) * 2} rx="6" transform="rotate(45)" />
            {:else}
              <circle class="shape" r={rad(p)} />
            {/if}
            <text class="glyph" dy="0.35em" font-size={rad(p) * 0.95}>{GLYPH[p.effect]}</text>
            {#if p.max_rank > 1}
              <text class="ranks" y={rad(p) + 14}>{r}/{p.max_rank}</text>
            {/if}
          </g>
        {/each}
      </svg>
      </div>
      <div class="legend small muted">
        <span><i class="dot owned"></i> owned</span>
        <span><i class="dot open"></i> can learn</span>
        <span><i class="dot locked"></i> not connected yet</span>
        {#if wanderer}
          <span>◇ keystone (lv 30)</span>
          <span>◈ apex (lv 38)</span>
        {:else}
          <span>◇ capstone (lv 20)</span>
          <span>◈ apex (lv 35)</span>
          <span>★ your specialization</span>
        {/if}
        <span>drag to move · wheel or pinch to zoom</span>
      </div>
    {/if}
  </div>

  {#if sel}
    {@const r = rank(sel)}
    {@const why = blocker(sel)}
    <div class="panel detail" style="--c:{color(sel)}">
      <div class="spread">
        <div>
          <strong class="name">{sel.name}</strong>
          <div class="small muted">{branchName(sel)}{apex(sel) ? ' · apex' : sel.kind === 'keystone' ? ' · capstone' : sel.kind === 'notable' ? ' · notable' : ''}{sel.req_level > 1 ? ` · level ${sel.req_level}` : ''}</div>
        </div>
        <span class="small">{r}/{sel.max_rank}</span>
      </div>
      <p class="small">{describeEffect(sel.effect, sel.per_rank)}{sel.max_rank > 1 ? ' per rank' : ''}.</p>
      {#if r > 0 && sel.max_rank > 1}<p class="small good">Now: {describeEffect(sel.effect, sel.per_rank * r)}.</p>{/if}
      {#if r < sel.max_rank}<p class="small">Next rank: <strong>{describeEffect(sel.effect, sel.per_rank * (r + 1))}</strong> in total.</p>{/if}
      {#if sel.max_rank > 1}
        <div class="ranks-table small" aria-label="Bonus at each rank">
          {#each Array.from({ length: sel.max_rank }, (_, i) => i + 1) as k (k)}
            <span class:have={k <= r} class:nextr={k === r + 1}><b>{k}</b> {describeEffect(sel.effect, sel.per_rank * k)}</span>
          {/each}
        </div>
      {/if}
      {#if sel.rule}<p class="small rule">{sel.rule}</p>{/if}
      {#if sel.flavor}<p class="small muted"><em>{sel.flavor}</em></p>{/if}
      {#if why && why !== 'Maxed'}<p class="small warn">{why}.</p>{/if}
      <button class="primary" disabled={!!why || game.busy} onclick={() => learnPerk(sel.id)}>
        {why === 'Maxed' ? 'Maxed' : r > 0 ? 'Rank up (1 point)' : 'Learn (1 point)'}
      </button>
    </div>
  {/if}

  {#if totals.length}
    <div class="panel">
      <h3>Your passive bonuses</h3>
      {#if worn.length}<p class="small muted">From the tree and your masteries ({worn.map((m) => m.name).join(', ')}).</p>{/if}
      <ul class="totals small">
        {#each totals as [eff, v] (eff)}
          <li><span class="g">{GLYPH[eff]}</span> {describeEffect(eff, v)}</li>
        {/each}
      </ul>
    </div>
  {/if}
</div>

<style>
  .pts { font-weight: 600; }
  .wander { border-color: #a88bd6; background: linear-gradient(135deg, color-mix(in srgb, #a88bd6 12%, var(--panel)), var(--panel)); }
  .wander h3 { color: #c9b3f0; margin: 0; }

  .tree-panel { padding: 0.5rem; }
  .scroller { overflow: auto; height: 70vh; overscroll-behavior: contain; -webkit-overflow-scrolling: touch; cursor: grab; touch-action: none; outline: none; border-radius: 6px; }
  .scroller:focus-visible { box-shadow: 0 0 0 2px var(--accent); }
  .scroller.grabbing { cursor: grabbing; }
  svg { display: block; margin: 0 auto; max-width: none; height: auto; touch-action: none; user-select: none; }
  .nav { display: flex; gap: 0.4rem 0.8rem; align-items: center; justify-content: space-between; flex-wrap: wrap; margin-bottom: 0.35rem; }
  .nav .grp { display: flex; gap: 0.3rem; align-items: center; flex-wrap: wrap; }
  .nav .tiny { min-width: 30px; min-height: 28px; padding: 0 0.45rem; }
  .nav input[type='range'] { width: 7rem; }
  .nav .pct { min-width: 2.8rem; text-align: right; }
  .tree-panel.big { position: fixed; inset: 0.5rem; z-index: 60; display: flex; flex-direction: column; box-shadow: 0 10px 40px rgba(0, 0, 0, 0.6); }
  .tree-panel.big .scroller { flex: 1; height: auto; }
  .node .halo { fill: none; stroke: var(--c); stroke-width: 2; stroke-dasharray: 4 4; opacity: 0.55; }
  .node.owned .halo { opacity: 1; stroke-dasharray: none; }
  .branch-label.mine { font-size: 18px; opacity: 1; }
  .edge { stroke: var(--line); stroke-width: 3; stroke-linecap: round; }
  .edge.half { stroke: var(--c); stroke-opacity: 0.45; stroke-dasharray: 6 6; }
  .edge.lit { stroke: var(--c); stroke-width: 5; }
  .branch-label { font-size: 16px; font-weight: 600; text-anchor: middle; dominant-baseline: middle; letter-spacing: 0.06em; text-transform: uppercase; opacity: 0.85; }

  .node { cursor: pointer; outline: none; }
  .node .hit { fill: transparent; }
  .node .shape { fill: var(--panel-2); stroke: var(--line); stroke-width: 2.5; transition: fill 0.2s, stroke 0.2s; }
  .node .glyph { text-anchor: middle; fill: var(--muted); pointer-events: none; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .node .ranks { text-anchor: middle; font-size: 13px; fill: var(--muted); pointer-events: none; }
  .node.locked { opacity: 0.45; }
  .node.reach .shape { stroke: var(--c); stroke-opacity: 0.5; }
  .node.open .shape { stroke: var(--c); stroke-width: 3; animation: pulse 1.8s ease-in-out infinite; }
  .node.open .glyph { fill: var(--text); }
  .node.owned .shape { fill: var(--c); stroke: var(--c); }
  .node.owned .glyph { fill: #17130d; }
  .node.owned .ranks { fill: var(--text); }
  .node.selected .shape { stroke: var(--text); stroke-width: 3.5; }
  .node:focus-visible .shape { stroke: var(--text); }
  @keyframes pulse { 50% { stroke-opacity: 0.35; } }

  .mobile-hint { display: none; }
  @media (max-width: 600px) { .mobile-hint { display: inline; } }
  .legend { display: flex; gap: 0.9rem; flex-wrap: wrap; justify-content: center; margin-top: 0.3rem; }
  .dot { display: inline-block; width: 0.7rem; height: 0.7rem; border-radius: 50%; border: 2px solid var(--accent); vertical-align: -0.05rem; }
  .dot.owned { background: var(--accent); }
  .dot.locked { border-color: var(--line); }

  .detail { border-left: 4px solid var(--c); }
  .detail p { margin: 0.35rem 0; }
  .detail .rule { border-left: 2px solid var(--c); padding-left: 0.5rem; }
  .detail .name { font-size: 1.1rem; color: var(--c); }
  .warn { color: var(--muted); }
  .ranks-table { display: flex; flex-direction: column; gap: 0.1rem; margin: 0.2rem 0 0.5rem; }
  .ranks-table span { color: var(--muted); padding: 0.05rem 0.35rem; border-radius: 3px; }
  .ranks-table span b { display: inline-block; width: 1.3rem; }
  .ranks-table span.have { color: var(--good); }
  .ranks-table span.nextr { color: var(--text); background: var(--panel-2); }
  .totals { list-style: none; padding: 0; margin: 0; columns: 2 14rem; }
  .totals li { margin: 0.15rem 0; }
  .totals .g { color: var(--accent); display: inline-block; width: 1.2rem; }
</style>
