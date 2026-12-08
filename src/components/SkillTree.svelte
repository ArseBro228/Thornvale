<script lang="ts">
  import { chooseSubclass, game, learnPerk } from '../lib/game.svelte';
  import { className, describeEffect, type Perk, type PerkEffect } from '../lib/types';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const paths = $derived(game.subclasses.filter((s) => s.class === c.class));
  const mine = $derived(game.subclasses.find((s) => s.id === c.subclass));
  const tree = $derived(game.perks.filter((p) => p.class === c.class));
  const byId = $derived(Object.fromEntries(tree.map((p) => [p.id, p])));
  const spent = $derived(Object.values(me.perks).reduce((a, b) => a + b, 0));
  const points = $derived(me.perk_points);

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

  // Branch colours: the three paths get their own, general branches share a muted one.
  const PATH_COLORS = ['#d0644f', '#7fb069', '#5b9bd5'];
  function color(p: Perk) {
    if (p.kind === 'root') return 'var(--accent)';
    const i = paths.findIndex((s) => s.id === p.subclass_id);
    return i >= 0 ? PATH_COLORS[i] : '#c9a14a';
  }

  const GLYPH: Record<PerkEffect, string> = {
    atk_pct: '⚔', def_pct: '⛨', hp_pct: '♥', crit: '✦', dodge: '≈', crit_dmg: '✸', lifesteal: '❦',
    first_strike: '➶', double_strike: '»', thorns: '✶', weaken: '↓', pet: '✿', xp_pct: '★', gold_pct: '◎',
    loot_pct: '◆', boss_pct: '♛', hunt_speed: '➤',
  };
  const R = { root: 27, keystone: 23, notable: 20, minor: 17 } as const;
  const STEP = 60;

  const rank = (p: Perk) => me.perks[p.id] ?? 0;
  function connected(p: Perk) {
    return p.kind === 'root' || rank(p) > 0 || [...(neighbours[p.id] ?? [])].some((id) => (me.perks[id] ?? 0) > 0);
  }
  /** Why the hero can't take this node now, or null if they can. Mirrors learn_perk() on the server. */
  function blocker(p: Perk): string | null {
    if (rank(p) >= p.max_rank) return 'Maxed';
    if (c.level < p.req_level) return `Needs level ${p.req_level}`;
    if (p.req_subclass && c.subclass !== p.req_subclass)
      return `Only the ${game.subclasses.find((s) => s.id === p.req_subclass)?.name ?? ''} path can take this`;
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

  // Labels at the outer end of each branch.
  const labels = $derived.by(() => {
    const out: { x: number; y: number; text: string; color: string }[] = [];
    const groups = new Map<string, Perk[]>();
    for (const p of tree) {
      if (p.kind === 'root') continue;
      const key = p.subclass_id ?? p.branch ?? '';
      groups.set(key, [...(groups.get(key) ?? []), p]);
    }
    for (const [key, nodes] of groups) {
      const far = nodes.reduce((a, b) => (Math.hypot(b.x, b.y) > Math.hypot(a.x, a.y) ? b : a));
      // Centre of the branch's end, pushed outward a little.
      const ends = nodes.filter((n) => Math.abs(Math.hypot(n.x, n.y) - Math.hypot(far.x, far.y)) < 0.2);
      const mx = ends.reduce((a, n) => a + n.x, 0) / ends.length;
      const my = ends.reduce((a, n) => a + n.y, 0) / ends.length;
      const d = Math.hypot(mx, my) || 1;
      const name = game.subclasses.find((s) => s.id === key)?.name ?? key;
      // Path labels sit straight above or below their capstone; general ones further out.
      if (far.kind === 'keystone') {
        out.push({ x: far.x, y: far.y + (far.y > 0 ? 1.25 : -0.85), text: name, color: color(nodes[0]) });
        continue;
      }
      const push = 0.8;
      out.push({ x: (mx / d) * (d + push), y: (my / d) * (d + push), text: name, color: color(nodes[0]) });
    }
    return out;
  });
  // Tight box around the nodes and labels, in pixels of the SVG.
  const box = $derived.by(() => {
    // Labels are about 0.15 steps wide per letter.
    const xs = [...tree.map((p) => p.x), ...labels.flatMap((l) => [l.x - l.text.length * 0.08, l.x + l.text.length * 0.08])];
    const ys = [...tree.map((p) => p.y), ...labels.map((l) => l.y)];
    const pad = 0.75;
    const x0 = (Math.min(0, ...xs) - pad) * STEP, y0 = (Math.min(0, ...ys) - pad) * STEP;
    return { x0, y0, w: (Math.max(0, ...xs) + pad) * STEP - x0, h: (Math.max(0, ...ys) + pad) * STEP - y0 };
  });
  // On narrow screens the tree is wider than the screen; start the scroll centred on the root.
  let scroller = $state<HTMLDivElement>();
  $effect(() => {
    if (scroller && tree.length) scroller.scrollLeft = (scroller.scrollWidth - scroller.clientWidth) / 2;
  });

  // Total bonus per effect from what the hero owns.
  const totals = $derived.by(() => {
    const t = new Map<PerkEffect, number>();
    for (const p of tree) if (rank(p)) t.set(p.effect, (t.get(p.effect) ?? 0) + p.per_rank * rank(p));
    return [...t.entries()];
  });

  function branchName(p: Perk) {
    if (p.kind === 'root') return `${className(c.class)} root`;
    if (p.subclass_id) return `${game.subclasses.find((s) => s.id === p.subclass_id)?.name} path`;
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
      You get <strong>1 passive point every level</strong>. Start at the centre and grow outward: you can take any node
      that touches one you already own, even in another path's branch. Only a path's capstone needs that path and level 20.
    </p>
    {#if mine}
      <div class="spread">
        <span class="small">Path: <strong>{mine.name}</strong> · {spent} point{spent === 1 ? '' : 's'} spent</span>
        <span class="small muted">Reset at your {className(c.class)} trainer ({c.level * 25}g)</span>
      </div>
    {:else if spent > 0}
      <div class="spread">
        <span class="small">{spent} point{spent === 1 ? '' : 's'} spent</span>
        <span class="small muted">Reset at your {className(c.class)} trainer ({c.level * 25}g)</span>
      </div>
    {/if}
  </div>

  {#if !c.class}
    <div class="panel stack">
      <h3>No class yet</h3>
      <p class="small muted">
        Every class has its own tree. Travel to Hearthmoor, walk to the class hall and finish a trainer's initiation quest
        to become a Warden, Arcanist or Ranger. Your passive points wait for you until then.
      </p>
    </div>
  {:else if !mine}
    <div class="panel stack">
      <h3>{c.level >= 5 ? 'Choose your path' : 'Paths unlock at level 5'}</h3>
      <p class="small muted">
        Your path picks which capstone you can take and which path skills you can learn.
        {c.level >= 5 ? `Changing it later means a reset at your class trainer in the city (${c.level * 25} gold).` : `You are level ${c.level}.`}
      </p>
      <div class="paths">
        {#each paths as s, i (s.id)}
          <div class="path" style="--c:{PATH_COLORS[i]}">
            <strong>{s.name}</strong>
            <p class="small muted">{s.description}</p>
            {#if c.level >= 5}
              <button class="primary small" disabled={game.busy} onclick={() => chooseSubclass(s.id)}>Follow {s.name}</button>
            {/if}
          </div>
        {/each}
      </div>
    </div>
  {/if}

  <div class="panel tree-panel">
    {#if !c.class}
      <p class="muted">Your tree appears once you join a class.</p>
    {:else if tree.length === 0}
      <p class="muted">The skill tree arrives with the next update.</p>
    {:else}
      <div class="scroller" bind:this={scroller}>
      <svg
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
          <text x={l.x * STEP} y={l.y * STEP} class="branch-label" fill={l.color}>{l.text}</text>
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
            onclick={() => (selected = p.id)}
            onkeydown={(e) => (e.key === 'Enter' || e.key === ' ') && (selected = p.id)}
          >
            <circle class="hit" r={R[p.kind] + 10} />
            {#if p.kind === 'keystone'}
              <rect class="shape" x={-R.keystone} y={-R.keystone} width={R.keystone * 2} height={R.keystone * 2} rx="6" transform="rotate(45)" />
            {:else}
              <circle class="shape" r={R[p.kind]} />
            {/if}
            <text class="glyph" dy="0.35em" font-size={R[p.kind] * 0.95}>{GLYPH[p.effect]}</text>
            {#if p.max_rank > 1}
              <text class="ranks" y={R[p.kind] + 14}>{r}/{p.max_rank}</text>
            {/if}
          </g>
        {/each}
      </svg>
      </div>
      <div class="legend small muted">
        <span><i class="dot owned"></i> owned</span>
        <span><i class="dot open"></i> can learn</span>
        <span><i class="dot locked"></i> not connected yet</span>
        <span>◇ capstone</span>
        <span class="mobile-hint">swipe sideways to see the whole tree</span>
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
          <div class="small muted">{branchName(sel)}{sel.kind === 'keystone' ? ' · capstone' : ''}</div>
        </div>
        <span class="small">{r}/{sel.max_rank}</span>
      </div>
      <p class="small">{describeEffect(sel.effect, sel.per_rank)}{sel.max_rank > 1 ? ' per rank' : ''}.</p>
      {#if r > 0 && sel.max_rank > 1}<p class="small good">Now: {describeEffect(sel.effect, sel.per_rank * r)}.</p>{/if}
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
  .paths { display: grid; grid-template-columns: repeat(auto-fit, minmax(180px, 1fr)); gap: 0.6rem; }
  .path { border: 1px solid var(--line); border-top: 3px solid var(--c); border-radius: 10px; padding: 0.6rem; background: var(--panel-2); display: flex; flex-direction: column; gap: 0.3rem; }
  .path p { margin: 0; }
  .path button { margin-top: auto; align-self: flex-start; }

  .tree-panel { padding: 0.5rem; }
  .scroller { overflow-x: auto; overscroll-behavior-x: contain; -webkit-overflow-scrolling: touch; }
  svg { display: block; width: 100%; min-width: 560px; max-width: 760px; margin: 0 auto; height: auto; touch-action: manipulation; user-select: none; }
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
  .detail .name { font-size: 1.1rem; color: var(--c); }
  .warn { color: var(--muted); }
  .totals { list-style: none; padding: 0; margin: 0; columns: 2 14rem; }
  .totals li { margin: 0.15rem 0; }
  .totals .g { color: var(--accent); display: inline-block; width: 1.2rem; }
</style>
