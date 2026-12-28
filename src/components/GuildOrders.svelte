<script lang="ts">
  // v0.25.5: the guild order board (Work Orders and Supply Contracts).
  import Info from './Info.svelte';
  import { game } from '../lib/game.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import { PROF_LABEL, tierName } from '../lib/types';
  import {
    cancelOrder, fillOrder, loadOrders, orderCatalog, orders, ORDER_PROFS, postOrder, type OrderChoice,
  } from '../lib/orders.svelte';

  $effect(() => {
    void game.me?.character.location;
    void loadOrders();
  });
  const s = $derived(orders.state);
  let open = $state(false);
  let prof = $state('smithing');
  let choices = $state<OrderChoice[]>([]);
  let filter = $state('');
  let what = $state('');
  let qty = $state(1);
  let gold = $state(0);
  let fillQty = $state<Record<number, number>>({});
  $effect(() => {
    const p = prof;
    if (!open) return;
    void orderCatalog(p).then((c) => {
      if (p === prof) {
        choices = c;
        what = '';
      }
    });
  });
  const shown = $derived(choices.filter((c) => !filter || trData(c.name).toLowerCase().includes(filter.toLowerCase())).slice(0, 200));
  const mineGold = $derived(game.me?.character.gold ?? 0);
  async function post() {
    if (await postOrder(prof, what, Math.floor(qty), Math.floor(gold))) {
      open = false;
      qty = 1;
      gold = 0;
    }
  }
</script>

{#if s?.guild}
  <div class="panel stack">
    <div class="spread"><h3>Guild orders<Info>Order gear, potions, dishes or materials from your guild's specialists. The gold is put aside when you post; a specialist with Work Orders or Supply Contracts in that profession's charter fills the order by parcel to the post where you posted it, and is paid for each piece. What the specialist made or gathered with their own hands also teaches them the craft, each piece once.</Info></h3>
      <button class="small" onclick={() => (open = !open)}>{open ? 'Close' : 'Post an order'}</button></div>
    {#if open}
      <div class="form stack">
        {#if !s.at_post}<p class="small warn">Post orders at a post in a city or village: the parcels wait there.</p>{/if}
        <div class="row">
          <label class="small">Profession
            <select bind:value={prof}>{#each ORDER_PROFS as p (p)}<option value={p}>{PROF_LABEL[p] ?? p}</option>{/each}</select></label>
          <label class="small">Find <input type="text" bind:value={filter} placeholder={__t('name')} /></label>
        </div>
        <select bind:value={what} size="6" aria-label="What to order">
          {#each shown as c (c.what)}<option value={c.what}>{trData(c.name)} · {tierName(c.tier)}</option>{/each}
        </select>
        {#if !choices.length}<p class="small muted">Nothing to order from this profession yet.</p>{/if}
        <div class="row">
          <label class="small">How many <input type="number" min="1" max="999" bind:value={qty} /></label>
          <label class="small">Gold for all <input type="number" min="0" bind:value={gold} /></label>
          <button class="primary small" disabled={game.busy || !what || !s.at_post || qty < 1 || gold < 0 || gold > mineGold} onclick={post}>Post</button>
        </div>
      </div>
    {/if}
    {#if !(s.orders ?? []).length}
      <p class="small muted">No open orders.</p>
    {/if}
    {#each s.orders ?? [] as o (o.id)}
      {@const left = o.qty - o.filled}
      {@const canFill = !!s.can_fill?.[o.prof] && o.poster !== s.me}
      <div class="item">
        <div class="grow">
          <strong>{trData(o.what_name)}</strong> <span class="muted small">× {left}{o.filled ? ` (${o.filled}/${o.qty})` : ''}</span>
          <div class="muted small">{PROF_LABEL[o.prof] ?? o.prof} · {o.poster_name} · {num(o.gold)} gold · {o.post_name ?? o.post}</div>
          {#if canFill}<div class="small">{__t('You have {0}', [o.have])}</div>{/if}
        </div>
        {#if o.poster === s.me}
          <button class="small" disabled={game.busy} onclick={() => cancelOrder(o.id)}>Call off</button>
        {:else if canFill}
          <input type="number" min="1" max={left} bind:value={fillQty[o.id]} placeholder={String(Math.min(left, Math.max(1, o.have)))} aria-label="How many to send" />
          <button class="small" disabled={game.busy || !s.at_post || o.have < 1}
            onclick={() => fillOrder(o.id, Math.floor(fillQty[o.id] || Math.min(left, o.have)))}>Fill</button>
        {/if}
      </div>
    {/each}
    {#if Object.keys(s.can_fill ?? {}).length && !s.at_post}<p class="small muted">Hand orders in at a post in a city or village.</p>{/if}
  </div>
{/if}

<style>
  .form { border: 1px solid var(--line); border-radius: 8px; padding: 0.5rem; }
  .form select[size] { width: 100%; }
  .item input[type='number'] { width: 4.5rem; }
  .warn { color: var(--accent); }
  button.small { min-height: var(--h-2); padding: 0.3rem 0.6rem; font-size: var(--fs-2); }
  @media (pointer: coarse) { button.small { min-height: var(--h-3); } }
</style>
