<script lang="ts">
  import { __t, plural } from '../lib/i18n/index.svelte';
  // v0.18.6: the Thornweb. One shared passive tree for every class (each starts at its own crest) and a
  // small subclass branch. Drag to pan, wheel or pinch to zoom; click a node to read it; a far node shows
  // the cheapest route from your path and can be learned in one go.
  import { tick } from 'svelte';
  import { game, learnPerk, learnRoute, refundPerk } from '../lib/game.svelte';
  import SpecChooser from './SpecChooser.svelte';
  import { CREST_DEFS } from '../lib/crests';
  import { artUrl } from '../lib/art';
  import {
    CLASS_COLORS, EFFECT_GLYPH, EFFECT_GROUPS, SPEC_COLORS, WEB_TAGS, tagName, className, describeEffect, perkFx, roleEffects,
    type Perk, type PerkEffect,
  } from '../lib/types';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const mine = $derived(game.subclasses.find((s) => s.id === c.subclass));
  const myRole = $derived(game.roles.find((r) => r.id === c.role));
  const atTrainer = $derived(!!c.class);

  let view = $state<'web' | 'branch'>('web');
  // v0.30.7: painted backdrops. The Thornweb has one shared picture (tree-web); the subclass branch shows its
  // subclass's own picture (tree-<subclass id>), else the shared one. Held still behind the tree and dimmed.
  const backdrop = $derived(view === 'branch' ? (artUrl(`tree-${c.role}`) ?? artUrl('tree-web')) : artUrl('tree-web'));
  const web = $derived(game.perks.filter((p) => p.class === 'web'));
  const branch = $derived(game.perks.filter((p) => p.class === 'branch' && p.req_role === c.role));
  const nodes = $derived(view === 'web' ? web : branch);
  const byId = $derived(Object.fromEntries(game.perks.filter((p) => p.class === 'web' || p.class === 'branch').map((p) => [p.id, p])));
  const neighbours = $derived.by(() => {
    const n: Record<string, string[]> = {};
    for (const p of nodes) n[p.id] ??= [];
    for (const p of nodes)
      for (const l of p.links) {
        if (!byId[l]) continue;
        n[p.id].push(l);
        (n[l] ??= []).push(p.id);
      }
    return n;
  });
  const edges = $derived(nodes.flatMap((p) => p.links.filter((l) => byId[l] && (byId[l].class === p.class)).map((l) => [byId[l], p] as const)));

  const webStart = $derived(me.web_start ?? null);
  const branchStart = $derived(branch.find((p) => p.kind === 'start')?.id ?? null);
  const myStart = $derived(view === 'web' ? webStart : branchStart);
  const points = $derived(view === 'web' ? me.perk_points : (me.branch_points ?? 0));
  const owns = (p: Perk) => p.id === myStart || (me.perks[p.id] ?? 0) > 0;
  const hasSpec = (id: string | null) => !!id && c.subclass === id;

  /** Why the hero can never take this node right now, apart from connection and points. */
  function hardBlock(p: Perk): string | null {
    if (p.kind === 'start') return p.id === myStart ? 'Your starting point' : 'Another starting point';
    if (p.req_start && p.req_start !== (c.class ?? 'wanderer')) return 'Only for heroes on the Wanderer\'s Path';
    if (c.level < p.req_level) return `Needs level ${p.req_level}`;
    if (p.req_subclass && !hasSpec(p.req_subclass))
      return `Needs the ${game.subclasses.find((s) => s.id === p.req_subclass)?.name ?? ''} specialization`;
    return null;
  }
  const touches = (p: Perk) => (neighbours[p.id] ?? []).some((id) => byId[id] && owns(byId[id]));
  function blocker(p: Perk): string | null {
    if (owns(p)) return p.kind === 'start' ? 'Your starting point' : 'Owned';
    const h = hardBlock(p);
    if (h) return h;
    if (!myStart) return view === 'web' ? 'Join a class first' : 'Take a subclass first';
    if (!touches(p)) return 'Connect it to your path first';
    if (points <= 0) return view === 'web' ? 'No passive points left' : 'No subclass points left';
    return null;
  }
  type NodeState = 'owned' | 'open' | 'reach' | 'locked';
  function nodeState(p: Perk): NodeState {
    if (owns(p)) return 'owned';
    if (!blocker(p)) return 'open';
    if (touches(p) && !hardBlock(p)) return 'reach';
    return 'locked';
  }

  /** Cheapest route from what you own to p (nodes still to learn, in order), or null. */
  function route(p: Perk): Perk[] | null {
    if (owns(p) || !myStart || hardBlock(p)) return null;
    const prev = new Map<string, string | null>();
    const q: string[] = [];
    for (const n of nodes) if (owns(n)) { prev.set(n.id, null); q.push(n.id); }
    while (q.length) {
      const id = q.shift()!;
      if (id === p.id) break;
      for (const nb of neighbours[id] ?? []) {
        if (prev.has(nb)) continue;
        const o = byId[nb];
        if (!o || hardBlock(o)) continue;
        prev.set(nb, id);
        q.push(nb);
      }
    }
    if (!prev.has(p.id)) return null;
    const path: Perk[] = [];
    let cur: string | null | undefined = p.id;
    while (cur && !owns(byId[cur])) { path.unshift(byId[cur]); cur = prev.get(cur); }
    return path;
  }

  let selected = $state<string | null>(null);
  const sel = $derived(selected && byId[selected] && byId[selected].class === (view === 'web' ? 'web' : 'branch') ? byId[selected] : null);
  const selRoute = $derived(sel ? route(sel) : null);
  const routeIds = $derived(new Set((selRoute ?? []).map((p) => p.id)));

  // ------------------------------------------------------------------ look
  const R: Record<string, number> = { start: 40, travel: 6, minor: 10, notable: 17, keystone: 24, sigil: 13, root: 20 };
  const rad = (p: Perk) => (view === 'branch' && p.kind === 'start' ? 34 : R[p.kind] ?? 10);
  const specs = $derived(game.subclasses.filter((s) => s.role === c.role));
  function color(p: Perk): string {
    if (p.kind === 'start') return CLASS_COLORS[p.start_class ?? c.class ?? 'wanderer'] ?? '#c9a14a';
    if (p.kind === 'keystone' && view === 'web') return '#e7c56a';
    if (p.kind === 'travel') return '#8b8170';
    if (p.kind === 'sigil') return '#7fd1c7';
    if (view === 'branch') {
      const i = specs.findIndex((s) => s.id === p.subclass_id);
      return i >= 0 ? SPEC_COLORS[i % SPEC_COLORS.length] : CLASS_COLORS[c.class ?? 'wanderer'];
    }
    return WEB_TAGS[p.tags?.[0] ?? '']?.color ?? '#c9a14a';
  }
  function glyph(p: Perk) {
    const fx = perkFx(p);
    return fx.length ? EFFECT_GLYPH[fx[0][0]] ?? '' : '';
  }
  function octagon(r: number) {
    return Array.from({ length: 8 }, (_, i) => {
      const t = (i / 8) * Math.PI * 2 + Math.PI / 8;
      return `${(Math.cos(t) * r).toFixed(1)},${(Math.sin(t) * r).toFixed(1)}`;
    }).join(' ');
  }
  function thorns(r: number) {
    let d = '';
    for (let i = 0; i < 12; i++) {
      const t = (i / 12) * Math.PI * 2;
      d += `M${(Math.cos(t) * r).toFixed(1)} ${(Math.sin(t) * r).toFixed(1)} L${(Math.cos(t + 0.12) * (r + 7)).toFixed(1)} ${(Math.sin(t + 0.12) * (r + 7)).toFixed(1)}`;
    }
    return d;
  }
  const startName = (p: Perk) => (view === 'branch' ? p.name : p.start_class === 'wanderer' ? 'Wanderer' : className(p.start_class as never));

  // Search and tag filters light matching nodes.
  let query = $state('');
  let tagOn = $state<Set<string>>(new Set());
  let hl = $state<PerkEffect | null>(null);
  const filtering = $derived(!!query.trim() || tagOn.size > 0 || !!hl);
  function lit(p: Perk) {
    const qq = query.trim().toLowerCase();
    if (qq && !(p.name + ' ' + perkFx(p).map(([k, v]) => describeEffect(k, v, c.class)).join(' ') + ' ' + (p.branch ?? '')).toLowerCase().includes(qq)) return false;
    if (tagOn.size && !(p.tags ?? []).some((t) => tagOn.has(t))) return false;
    if (hl && !perkFx(p).some(([k]) => k === hl)) return false;
    return true;
  }
  function toggleTag(t: string) {
    const n = new Set(tagOn);
    if (n.has(t)) n.delete(t); else n.add(t);
    tagOn = n;
  }

  // ------------------------------------------------------------------ pan and zoom (as the old tree)
  const box = $derived.by(() => {
    if (!nodes.length) return { x0: -100, y0: -100, w: 200, h: 200 };
    const xs = nodes.map((p) => p.x), ys = nodes.map((p) => p.y);
    const pad = view === 'web' ? 110 : 90;
    const x0 = Math.min(...xs) - pad, y0 = Math.min(...ys) - pad - (view === 'branch' ? 30 : 0);
    return { x0, y0, w: Math.max(...xs) + pad - x0, h: Math.max(...ys) + pad + 40 - y0 };
  });
  let scroller = $state<HTMLDivElement>();
  let zoom = $state(0.6);
  let big = $state(false);
  const ZMIN = 0.15, ZMAX = 2;
  const fitZoom = () => (scroller ? Math.max(ZMIN, Math.min(1.2, Math.min(scroller.clientWidth / box.w, scroller.clientHeight / box.h) * 0.98)) : 1);
  function placeAt(x: number, y: number, vx?: number, vy?: number) {
    if (!scroller) return;
    scroller.scrollLeft = (x - box.x0) * zoom - (vx ?? scroller.clientWidth / 2);
    scroller.scrollTop = (y - box.y0) * zoom - (vy ?? scroller.clientHeight / 2);
  }
  function pointAt(vx: number, vy: number) {
    return { x: box.x0 + (scroller!.scrollLeft + vx) / zoom, y: box.y0 + (scroller!.scrollTop + vy) / zoom };
  }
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
  async function centreOn(id: string | null | undefined, z?: number) {
    const p = id ? byId[id] : null;
    if (!p) return fit();
    if (z) zoom = z;
    else if (zoom < 0.6) zoom = 0.6;
    await tick();
    placeAt(p.x, p.y);
  }
  // First look at each view: the web centred on your start, the branch fitted.
  let shownFor = '';
  $effect(() => {
    const key = view + ':' + nodes.length + ':' + (myStart ?? '');
    if (!scroller || !nodes.length || shownFor === key) return;
    shownFor = key;
    if (view === 'web' && myStart) void centreOn(myStart, 0.55);
    else void tick().then(fit);
  });
  // Full screen changes the room: fit again (only when it changes).
  let lastBig = false;
  $effect(() => {
    if (big === lastBig) return;
    lastBig = big;
    if (scroller && shownFor) void tick().then(fit);
  });

  const pointers = new Map<number, { x: number; y: number }>();
  let drag = $state<{ x: number; y: number; sl: number; st: number; moved: boolean } | null>(null);
  let pinch: { d: number; z: number } | null = null;
  let justDragged = false;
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
    if (e.shiftKey || !scroller) return;
    e.preventDefault();
    const r = scroller.getBoundingClientRect();
    void zoomTo(zoom * (e.deltaY < 0 ? 1.12 : 1 / 1.12), e.clientX - r.left, e.clientY - r.top);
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

  // ------------------------------------------------------------------ totals
  const ownedAll = $derived(game.perks.filter((p) => (p.class === 'web' || p.class === 'branch') && (me.perks[p.id] ?? 0) > 0));
  const totals = $derived.by(() => {
    const t = new Map<PerkEffect, { v: number; n: number }>();
    for (const p of ownedAll)
      for (const [k, v] of perkFx(p)) {
        const cur = t.get(k) ?? { v: 0, n: 0 };
        t.set(k, { v: cur.v + v, n: cur.n + 1 });
      }
    return t;
  });
  const grouped = $derived(EFFECT_GROUPS.map((g) => ({
    title: g.title,
    rows: g.keys.filter((k) => Math.abs(totals.get(k)?.v ?? 0) > 1e-9).map((k) => [k, totals.get(k)!] as const),
  })).concat([{ title: 'Other', rows: [...totals.entries()].filter(([k, t]) => Math.abs(t.v) > 1e-9 && !EFFECT_GROUPS.some((g) => g.keys.includes(k))) }])
    .filter((g) => g.rows.length));
  const webSpent = $derived(ownedAll.filter((p) => p.class === 'web').length);
  const branchSpent = $derived(ownedAll.filter((p) => p.class === 'branch').length);

  let help = $state(false);
  let openFx = $state(true);
  let openFind = $state(false);
  // v0.18.8: the subclass (level 10) and specialization (level 20) pickers sit on top of the tree until both are chosen.
  const specChoice = $derived(!!c.class && !mine);
  const kindName = (p: Perk) => ({
    start: view === 'web' ? 'Starting point' : 'Subclass root', travel: 'Travel node', minor: 'Minor node', notable: p.mastery ? 'Mastery (works while you own it; Class Masters can strengthen it)' : 'Notable',
    keystone: view === 'web' ? 'Keystone: a big gain with a cost' : 'Apex', sigil: 'Sigil node', root: 'Root',
  })[p.kind];
  const freeWeek = $derived(!!me.free_respec_until && new Date(me.free_respec_until).getTime() > Date.now());
