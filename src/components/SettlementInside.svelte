<script lang="ts">
  // v0.16.6: a guild building seen from inside. v0.43.0: first what can be done with it (SettlementActs), then what it is: the drawing with its parts named and what it does for its land, behind one line.
  import { untrack } from 'svelte';
  import { inkOn } from '../lib/ink';
  import { plotOutline, type PlotInfo } from '../lib/plots';
  import { FOOD_STATE, freshSettlements, resting, settle, typeOf } from '../lib/settlement.svelte';
  import { __t, fmtDur, trData } from '../lib/i18n/index.svelte';
  import { serverNow } from '../lib/game.svelte';
  import { num } from '../lib/num';
  import { wardInfo } from '../lib/areas';
  import { city } from '../lib/city.svelte';
  import CityWards from './CityWards.svelte';
  import Fold from './Fold.svelte';
  import Granary from './Granary.svelte';
  import SettlementActs from './SettlementActs.svelte';
  import SettlementArt from './SettlementArt.svelte';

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
  $effect(() => { void id; untrack(freshSettlements); });
  const left = (iso: string | null) => (iso ? fmtDur(Math.ceil((new Date(iso).getTime() - serverNow()) / 60000) * 60) : '');
  const fed = $derived(eco?.state ? FOOD_STATE[eco.state] : null);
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
    return out;
  });
</script>

{#if s && t && info}
  <div class="inside" style="--g:{s.color};--gi:{inkOn(s.color)}">
    <div class="head">
      <span class="ticon" aria-hidden="true">{t.icon}</span>
      <div class="who"><strong>{s.name}</strong> <span class="tag">{s.guild_tag}</span><span class="small muted">{t.name} · level {s.level ?? 1}{t.kind === 'strategic' ? ' · strategic point' : ''}{#if here}{' '}· <span class="good">you are here</span>{/if}</span></div>
    </div>
    {#if s.raided_now}<p class="small bad">Under attack right now.</p>
    {:else if resting(s)}<p class="small warn">{t.kind === 'strategic' ? 'Burned' : 'Plundered'}, recovering for {left(s.rest_until)}. It gives its land nothing for now.</p>{/if}
    <SettlementActs {s} main>
      <Fold id="stl-about" plain title="About the building" note={t.name}>
        <!-- v0.34.3: a city's sections are buttons here too. -->
        <div class="pic" bind:clientWidth={w}>
        <svg viewBox="-100 -84 200 168" role="group" aria-label="{s.name}, a {t.name} of level {s.level ?? 1}, seen from above">
          <rect x="-100" y="-84" width="200" height="168" class="land" />
          <SettlementArt {info} {poly} {R} detail />
          {#if s.type === 'city' && s.zone && onpick}<CityWards id={s.id} zone={s.zone} {poly} {R} k={200 / (w || 360)} spots={city.spots} {onpick} />{/if}
        </svg>
        </div>
        <p class="small muted blurb">{t.blurb} The building grows on the map as its level rises.</p>
        <ul class="does small">
          {#each does as line}<li>{line}</li>{/each}
        </ul>
      </Fold>
      {#if eco}
        <Fold id="stl-land" plain title="The land and its food" note={fed ? `${fed.icon} ${fed.label}` : ''}>
          <p class="small muted blurb">👥 {num(eco.population)}/{num(eco.housing)} people · 🌾 {num(eco.food)} food · ⚖ {eco.stability} stability</p>
          <Granary {eco} {here} />
        </Fold>
      {/if}
    </SettlementActs>
  </div>
{/if}

<style>
  .inside { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-2); border: 1px solid var(--line); border-left: 3px solid var(--g); border-radius: var(--r-2); padding: var(--s-2) var(--s-3); background: rgba(0, 0, 0, 0.18); }
  .inside p { margin: 0; }
  .head { display: flex; gap: var(--s-2); align-items: center; }
  .ticon { flex: none; font-size: var(--fs-6); }
  .who { min-width: 0; line-height: 1.3; overflow-wrap: anywhere; }
  .who strong { font-size: var(--fs-5); }
  .who .muted { display: block; }
  .tag { background: var(--g); color: var(--gi); border-radius: var(--r-1); padding: 0 0.35rem; font-size: var(--fs-1); font-weight: 700; }
  .warn { color: var(--accent); }
  .bad { color: var(--bad-text); }
  .pic { max-width: 30rem; }
  svg { width: 100%; height: auto; display: block; border-radius: var(--r-2); }
  .land { fill: #d9c99a; }
  .does { list-style: none; margin: 0; padding: 0; display: grid; gap: 0.1rem; }
</style>
