<script lang="ts">
  // v0.37.2: what lies on the sea chart and can be tapped: the waters next to the ship with the time to reach them, what the lookout sees, and the ship itself.
  import ShipArt from './ShipArt.svelte';
  import type { Cam } from '../lib/mapdraw';
  import { fmtDur } from '../lib/i18n/index.svelte';
  import { sailAt, sails, watchSails } from '../lib/sails.svelte';
  import { chart, firstWaters, SIGHT, shipAt, ships, stepTo, waterName, willAttack, type Ship, type Sight } from '../lib/ships.svelte';

  let { ship, cam, w, h, step, now, onpick }: { ship: Ship | null; cam: Cam; w: number; h: number; /** map pixels in a mile */ step: number; now: number; onpick: (id: number) => void } = $props();
  const at = $derived(shipAt(ship, now));
  const max = $derived(ship?.spec.water ?? 1);
  /** The ship can be steered: at anchor or in port, by its captain. */
  const free = $derived(!!ship?.mine && ship.state !== 'sailing' && ship.state !== 'battle');
  const marks = $derived.by(() => {
    const out = new Map<number, { id: number; x: number; y: number; secs: number | null; rough: boolean; sight: Sight | null; lv: number | null; bold: boolean }>();
    const put = (id: number, near: boolean) => {
      const v = ships.waters?.get(id);
      const seen = ships.state?.sights[id];
      if (v && !out.has(id)) out.set(id, { id, x: v.x * step, y: v.y * step, secs: near && ship ? stepTo(ship, id) : null, rough: near && v.kind > max, sight: seen?.k ?? null, lv: seen?.lv ?? null, bold: willAttack(id, seen) });
    };
    if (ship && free) for (const id of firstWaters(ship)) put(id, true);
    for (const id of Object.keys(ships.state?.sights ?? {})) put(Number(id), false);
    return [...out.values()];
  });
  const sx = (x: number) => (x - cam.x) * cam.z + w / 2, sy = (y: number) => (y - cam.y) * cam.z + h / 2;
  const size = $derived(Math.max(44, Math.min(104, 110 * cam.z ** 0.7)));
  const left = $derived.by(() => {
    if (!ship || ship.state !== 'sailing' || !ship.from) return false;
    return (ships.waters?.get(ship.to_water ?? -1)?.x ?? 0) < ship.from[0];
  });
  // ---- the ships of other players ----
  $effect(() => watchSails());
  const small = $derived(size * 0.72);
  /** Ships that lie in the same water lie around each other, not on top of each other. */
  const others = $derived.by(() => {
    const n = new Map<number, number>(), here = ship && ship.state !== 'sailing' ? ship.water : null;
    return [...sails.all].sort((a, b) => a.id - b.id).flatMap((s) => {
      const p = sailAt(s, now);
      if (!p) return [];
      let dx = 0, dy = 0;
      if (s.state !== 'sailing') { const i = n.get(s.at) ?? (s.at === here ? 1 : 0); n.set(s.at, i + 1); if (i) { const a = i * 2.4 - 1.9; dx = Math.cos(a) * size * 0.85; dy = Math.sin(a) * size * 0.6; } }
      return [{ s, x: p.x * step, y: p.y * step, dx, dy, left: s.state === 'sailing' && !!s.from && (ships.waters?.get(s.to_water ?? -1)?.x ?? 0) < s.from[0] }];
    });
  });
</script>

