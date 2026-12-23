<script lang="ts">
  // "Battles at Sea": guns for a ship in the shipyard: what kind, and cast from what. How hard they hit at each distance is drawn beside the guns it has now.
  import Info from './Info.svelte';
  import ShipArt from './ShipArt.svelte';
  import Swatches from './Swatches.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game } from '../lib/game.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { DIST } from '../lib/seabattle.svelte';
  import { partColor } from '../lib/shipart';
  import { gunBlow, gunCount, type ShipHull } from '../lib/ships';
  import { armShip, ships, type Ship } from '../lib/ships.svelte';
  import { tierName } from '../lib/types';

  let { ship, hull, have, gold }: { ship: Ship; hull: ShipHull; /** how much of a material the hero can bring */ have: (res: string) => number; gold: number } = $props();
  const cat = $derived(ships.catalog!);
  let kind = $state(''), metal = $state(''), owned = $state(false);
  const k = $derived(cat.guns.find((g) => g.id === (kind || ship.guns?.kind)) ?? cat.guns[0]);
  const m = $derived(cat.gun_natures.find((n) => n.id === (metal || ship.guns?.metal)) ?? cat.gun_natures[0]);
  const n = $derived(gunCount(hull, k)), bars = $derived(Math.ceil(n * (cat.tune.ship_gun_bars ?? 3))), cost = $derived(Math.ceil(hull.gold * (cat.tune.ship_gun_gold ?? 0.1)));
  const blow = $derived(gunBlow(hull, k, m.pow));
  const same = $derived(ship.guns?.kind === k.id && ship.guns.metal === m.id);
  const back = $derived(ship.guns ? Math.floor((ship.guns.n * (cat.tune.ship_gun_bars ?? 3)) / 2) : 0);
  const enough = $derived(cat.gun_natures.filter((x) => have(x.id) >= bars));
  const list = $derived((owned && enough.length ? cat.gun_natures.filter((x) => have(x.id) >= bars || x.id === m.id) : cat.gun_natures).map((x) => ({
    id: x.id, color: partColor(x.id), name: x.name, sub: `${tierName(x.tier)} · ${x.word}`, note: `${have(x.id).toLocaleString()} / ${bars}`, ok: have(x.id) >= bars, title: x.does,
  })));
  const at = $derived([0, 1, 2, 3].map((d) => ({ d, v: Math.round(blow * k.far[d]), was: ship.guns ? Math.round(ship.guns.blow * ship.guns.far[d]) : 0 })));
  const top = $derived(Math.max(1, ...at.flatMap((x) => [x.v, x.was])));
  const short = $derived(gold < cost || have(m.id) < bars);
  async function cast() {
    if (ship.guns && !(await confirm(__t('Cast new guns for {0}? The old ones are melted down, and you get {1} × {2} back.', [ship.name, back, game.resources[ship.guns.metal]?.name ?? ''])))) return;
    await armShip(ship.id, k.id, m.id);
    kind = metal = '';
  }
</script>

<div class="stack guns">
  <div class="picks" role="group" aria-label="Guns">
    {#each cat.guns as g (g.id)}<button class:on={k.id === g.id} aria-pressed={k.id === g.id} onclick={() => (kind = g.id)}><strong>{g.name}</strong><span class="small muted">{gunCount(hull, g)} of them</span></button>{/each}
  </div>
  <p class="small">{k.blurb}</p>
  <p class="small"><strong>{bars} × {m.name}</strong>. {m.word}: {m.does} <span class="muted">A better tier hits harder, and every metal has its own nature.</span></p>
  {#if enough.length && enough.length < cat.gun_natures.length}<label class="small own"><input type="checkbox" bind:checked={owned} /> Only what I have enough of ({enough.length})</label>{/if}
  <Swatches label="Metal of the guns" {list} value={m.id} onpick={(id) => (metal = id)} long />
  <div class="pair">
    <ShipArt hull={ship.hull} build={ship.build} parts={ship.parts} guns={n} width={132} />
    <div class="small">
      <strong>A volley of all {n}</strong><Info label="Volleys"><p>How hard all guns together hit at each distance. How much of a ship that is depends on the level of the other side: better guns are for wilder waters.</p></Info>
      {#each at as x (x.d)}<div class="d"><span class="muted">{DIST[x.d]}</span><span class="track"><span style="width:{(100 * x.v) / top}%"></span>{#if x.was && !same}<i style="left:{(100 * x.was) / top}%"></i>{/if}</span><span class="v" class:good={!same && !!x.was && x.v > x.was} class:bad={!same && x.v < x.was}>{x.v}</span></div>{/each}
      {#if ship.guns && !same}<div class="muted">The line shows the guns it has now.</div>{/if}
    </div>
  </div>
  {#if same}<p class="small good">These are the guns it has.</p>
  {:else}<div class="row"><button class="primary" disabled={game.busy || short} onclick={() => void cast()}>Cast them</button>
    <span class="small"><span class:bad={gold < cost}>{cost.toLocaleString()} gold</span>, <span class:bad={have(m.id) < bars}>{bars} × {m.name}</span></span></div>{/if}
</div>

<style>
  .guns { --gap: 0.45rem; }
  .guns p { margin: 0; }
  .picks { display: flex; flex-wrap: wrap; gap: 0.4rem; }
  .picks button { flex: 1 1 5rem; display: grid; justify-items: center; padding: 0.35rem 0.5rem; }
  .picks button.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 14%, var(--panel)); }
  .own { display: flex; align-items: center; gap: 0.4rem; }
  .pair { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 0.8rem; align-items: center; }
  .d { display: grid; grid-template-columns: 8.5em 1fr 3em; align-items: center; gap: 0.5rem; }
  .track { position: relative; height: 8px; border-radius: 4px; background: rgba(255, 255, 255, 0.09); }
  .track > span { display: block; height: 100%; border-radius: 4px; background: var(--accent); }
  .track i { position: absolute; top: -2px; width: 2px; height: 12px; background: var(--text); }
  .v { text-align: right; font-variant-numeric: tabular-nums; }
  @container (max-width: 26rem) { .pair { grid-template-columns: 1fr; justify-items: center; } .pair > div { width: 100%; } .d { grid-template-columns: 7.5em 1fr 2.6em; } }
</style>
