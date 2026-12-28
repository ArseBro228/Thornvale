<script lang="ts">
  // v0.16.6: a guild building seen from inside: the same drawing as on the map, large and with its
  // parts named, and what it is doing for its land right now.
  import { game } from '../lib/game.svelte';
  import { inkOn } from '../lib/ink';
  import { plotOutline, type PlotInfo } from '../lib/plots';
  import { maxSoldiers, resting, settle, typeOf } from '../lib/settlement.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { wardInfo } from '../lib/areas';
  import { city } from '../lib/city.svelte';
  import CityWards from './CityWards.svelte';
  import SettlementArt from './SettlementArt.svelte';
  import Granary from './Granary.svelte';

  let { id, here = false, onpick }: { id: number; here?: boolean; onpick?: (key: string) => void } = $props();
  /** Width of the drawing on the screen (200 units). */
  let w = $state(360);
  const s = $derived(settle.data?.settlements.find((x) => x.id === id) ?? null);
  const t = $derived(s ? typeOf(s.type) : undefined);
  const R = 74;
  const poly = $derived(s ? plotOutline(s.type, R, s.id * 7919 + 17) : []);
  const info = $derived<PlotInfo | null>(
    s ? { id: s.id, type: s.type, level: s.level ?? 1, color: s.color, soldiers: s.soldiers, upgrades: s.upgrades, resting: resting(s), wards: s.type === 'city' ? wardInfo(s.zone, city.spots) : undefined } : null,
  );
  const eco = $derived(s ? (settle.data?.lands?.[s.region] ?? null) : null);
  const goods = $derived(Object.entries(s?.res_stash ?? {}).filter(([, n]) => n >= 1));
  const resName = (k: string) => game.resources[k]?.name ?? k;
  /** What this building does, in plain lines. */
  const does = $derived.by(() => {
    if (!s || !t) return [];
    const n = s.numbers, out: string[] = [];
    if (n?.housing) out.push(`🏠 Houses ${n.housing} people`);
    if (n?.food) out.push(`🌾 Grows ${n.food} food an hour`);
    if (n?.res && t.res_kind) out.push(`📦 Makes ${n.res} ${trData(t.res_kind, 'Resource')} an hour`);
    if (n?.workers) out.push(`⚒ Gives work to ${n.workers}`);
    if (s.gold_hour) out.push(`🪙 Earns ${s.gold_hour} gold an hour`);
    if (s.gold_hour && s.pop_mult != null) out.push(`👥 ${s.residents ?? 0} residents: gold ×${s.pop_mult} (×1, +1 per 6 residents)`);
    if (n?.stability) out.push(`⚖ +${n.stability} stability`);
    if (n?.castle) out.push(`🏰 +${Math.round(n.castle * 100)}% garrison HP in the whole land`);
    if (n?.tower) out.push(`🏹 +${Math.round(n.tower * 100)}% garrison damage in the whole land`);
    out.push(`🛡 Garrison ${s.soldiers}/${maxSoldiers(s)} soldiers`);
    return out;
  });
</script>

{#if s && t && info}
  <div class="inside" style="--g:{s.color};--gi:{inkOn(s.color)}">
    <div class="spread head">
      <span><span class="ticon">{t.icon}</span> <strong>{t.name}</strong> <span class="muted small">level {s.level ?? 1}</span></span>
      <span class="tag">{s.guild_tag}</span>
    </div>
    <!-- v0.34.3: a city's sections are buttons here too. -->
    <div bind:clientWidth={w}>
    <svg viewBox="-100 -84 200 168" role="group" aria-label="{s.name}, a {t.name} of level {s.level ?? 1}, seen from above">
      <rect x="-100" y="-84" width="200" height="168" class="land" />
      <SettlementArt {info} {poly} {R} detail />
      {#if s.type === 'city' && s.zone && onpick}<CityWards id={s.id} zone={s.zone} {poly} {R} k={200 / (w || 360)} spots={city.spots} {onpick} />{/if}
    </svg>
    </div>
    <p class="small muted blurb">{t.blurb}</p>
    <ul class="does small">
      {#each does as line}<li>{line}</li>{/each}
      {#if goods.length}<li>📦 In storage: {goods.map(([k, n]) => `${n} ${resName(k)}`).join(', ')}</li>{/if}
      {#if eco}<li class="muted">The land: 👥 {eco.population}/{eco.housing} people · 🌾 {eco.food} food · ⚖ {eco.stability} stability</li>{/if}
    </ul>
    {#if eco}<Granary {eco} {here} />{/if}
    {#if resting(s)}<p class="small warn">{t.kind === 'strategic' ? 'Burned' : 'Plundered'} in a raid: it is recovering and gives its land nothing for now.</p>{/if}
    {#if !here}<p class="small muted">Walk here to collect, upgrade or raid it. The building grows on the map as its level rises.</p>{/if}
  </div>
{/if}

<style>
  .inside { border: 1px solid var(--border, #3a3226); border-left: 3px solid var(--g); border-radius: 8px; padding: 0.5rem 0.6rem; background: rgba(0, 0, 0, 0.18); }
  .head { margin-bottom: 0.35rem; }
  .ticon { font-size: 1.15rem; }
  .tag { background: var(--g); color: var(--gi); border-radius: 4px; padding: 0 0.35rem; font-size: max(0.75rem, var(--fs-min)); font-weight: 700; }
  svg { width: 100%; height: auto; display: block; border-radius: 6px; }
  .land { fill: #d9c99a; }
  .blurb { margin: 0.4rem 0 0.2rem; }
  .does { list-style: none; margin: 0.2rem 0 0; padding: 0; display: grid; gap: 0.1rem; }
</style>
