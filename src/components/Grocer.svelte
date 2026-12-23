<script lang="ts">
  // v0.21.7: the Grocer: farm goods for the pot by the sack, and well water for nothing.
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import { onMount } from 'svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { act, game } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { TIER_LEVELS, tierName } from '../lib/types';
  import QtyInput from './QtyInput.svelte';

  interface Good { id: string; name: string; tier: number; family: string; price: number; have: number }
  let tier = $state(0);
  let free = $state(0);
  let goods = $state<Good[]>([]);
  let qty = $state<Record<string, number>>({});
  const gold = $derived(game.me?.character.gold ?? 0);

  async function load() {
    const { data } = await supabase.rpc('grocer_goods');
    if (!data) return;
    const d = data as { tier: number; free: number; goods: Good[] };
    tier = d.tier;
    free = d.free;
    goods = d.goods;
  }
  onMount(() => void load());

  /** v0.30.5: the most you can take now: your gold, your free Resource Bag room, and 500 a time. */
  const maxOf = (g: Good) => Math.max(0, Math.min(free, 500, g.price ? Math.floor(gold / g.price) : 500));
  async function buy(g: Good, n: number) {
    const got = await act<number>('buy_food', { p_res: g.id, p_qty: n });
    if (got) game.toast = { text: `You buy ${got} × ${g.name}.`, kind: 'ok' };
    await load();
  }
</script>

<div class="panel">
  <p class="small">Your Resource Bag has room for <strong>{free.toLocaleString()}</strong>.<Info>Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to the {tierName(tier)} tier here (lands of level {TIER_LEVELS[Math.max(0, tier - 1)]}). Well water costs nothing (you can also draw it at any city well from the Cooking &amp; camp window, 🍲). Everything goes into your Resource Bag ({free} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering. Birch Logs are firewood for a camp in the wild.</Info></p>
  {#each goods as g (g.id)}
    {@const n = qty[g.id] ?? 10}
    <div class="item">
      {#if g.family === 'firewood'}<ItemIcon kind={RESOURCE_GLYPH.wood ?? 'ore'} tint={RESOURCE_TINT.wood} size={28} />{:else}<ItemIcon kind={RESOURCE_GLYPH.food} tint={RESOURCE_TINT.food} size={28} />{/if}
      <div class="grow">
        <strong>{g.name}</strong>{#if g.family === 'firewood'}{" "}<span class="small muted">firewood for a camp</span>{/if}
        <span class="muted small"><Metal t={g.tier} /> · {g.price ? `${g.price}g each` : 'free'}{g.have ? ` · you have ${g.have}` : ''}</span>
      </div>
      <div class="row">
        <QtyInput value={n} max={500} label="How many {g.name}" onchange={(v) => (qty[g.id] = v)} />
        <button disabled={game.busy || free <= 0 || gold < g.price * n} onclick={() => buy(g, n)}>{g.price ? `Buy ${g.price * n}g` : 'Draw water'}</button>
        <button class="small" disabled={game.busy || maxOf(g) <= 0} title="As many as your gold and Resource Bag allow" onclick={() => buy(g, maxOf(g))}>{g.price ? `Buy max (${maxOf(g)})` : `Fill bag (${maxOf(g)})`}</button>
      </div>
    </div>
  {:else}
    <p class="small muted">The Grocer has nothing for sale here yet.</p>
  {/each}
</div>

<style>
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .item:last-child { border-bottom: none; }
  .grow { flex: 1; min-width: 9rem; }
  .row { display: flex; gap: 0.25rem; align-items: center; flex-wrap: wrap; }
</style>
