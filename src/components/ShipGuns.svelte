<script lang="ts">
  // "Battles at Sea": guns for a ship in the shipyard: what kind, and cast from what. How hard they hit at each distance is drawn beside the guns it has now.
  // v0.43.0: only the metals you have, the others behind "Show all"; price, reason and button stay at the lower edge.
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
  import { goldShort } from '../lib/held';
  import { num } from '../lib/num';
  import { tierName } from '../lib/types';
  import { bestOwned, shownFirst } from '../lib/yard';
  import Why from './Why.svelte';

  let { ship, hull, have, gold, main = true }: { ship: Ship; hull: ShipHull; /** how much of a material the hero can bring */ have: (res: string) => number; gold: number; /** no other job of the yard has the gold button */ main?: boolean } = $props();
  const cat = $derived(ships.catalog!);
  let kind = $state(''), metal = $state(''), every = $state(false);
  const k = $derived(cat.guns.find((g) => g.id === (kind || ship.guns?.kind)) ?? cat.guns[0]);
  const n = $derived(gunCount(hull, k)), bars = $derived(Math.ceil(n * (cat.tune.ship_gun_bars ?? 3)));
  const m = $derived(cat.gun_natures.find((x) => x.id === (metal || bestOwned(cat.gun_natures, have, bars, ship.guns?.metal))) ?? cat.gun_natures[0]);
  const cost = $derived(Math.ceil(hull.gold * (cat.tune.ship_gun_gold ?? 0.1)));
  const blow = $derived(gunBlow(hull, k, m.pow));
  const same = $derived(ship.guns?.kind === k.id && ship.guns.metal === m.id);
  const back = $derived(ship.guns ? Math.floor((ship.guns.n * (cat.tune.ship_gun_bars ?? 3)) / 2) : 0);
  const mine = $derived(shownFirst(cat.gun_natures, have, m.id));
  const list = $derived((every ? cat.gun_natures : mine).map((x) => ({
    id: x.id, color: partColor(x.id), name: x.name, sub: `${tierName(x.tier)} · ${x.word}`, note: `${have(x.id).toLocaleString()} / ${bars}`, ok: have(x.id) >= bars, title: x.does,
  })));
  const at = $derived([0, 1, 2, 3].map((d) => ({ d, v: Math.round(blow * k.far[d]), was: ship.guns ? Math.round(ship.guns.blow * ship.guns.far[d]) : 0 })));
  const top = $derived(Math.max(1, ...at.flatMap((x) => [x.v, x.was])));
  const why = $derived(have(m.id) < bars ? __t('{0} more {1} needed.', [bars - have(m.id), m.name]) : gold < cost ? goldShort(cost) : null);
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
  <Swatches label="Metal of the guns" {list} value={m.id} onpick={(id) => (metal = id)} long />
  {#if !every && mine.length < cat.gun_natures.length}<button class="link small all" onclick={() => (every = true)}>Show all {cat.gun_natures.length} metals</button>{/if}
  <div class="pair">
    <ShipArt hull={ship.hull} build={ship.build} parts={ship.parts} guns={n} width={132} />
    <div class="small">
      <strong>A volley of all {n}</strong><Info label="Volleys"><p>How hard all guns together hit at each distance. How much of a ship that is depends on the level of the other side: better guns are for wilder waters.</p></Info>
      {#each at as x (x.d)}<div class="d"><span class="muted">{DIST[x.d]}</span><span class="track"><span style="width:{(100 * x.v) / top}%"></span>{#if x.was && !same}<i style="left:{(100 * x.was) / top}%"></i>{/if}</span><span class="v" class:good={!same && !!x.was && x.v > x.was} class:bad={!same && x.v < x.was}>{x.v}</span></div>{/each}
      {#if ship.guns && !same}<div class="muted">The line shows the guns it has now.</div>{/if}
    </div>
  </div>
  {#if same}<p class="small good">These are the guns it has.</p>
  {:else}<div class="pay">
    <span class="small"><span class:bad={gold < cost} class:good={gold >= cost}>{num(cost)} gold</span>, <span class:bad={have(m.id) < bars} class:good={have(m.id) >= bars}>{bars} × {m.name}</span> <span class="muted">({num(have(m.id))})</span></span>
    <Why text={why} end>{#snippet children(by)}<button class:primary={main && !why} disabled={game.busy || !!why} aria-describedby={by} onclick={() => void cast()}>Cast them</button>{/snippet}</Why></div>{/if}
</div>

<style>
  .guns { --gap: 0.45rem; }
  .guns p { margin: 0; }
  .picks { display: flex; flex-wrap: wrap; gap: 0.4rem; }
  .picks button { flex: 1 1 5rem; display: grid; justify-items: center; padding: 0.35rem 0.5rem; }
  .picks button.on { border-color: var(--accent); background: var(--chosen); }
  .all { min-height: var(--h-2); }
  /* The button stays in sight under the tiles. */
  .pay { position: sticky; bottom: 0; z-index: 2; display: flex; flex-wrap: wrap; gap: var(--s-1) var(--s-3); align-items: center; justify-content: space-between; padding: var(--s-2) 0; background: var(--panel); border-top: 1px solid var(--line); }
  .pay button { min-height: var(--h-3); }
  .pair { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 0.8rem; align-items: center; }
  .d { display: grid; grid-template-columns: 8.5em 1fr 3em; align-items: center; gap: 0.5rem; }
  .track { position: relative; height: 8px; border-radius: 4px; background: rgba(255, 255, 255, 0.09); }
  .track > span { display: block; height: 100%; border-radius: 4px; background: var(--accent); }
  .track i { position: absolute; top: -2px; width: 2px; height: 12px; background: var(--text); }
  .v { text-align: right; font-variant-numeric: tabular-nums; }
  @container (max-width: 26rem) { .pair { grid-template-columns: 1fr; justify-items: center; } .pair > div { width: 100%; } .d { grid-template-columns: 7.5em 1fr 2.6em; } }
</style>
