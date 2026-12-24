<script lang="ts" module>
  /** What one turn did, for the picture: the volleys in their order, and what they took. */
  export interface SeaFx { n: number; shots: [who: 'me' | 'foe', kind: 'round' | 'chain' | 'grape'][]; me: string[]; foe: string[] }
</script>

<script lang="ts">
  // "Battles at Sea": both sides on the water. They stand as far apart as they are, sink as they are hurt, and the last turn's volleys fly once.
  import { beastSvg, corsairLook, gunsDrawn, shipLook, shipSvg, type ShipLook } from '../lib/shipart';
  import type { Ship } from '../lib/ships.svelte';
  import { seaArt } from '../lib/stage';
  import type { SeaStand, Post } from '../lib/seabattle';

  let { st, ship, foe = null, night = false, rain = false, fx = null, heroes = [] }: { st: SeaStand; ship: Ship | null; /** the other ship, when it belongs to players */ foe?: Pick<Ship, 'hull' | 'build' | 'parts'> | null; night?: boolean; rain?: boolean; fx?: SeaFx | null; /** v0.39.5: who stands at which post, in the gear they wear */ heroes?: { post: Post; url: string }[] } = $props();
  const uid = $props.id();
  const WL = 262;
  const X = [[402, 598], [330, 670], [268, 732], [204, 796]];
  const at = $derived(X[Math.max(0, Math.min(3, st.d))]);
  /** Small ships are drawn a little bigger than they are, or a skiff would be lost beside a frigate. */
  const big = (len: number) => 1.32 * Math.sqrt(142 / len);
  const mine = $derived(ship ? shipLook(ship, { id: `${uid}m`, hp: st.mh / 100, rig: st.ms / 100, crew: Math.ceil((10 * st.mc) / Math.max(1, st.m0) * (ship.hull === 'skiff' ? 0.3 : 0.6)), guns: ship.guns ? gunsDrawn(ship.hull, ship.guns.n) : 0 }) : null);
  const foeShip = $derived(foe ? shipLook(foe, { id: `${uid}f`, hp: st.fh / 100, rig: st.fs / 100, crew: Math.ceil(((10 * st.fc) / Math.max(1, st.xc)) * (foe.hull === 'skiff' ? 0.3 : 0.6)), guns: st.plan === 'idle' ? 0 : gunsDrawn(foe.hull, 12) }) : st.sort === 'corsair' ? corsairLook(st.foe, { id: `${uid}f`, hp: st.fh / st.xh, rig: st.fs / st.xs, crew: Math.ceil((8 * st.fc) / st.xc) }) : null);
  const mySvg = $derived(mine ? shipSvg(mine) : ''), foeSvg = $derived(foeShip ? shipSvg(foeShip) : beastSvg(st.foe, { body: st.fh / st.xh, limbs: st.fs / st.xs, held: st.held }));
  const myY = $derived(WL + (st.end === 'lost' ? 34 : (100 - st.mh) * 0.1));
  const foeY = $derived(WL + (st.end === 'sunk' ? 96 : st.end === 'dead' ? 120 : st.end === 'calmed' ? 190 : st.dive ? 74 : (1 - st.fh / st.xh) * 11));
  /** Where the posts are on the deck, from the stern (0) to the bow (1). */
  const POST_X: Record<Post, number> = { helm: 0.1, guns: 0.36, deck: 0.59, board: 0.8 };
  const HERO = 31;
  const deckY = (o: ShipLook, k: number) => -(10 + o.len * 0.13) * (o.tall || 1) * (k < 0.2 ? 1.2 : 1);
  const gap = $derived(at[1] - at[0]);
  const wave = (y: number) => `M0 ${y}${'q20 -9 40 0t40 0'.repeat(13)}V360H0Z`;
  const BALLS = { round: 5, chain: 4, grape: 9 };
</script>

