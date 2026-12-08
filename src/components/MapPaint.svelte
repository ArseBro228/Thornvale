<script lang="ts">
  // The painted background of the world map (v0.4.3): aged parchment, a ring of mountains around the
  // valley, each land's terrain drawn as little ink-and-wash symbols (trees, reeds, hills, dead trees,
  // peaks, fog), the river Lisle, a title cartouche and a compass. Everything is generated from the
  // land shapes with a fixed seed, so it looks the same for everyone and follows any new land.
  import type { Region, Terrain } from '../lib/types';
  import { inside, rng, seedOf, smoothPath, type Pt } from '../lib/mapgeo';

  type Land = { r: Region; poly: Pt[]; d: string };
  let {
    box,
    lands,
    outline,
    outlinePath,
    step,
  }: { box: { x0: number; y0: number; w: number; h: number }; lands: Land[]; outline: Pt[]; outlinePath: string; step: number } =
    $props();

  const TINT: Record<Terrain, string> = {
    meadow: '#8fa85c', fen: '#5f938b', highland: '#8b9455', ash: '#ad7a55', wither: '#7d6688', mountain: '#9a8f80', fog: '#b9b6bd',
  };
  const terrainOf = (r: Region): Terrain => r.terrain ?? 'meadow';
  const nodes = $derived(lands.map((l) => [l.r.x * step, l.r.y * step] as Pt));

  // Corners kept clear for the title and the compass.
  const cart = $derived({ x: box.x0 + 22, y: box.y0 + 20, w: 214, h: 58 });
  const comp = $derived({ x: box.x0 + box.w - 62, y: box.y0 + box.h - 62 });

  /** True where a symbol would sit on a land node, its name, the title or the compass. */
  function blocked(p: Pt): boolean {
    for (const [nx, ny] of nodes) {
      const dx = p[0] - nx, dy = p[1] - ny;
      if (Math.hypot(dx, dy) < 50) return true;
      if (Math.abs(dx) < 92 && dy > 20 && dy < 74) return true;
    }
    if (p[0] < cart.x + cart.w + 14 && p[1] < cart.y + cart.h + 14) return true;
    if (Math.hypot(p[0] - comp.x, p[1] - comp.y) < 52) return true;
    return false;
  }

  type Sym = { k: string; x: number; y: number; s: number; f: boolean };
  const KINDS: Record<Terrain, [string, number][]> = {
    meadow: [['trees', 7], ['field', 2], ['tree', 4]],
    fen: [['reeds', 5], ['pool', 3], ['tree', 1]],
    highland: [['hill', 5], ['thorn', 3], ['trees', 1]],
    ash: [['dune', 5], ['stump', 3]],
    wither: [['dead', 6], ['crack', 2]],
    mountain: [['peak', 8], ['snowpeak', 3]],
    fog: [['fog', 6], ['peak', 1]],
  };
  function pick(r: () => number, list: [string, number][]): string {
    const total = list.reduce((a, [, w]) => a + w, 0);
    let x = r() * total;
    for (const [k, w] of list) if ((x -= w) < 0) return k;
    return list[0][0];
  }

  const symbols = $derived.by(() => {
    const out: Sym[] = [];
    for (const l of lands) {
      const t = terrainOf(l.r);
      const r = rng(seedOf(l.r.id + t));
      const xs = l.poly.map((p) => p[0]), ys = l.poly.map((p) => p[1]);
      const [x0, x1, y0, y1] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
      // Jittered grid, so symbols spread evenly but not in rows.
      const gap = t === 'fog' ? 40 : t === 'meadow' || t === 'fen' ? 27 : 31;
      for (let y = y0 + gap / 2; y < y1; y += gap)
        for (let x = x0 + gap / 2; x < x1; x += gap) {
          const p: Pt = [x + (r() - 0.5) * gap * 0.8, y + (r() - 0.5) * gap * 0.8];
          if (r() < 0.15) continue;
          const margin = 13;
          if (![p, [p[0] + margin, p[1]], [p[0] - margin, p[1]], [p[0], p[1] + margin], [p[0], p[1] - margin]].every((q) => inside(q as Pt, l.poly)))
            continue;
          if (blocked(p)) continue;
          out.push({ k: pick(r, KINDS[t]), x: p[0], y: p[1], s: 0.75 + r() * 0.5, f: r() < 0.5 });
        }
    }
    // Draw the ones further down last, so they overlap the ones behind them like on a painted map.
    return out.sort((a, b) => a.y - b.y);
  });

  // A ring of mountains just inside the edge of the valley.
  const ring = $derived.by(() => {
    const out: Sym[] = [];
    const r = rng(1234);
    for (let i = 0; i < outline.length; i++) {
      const a = outline[i], b = outline[(i + 1) % outline.length];
      const len = Math.hypot(b[0] - a[0], b[1] - a[1]);
      const n = Math.floor(len / 30);
      for (let k = 0; k < n; k++) {
        const t = (k + r() * 0.6) / n;
        // Step inward, toward the centre of the map.
        const cx = box.x0 + box.w / 2, cy = box.y0 + box.h / 2;
        let x = a[0] + (b[0] - a[0]) * t, y = a[1] + (b[1] - a[1]) * t;
        const d = Math.hypot(cx - x, cy - y) || 1;
        const inward = 16 + r() * 10;
        x += ((cx - x) / d) * inward;
        y += ((cy - y) / d) * inward;
        if (blocked([x, y])) continue;
        out.push({ k: r() < 0.35 ? 'snowpeak' : 'peak', x, y, s: 0.75 + r() * 0.35, f: r() < 0.5 });
      }
    }
    return out.sort((p, q) => p.y - q.y);
  });

  // The river Lisle: from the hills under the Withered Reach, past Thornspire, into the Fens' lake.
  const byId = $derived(Object.fromEntries(lands.map((l) => [l.r.id, l.r])));
  const river = $derived.by(() => {
    const w = byId['withered_reach'], h = byId['thornspire_heights'], f = byId['lisle_fens'];
    if (!w || !h || !f) return null;
    const S = step;
    const pts: Pt[] = [
      [(w.x + 0.9) * S, (w.y + 0.55) * S],
      [(h.x + 0.95) * S, (h.y - 0.35) * S],
      [((h.x + f.x) / 2 + 0.55) * S, ((h.y + f.y) / 2 - 0.15) * S],
      [(f.x + 0.25) * S, (f.y - 0.72) * S],
      [(f.x + 0.95) * S, (f.y - 0.25) * S],
    ];
    const lake = { x: (f.x + 1.05) * S, y: (f.y + 0.05) * S };
    return { d: smoothPath(pts), lake };
  });
