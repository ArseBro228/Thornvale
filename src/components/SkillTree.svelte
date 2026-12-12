<script lang="ts">
  import { tick } from 'svelte';
  import { game, learnPerk, treeClass } from '../lib/game.svelte';
  import SpecChooser from './SpecChooser.svelte';
  import Masteries from './Masteries.svelte';
  import { EFFECT_GLYPH, EFFECT_GROUPS, SPEC_COLORS, className, describeEffect, roleEffects, type Perk, type PerkEffect } from '../lib/types';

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
  // v0.13.8: the subclass (role) a specialization belongs to.
  const myRole = $derived(game.roles.find((r) => r.id === c.role));
  const roleOf = (spec: string | null) => game.subclasses.find((s) => s.id === spec)?.role ?? null;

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
    if (p.req_role && c.role !== p.req_role)
      return `Needs the ${game.roles.find((r) => r.id === p.req_role)?.name ?? ''} path`;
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
    const out: { x: number; y: number; text: string; color: string; mine: boolean; far?: boolean }[] = [];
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
      const r = roleOf(key);
      out.push({ x: (sx / d) * out_, y: (sy / d) * out_, text: name, color: color(nodes[0]), mine: hasSpec(key), far: !!r && !!c.role && r !== c.role });
    }
    return out;
  });
  // Tight box around the nodes and labels, in pixels of the SVG.
  const box = $derived.by(() => {
    // Labels are about 0.15 steps wide per letter.
    const xs = [...tree.map((p) => p.x), ...labels.flatMap((l) => [l.x - (l.text.length + 3) * 0.105, l.x + (l.text.length + 3) * 0.105])];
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
  const ZMIN = 0.2, ZMAX = 2.5;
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
  // v0.14.3: the effects panel. Where each total comes from, grouped, and a click lights its nodes up.
  const sources = $derived.by(() => {
    const m = new Map<PerkEffect, { nodes: number; mast: string[] }>();
    const at = (k: PerkEffect) => m.get(k) ?? m.set(k, { nodes: 0, mast: [] }).get(k)!;
    for (const p of tree) if (rank(p)) at(p.effect).nodes++;
    for (const w of worn) for (const k of Object.keys(w.effects)) at(k as PerkEffect).mast.push(w.name);
    return m;
  });
  const grouped = $derived(EFFECT_GROUPS.map((g) => ({ title: g.title, rows: totals.filter(([k]) => g.keys.includes(k)).sort((a, b) => g.keys.indexOf(a[0]) - g.keys.indexOf(b[0])) }))
    .concat([{ title: 'Other', rows: totals.filter(([k]) => !EFFECT_GROUPS.some((g) => g.keys.includes(k))) }]).filter((g) => g.rows.length));
  let hl = $state<PerkEffect | null>(null);
  let help = $state(false);
  let openFx = $state(true);
  let openMast = $state(false);
  const sourceText = (k: PerkEffect) => {
    const s = sources.get(k);
    if (!s) return '';
    return [s.nodes ? `${s.nodes} node${s.nodes === 1 ? '' : 's'}` : '', ...s.mast].filter(Boolean).join(' · ');
  };
  const specChoice = $derived(!wanderer && !!c.class && !mine);

  function branchName(p: Perk) {
    if (p.kind === 'root') return wanderer ? "The Wanderer's root" : `${className(c.class)} root`;
    if (p.subclass_id) return `${game.subclasses.find((s) => s.id === p.subclass_id)?.name} branch`;
    return `${p.branch} branch`;
  }
</script>

<div class="tree-root">
  {#if specChoice}
    <SpecChooser />
  {:else if !wanderer && c.class && mine && !mine2 && c.level >= secondAt && me.spec_level === undefined}
    <SpecChooser second />
  {/if}

  <div class="ws panel" class:big>
    <!-- The tree -->
    <div class="canvas">
      {#if !tc}
        <p class="muted pad">Your tree appears once you join a class. Travel to Hearthmoor, walk to the class hall and finish a trainer's initiation quest. Your passive points wait for you until then.</p>
      {:else if tree.length === 0}
        <p class="muted pad">The skill tree arrives with the next update.</p>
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
          {/if}

        </div>
        <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
        <div class="scroller" class:grabbing={!!drag?.moved} bind:this={scroller} tabindex="0" role="region" aria-label="Skill tree: drag to move, wheel or pinch to zoom, + and − keys"
          onpointerdown={onDown} onpointermove={onMove} onpointerup={onUp} onpointercancel={onUp} onwheel={onWheel} onkeydown={onKey}>
        <svg
          style="width:{box.w * zoom}px"
          viewBox="{box.x0} {box.y0} {box.w} {box.h}"
          role="group"
          aria-label="Passive skill tree"
          class:lit={!!hl}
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
            <text x={l.x * STEP} y={l.y * STEP} class="branch-label" class:mine={l.mine} class:far={l.far} fill={l.color}>{l.mine ? '★ ' : ''}{l.text}</text>
          {/each}
          {#each tree as p (p.id)}
            {@const st = nodeState(p)}
            {@const r = rank(p)}
            <g
              class="node {st} {p.kind}"
              class:selected={selected === p.id}
              class:hl={hl === p.effect}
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
        <!-- Phones: the selected node and its button stay under the tree, so nothing needs scrolling. -->
        {#if sel}
          {@const r = rank(sel)}
          {@const why = blocker(sel)}
          <div class="quick" style="--c:{color(sel)}">
            <div class="grow">
              <strong class="name">{sel.name}</strong> <span class="small muted">{r}/{sel.max_rank}</span>
              <div class="small">{describeEffect(sel.effect, sel.per_rank, tc)}{sel.max_rank > 1 ? ' per rank' : ''}{why && why !== 'Maxed' ? ` · ${why}` : ''}</div>
            </div>
            <button class="primary" disabled={!!why || game.busy} onclick={() => learnPerk(sel.id)}>{why === 'Maxed' ? 'Maxed' : r > 0 ? 'Rank up' : 'Learn'}</button>
          </div>
        {/if}
      {/if}
    </div>

    <!-- Everything else lives in one side panel -->
    <aside class="side">
      <div class="head">
        <div class="spread">
          <h2>Skill tree</h2>
          <span class="pts" class:good={points > 0}>{points} passive point{points === 1 ? '' : 's'}</span>
        </div>
        <div class="small muted">
          {#if mine}★ {mine.name}{#if mine2} and {mine2.name}{/if}{' · '}{/if}{spent} spent · {nodesOwned} of {tree.length} nodes
          <button class="link small" onclick={() => (help = !help)}>{help ? 'Hide help' : 'How it works'}</button>
        </div>
        {#if help}
          <p class="small muted">
            You get <strong>1 passive point every level, plus 1 bonus point every 5 levels</strong> (48 by level 40). Start at the
            centre and grow outward: you can take any node that touches one you already own, in any branch.
            {#if wanderer}
              This hidden tree belongs only to heroes without a class: four branches joined in a ring, with keystones at level 30
              and apexes at level 38. Joining a class closes the path and refunds it.
            {:else}
              Each specialization branch ends in a <strong>capstone</strong> (level 20) and an <strong>apex</strong> (level 35) that need that specialization.
              The five specializations of a subclass sit side by side.
            {/if}
            Reset at {wanderer ? 'any class trainer' : `your ${className(c.class)} trainer`} ({c.level * 25}g).
          </p>
        {/if}
      </div>

      {#if sel}
        {@const r = rank(sel)}
        {@const why = blocker(sel)}
        <div class="detail" style="--c:{color(sel)}">
          <div class="spread">
            <div>
              <strong class="name"><span class="g">{GLYPH[sel.effect]}</span> {sel.name}</strong>
              <div class="small muted">{branchName(sel)}{apex(sel) ? ' · apex' : sel.kind === 'keystone' ? ' · capstone' : sel.kind === 'notable' ? ' · notable' : ''}{sel.req_level > 1 ? ` · level ${sel.req_level}` : ''}</div>
            </div>
            <span class="rk">{r}/{sel.max_rank}</span>
          </div>
          <p class="small">{describeEffect(sel.effect, sel.per_rank, tc)}{sel.max_rank > 1 ? ' per rank' : ''}.</p>
          {#if sel.max_rank > 1}
            <div class="ranks-table small" aria-label="Bonus at each rank">
              {#each Array.from({ length: sel.max_rank }, (_, i) => i + 1) as k (k)}
                <span class:have={k <= r} class:nextr={k === r + 1}><b>{k}</b> {describeEffect(sel.effect, sel.per_rank * k, tc)}</span>
              {/each}
            </div>
          {/if}
          {#if sel.rule}<p class="small rule">{sel.rule}</p>{/if}
          {#if sel.flavor}<p class="small muted"><em>{sel.flavor}</em></p>{/if}
          {#if why && why !== 'Maxed'}<p class="small warn">{why}.</p>{/if}
          <button class="primary wide" disabled={!!why || game.busy} onclick={() => learnPerk(sel.id)}>
            {why === 'Maxed' ? 'Maxed' : r > 0 ? `Rank up to ${r + 1}/${sel.max_rank} (1 point)` : 'Learn (1 point)'}
          </button>
        </div>
      {:else if tc}
        <p class="small muted pad">Pick a node in the tree to read it and learn it here.</p>
      {/if}

      <div class="sec">
        <button class="sec-h" onclick={() => (openFx = !openFx)} aria-expanded={openFx}>
          <span>Your effects</span><span class="small muted">{totals.length || 'none yet'} {openFx ? '▾' : '▸'}</span>
        </button>
        {#if openFx}
          {#if !totals.length && !myRole}
            <p class="small muted">Everything your tree and masteries give you adds up here.</p>
          {/if}
          {#each grouped as g (g.title)}
            <div class="fx-g small muted">{g.title}</div>
            <ul class="totals small">
              {#each g.rows as [eff, v] (eff)}
                <li>
                  <button class="fx" class:on={hl === eff} class:bad={v < 0} onclick={() => (hl = hl === eff ? null : eff)} title="Show these nodes in the tree">
                    <span class="g">{GLYPH[eff] ?? '•'}</span>
                    <span class="grow">{describeEffect(eff, v, tc)}</span>
                    <span class="src muted">{sourceText(eff)}</span>
                  </button>
                </li>
              {/each}
            </ul>
          {/each}
          {#if hl}<p class="small muted">Nodes with this effect are lit in the tree. <button class="link small" onclick={() => (hl = null)}>Clear</button></p>{/if}
          {#if myRole}
            <div class="fx-g small muted">From your subclass ({myRole.name})</div>
            <ul class="totals small plain">
              {#each roleEffects(myRole) as e (e.text)}<li class:bad={!e.good}><span class="g">◇</span> {e.text}</li>{/each}
            </ul>
          {/if}
        {/if}
      </div>

      {#if tc}
        <div class="sec">
          <button class="sec-h" onclick={() => (openMast = !openMast)} aria-expanded={openMast}>
            <span>Masteries</span><span class="small muted">{worn.length} / {me.mastery_slots ?? 0} worn {openMast ? '▾' : '▸'}</span>
          </button>
          {#if !openMast && worn.length}<p class="small muted">{worn.map((m) => m.name).join(', ')}</p>{/if}
          {#if openMast}<Masteries embedded />{/if}
        </div>
      {/if}
    </aside>
  </div>
</div>

<style>
  .pts { font-weight: 600; }

  /* v0.14.3: one workspace. The tree on the left, one side panel for the node, your effects and masteries. */
  .tree-root { display: flex; flex-direction: column; gap: 0.75rem; min-height: 0; }
  .ws { display: grid; grid-template-columns: minmax(0, 1fr) 24rem; gap: 0; padding: 0; flex: 1 1 0; min-height: 30rem; overflow: hidden; }
  .canvas { display: flex; flex-direction: column; min-width: 0; min-height: 0; padding: 0.5rem; }
  .side { border-left: 1px solid var(--line); overflow-y: auto; padding: 0.75rem; display: flex; flex-direction: column; gap: 0.75rem; min-height: 0; background: color-mix(in srgb, var(--panel-2) 45%, var(--panel)); }
  .side h2 { margin: 0; font-size: 1.05rem; }
  .side .head p { margin: 0.4rem 0 0; }
  .pad { padding: 0.75rem; }
  .sec { border-top: 1px solid var(--line); padding-top: 0.5rem; }
  .sec-h { display: flex; justify-content: space-between; align-items: baseline; width: 100%; background: none; border: 0; padding: 0.1rem 0; color: var(--text); font-weight: 600; cursor: pointer; text-align: left; }
  .sec p { margin: 0.3rem 0; }
  .fx-g { margin-top: 0.5rem; text-transform: uppercase; letter-spacing: 0.05em; font-size: 0.72rem; }
  .fx { display: flex; gap: 0.35rem; align-items: baseline; width: 100%; min-height: 0; text-align: left; background: none; border: 1px solid transparent; border-radius: 6px; padding: 0.15rem 0.3rem; color: var(--text); cursor: pointer; font: inherit; line-height: 1.3; }
  .sec-h { min-height: 0; font: inherit; font-weight: 600; }
  .fx:hover { border-color: var(--line); }
  .fx.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, transparent); }
  .fx.bad, .totals li.bad { color: var(--bad, #e07a6a); }
  .fx .src { font-size: 0.72rem; white-space: nowrap; }
  .grow { flex: 1; min-width: 0; }
  .quick { display: none; }
  .scroller { overflow: auto; flex: 1; min-height: 0; overscroll-behavior: contain; -webkit-overflow-scrolling: touch; cursor: grab; touch-action: none; outline: none; border-radius: 6px; }
  .scroller:focus-visible { box-shadow: 0 0 0 2px var(--accent); }
  .scroller.grabbing { cursor: grabbing; }
  svg { display: block; margin: 0 auto; max-width: none; height: auto; touch-action: none; user-select: none; }
  .nav { display: flex; gap: 0.4rem 0.8rem; align-items: center; justify-content: space-between; flex-wrap: wrap; margin-bottom: 0.35rem; }
  .nav .grp { display: flex; gap: 0.3rem; align-items: center; flex-wrap: wrap; }
  .nav .tiny { min-width: 30px; min-height: 28px; padding: 0 0.45rem; }
  .nav input[type='range'] { width: 7rem; }
  .nav .pct { min-width: 2.8rem; text-align: right; }
  .ws.big { position: fixed; inset: 0.5rem; z-index: 60; height: auto; box-shadow: 0 10px 40px rgba(0, 0, 0, 0.6); }
  .node .halo { fill: none; stroke: var(--c); stroke-width: 2; stroke-dasharray: 4 4; opacity: 0.55; }
  .node.owned .halo { opacity: 1; stroke-dasharray: none; }
  .branch-label.mine { font-size: 18px; opacity: 1; }
  .branch-label.far { opacity: 0.45; }
  svg.lit .node:not(.hl) { opacity: 0.25; }
  svg.lit .node.hl .shape { stroke: var(--text); stroke-width: 3.5; }
  svg.lit .edge { opacity: 0.3; }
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

  .legend { display: flex; gap: 0.2rem 0.9rem; flex-wrap: wrap; margin: 0 0 0.3rem; }
  .dot { display: inline-block; width: 0.7rem; height: 0.7rem; border-radius: 50%; border: 2px solid var(--accent); vertical-align: -0.05rem; }
  .dot.owned { background: var(--accent); }
  .dot.locked { border-color: var(--line); }

  .detail { border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 10px; padding: 0.6rem 0.7rem; background: var(--panel); }
  .detail p { margin: 0.35rem 0; }
  .detail .g { color: var(--c); }
  .detail .rk { font-weight: 600; font-variant-numeric: tabular-nums; }
  .detail .wide { width: 100%; margin-top: 0.3rem; }
  .detail .rule { border-left: 2px solid var(--c); padding-left: 0.5rem; }
  .detail .name { font-size: 1.1rem; color: var(--c); }
  .warn { color: var(--muted); }
  .ranks-table { display: flex; flex-direction: column; gap: 0.1rem; margin: 0.2rem 0 0.5rem; }
  .ranks-table span { color: var(--muted); padding: 0.05rem 0.35rem; border-radius: 3px; }
  .ranks-table span b { display: inline-block; width: 1.3rem; }
  .ranks-table span.have { color: var(--good); }
  .ranks-table span.nextr { color: var(--text); background: var(--panel-2); }
  .totals { list-style: none; padding: 0; margin: 0.15rem 0 0; }
  .totals li { margin: 0.05rem 0; }
  .totals.plain li { padding: 0.1rem 0.3rem; }
  .totals .g { color: var(--accent); display: inline-block; width: 1.2rem; flex: none; }

  /* Narrow screens: the tree first, the panel under it, and the selected node pinned under the tree. */
  @media (max-width: 860px) {
    .ws { display: flex; flex-direction: column; flex: none; min-height: 0; overflow: visible; }
    .ws.big { overflow-y: auto; }
    .canvas { height: 66dvh; min-height: 24rem; }
    .side { border-left: 0; border-top: 1px solid var(--line); overflow: visible; }
    .quick { display: flex; gap: 0.5rem; align-items: center; border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 10px; padding: 0.4rem 0.55rem; margin-top: 0.35rem; background: var(--panel-2); }
    .quick .name { color: var(--c); }
    .nav .grp:first-child, .legend { display: none; }
  }
</style>