{#if cam.z > 0.13}
  {#each marks as m (m.id)}
    {@const x = sx(m.x)}
    {@const y = sy(m.y)}
    {#if x > -60 && y > -40 && x < w + 60 && y < h + 40 && m.id !== ship?.water}
      <button class="mark" class:on={chart.pick === m.id} class:rough={m.rough} class:foe={m.bold} style="transform:translate(-50%,-50%) translate({x.toFixed(1)}px,{y.toFixed(1)}px)" onclick={(e) => { e.stopPropagation(); onpick(m.id); }}
        title="{waterName(m.id)}{m.sight ? `: ${SIGHT[m.sight].name}` : ''}">
        {#if m.sight}<span class="ic" aria-hidden="true">{SIGHT[m.sight].icon}</span>{/if}{#if m.lv}<span class="t">lv {m.lv}</span>{/if}
        {#if m.rough}<span class="t">too rough</span>{:else if m.secs != null}<span class="t" class:far={!!m.lv}>{fmtDur(Math.round(m.secs / 60) * 60)}</span>{/if}
        <span class="sr">{waterName(m.id)}</span>
      </button>
    {/if}
  {/each}
{/if}
{#if cam.z > 0.13}
  {#each others as o (o.s.id)}
    {@const x = sx(o.x) + o.dx}
    {@const y = sy(o.y) + o.dy}
    {#if x > -60 && y > -60 && x < w + 60 && y < h + 60}
      <button class="sail" class:left={o.left} style="width:{small}px;transform:translate(-50%,-72%) translate({x.toFixed(1)}px,{y.toFixed(1)}px)" onclick={(e) => { e.stopPropagation(); onpick(o.s.at); }} title="{o.s.name}: {o.s.captain}, lv {o.s.level}">
        <span class="rock"><ShipArt hull={o.s.hull} build={o.s.build} parts={o.s.parts} width={small} crew={0} guns={6} bare /></span>
        <span class="who" class:bad={o.s.wanted}>{o.s.wanted ? '⚠ ' : ''}{o.s.captain}{' '}{o.s.level}</span></button>
    {/if}
  {/each}
{/if}
{#if ship && at}
  <span class="boat" class:left class:under={ship.state === 'sailing'} style="width:{size}px;transform:translate(-50%,-82%) translate({sx(at.x * step).toFixed(1)}px,{sy(at.y * step).toFixed(1)}px)"><span class="rock"><ShipArt hull={ship.hull} build={ship.build} parts={ship.parts} width={size} whole={ship.hp / Math.max(1, ship.spec.hp)} crew={0} guns={ship.guns?.n} bare /></span></span>
{/if}

<style>
  .mark { position: absolute; left: 0; top: 0; display: inline-flex; align-items: center; gap: 0.25rem; min-height: 30px; padding: 0.1rem 0.5rem; border-radius: 999px; white-space: nowrap; font-size: max(0.78rem, var(--fs-min));
    background: rgba(18, 30, 34, 0.86); border: 1px solid rgba(214, 236, 230, 0.45); color: #eef6f1; box-shadow: 0 2px 8px rgba(0, 0, 0, 0.45); }
  .mark:hover, .mark.on { border-color: #ffd36b; }
  .mark.on { background: rgba(70, 54, 18, 0.92); }
  .mark.rough { opacity: 0.75; border-color: rgba(220, 120, 90, 0.6); color: #f0b7a2; }
  .mark.foe { border-color: #e06a4a; background: rgba(66, 22, 16, 0.92); }
  .t.far { opacity: 0.75; }
  .ic { font-size: 1.05rem; line-height: 1; }
  .sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
  .boat { position: absolute; left: 0; top: 0; pointer-events: none; filter: drop-shadow(0 3px 5px rgba(0, 0, 0, 0.55)); }
  .sail { position: absolute; left: 0; top: 0; min-height: 0; padding: 0; border: 0; background: none; box-shadow: none; line-height: 1; filter: drop-shadow(0 3px 5px rgba(0, 0, 0, 0.55)); }
  .who { position: absolute; left: 50%; top: 86%; transform: translateX(-50%); padding: 0.05rem 0.45rem; border-radius: 999px; background: rgba(12, 20, 24, 0.78); color: #eef6f1; font-size: max(0.74rem, var(--fs-min)); white-space: nowrap; }
  .sail:hover .who, .sail:focus-visible .who { outline: 1px solid #ffd36b; }
  .who.bad { color: #ffb9a4; }
  .rock { display: block; transform-origin: 50% 82%; }
  .left .rock { transform: scaleX(-1); }
  @media (hover: hover) and (prefers-reduced-motion: no-preference) {
    .under:not(.left) .rock { animation: rock 3.6s ease-in-out infinite; }
    .under.left .rock { animation: rockl 3.6s ease-in-out infinite; }
  }
  @keyframes rock { 0%, 100% { transform: rotate(-2deg); } 50% { transform: rotate(2.4deg); } }
  @keyframes rockl { 0%, 100% { transform: scaleX(-1) rotate(-2deg); } 50% { transform: scaleX(-1) rotate(2.4deg); } }
</style>