</script>

<defs>
  <filter id="tv-paper" x="0" y="0" width="100%" height="100%">
    <feTurbulence type="fractalNoise" baseFrequency="0.011" numOctaves="4" seed="7" />
    <feColorMatrix values="0 0 0 0 0.42  0 0 0 0 0.29  0 0 0 0 0.14  0 0 0 0.55 -0.12" />
  </filter>
  <filter id="tv-grain" x="0" y="0" width="100%" height="100%">
    <feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" seed="3" />
    <feColorMatrix values="0 0 0 0 0.3  0 0 0 0 0.2  0 0 0 0 0.1  0 0 0 0.22 0" />
  </filter>
  <filter id="tv-soft"><feGaussianBlur stdDeviation="5" /></filter>
  <filter id="tv-wash"><feGaussianBlur stdDeviation="9" /></filter>
  <radialGradient id="tv-vignette" cx="50%" cy="50%" r="65%">
    <stop offset="55%" stop-color="#5b3b1a" stop-opacity="0" />
    <stop offset="100%" stop-color="#5b3b1a" stop-opacity="0.6" />
  </radialGradient>
  <clipPath id="tv-valley-clip"><path d={outlinePath} /></clipPath>
</defs>

<!-- Parchment -->
<path d={outlinePath} fill="#dcc59a" />
<g clip-path="url(#tv-valley-clip)">
  <rect x={box.x0} y={box.y0} width={box.w} height={box.h} filter="url(#tv-paper)" />
  <rect x={box.x0} y={box.y0} width={box.w} height={box.h} filter="url(#tv-grain)" />

  <!-- Soft washes of colour for each land, blurred so the lands bleed into each other like paint -->
  <g filter="url(#tv-wash)" opacity="0.55">
    {#each lands as l (l.r.id)}
      <path d={l.d} fill={TINT[terrainOf(l.r)]} />
    {/each}
  </g>

  <!-- River and lake -->
  {#if river}
    <ellipse cx={river.lake.x} cy={river.lake.y} rx="46" ry="22" fill="#6c9aa0" stroke="#3f6873" stroke-width="2" opacity="0.85" />
    <ellipse cx={river.lake.x - 8} cy={river.lake.y - 4} rx="26" ry="9" fill="#9cc0c2" opacity="0.5" />
    <path d={river.d} fill="none" stroke="#3f6873" stroke-width="7" stroke-linecap="round" opacity="0.55" />
    <path d={river.d} fill="none" stroke="#7fa9ad" stroke-width="4" stroke-linecap="round" />
  {/if}

  {#each ring as s, i (i)}{@render sym(s)}{/each}
  {#each symbols as s, i (i)}{@render sym(s)}{/each}

  <rect x={box.x0} y={box.y0} width={box.w} height={box.h} fill="url(#tv-vignette)" />
</g>
<path d={outlinePath} fill="none" stroke="#4a3018" stroke-width="5" stroke-opacity="0.7" />
<path d={outlinePath} fill="none" stroke="#8a6a3e" stroke-width="1.5" transform="translate(0 0)" stroke-dasharray="1 5" opacity="0.6" />

<!-- Title cartouche -->
<g class="cart" transform="translate({cart.x} {cart.y})">
  <path
    d="M10 6 H{cart.w - 10} Q{cart.w} 6 {cart.w} 16 V{cart.h - 10} Q{cart.w} {cart.h} {cart.w - 10} {cart.h} H10 Q0 {cart.h} 0 {cart.h - 10} V16 Q0 6 10 6 Z"
    fill="#ecdcb5" stroke="#5a3d22" stroke-width="2"
  />
  <path d="M6 12 H{cart.w - 6} M6 {cart.h - 6} H{cart.w - 6}" stroke="#8a6a3e" stroke-width="1" />
  <circle cx="4" cy={cart.h / 2 + 3} r="7" fill="#d9c39a" stroke="#5a3d22" stroke-width="1.5" />
  <circle cx={cart.w - 4} cy={cart.h / 2 + 3} r="7" fill="#d9c39a" stroke="#5a3d22" stroke-width="1.5" />
  <text x={cart.w / 2} y="36" class="title">Thornvale</text>
  <text x={cart.w / 2} y="51" class="sub">the valley and its lands</text>
</g>

<!-- Compass rose -->
<g class="compass" transform="translate({comp.x} {comp.y})">
  <circle r="34" fill="#ecdcb5" fill-opacity="0.6" stroke="#5a3d22" stroke-width="1.5" />
  <circle r="27" fill="none" stroke="#5a3d22" stroke-width="0.8" stroke-dasharray="2 3" />
  {#each [0, 90, 180, 270] as a (a)}
    <g transform="rotate({a})">
      <polygon points="0,-30 5,-5 0,0" fill="#5a3d22" />
      <polygon points="0,-30 -5,-5 0,0" fill="#b08a55" />
    </g>
  {/each}
  {#each [45, 135, 225, 315] as a (a)}
    <g transform="rotate({a})">
      <polygon points="0,-19 3,-3 0,0" fill="#7a5a34" />
      <polygon points="0,-19 -3,-3 0,0" fill="#c9a874" />
    </g>
  {/each}
  <circle r="3" fill="#5a3d22" />
  <text y="-38" class="north">N</text>
</g>

{#snippet sym(s: Sym)}
  <g transform="translate({s.x.toFixed(1)} {s.y.toFixed(1)}) scale({s.f ? -s.s : s.s} {s.s})">
    {#if s.k === 'tree'}
      <ellipse cx="2" cy="7" rx="7" ry="2.5" fill="#3b2a14" opacity="0.25" />
      <path d="M0 7 V1" stroke="#4a3520" stroke-width="2" />
      <circle cy="-2" r="6.5" fill="#56733a" stroke="#2f4320" stroke-width="1.2" />
      <circle cx="-2" cy="-4" r="2.5" fill="#7d9a55" opacity="0.7" />
    {:else if s.k === 'trees'}
      <ellipse cx="1" cy="9" rx="14" ry="3" fill="#3b2a14" opacity="0.25" />
      {#each [[-7, 1, 6], [6, 2, 6.5], [0, -4, 7]] as [x, y, r] (x)}
        <circle cx={x} cy={y} r={r} fill="#4f6d35" stroke="#2c401d" stroke-width="1.2" />
        <circle cx={x - 2} cy={y - 2} r={r * 0.4} fill="#7d9a55" opacity="0.7" />
      {/each}
    {:else if s.k === 'field'}
      <g transform="rotate(-14)">
        <rect x="-11" y="-6" width="22" height="12" fill="#cdb873" stroke="#8a7440" stroke-width="1" opacity="0.8" />
        <path d="M-9 -2 H9 M-9 2 H9" stroke="#9c8448" stroke-width="0.8" />
      </g>
    {:else if s.k === 'pool'}
      <ellipse rx="13" ry="6" fill="#6c9aa0" stroke="#3f6873" stroke-width="1.3" opacity="0.85" />
      <path d="M-6 -1 h6" stroke="#a7c6c6" stroke-width="1" />
    {:else if s.k === 'reeds'}
      <path d="M-5 6 Q-6 -2 -8 -7 M0 6 V-9 M5 6 Q6 -1 8 -6 M-9 6 H9" stroke="#4d6b45" stroke-width="1.4" fill="none" stroke-linecap="round" />
      <ellipse cy="-9" rx="1.4" ry="3" fill="#6b4f2e" />
    {:else if s.k === 'hill'}
      <path d="M-16 6 Q-4 -12 14 6 Z" fill="#a8a86a" stroke="#5f5c34" stroke-width="1.3" />
      <path d="M-2 -3 Q4 -1 9 5" stroke="#7d7a45" stroke-width="1" fill="none" />
    {:else if s.k === 'thorn'}
      <path d="M0 8 V-6 M0 -1 L-6 -7 M0 -3 L6 -9 M0 2 L5 -2 M-3 -4 l-2 -1 M3 -6 l2 -1" stroke="#3f3322" stroke-width="1.5" fill="none" stroke-linecap="round" />
    {:else if s.k === 'dune'}
      <path d="M-14 4 Q-4 -5 8 4 M-4 9 Q6 2 15 9" stroke="#7d4f32" stroke-width="1.5" fill="none" />
    {:else if s.k === 'stump'}
      <path d="M0 7 V-5 M0 -1 L-4 -5 M0 -3 L3 -7" stroke="#2e1f14" stroke-width="1.8" fill="none" stroke-linecap="round" />
      <ellipse cx="0" cy="7.5" rx="6" ry="1.8" fill="#4a3424" opacity="0.4" />
      <circle cx="-7" cy="4" r="1" fill="#c2603c" opacity="0.8" />
    {:else if s.k === 'dead'}
      <path d="M0 9 V-4 M0 -1 L-6 -8 M0 -4 L5 -10 M-3 -5 L-7 -6 M3 -7 L7 -6 M0 3 L5 -1" stroke="#41334a" stroke-width="1.5" fill="none" stroke-linecap="round" />
      <ellipse cx="1" cy="9" rx="7" ry="2" fill="#3b2a14" opacity="0.2" />
    {:else if s.k === 'crack'}
      <path d="M-12 -2 L-4 2 L1 -3 L8 3 L13 0 M1 -3 L3 -8" stroke="#5a4a5f" stroke-width="1.1" fill="none" />
    {:else if s.k === 'peak' || s.k === 'snowpeak'}
      <polygon points="-17,10 0,-15 17,10" fill="#bfae90" stroke="#4e3c28" stroke-width="1.3" stroke-linejoin="round" />
      <polygon points="0,-15 17,10 3,10" fill="#8d7a5e" />
      {#if s.k === 'snowpeak'}<polygon points="-5,-7.5 0,-15 5,-7.5 2,-9 0,-7 -2,-9" fill="#f3ecdc" />{/if}
    {:else if s.k === 'fog'}
      <ellipse rx="26" ry="8" fill="#fbf8f1" opacity="0.8" filter="url(#tv-soft)" />
      <path d="M-18 0 q6 -4 12 0 t12 0 t12 0" stroke="#8d8798" stroke-width="1.2" fill="none" opacity="0.6" />
    {/if}
  </g>
{/snippet}

<style>
  .title { text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 25px; font-style: italic; font-weight: 700; fill: #4a2c14; letter-spacing: 0.04em; }
  .sub { text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 10px; fill: #6b4a2a; letter-spacing: 0.12em; text-transform: uppercase; }
  .north { text-anchor: middle; font-family: Georgia, 'Times New Roman', serif; font-size: 13px; font-weight: 700; fill: #4a2c14; }
  .cart, .compass { pointer-events: none; }
</style>