<svg viewBox="0 0 1000 340" preserveAspectRatio="xMidYMax slice" class:night aria-hidden="true">
  <defs>
    <pattern id="{uid}w" width="430" height="82" patternUnits="userSpaceOnUse" y={WL - 8}><image href={seaArt('water')} width="430" height="82" preserveAspectRatio="none" /></pattern>
    <linearGradient id="{uid}d" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#0c1418" stop-opacity="0" /><stop offset="1" stop-color="#0c1418" stop-opacity=".72" /></linearGradient>
  </defs>
  <image href={seaArt(night ? 'night' : 'day')} x="-1" y="0" width="1002" height="334" preserveAspectRatio="none" />
  {#if st.ink}<path d="M{at[0] - 130} {WL + 6}q60 -26 130 -8t150 0q40 22 -20 34H{at[0] - 110}Z" fill="#0d0a14" opacity=".75" />{/if}
  <path d={wave(WL - 7)} fill="url(#{uid}w)" opacity=".85" />
  <path d={wave(WL - 7)} fill={night ? '#16243a' : '#2c5560'} opacity={night ? 0.72 : 0.35} />
  <!-- eslint-disable svelte/no-at-html-tags : made by shipart.ts from fixed colours and numbers -->
  <g class="side" style="transform:translate({at[1]}px,{foeY}px)"><g class="rock b">
    {#if foeShip}<g transform="scale({-big(foeShip.len)} {big(foeShip.len)})">{@html foeSvg}</g>{:else}<g class:shell={st.shell}>{@html foeSvg}</g>{/if}
  </g></g>
  {#if st.hook}<path d="M{at[0] + 40} {WL - 46}Q500 {WL - 20} {at[1] - 40} {WL - 46}M{at[0] + 60} {WL - 30}Q500 {WL - 6} {at[1] - 60} {WL - 30}" fill="none" stroke="#e8d7a8" stroke-width="2.500" stroke-dasharray="7 3" />{/if}
  <g class="side" style="transform:translate({at[0]}px,{myY}px)"><g class="rock">{#if mine}<g transform="scale({big(mine.len)})">{@html mySvg}
    {#each heroes as h (h.post)}<image href={h.url} x={mine.len * (POST_X[h.post] - 0.5) - HERO / 2} y={deckY(mine, POST_X[h.post]) - HERO} width={HERO} height={HERO + 2} preserveAspectRatio="xMidYMax meet" />{/each}</g>{/if}</g></g>
  <!-- eslint-enable svelte/no-at-html-tags -->
  <!-- The drawings are cleaner and brighter than the painting: they take on a little of its dusk. -->
  <rect y="0" width="1000" height={WL + 30} fill={night ? '#0b1222' : '#2a2620'} opacity={night ? 0.3 : 0.16} />
  <path d={wave(WL + 8)} fill="url(#{uid}w)" />
  <path d={wave(WL + 8)} fill={night ? '#101c2e' : '#1f434e'} opacity={night ? 0.76 : 0.42} />
  {#each [[at[0], mine?.len ?? 120, 1], [at[1], foeShip?.len ?? 210, foeShip ? 1 : 0]] as [x, len, ship], i (i)}
    {@const w = (len * (ship ? big(len) : 1)) / 2}
    <path class="foam" d="M{-w} {WL + 9}q{w * 0.2} -7 {w * 0.4} -1t{w * 0.4} 0t{w * 0.4} -1t{w * 0.4} 0t{w * 0.5} 2" style="transform:translate({x}px,0)" />
  {/each}
  <path d={wave(WL + 34)} fill="url(#{uid}w)" />
  <path d={wave(WL + 34)} fill={night ? '#0b1423' : '#17343e'} opacity={night ? 0.82 : 0.55} />
  <rect y={WL - 10} width="1000" height="90" fill="url(#{uid}d)" />
  {#if rain}<g class="rain">{#each { length: 46 } as _, i (i)}<path d="M{(i * 137) % 1000} {(i * 89) % 330}l-9 30" />{/each}</g>{/if}
  {#if fx}
    {#key fx.n}
      <g class="fx">
        {#each fx.shots as [who, kind], i (i)}
          {@const from = who === 'me' ? at[0] + 34 : at[1] - 34}
          {@const dir = who === 'me' ? 1 : -1}
          <circle class="smoke" cx={from} cy={WL - 28} r="26" fill="#f4ead2" style="animation-delay:{i * 520}ms" />
          {#each { length: BALLS[kind] }, k (k)}
            <g class="fly" style="--dx:{dir * (gap - 68)}px;animation-delay:{i * 520 + k * 45}ms">
              <g class="arc" style="--up:{-(gap * 0.16 + 10 + ((k * 7) % 11))}px;--dy:{kind === 'chain' ? -72 : kind === 'grape' ? -26 : 4}px;animation-delay:{i * 520 + k * 45}ms">
                {#if kind === 'chain'}<g fill="#17120f" stroke="#17120f" stroke-width="2"><circle cx={from - 6} cy={WL - 28} r="4.500" /><circle cx={from + 7} cy={WL - 25} r="4.500" /><path d="M{from - 6} {WL - 28}L{from + 7} {WL - 25}" /></g>
                {:else}<circle cx={from} cy={WL - 28 + ((k * 5) % 9)} r={kind === 'grape' ? 2.8 : 5.5} fill="#17120f" />{/if}
              </g>
            </g>
          {/each}
        {/each}
      </g>
      {#each [{ x: at[1], l: fx.foe, w: 380 }, { x: at[0], l: fx.me, w: fx.shots.length > 1 ? 900 : 620 }] as f (f.x)}
        <g class="nums" style="animation-delay:{f.w}ms"><text x={f.x} y="62" text-anchor="middle">{#each f.l as t, i (i)}<tspan x={f.x} dy="1.08em">{t}</tspan>{/each}</text></g>
      {/each}
    {/key}
  {/if}
</svg>

<style>
  svg { display: block; width: 100%; height: 100%; }
  .side { transition: transform 0.9s ease-in-out; }
  .foam { fill: none; stroke: #dfeae6; stroke-width: 2.4; stroke-linecap: round; opacity: 0.38; transition: transform 0.9s ease-in-out; }
  .night .foam { opacity: 0.16; }
  .rain path { stroke: #cfdde2; stroke-width: 1.4; opacity: 0.3; }
  .shell { opacity: 0.85; }
  .fx > * { opacity: 0; }
  .nums { opacity: 0; font: 700 25px var(--serif, Georgia, serif); fill: #fff3d6; stroke: #2a1408; stroke-width: 5px; paint-order: stroke; stroke-linejoin: round; animation: rise 2.4s ease-out both; }
  .smoke { transform-box: fill-box; transform-origin: center; animation: puff 0.8s ease-out both; }
  .fly { animation: fly 0.55s linear both; }
  .arc { animation: arc 0.55s linear both; }
  @keyframes fly { 0% { transform: none; opacity: 1; } 96% { opacity: 1; } 100% { transform: translateX(var(--dx)); opacity: 0; } }
  @keyframes arc { 0% { transform: none; animation-timing-function: ease-out; } 50% { transform: translateY(var(--up)); animation-timing-function: ease-in; } 100% { transform: translateY(var(--dy)); } }
  @keyframes puff { 0% { transform: scale(0.2); opacity: 0.85; } 100% { transform: scale(1.7); opacity: 0; } }
  @keyframes rise { 0% { opacity: 0; transform: translateY(16px); } 12% { opacity: 1; } 75% { opacity: 1; } 100% { opacity: 0; transform: translateY(-14px); } }
  @media (max-width: 860px) { .nums { font-size: 40px; stroke-width: 8px; } }
  @media (hover: hover) and (prefers-reduced-motion: no-preference) {
    .rock { animation: rock 4.2s ease-in-out infinite; }
    .rock.b { animation-delay: -1.9s; }
  }
  @keyframes rock { 0%, 100% { transform: rotate(-1.2deg); } 50% { transform: rotate(1.5deg); } }
  @media (prefers-reduced-motion: reduce) { .side, .foam { transition: none; } .fx { display: none; } .nums { animation: none; } }
</style>
