<script lang="ts">
  // v0.43.0: what a guild owns together, a page of its own: gold and what eats it, the storehouse, the orders. An officer hands goods out in one window,
  // which asks how many and to whom at the same time.
  import { onMount } from 'svelte';
  import GuildOrders from './GuildOrders.svelte';
  import Info from './Info.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import Price from './Price.svelte';
  import Window from './Window.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { act, game } from '../lib/game.svelte';
  import type { Guild, MyGuild } from '../lib/guild.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { num } from '../lib/num';
  import { screen } from '../lib/screen.svelte';
  import { donate, settle, storeDonate, storeGive, typeOf } from '../lib/settlement.svelte';
  import { supabase } from '../lib/supabase';

  let { g, mine }: { g: Guild; mine: MyGuild } = $props();
  const c = $derived(game.me!.character);
  const officer = $derived(mine.rank === 'leader' || mine.rank === 'officer');

  // v0.26.9: the toll this guild takes from outsiders' caravans in its lands.
  let toll = $state<{ pct: number; can_set: boolean; lands: number } | null>(null);
  let tollPick = $state(0);
  async function loadToll() {
    const { data } = await supabase.rpc('caravan_toll_state');
    toll = (data as typeof toll) ?? null;
    tollPick = toll?.pct ?? 0;
  }
  onMount(() => void loadToll());
  async function setToll() {
    if ((await act('guild_set_caravan_toll', { p_pct: tollPick })) !== null) game.toast = { text: `Caravan toll set to ${tollPick}%.`, kind: 'ok' };
    await loadToll();
  }

  let gift = $state(100);
  const purse = $derived(Math.max(0, c.gold));
  const okGift = $derived(Number.isFinite(gift) && gift >= 1 && gift <= purse);
  async function giveGold() {
    const n = Math.floor(gift);   // a large part of the purse asks first
    if (n > purse / 10 && !await confirm(`Give ${num(n)} gold to the treasury? It belongs to the guild then and does not come back to you.`, { yes: 'Give' })) return;
    void donate(n);
  }
  const ours = $derived(settle.data?.settlements.filter((x) => x.guild_id === g.id) ?? []);
  const upkeep = $derived(ours.reduce((a, x) => a + x.soldiers, 0) * (settle.data?.upkeep ?? 0));
  const lasts = $derived(upkeep ? Math.floor((g.treasury ?? 0) / upkeep) : 0);
  const landName = (id: string) => game.regions.find((r) => r.id === id)?.name ?? id;

  const sort = (a: [string, number], b: [string, number]) => (game.resources[a[0]]?.sort ?? 0) - (game.resources[b[0]]?.sort ?? 0);
  const store = $derived(Object.entries(settle.data?.storehouse ?? {}).filter(([, n]) => n > 0).sort(sort));
  const bag = $derived(Object.entries(game.me?.resources ?? {}).filter(([, n]) => n > 0).sort(sort));
  const resName = (id: string) => game.resources[id]?.name ?? id;
  let donRes = $state(''), donQty = $state(10);

  // Handing out: how many, and to whom.
  let hand = $state<{ id: string; n: number } | null>(null);
  let qty = $state(1), to = $state('');
  function ask(id: string, n: number) { hand = { id, n }; qty = Math.min(n, 10); to = c.id; }
  async function give() {
    if (!hand) return;
    const { id, n } = hand;
    hand = null;
    await storeGive(id, Math.max(1, Math.min(n, Math.floor(qty))), to === c.id ? null : to);
  }
</script>

