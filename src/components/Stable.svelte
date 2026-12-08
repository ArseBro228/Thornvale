<script lang="ts">
  import { onMount } from 'svelte';
  import { game } from '../lib/game.svelte';
  import { buyMount, city, loadMounts } from '../lib/city.svelte';
  import type { Mount } from '../lib/types';

  onMount(() => void loadMounts());

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const gold = $derived(c.gold);
  const riding = $derived<Mount | null>(me.mount ?? city.mounts.find((m) => m.id === c.mount) ?? null);
  const inFight = $derived(Boolean(me.battle));

  /** Mirrors mount_cost() on the server: price minus half of what your horse cost. */
  const tradeIn = $derived(riding ? Math.floor(riding.price / 2) : 0);
  const cost = (m: Mount) => Math.max(0, m.price - tradeIn);
  const pct = (v: number) => `${Math.round(Number(v) * 100)}%`;

  function buy(m: Mount) {
    const price = cost(m);
    const msg = riding
      ? `Trade your ${riding.name} for the ${m.name} and pay ${price.toLocaleString()} gold?`
      : `Buy the ${m.name} for ${price.toLocaleString()} gold?`;
    if (confirm(msg)) void buyMount(m.id, m.name);
  }
</script>

<div class="panel stack">
  <h3>Stables</h3>
  <p class="muted small">
    Hobb Tanner sells horses, and he does not haggle. A horse makes every journey shorter: walks in the city, paths between places and the
    long roads between lands. Its saddlebags carry loot too, so you get more bag slots. You ride one horse at a time. Buy a better one and Hobb
    takes your old horse back for half of what it cost.
  </p>
  <p class="small">
    {#if riding}
      You ride a <strong>{riding.name}</strong>: travel {pct(riding.speed)} faster, +{riding.bag} bag slots.
    {:else}
      You go <strong>on foot</strong>.
    {/if}
    You have <strong class="gold">{gold.toLocaleString()} gold</strong>.
  </p>
  {#if city.mounts.length === 0}
    <p class="muted small">The stalls are still empty. (The server has not been updated for this version yet.)</p>
  {/if}
  {#each city.mounts as m (m.id)}
    {@const mine = riding?.id === m.id}
    {@const worse = !!riding && riding.tier > m.tier}
    {@const locked = m.min_level > c.level}
    {@const price = cost(m)}
    <div class="item" class:mine>
      <span class="icon" aria-hidden="true">🐎</span>
      <div class="grow">
        <strong>{m.name}</strong>
        <span class="muted small">{m.price.toLocaleString()}g{locked ? ` · needs lv ${m.min_level}` : ` · lv ${m.min_level}+`}</span>
        <div class="small">Travel {pct(m.speed)} faster · +{m.bag} bag slots</div>
        {#if m.flavor}<div class="muted small"><em>{m.flavor}</em></div>{/if}
      </div>
      {#if mine}
        <span class="good small">your horse</span>
      {:else if worse}
        <span class="muted small">yours is better</span>
      {:else}
        <div class="stack-r">
          <button disabled={game.busy || inFight || locked || gold < price} onclick={() => buy(m)}>
            {riding ? 'Trade up' : 'Buy'} {price.toLocaleString()}g
          </button>
          {#if riding}<span class="muted small">after {tradeIn.toLocaleString()}g for your {riding.name}</span>{/if}
          {#if !locked && gold < price}<span class="muted small">{(price - gold).toLocaleString()}g short</span>{/if}
        </div>
      {/if}
    </div>
  {/each}
  <p class="muted small">Speed stacks with travel perks from the skill tree. Long roads still take at least a minute, paths at least 10 seconds.</p>
</div>

<style>
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .item:last-child { border-bottom: none; }
  .item.mine strong { color: var(--good); }
  .icon { font-size: 1.4rem; width: 2rem; text-align: center; }
  .grow { flex: 1; min-width: 10rem; }
  .gold { color: var(--accent); }
  .stack-r { display: flex; flex-direction: column; align-items: flex-end; gap: 0.25rem; }
</style>
