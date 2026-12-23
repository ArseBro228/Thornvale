<script lang="ts">
  // v0.36.4 (from Workshop.svelte): the rarity to aim for, how many to make, and the two buttons.
  import { craft, game } from '../lib/game.svelte';
  import { trData } from '../lib/i18n/index.svelte';
  import { aimChoices, aimCost, aimP, bagBound, baseRar, canAim, bench, canMake, dur, failP, maxOf, missP, pct as pc, resBound, secsOf } from '../lib/bench.svelte';
  import { rarityName, type Recipe } from '../lib/types';
  let { r, aim, onaim, temper = null, heart = null, shape = null, name = null, working, blocked = null }: {
    r: Recipe; aim: string; onaim: (a: string) => void; temper?: string | null; heart?: string | null; /** v0.38.0: the shape it is made in, and what it is called then. */ shape?: string | null; name?: string | null; /** A job is running. */ working: boolean; /** Why nothing can be made, when it is not the materials. */ blocked?: string | null;
  } = $props();
  const n = $derived(canMake(r, aim, temper, heart));
  const cap = $derived(blocked ? 0 : maxOf(r, aim, temper, heart));
  let want = $state(1);
  $effect(() => { if (bench.order?.recipe === r.id) want = bench.order.n; });   // v0.37.1: as many as the town order still needs
  const q = $derived(Math.max(1, Math.min(Math.max(1, cap), want)));
  const rName = $derived(name ?? (r.out_kind === 'consumable' ? trData(r.name, 'Consumable') : r.name));
</script>

<div class="acts">
  {#if canAim(r)}
    <label class="qty small" title="Aim for a rarity above the pattern's own. The higher you aim, the more pieces fail and the more materials and gold each piece takes; a piece that comes out can still be rarer than the aim.">Rarity
      <select value={aim} disabled={working} onchange={(e) => onaim((e.currentTarget as HTMLSelectElement).value)} aria-label="Rarity to aim for with {rName}">
        <option value="">As it comes ({rarityName(baseRar(r))}+)</option>
        {#each aimChoices(r) as a (a)}<option value={a}>{rarityName(a)} · {pc((1 - failP(r)) * aimP(r, a))} comes out · ×{aimCost(r, a)} cost</option>{/each}
      </select>
    </label>
  {/if}
  <label class="qty small" title="How many to make in one job">×
    <input type="number" inputmode="numeric" min="1" max={Math.max(1, cap)} value={q} disabled={working || cap < 1}
      oninput={(e) => { const v = +(e.currentTarget as HTMLInputElement).value; want = Number.isFinite(v) ? Math.max(1, Math.floor(v)) : 1; }}
      onchange={(e) => ((e.currentTarget as HTMLInputElement).value = String(q))} aria-label="Quantity of {rName}" />
  </label>
  <button class="primary" disabled={game.busy || cap < 1 || working} title={blocked ?? `${q} ${q === 1 ? 'piece' : 'pieces'} · about ${dur(secsOf(r) * q)}`} onclick={() => craft(r.id, q, aim || null, temper, heart, shape)}>{missP(r, aim) > 0 ? 'Attempt' : 'Craft'}</button>
  <button disabled={game.busy || cap < 1 || working} title={blocked ?? (cap < 1 ? (n > 0 ? 'No room for what this makes' : 'You lack the materials') : `Everything your materials, gold${bagBound(r) ? ' and bag space' : ''}${resBound(r, aim) ? ' and Resource Bag room' : ''} allow: ${cap.toLocaleString()} · about ${dur(secsOf(r) * cap)}`)} onclick={() => craft(r.id, cap, aim || null, temper, heart, shape)}>Craft max{cap > 0 ? ` (${cap.toLocaleString()})` : ''}</button>
</div>

<style>
  .acts { display: flex; gap: 0.4rem; align-items: center; flex-wrap: wrap; }
  .qty { display: inline-flex; align-items: center; gap: 0.2rem; }
  .qty select { max-width: 16rem; padding: 0.3rem 0.35rem; }
  .qty input { width: 4.2rem; padding: 0.3rem 0.35rem; text-align: right; }
</style>
