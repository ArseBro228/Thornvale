<script lang="ts">
  // v0.21.9: a land's granary: how the land eats, what is in store, and handing food over.
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { cooking, dishName, loadLarder } from '../lib/cooking.svelte';
  import { deliverFood, FOOD_STATE, settlementsIn, type LandEconomy } from '../lib/settlement.svelte';
  import { trData } from '../lib/i18n/index.svelte';

  let { eco = null, here = false }: { eco?: LandEconomy | null; here?: boolean } = $props();

  onMount(() => { if (here && !cooking.larder) void loadLarder(); });

  const st = $derived(eco?.state ? FOOD_STATE[eco.state] : null);
  const store = $derived((eco?.granary ?? []).slice(0, 8));
  // Only guild cities have a Grocer whose prices follow the land.
  const hasCity = $derived(!!eco && settlementsIn(eco.region).some((x) => x.type === 'city'));
  const resName = (id: string) => trData(game.resources[id]?.name ?? id);
  const busy = $derived(game.busy || !!game.me?.character.action || !!game.me?.battle);

  // What the hero can hand over: ingredients that feed someone, and Larder dishes.
  const food = $derived([
    ...Object.entries(game.me?.resources ?? {})
      .filter(([id, q]) => (q as number) > 0 && (game.ingredients[id]?.nourish ?? 0) > 0)
      .map(([id, q]) => ({ key: `r:${id}`, name: resName(id), qty: q as number, res: id, dish: undefined as number | undefined, value: game.resources[id]?.value ?? 0 }))
      .sort((a, b) => b.value - a.value),
    ...(cooking.larder?.dishes ?? []).filter((d) => (d.qty ?? 0) > 0)
      .map((d) => ({ key: `d:${d.id}`, name: `🍲 ${dishName(d)}`, qty: d.qty ?? 0, res: undefined as string | undefined, dish: d.id, value: 0 })),
  ]);
  let pick = $state('');
  let qty = $state(1);
  const item = $derived(food.find((f) => f.key === pick) ?? null);
  $effect(() => { if (item && qty > item.qty) qty = item.qty; });
  async function give() {
    if (!item) return;
    const r = await deliverFood({ res: item.res, dish: item.dish }, qty);
    if (r && item.dish) void loadLarder();
  }
  // No granary here (a front land without settlements): the army takes everything for the supply contract.
  const room = $derived(eco ? Math.max(0, Math.floor((eco.cap ?? 0) - eco.food)) : Infinity);
</script>

<div class="granary small">
  {#if st}
    <div title={st.blurb}><strong>{st.icon} {st.label}</strong> <span class="muted">· {st.blurb}</span></div>
  {/if}
  {#if eco}
  <div class="muted">
    Granary {eco.food.toLocaleString()}{eco.cap ? ` / ${Math.round(eco.cap).toLocaleString()}` : ''} food
    {#if eco.pay}· pays {Math.round(eco.pay * 100)}% of an ingredient's value for deliveries{/if}
    {#if hasCity && eco.price && eco.price !== 1}· Grocer prices ×{eco.price}{/if}
  </div>
  {#if store.length}
    <div class="muted">In store: {store.map((g) => `${g.qty.toLocaleString()} ${resName(g.id)}`).join(', ')}</div>
  {/if}
  {/if}
  {#if here}
    {#if food.length}
      <div class="row">
        <select bind:value={pick} aria-label="Food to deliver">
          <option value="">Deliver food…</option>
          {#each food as f (f.key)}<option value={f.key}>{f.name} ({f.qty})</option>{/each}
        </select>
        {#if item}
          <input type="number" min="1" max={item.qty} bind:value={qty} style="width:4.5rem" aria-label="How many" />
          <button class="small primary" disabled={busy || qty < 1} onclick={give}>🌾 Deliver</button>
        {/if}
      </div>
      {#if room <= 0}<div class="muted">The granary is full. Only a supply contract for this land still takes food.</div>{/if}
    {:else}
      <div class="muted">Bring ingredients or cooked dishes here to fill the granary: the hungrier the land, the better it pays.</div>
    {/if}
  {/if}
</div>

<style>
  .granary { display: flex; flex-direction: column; gap: 0.25rem; margin: 0.35rem 0; }
  .row { display: flex; gap: 0.4rem; align-items: center; flex-wrap: wrap; }
  select { max-width: 100%; }
</style>
