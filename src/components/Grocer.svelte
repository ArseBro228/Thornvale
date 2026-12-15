<script lang="ts">
  // v0.21.7: the Grocer: farm goods for the pot by the sack, and well water for nothing.
  import { onMount } from 'svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { act, game } from '../lib/game.svelte';
  import { supabase } from '../lib/supabase';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { TIER_LEVELS } from '../lib/types';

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

  async function buy(g: Good, n: number) {
    const got = await act<number>('buy_food', { p_res: g.id, p_qty: n });
    if (got) game.toast = { text: `You buy ${got} × ${g.name}.`, kind: 'ok' };
    await load();
  }
</script>

<div class="panel">
  <h3>🧺 Grocer</h3>
  <p class="small muted tuck">
    Farm goods for the pot, by the sack: grain, vegetables, milk, eggs and cheese, up to tier {tier} here
    (lands of level {TIER_LEVELS[Math.max(0, tier - 1)]}). Well water costs nothing. Everything goes into your Resource Bag
    ({free} free). Cooks will turn these into meals; fish, meat, herbs and fruit come from fishing, hunting and gathering.
  </p>
  {#each goods as g (g.id)}
    {@const n = qty[g.id] ?? 10}
    <div class="item">
      <ItemIcon kind={RESOURCE_GLYPH.food} tint={RESOURCE_TINT.food} size={28} />
      <div class="grow">
        <strong>{g.name}</strong>
        <span class="muted small">tier {g.tier} · {g.price ? `${g.price}g each` : 'free'}{g.have ? ` · you have ${g.have}` : ''}</span>
      </div>
      <div class="row">
        <select class="small" aria-label="How many" value={n} onchange={(e) => (qty[g.id] = Number((e.target as HTMLSelectElement).value))}>
          {#each [1, 10, 50, 100] as o (o)}<option value={o}>{o}</option>{/each}
        </select>
        <button disabled={game.busy || free <= 0 || gold < g.price * n} onclick={() => buy(g, n)}>{g.price ? `Buy ${g.price * n}g` : 'Draw water'}</button>
      </div>
    </div>
  {:else}
    <p class="small muted">The Grocer has nothing for sale here yet.</p>
  {/each}
</div>