</script>

<div class="tree-root">
  {#if specChoice}<SpecChooser />{/if}

  <div class="ws panel" class:big>
    <div class="canvas">
      <div class="tabs small" role="tablist" aria-label="Which tree">
        <button role="tab" aria-selected={view === 'web'} class:on={view === 'web'} onclick={() => { view = 'web'; selected = null; }}>
          The Thornweb <span class="ptb" class:have={me.perk_points > 0} title="Passive points to spend">{me.perk_points}</span>
        </button>
        <button role="tab" aria-selected={view === 'branch'} class:on={view === 'branch'} onclick={() => { view = 'branch'; selected = null; }}>
          {myRole ? `${myRole.name} branch` : 'Subclass branch'} <span class="ptb" class:have={(me.branch_points ?? 0) > 0} title="Subclass points to spend">{me.branch_points ?? 0}</span>
        </button>
        <!-- v0.22.20: the points you can still spend on the tree in front of you, big and always on screen. -->
        <span class="left" class:have={points > 0} role="status"><b>{points}</b> {plural(points, 'point to spend', 'points to spend').slice(String(points).length + 1)}</span>
      </div>
      {#if view === 'web' && !webStart}
        <p class="muted pad">Your place on the Thornweb appears once you join a class. Travel to Hearthmoor, walk to the class hall and finish a trainer's initiation quest. Your passive points wait for you until then.</p>
      {:else if view === 'branch' && !branchStart}
        <p class="muted pad">Your subclass branch opens at level {me.role_level ?? 10}, when you choose a subclass at your class trainer.</p>
      {:else}
        <div class="nav small">
          <div class="grp">
            <button class="tiny" onclick={() => zoomTo(zoom / 1.25)} aria-label="Zoom out" title="Zoom out (−)">−</button>
            <input type="range" min={ZMIN} max={ZMAX} step="0.05" value={zoom} aria-label="Zoom" oninput={(e) => zoomTo(Number((e.target as HTMLInputElement).value))} />
            <button class="tiny" onclick={() => zoomTo(zoom * 1.25)} aria-label="Zoom in" title="Zoom in (+)">+</button>
          </div>
          <div class="grp">
            <button class="tiny" onclick={fit} title="See the whole tree (0)">⤢ Whole tree</button>
            <button class="tiny" onclick={() => centreOn(myStart, view === 'web' ? 0.6 : undefined)} title="Back to your start">◎ My start</button>
            {#if sel}<button class="tiny" onclick={() => centreOn(sel.id)}>◉ Selected</button>{/if}
            <button class="tiny" onclick={() => (big = !big)} title={big ? 'Back to the page (Esc)' : 'Full screen'}>{big ? '✕ Close' : '⛶ Full screen'}</button>
          </div>
        </div>
        <!-- svelte-ignore a11y_no_noninteractive_tabindex, a11y_no_noninteractive_element_interactions -->
        <div class="scroller" class:grabbing={!!drag?.moved} class:art={!!backdrop} style={backdrop ? `--bg:url("${backdrop}")` : undefined} bind:this={scroller} tabindex="0" role="region" aria-label="Passive tree: drag to move, wheel or pinch to zoom, + and − keys"
          onpointerdown={onDown} onpointermove={onMove} onpointerup={onUp} onpointercancel={onUp} onwheel={onWheel} onkeydown={onKey}>
          <svg style="width:{box.w * zoom}px" viewBox="{box.x0} {box.y0} {box.w} {box.h}" role="group" aria-label="Passive tree" class:filtering>
            <defs>
              {@html CREST_DEFS}
              <radialGradient id="tw-crest-bg" cx="50%" cy="40%"><stop offset="0" stop-color="#3b3022" /><stop offset="1" stop-color="#1a1611" /></radialGradient>
              <radialGradient id="tw-glow"><stop offset="0%" stop-color="#c9a14a" stop-opacity="0.14" /><stop offset="100%" stop-color="#c9a14a" stop-opacity="0" /></radialGradient>
            </defs>
            <circle cx={box.x0 + box.w / 2} cy={box.y0 + box.h / 2} r={Math.max(box.w, box.h) * 0.5} fill="url(#tw-glow)" />
            {#each edges as [a, b] (a.id + '>' + b.id)}
              {@const on = owns(a) && owns(b)}
              {@const path = (routeIds.has(a.id) || owns(a)) && (routeIds.has(b.id) || owns(b)) && (routeIds.has(a.id) || routeIds.has(b.id))}
              <line x1={a.x} y1={a.y} x2={b.x} y2={b.y} class="edge" class:on class:path style="--c:{color(b)}" />
            {/each}
            {#each nodes as p (p.id)}
              {@const st = nodeState(p)}
              {@const r = rad(p)}
              {@const col = color(p)}
              {@const hit = filtering && lit(p)}
              <g class="node {st} {p.kind}" class:selected={selected === p.id} class:route={routeIds.has(p.id)} class:dim={filtering && !hit} class:lit={hit}
                style="--c:{col}" transform="translate({p.x} {p.y})" role="button" tabindex="0"
                aria-label="{p.kind === 'start' ? startName(p) : p.name}{st === 'owned' ? __t(', learned') : ''}"
                onclick={() => pick(p.id)} onkeydown={(e) => (e.key === 'Enter' || e.key === ' ') && (selected = p.id)}>
                <circle class="hit" r={r + 8} />
                {#if hit && p.kind !== 'start'}<circle class="flare" r={r + 10} />{/if}
                {#if p.kind === 'start'}
                  <circle r={r + 12} class="halo" />
                  <circle r={r} class="crest-bg" />
                  <path d={thorns(r)} class="thorns" />
                  <use href="#crest-{view === 'web' ? p.start_class : (c.class ?? 'wanderer')}" x={-r * 0.72} y={-r * 0.72} width={r * 1.44} height={r * 1.44} class="crest" />
                {:else if p.kind === 'keystone'}
                  <polygon class="shape" points={octagon(r)} />
                {:else if p.kind === 'sigil'}
                  <polygon class="shape" points="0,{-r} {r},0 0,{r} {-r},0" />
                {:else}
                  <circle class="shape" r={r} />
                {/if}
                {#if (p.kind === 'notable' || p.kind === 'keystone') && glyph(p)}
                  <text class="glyph" dy="0.35em" font-size={r * 0.9}>{glyph(p)}</text>
                {/if}
              </g>
            {/each}
            <!-- Labels on top, so lines never cross them. -->
            {#each nodes as p (p.id + ':l')}
              {#if p.kind === 'start'}
                <text class="lbl start" x={p.x} y={p.y + rad(p) + 30} fill={color(p)} class:dim={filtering && !lit(p)}>{startName(p)}</text>
              {:else if p.kind === 'keystone' || (p.kind === 'notable' && zoom >= 0.42) || (p.kind === 'sigil' && zoom >= 0.6)}
                <text class="lbl {p.kind}" x={p.x} y={p.y - rad(p) - 8} class:dim={filtering && !lit(p)}>{p.name}</text>
              {/if}
            {/each}
          </svg>
        </div>
        {#if sel}
          {@const why = blocker(sel)}
          <div class="quick" style="--c:{color(sel)}">
            <div class="grow">
              <strong class="name">{sel.kind === 'start' ? startName(sel) : sel.name}</strong>
              <div class="small">{perkFx(sel).map(([k, v]) => describeEffect(k, v, c.class)).join(', ')}{why && (!owns(sel) || sel.kind === 'start') ? ` · ${why}` : ''}</div>
            </div>
            {#if !why}
              <button class="primary" disabled={game.busy} onclick={() => learnPerk(sel.id)}>Learn</button>
            {:else if selRoute && selRoute.length > 1 && selRoute.length <= points}
              <button class="primary" disabled={game.busy} onclick={() => learnRoute(selRoute.map((p) => p.id))}>Route ({selRoute.length})</button>
            {/if}
          </div>
        {/if}
      {/if}
    </div>

    <aside class="side">
      <div class="head">
        <div class="spread">
          <h2>Skill tree</h2>
          <span class="pts" class:have={points > 0}>{view === 'web' ? plural(points, 'passive point', 'passive points') : plural(points, 'subclass point', 'subclass points')}</span>
        </div>
        <div class="small muted">
          {webSpent} on the web · {branchSpent} on the branch{#if mine} · ★ {mine.name}{/if}
          <button class="link small" onclick={() => (help = !help)}>{help ? 'Hide help' : 'How it works'}</button>
        </div>
        {#if freeWeek}<p class="small good">Resets and single-node refunds are free until {new Date(me.free_respec_until!).toLocaleDateString()}.</p>{/if}
        {#if help}
          <p class="small muted tuck">
            <strong>The Thornweb</strong> is one great tree shared by every class. You start at your class crest and grow outward:
            any node that touches one you own can be learned, so you can wander toward a neighbouring class's land for a hybrid build.
            You get 1 passive point a level and 1 more every 5 levels (48 by level 40). Travel nodes give attributes, notables are the
            named powers, keystones on the far ring give a lot and cost something, and diamond Sigil nodes unlock skill Sigils.
          </p>
          <p class="small muted tuck">
            <strong>Your subclass branch</strong> opens with your subclass: its own points (1 at level 10, then 1 every 3 levels),
            a trunk with your class masteries, and at level 20 a twig for your specialization with its capstone, masteries and apex.
          </p>
          <p class="small muted tuck">
            Click a far node to see the cheapest route and learn it in one go. Give back one node at your class trainer
            ({(me.node_refund_cost ?? 0) > 0 ? `${me.node_refund_cost} gold` : 'free now'}), or reset everything there.
          </p>
        {/if}
      </div>

      {#if sel}
        {@const why = blocker(sel)}
        <div class="detail" style="--c:{color(sel)}">
          <strong class="name">{sel.kind === 'start' ? startName(sel) : sel.name}</strong>
          <div class="small muted">{kindName(sel)}{sel.branch && sel.kind !== 'start' && sel.kind !== 'travel' ? ` · ${sel.branch}` : ''}{sel.req_level > 1 ? ` · level ${sel.req_level}` : ''}</div>
          {#if sel.tags?.length}
            <div class="tags">{#each sel.tags as t (t)}<span class="tag" style="--t:{WEB_TAGS[t]?.color ?? 'var(--muted)'}">{tagName(t)}</span>{/each}</div>
          {/if}
          {#if perkFx(sel).length}
            <ul class="fxl small">
              {#each perkFx(sel) as [k, v] (k)}<li class:bad={v < 0}><span class="g">{EFFECT_GLYPH[k] ?? '•'}</span> {describeEffect(k, v, c.class)}</li>{/each}
            </ul>
          {/if}
          {#if sel.sigil}<p class="small rule">Unlocks the {sel.name} for your skill sockets (they arrive with the skill rework).</p>{/if}
          {#if sel.rule}<p class="small rule">{sel.rule}</p>{/if}
          {#if sel.kind === 'start' && view === 'web'}<p class="small">{sel.id === myStart ? 'Every node you learn grows from here.' : 'The start of another class. You cannot walk through it.'}</p>{/if}
          {#if sel.flavor}<p class="small muted"><em>{sel.flavor}</em></p>{/if}
          {#if why && !owns(sel) && sel.kind !== 'start'}<p class="small warn">{why}.</p>{/if}
          {#if !why}
            <button class="primary wide" disabled={game.busy} onclick={() => learnPerk(sel.id)}>Learn (1 point)</button>
          {:else if selRoute && selRoute.length > 0 && !owns(sel)}
            <p class="small">Cheapest route from your path: <strong>{selRoute.length} point{selRoute.length === 1 ? '' : 's'}</strong>{selRoute.length > points ? ` (you have ${points})` : ''}.</p>
            <button class="primary wide" disabled={game.busy || selRoute.length > points || selRoute.some((p) => c.level < p.req_level)} onclick={() => learnRoute(selRoute.map((p) => p.id))}>
              Learn the route ({selRoute.length} points)
            </button>
          {:else if owns(sel) && sel.kind !== 'start'}
            <button class="wide" disabled={game.busy || !atTrainer} onclick={() => refundPerk(sel.id)}
              title="At your class trainer in the class hall">Refund ({(me.node_refund_cost ?? 0) > 0 ? `${me.node_refund_cost} gold` : 'free'}, at your trainer)</button>
          {/if}
        </div>
      {:else}
        <p class="small muted pad">Pick a node to read it, see its route and learn it here.</p>
      {/if}

      <div class="sec">
        <button class="sec-h" onclick={() => (openFind = !openFind)} aria-expanded={openFind}>
          <span>Find and filter</span><span class="small muted">{#if filtering}<span class="fon">{tagOn.size + (query.trim() ? 1 : 0) + (hl ? 1 : 0)} on</span>{/if} {openFind ? '▾' : '▸'}</span>
        </button>
        {#if openFind}
          <input class="find" type="search" placeholder="Search names and effects" bind:value={query} aria-label="Search nodes" />
          {#each ['Style', 'Element', 'Defence', 'Utility'] as fam (fam)}
            <div class="fx-g small muted">{fam}</div>
            <div class="chips">
              {#each Object.entries(WEB_TAGS).filter(([, t]) => t.family === fam) as [t, info] (t)}
                <button class="chip small" style="--t:{info.color}" aria-pressed={tagOn.has(t)} onclick={() => toggleTag(t)}><i></i>{tagName(t)}</button>
              {/each}
            </div>
          {/each}
          {#if filtering}<button class="link small" onclick={() => { query = ''; tagOn = new Set(); hl = null; }}>Clear filters</button>{/if}
        {/if}
      </div>

      <div class="sec">
        <button class="sec-h" onclick={() => (openFx = !openFx)} aria-expanded={openFx}>
          <span>Your effects</span><span class="small muted">{totals.size || 'none yet'} {openFx ? '▾' : '▸'}</span>
        </button>
        {#if openFx}
          {#if !totals.size}<p class="small muted">Everything your web and branch give you adds up here.</p>{/if}
          {#each grouped as g (g.title)}
            <div class="fx-g small muted">{g.title}</div>
            <ul class="totals small">
              {#each g.rows as [eff, t] (eff)}
                <li>
                  <button class="fx" class:on={hl === eff} class:bad={t.v < 0} onclick={() => (hl = hl === eff ? null : eff)} title="Light these nodes in the tree">
                    <span class="g">{EFFECT_GLYPH[eff] ?? '•'}</span>
                    <span class="grow">{describeEffect(eff, t.v, c.class)}</span>
                    <span class="src muted">{t.n} node{t.n === 1 ? '' : 's'}</span>
                  </button>
                </li>
              {/each}
            </ul>
          {/each}
          {#if myRole}
            <div class="fx-g small muted">From your subclass ({myRole.name})</div>
            <ul class="totals small plain">
              {#each roleEffects(myRole) as e (e.text)}<li class:bad={!e.good}><span class="g">◇</span> {e.text}</li>{/each}
            </ul>
          {/if}
        {/if}
      </div>
    </aside>
  </div>
</div>

<style>
  .pts { font-weight: 600; padding: 0.1rem 0.6rem; border-radius: 999px; border: 1px solid var(--line); color: var(--muted); white-space: nowrap; }
  .pts.have { background: var(--good); border-color: var(--good); color: #10200c; }
  .tree-root { display: flex; flex-direction: column; gap: 0.75rem; min-height: 0; }
  .ws { display: grid; grid-template-columns: minmax(0, 1fr) 24rem; gap: 0; padding: 0; flex: 1 1 0; min-height: 30rem; overflow: hidden; }
  .canvas { display: flex; flex-direction: column; min-width: 0; min-height: 0; padding: 0.5rem; background: radial-gradient(circle at 50% 50%, #231e16 0, #16130f 60%, #100e0b 100%); }
  .side { border-left: 1px solid var(--line); overflow-y: auto; padding: 0.75rem; display: flex; flex-direction: column; gap: 0.75rem; min-height: 0; background: color-mix(in srgb, var(--panel-2) 45%, var(--panel)); }
  .side h2 { margin: 0; font-size: 1.05rem; }
  .side .head p { margin: 0.4rem 0 0; }
  .pad { padding: 0.75rem; }
  .good { color: var(--good); }
  .tabs { display: flex; gap: 0.3rem; margin-bottom: 0.4rem; flex-wrap: wrap; }
  .tabs button { border-radius: 8px 8px 0 0; border-bottom-width: 2px; }
  .tabs button.on { border-color: var(--accent); color: var(--text); background: color-mix(in srgb, var(--accent) 14%, var(--panel-2)); }
  .sec { border-top: 1px solid var(--line); padding-top: 0.5rem; }
  .sec-h { display: flex; justify-content: space-between; align-items: baseline; width: 100%; background: none; border: 0; padding: 0.1rem 0; color: var(--text); font: inherit; font-weight: 600; cursor: pointer; text-align: left; min-height: 0; }
  .sec p { margin: 0.3rem 0; }
  .fx-g { margin-top: 0.5rem; text-transform: uppercase; letter-spacing: 0.05em; font-size: max(0.72rem, var(--fs-min)); }
  .fx { display: flex; gap: 0.35rem; align-items: baseline; width: 100%; min-height: 0; text-align: left; background: none; border: 1px solid transparent; border-radius: 6px; padding: 0.15rem 0.3rem; color: var(--text); cursor: pointer; font: inherit; line-height: 1.3; }
  .fx:hover { border-color: var(--line); }
  .fx.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 12%, transparent); }
  .fx.bad, .totals li.bad, .fxl li.bad { color: var(--bad, #e07a6a); }
  .fx .src { font-size: max(0.72rem, var(--fs-min)); white-space: nowrap; }
  .grow { flex: 1; min-width: 0; }
  .find { width: 100%; margin: 0.35rem 0 0.1rem; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .chip { min-height: 28px; padding: 0 0.5rem; border-radius: 14px; display: inline-flex; gap: 0.3rem; align-items: center; }
  .chip i { width: 0.55rem; height: 0.55rem; border-radius: 50%; display: inline-block; background: var(--t); }
  /* v0.22.20: a filter that is on is filled with its own colour, so it cannot be mistaken for one that is off. */
  .chip[aria-pressed='true'] { border-color: #fff6d8; background: var(--t); color: #15110b; font-weight: 700; box-shadow: 0 0 0 2px color-mix(in srgb, var(--t) 45%, transparent), 0 0 12px color-mix(in srgb, var(--t) 55%, transparent); }
  .chip[aria-pressed='true'] i { background: #15110b; }
  .fon { color: #15110b; background: var(--accent); border-radius: 999px; padding: 0 0.45rem; font-weight: 700; }
  /* v0.22.20: points left, on the tabs and beside them. */
  .ptb { display: inline-grid; place-items: center; min-width: 1.4rem; height: 1.4rem; padding: 0 0.35rem; margin-left: 0.25rem; border-radius: 999px; border: 1px solid var(--line); color: var(--muted);
    font-family: var(--font-body); font-size: max(0.8rem, var(--fs-min)); font-weight: 700; line-height: 1; font-variant-numeric: tabular-nums; vertical-align: middle; }
  .ptb.have { background: var(--good); border-color: var(--good); color: #10200c; }
  .left { margin-left: auto; align-self: center; display: inline-flex; align-items: center; gap: 0.4rem; padding: 0.15rem 0.7rem 0.15rem 0.2rem; border-radius: 999px; border: 1px solid var(--line); color: var(--muted); background: var(--panel-2); white-space: nowrap; }
  .left b { display: inline-grid; place-items: center; min-width: 1.7rem; height: 1.7rem; padding: 0 0.35rem; border-radius: 999px; border: 2px solid var(--line); font-family: var(--font-body); font-size: 1.05rem; font-variant-numeric: tabular-nums; }
  .left.have { border-color: var(--good); color: var(--good); background: color-mix(in srgb, var(--good) 16%, var(--panel)); font-weight: 600; }
  .left.have b { background: var(--good); border-color: var(--good); color: #10200c; }
  .quick { display: none; }
  .scroller { overflow: auto; flex: 1; min-height: 0; overscroll-behavior: contain; -webkit-overflow-scrolling: touch; cursor: grab; touch-action: none; outline: none; border-radius: 6px; }
  .scroller:focus-visible { box-shadow: 0 0 0 2px var(--accent); }
  .scroller.grabbing { cursor: grabbing; }
  /* v0.30.7: the painted backdrop stays put while the tree pans; a dark veil, heavier in the middle, keeps nodes and lines readable. */
  .scroller.art { background: radial-gradient(ellipse at 50% 50%, rgba(16, 14, 11, 0.78) 0, rgba(16, 14, 11, 0.62) 55%, rgba(16, 14, 11, 0.45) 100%), var(--bg) center / cover no-repeat; }
  svg { display: block; margin: 0 auto; max-width: none; height: auto; touch-action: none; user-select: none; }
  .nav { display: flex; gap: 0.4rem 0.8rem; align-items: center; justify-content: space-between; flex-wrap: wrap; margin-bottom: 0.35rem; }
  .nav .grp { display: flex; gap: 0.3rem; align-items: center; flex-wrap: wrap; }
  .nav .tiny { min-width: 30px; min-height: 28px; padding: 0 0.45rem; }
  .nav input[type='range'] { width: 7rem; }
  .ws.big { position: fixed; inset: 0.5rem; z-index: 60; height: auto; box-shadow: 0 10px 40px rgba(0, 0, 0, 0.6); }

  .edge { stroke: #3d362b; stroke-width: 2.6; stroke-linecap: round; }
  .edge.on { stroke: #e2be62; stroke-width: 5; }
  .edge.path { stroke: var(--good); stroke-width: 4; stroke-dasharray: 8 6; }
  svg.filtering .edge { opacity: 0.22; }

  .node { cursor: pointer; outline: none; }
  .node .hit { fill: transparent; }
  .node .shape { fill: #191510; stroke: var(--c); stroke-opacity: 0.45; stroke-width: 2.2; transition: fill 0.2s, stroke 0.2s; }
  .node.notable .shape, .node.keystone .shape { stroke-width: 3.2; }
  .node.travel .shape { stroke-width: 1.6; }
  .node .glyph { text-anchor: middle; fill: var(--muted); pointer-events: none; font-family: 'Segoe UI Symbol', 'DejaVu Sans', system-ui, sans-serif; }
  .node.locked { opacity: 0.6; }
  .node.reach .shape { stroke-opacity: 0.75; }
  .node.open .shape { stroke-opacity: 1; stroke-width: 3; animation: pulse 1.8s ease-in-out infinite; }
  .node.open .glyph { fill: var(--text); }
  .node.owned .shape { fill: var(--c); stroke: #f4e3b0; stroke-opacity: 1; }
  .node.owned .glyph { fill: #17130d; }
  .node.route .shape { stroke: var(--good); stroke-opacity: 1; stroke-width: 3; }
  .node.selected .shape { stroke: #f4e3b0; stroke-opacity: 1; stroke-width: 3.5; }
  .node:focus-visible .shape { stroke: var(--text); }
  .node.dim, .lbl.dim { opacity: 0.14; }
  /* v0.22.20: what a filter finds is lit: a soft disc of the node's colour behind it and a bright, thick rim. */
  .node .flare { fill: var(--c); fill-opacity: 0.3; stroke: var(--c); stroke-opacity: 0.9; stroke-width: 1.5; pointer-events: none; }
  .node.lit .shape { stroke: color-mix(in srgb, var(--c) 45%, #fff6d8); stroke-opacity: 1; stroke-width: 4.5; }
  .node.lit:not(.owned) .shape { fill: color-mix(in srgb, var(--c) 38%, #191510); }
  .node.lit .glyph { fill: #fff6d8; }
  .node.lit.owned .glyph { fill: #17130d; }
  .node.lit.locked { opacity: 1; }
  svg.filtering .lbl:not(.dim) { fill: #fff6d8; font-weight: 600; }
  .node .halo { fill: none; stroke: var(--c); stroke-opacity: 0.35; stroke-width: 1.5; stroke-dasharray: 2 6; }
  .node .crest-bg { fill: url(#tw-crest-bg); stroke: var(--c); stroke-width: 3; }
  .node.owned .crest-bg { stroke-width: 5; }
  .node .thorns { stroke: var(--c); stroke-width: 2.5; stroke-linecap: round; fill: none; }
  .node .crest { color: var(--c); }
  .node.owned .crest { color: #f4e3b0; }
  .node.start.selected .crest-bg { stroke: #f4e3b0; }
  .lbl { text-anchor: middle; font-size: 15px; fill: #d9cdb0; paint-order: stroke; stroke: #14120f; stroke-width: 4px; pointer-events: none; }
  .lbl.start { font-size: 26px; font-weight: 600; }
  .lbl.keystone { fill: #e7c56a; font-size: 17px; }
  .lbl.sigil { fill: #7fd1c7; font-size: 13px; }
  @keyframes pulse { 50% { stroke-opacity: 0.4; } }
  @media (prefers-reduced-motion: reduce) { .node.open .shape { animation: none; } }

  .detail { border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 10px; padding: 0.6rem 0.7rem; background: var(--panel); }
  .detail p { margin: 0.35rem 0; }
  .detail .wide { width: 100%; margin-top: 0.3rem; }
  .detail .rule { border-left: 2px solid var(--c); padding-left: 0.5rem; }
  .detail .name { font-size: 1.1rem; color: var(--c); }
  .tags { display: flex; flex-wrap: wrap; gap: 0.25rem; margin: 0.35rem 0 0.1rem; }
  .tag { font-size: max(0.75rem, var(--fs-min)); padding: 0 0.45rem; border-radius: 10px; border: 1px solid var(--t); color: var(--t); }
  .fxl { list-style: none; padding: 0; margin: 0.35rem 0; }
  .fxl .g, .totals .g { color: var(--accent); display: inline-block; width: 1.3rem; flex: none; }
  .warn { color: var(--muted); }
  .totals { list-style: none; padding: 0; margin: 0.15rem 0 0; }
  .totals li { margin: 0.05rem 0; }
  .totals.plain li { padding: 0.1rem 0.3rem; }

  @media (max-width: 860px) {
    .ws { display: flex; flex-direction: column; flex: none; min-height: 0; overflow: visible; }
    .ws.big { overflow-y: auto; }
    .canvas { height: 66dvh; min-height: 24rem; }
    .side { border-left: 0; border-top: 1px solid var(--line); overflow: visible; }
    .quick { display: flex; gap: 0.5rem; align-items: center; border: 1px solid var(--line); border-left: 4px solid var(--c); border-radius: 10px; padding: 0.4rem 0.55rem; margin-top: 0.35rem; background: var(--panel-2); }
    .quick .name { color: var(--c); }
    .nav .grp:first-child { display: none; }
  }
</style>