<section class="panel stack">
  <div class="spread"><h3>Treasury<Info>Pays for settlements and strategic points in lands your guild holds, and for their garrisons. Soldiers leave if it runs dry.</Info></h3><strong class="big"><Price n={g.treasury ?? 0} /></strong></div>
  {#if upkeep}<p class="small" class:muted={lasts >= 3} class:bad={lasts < 3}>Garrisons cost {num(upkeep)} gold a day. That is enough for {plural(lasts, 'day', 'days')}.</p>{/if}
  <div class="give">
    <label>Give gold <input type="number" min="1" max={purse} inputmode="numeric" bind:value={gift} /></label>
    <div class="row">
      {#each [0.1, 0.5, 1] as part (part)}<button class="chip" onclick={() => (gift = Math.floor(purse * part))}>{part === 1 ? __t('Max') : part === 0.5 ? __t('Half') : '10%'}</button>{/each}
    </div>
    <button disabled={game.busy || !okGift} onclick={giveGold}>Give</button>
    <span class="small muted">You have {num(purse)} gold.</span>
  </div>
  {#if toll}
    <div class="toll">
      <p class="small">Caravan toll: {toll.pct}% of the value of the trade goods outsiders carry into your lands ({toll.lands} held). It goes to the treasury.</p>
      {#if toll.can_set}
        <span class="row">
          <select aria-label="Caravan toll" bind:value={tollPick}>{#each [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10] as v (v)}<option value={v}>{v}%</option>{/each}</select>
          <button disabled={game.busy || tollPick === toll.pct} onclick={setToll}>Set toll</button>
        </span>
      {/if}
    </div>
  {/if}
  {#if ours.length}
    <ul>
      {#each ours as x (x.id)}
        <li><span class="grow"><strong>{x.name}</strong> <span class="small muted">{typeOf(x.type)?.name ?? ''} · {landName(x.region)}</span></span>
          <span class="small muted end">garrison {x.soldiers}{#if typeOf(x.type)?.kind === 'settlement'}{' '}· stash {num(x.stash)}{/if}</span></li>
      {/each}
    </ul>
  {/if}
</section>

{#if settle.data?.storehouse}
  <section class="panel stack">
    <div class="spread"><h3>Storehouse<Info>Ore, gems, logs and herbs from your mines, sawmills and gardens land here when someone collects them. Officers hand them out to members' Resource Bags; anyone can give.</Info></h3><span class="small muted">{num(store.reduce((a, [, n]) => a + n, 0))} goods</span></div>
    {#if !store.length}<p class="muted">Empty for now.</p>{:else}
      <ul class="goods">
        {#each store as [id, n] (id)}
          <li><ItemIcon kind={RESOURCE_GLYPH[game.resources[id]?.kind ?? 'ore'] ?? 'ore'} tint={RESOURCE_TINT[game.resources[id]?.kind ?? 'ore']} size={24} />
            <span class="grow">{resName(id)}</span><strong class="n">{num(n)}</strong>
            {#if officer}<button class="small" disabled={game.busy} title="Hand out" aria-label={__t('Hand out: {0}', [resName(id)])} onclick={() => ask(id, n)}>{#if screen.phone}⋯{:else}Hand out…{/if}</button>{/if}</li>
        {/each}
      </ul>
    {/if}
    {#if bag.length}
      <div class="give">
        <label>From your bag <select bind:value={donRes}><option value="" disabled>Pick a material…</option>{#each bag as [id, n] (id)}<option value={id}>{resName(id)} ({num(n)})</option>{/each}</select></label>
        <label>How many <input type="number" min="1" inputmode="numeric" bind:value={donQty} /></label>
        <button disabled={game.busy || !donRes || !(donQty >= 1)} onclick={() => storeDonate(donRes, Math.floor(donQty))}>Give</button>
      </div>
    {/if}
  </section>
{/if}

<GuildOrders />

{#if hand}
  {@const most = hand.n}
  <Window title={__t('Hand out: {0}', [resName(hand.id)])} onclose={() => (hand = null)} width={420} z={23}>
    <div class="form">
      <label>How many <input type="number" min="1" max={most} inputmode="numeric" bind:value={qty} /></label>
      <div class="row"><button class="chip" onclick={() => (qty = Math.ceil(most / 2))}>{__t('Half')}</button><button class="chip" onclick={() => (qty = most)}>{__t('Max')}</button><span class="small muted">{num(most)} in the storehouse</span></div>
      <label>To whom <select bind:value={to}>{#each mine.members ?? [] as m (m.id)}<option value={m.id}>{m.id === c.id ? __t('{0} (you)', [m.name]) : m.name}</option>{/each}</select></label>
    </div>
    {#snippet foot()}<button class="primary" disabled={game.busy || !(qty >= 1 && qty <= most)} onclick={() => void give()}>Hand out</button><button onclick={() => (hand = null)}>Cancel</button>{/snippet}
  </Window>
{/if}

<style>
  h3, p, ul { margin: 0; }
  .panel.stack > :global(* + *) { margin-top: var(--s-2); }
  ul { padding: 0; list-style: none; }
  li { display: flex; flex-wrap: wrap; align-items: center; gap: 0 var(--s-3); min-height: var(--h-3); padding: var(--s-1) 0; border-top: 1px solid var(--line); }
  .spread { flex-wrap: wrap; }
  .big { font-size: var(--fs-5); }
  .give { display: flex; flex-wrap: wrap; align-items: end; gap: var(--s-2) var(--s-3); }
  .give .small { align-self: center; }
  .give input { width: 8rem; }
  .give select { max-width: 14rem; }
  label { display: grid; gap: var(--s-1); font-size: var(--fs-2); }
  .grow { flex: 1 1 9rem; min-width: 0; overflow-wrap: anywhere; }
  .n { font-variant-numeric: tabular-nums; }
  .end { text-align: right; }
  .goods li { flex-wrap: nowrap; }
  .toll { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: var(--s-2); }
  .toll p { flex: 1 1 16rem; }
  .form { display: grid; gap: var(--s-3); }
  .bad { color: var(--bad-text); }
</style>
