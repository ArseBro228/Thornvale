<script lang="ts">
  // v0.37.2: what a ship can do, in the words of the shipyard. `was`: the ship as it is now, when a part is about to change.
  import Info from './Info.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { ROUGH_NEED, type ShipSpec } from '../lib/ships';
  import { SEA_KIND } from '../lib/ships.svelte';

  let { spec, was = null, guns = null, hidden = 0 }: { spec: ShipSpec; was?: ShipSpec | null; /** null: nothing is said about them */ guns?: string | null; /** of the build: what the second hold saves */ hidden?: number } = $props();
  /** From the middle of one water to the middle of the next. */
  const STEP = 4.2;
  const mins = (s: ShipSpec) => Math.max(1, Math.round(STEP * s.pace));
  const rows = $derived([
    { t: __t('Hull'), v: spec.hp.toLocaleString(), d: was ? spec.hp - was.hp : 0 },
    { t: __t('From water to water'), v: __t('about {0} min', [mins(spec)]), d: was ? mins(was) - mins(spec) : 0, less: true },
    { t: __t('Hold'), v: spec.hold.toLocaleString(), d: was ? spec.hold - was.hold : 0 },
    { t: __t('On board'), v: `${plural(spec.heroes, 'hero', 'heroes')}, ${plural(spec.sailors, 'sailor', 'sailors')}`, d: was ? was.sailors - spec.sailors : 0, less: true },
  ]);
  const next = $derived(spec.water < 4 ? { kind: SEA_KIND[spec.water + 1], n: ROUGH_NEED[spec.water] } : null);
</script>

<dl class="stats small">
  {#each rows as r (r.t)}
    <dt>{r.t}</dt>
    <dd>{r.v}{#if r.d}{' '}<span class={r.d > 0 ? 'good' : 'bad'}>{(r.less ? r.d < 0 : r.d > 0) ? '+' : '−'}{Math.abs(r.d).toLocaleString()}</span>{/if}</dd>
  {/each}
  {#if guns}<dt>Guns</dt><dd>{guns}</dd>{/if}
  {#if hidden}<dt>Lost when beaten</dt><dd>{Math.round(25 * (1 - hidden))}% <span class="muted">(25%)</span></dd>{/if}
  <dt>Goes as far as<Info label="Rough water">
    <p>Near the coast the water is calm. The outer ocean, the dark water and the edge of the world get rougher and rougher, and a ship that cannot take a water does not sail there.</p>
    <p>A bigger hull, better planks and a deep build take rougher water: home waters any ship, the outer ocean from {ROUGH_NEED[1]}, the dark water from {ROUGH_NEED[2]}, the edge of the world from {ROUGH_NEED[3]}.</p>
  </Info></dt>
  <dd>{SEA_KIND[spec.water]} <span class="muted">({spec.rough}{next ? ` / ${next.n}` : ''})</span></dd>
</dl>

<style>
  .stats { display: grid; grid-template-columns: auto 1fr; gap: 0.15rem 0.8rem; margin: 0; }
  dt { color: var(--muted); }
  dd { margin: 0; text-align: right; }
</style>
