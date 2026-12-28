<script lang="ts">
  // v0.42.3: wanted goods: what others ask for, and the form to ask for something yourself. A tab of the auction house, and a list under the board of a
  // village (`village`: only selling, the nearest eight). What you carry stands first: that can be sold on the spot.
  import { __t, fmtDur } from '../lib/i18n/index.svelte';
  import { auctionCut, city, feePct, listingFee, SCOPE_ICON, type AhScope } from '../lib/city.svelte';
  import { game, openItemDb, serverNow } from '../lib/game.svelte';
  import { guild } from '../lib/guild.svelte';
  import { goldShort, heldBy } from '../lib/held';
  import { trouble } from '../lib/loading.svelte';
  import { num } from '../lib/num';
  import { cityAt } from '../lib/settlement.svelte';
  import { goldUp } from '../lib/settleview';
  import { sideOf } from '../lib/sides.svelte';
  import { store } from '../lib/store';
  import { levelTier, RESOURCE_KIND, TIER_LEVELS, tierName, type ResourceKind } from '../lib/types';
  import { loadWanted, postWanted, sellWanted, wanted, wantOpen, type WantOrder } from '../lib/wanted.svelte';
  import AuctionScope from './AuctionScope.svelte';
  import Info from './Info.svelte';
  import LoadLine from './LoadLine.svelte';
  import MatIcon from './MatIcon.svelte';
  import Metal from './Metal.svelte';
  import Price from './Price.svelte';
  import QtyInput from './QtyInput.svelte';
  import TradeRow from './TradeRow.svelte';
  import Why from './Why.svelte';

  let { village = false }: { village?: boolean } = $props();

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const have = (id: string) => me.resources?.[id] ?? 0;
  const KINDS = Object.entries(RESOURCE_KIND) as [ResourceKind, string][];

  // ---- what others ask for ----
  let search = $state(''), kind = $state(''), tier = $state(0), sort = $state('have'), page = $state(0), all = $state(false);
  let much = $state<Record<number, number>>({});
  const look = (p = 0) => { page = p; void loadWanted({ search, kind, tier, sort, page: p }); };
  let begun = false;
  $effect(() => { if (!begun) { begun = true; look(); } });
  const carried = $derived(sort === 'have' ? wanted.orders.filter((o) => have(o.resource_id) > 0) : []);
  const rest = $derived(wanted.orders.filter((o) => !carried.includes(o)));
  const EIGHT = 8;
  const cut = $derived(village && !all && wanted.orders.length > EIGHT + 2);
  const most = (o: WantOrder) => Math.min(o.left, have(o.resource_id));
  const count = (o: WantOrder) => Math.max(1, Math.min(much[o.id] ?? most(o), most(o)));
  const pay = (o: WantOrder, n: number) => n * o.price - auctionCut(n * o.price);
  /** The time is said when it is short: an order stands for a week. */
  const soon = (o: WantOrder) => { const s = (new Date(o.expires_at).getTime() - serverNow()) / 1000; return s < 86400 ? fmtDur(Math.max(3600, Math.ceil(s / 3600) * 3600)) : ''; };
  async function sell(o: WantOrder) {
    if (await sellWanted(o, count(o))) delete much[o.id];
  }

  // ---- what you ask for ----
  let asking = $state(false);
  let wKind = $state<ResourceKind>('ore'), wRes = $state(''), wQty = $state(20), wPrice = $state(0);
  let wScope = $state<AhScope>((store.get('tv-ah-scope') as AhScope) || 'global');
  const choices = $derived(Object.values(game.resources).filter((r) => r.kind === wKind).sort((a, b) => a.sort - b.sort || a.tier - b.tier));
  const what = $derived(game.resources[wRes] ?? null);
  /** Twice what the Junk Dealer pays, as in a shop: a first offer that is worth a walk. */
  const offer = (v: number) => Math.max(1, v * 2);
  function take(id: string) { wRes = id; wPrice = offer(game.resources[id]?.value ?? 1); }
  function kindTo(k: ResourceKind) {
    wKind = k;
    const t = levelTier(c.level);
    take(([...choices].reverse().find((r) => r.tier <= t) ?? choices[0])?.id ?? '');
  }
  function begin() { asking = true; if (!what) kindTo(wKind); }
  const n = $derived(Math.floor(wQty || 0)), each = $derived(Math.floor(wPrice || 0)), total = $derived(Math.max(0, n * each));
  const fx = $derived(sideOf(c.side)?.fx);
  const fee = $derived(total ? listingFee(total, 'kingdom', fx) : 0);
  /** The city of another guild takes its share of what is spent on its auction, here of all that is set aside. */
  const town = $derived(cityAt(c.location));
  const rate = $derived(town && town.guild_id !== guild.mine?.guild?.id ? Number(town.policy?.auction_tax ?? 0) : 0);
  const tax = $derived(goldUp((total + fee) * rate)), sum = $derived(total + fee + tax);
  const LIMIT = 10_000_000;
  const least = $derived(Math.max(1, what?.value ?? 1));
  const wrong = $derived(
    wantOpen() >= wanted.max ? __t('You have {0} orders already: take one back first.', [wanted.max])
    : !(n >= 1 && n <= 999) ? __t('Ask for 1 to {0} pieces.', [999])
    : each < least ? __t('Offer at least {0} gold for one: that is what the Junk Dealer pays.', [num(least)])
    : each > LIMIT ? __t('Offer at most {0} gold for one.', [num(LIMIT)])
    : total > 2_000_000_000 ? __t('That is more gold than an order can hold.')
    : heldBy() ?? goldShort(sum));
  async function post() {
    if (wrong || !what) return;
    if (await postWanted(what.id, n, each, wScope)) asking = false;
  }
</script>

{#snippet row(o: WantOrder)}
  {@const own = have(o.resource_id)}
  <TradeRow price={o.price} why={own ? heldBy() ?? '' : ''}>
    {#snippet pic()}<MatIcon id={o.resource_id} kind={o.kind} />{/snippet}
    {#snippet name()}{num(o.left)} × {o.name}{/snippet}
    {#snippet sub()}{#if o.kind !== 'heart'}<Metal t={o.tier} />{' '}·{' '}{/if}{#if o.crown}<strong class="crown" title={o.city_name}>{__t('asked by the quartermaster')}</strong>{:else}{#if o.scope !== 'global'}<span title={o.scope === 'guild' ? __t('Only for your guild') : __t('Only for your kingdom')}>{SCOPE_ICON[o.scope]}</span>{' '}{/if}{__t('asked by {0}', [o.buyer_name ?? ''])}{/if}{#if soon(o)}{' '}· {soon(o)}{/if}{/snippet}
    {#if own}<span class="much"><QtyInput value={count(o)} max={most(o)} label={__t('How many: {0}', [o.name])} onchange={(v) => (much[o.id] = v)} /><span class="muted">{__t('of {0}', [num(own)])}</span></span>
      <span class="good">{__t('You get {0} gold', [num(pay(o, count(o)))])}</span>{:else}<span class="muted">{__t('The Junk Dealer pays {0}', [num(o.value)])}</span>{/if}
    {#snippet act()}
      {#if own}<button disabled={game.busy || !!heldBy()} aria-label={__t('Sell {0} × {1}', [num(count(o)), o.name])} onclick={() => sell(o)}>Sell</button>
      {:else}<button onclick={() => openItemDb(o.name)}>{__t('Where to get it')}</button>{/if}
    {/snippet}
  </TradeRow>
{/snippet}

{#snippet list()}
  {#if trouble.want_list || !wanted.ready}<LoadLine of="want_list" again={() => look(page)} />
  {:else if !wanted.orders.length}
    <p class="empty muted">{search || kind || tier || page ? __t('Nobody asks for that right now.') : __t('Nobody has asked for anything yet. Say what you need: the gold waits here, the goods find you.')}</p>
  {:else}
    {#if carried.length && rest.length}<h5 class="ghead">{__t('You carry this')} <span class="muted">{carried.length}</span></h5>{/if}
    {#each (cut ? carried.slice(0, EIGHT) : carried) as o (o.id)}{@render row(o)}{/each}
    {#if carried.length && rest.length}<h5 class="ghead">{__t('Also wanted')} <span class="muted">{rest.length}</span></h5>{/if}
    {#each (cut ? rest.slice(0, Math.max(0, EIGHT - carried.length)) : rest) as o (o.id)}{@render row(o)}{/each}
    {#if cut}<button onclick={() => (all = true)}>{__t('Show all {0}', [wanted.orders.length])}</button>{/if}
  {/if}
{/snippet}

{#if village}
  {#if c.level >= (city.state?.auction_level ?? 5)}
    <div class="panel want">
      <h3>{__t('Wanted goods')}<Info>What heroes and the quartermaster of your capital ask for. You are paid at once, less 5%, and a cart takes the goods along. To ask for something yourself, go to an auction house.</Info></h3>
      {@render list()}
    </div>
  {/if}
{:else}
  <div class="panel stack want">
    {#if asking}
      <form class="ask" onsubmit={(e) => { e.preventDefault(); void post(); }}>
        <h4>{__t('What do you need?')}</h4>
        <div class="two">
          <label class="small long">Kind
            <select value={wKind} onchange={(e) => kindTo(e.currentTarget.value as ResourceKind)}>{#each KINDS as [id, label] (id)}<option value={id}>{label}</option>{/each}</select>
          </label>
          <label class="small long">Material
            <select value={wRes} onchange={(e) => take(e.currentTarget.value)}>{#each choices as r (r.id)}<option value={r.id}>{#if r.kind === 'heart'}{r.name}{:else}{r.name} (lv {TIER_LEVELS[r.tier - 1]}){/if}</option>{/each}</select>
          </label>
          <label class="small">How many<input type="number" min="1" max="999" inputmode="numeric" bind:value={wQty} /></label>
          <label class="small">Price for one<input type="number" min={least} max={LIMIT} inputmode="numeric" bind:value={wPrice} /></label>
        </div>
        {#if what}<p class="small muted">{__t('The Junk Dealer pays {0}, and nobody sells for less. You have {1} with you.', [num(what.value), num(have(what.id))])}</p>{/if}
        <AuctionScope bind:scope={wScope} price={total} order />
        <div class="sum small">
          <span>{num(n)} × {num(each)}</span><Price n={total} />
          <span>Fee ({feePct(fx)}%), kept in any case</span><Price n={fee} />
          {#if tax}<span>City tax ({Math.round(rate * 1000) / 10}%), given back for what does not come</span><Price n={tax} />{/if}
        </div>
        <div class="row">
          <Why text={wrong}>{#snippet children(by)}<button class="primary" type="submit" disabled={game.busy || !!wrong} aria-describedby={by}>{__t('Set aside {0} gold', [num(sum)])}</button>{/snippet}</Why>
          <button type="button" onclick={() => (asking = false)}>Cancel</button>
        </div>
      </form>
    {:else}
      <div class="head">
        <p class="small">{__t('Say what you need: the gold waits here, the goods find you.')}<Info>The gold is set aside at once, with a fee of {feePct(fx)}%. An order stands for {wanted.days} days, and you can have {wanted.max} at a time. Heroes sell into it at any auction house or village board, also in part, and the goods come to this city as a parcel. What nobody brings comes back to you as gold.</Info></p>
        <button class="primary" onclick={begin}>{__t('Ask for something')}</button>
      </div>
    {/if}
    <form class="row filters" onsubmit={(e) => { e.preventDefault(); look(); }}>
      <input type="search" bind:value={search} placeholder="Search materials by name" aria-label="Search materials by name" />
      <button type="submit">Search</button>
      <select bind:value={kind} aria-label="Kind" onchange={() => look()}><option value="">Every kind</option>{#each KINDS as [id, label] (id)}<option value={id}>{label}</option>{/each}</select>
      <select bind:value={tier} aria-label="Tier" onchange={() => look()}><option value={0}>Every tier</option>{#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}</select>
      <select bind:value={sort} aria-label="Sort" onchange={() => look()}>
        <option value="have">{__t('What you carry')}</option><option value="dear">Most expensive each</option><option value="new">Newest</option><option value="tier">Highest tier</option>
      </select>
    </form>
    <div class:dim={wanted.asking}>{@render list()}</div>
    {#if wanted.orders.length === 30 || page > 0}
      <div class="row pager">
        <button class="small" disabled={page === 0} onclick={() => look(page - 1)}>‹ Previous</button>
        <span class="small muted">Page {page + 1}</span>
        <button class="small" disabled={wanted.orders.length < 30} onclick={() => look(page + 1)}>Next ›</button>
      </div>
    {/if}
  </div>
{/if}

<style>
  .want { container-type: inline-size; }
  .head { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: var(--s-2) var(--s-3); }
  .head p { margin: 0; flex: 1 1 14rem; }
  .filters { flex-wrap: wrap; gap: var(--s-1); }
  .filters input { flex: 1 1 9rem; min-width: 0; }
  .filters select { max-width: 10.4rem; }
  @media (max-width: 500px) { .filters select { flex: 1 1 8rem; min-width: 0; max-width: none; } }
  .much { display: inline-flex; flex-wrap: wrap; align-items: center; gap: 0.15rem 0.5rem; }
  .crown { color: var(--accent); font-weight: 600; }
  .good { color: var(--good); }
  .empty { text-align: center; padding: var(--s-4) 0; margin: 0; }
  .dim { opacity: 0.6; }
  .pager { justify-content: center; }
  .ask { display: grid; gap: var(--s-2); padding: var(--s-3); border: 1px solid var(--accent); border-radius: var(--r-3); background: var(--panel-2); }
  .ask h4, .ask p { margin: 0; }
  .two { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: var(--s-2) var(--s-3); }
  .two label { display: grid; gap: 0.15rem; color: var(--muted); min-width: 0; }
  .two input, .two select { width: 100%; min-width: 0; }
  .sum { display: grid; grid-template-columns: 1fr auto; gap: 0.15rem var(--s-4); max-width: 22rem; }
  @container (max-width: 430px) { .two .long { grid-column: 1 / -1; } }
  @container (min-width: 600px) { .two { grid-template-columns: 1fr 1.4fr 0.7fr 0.8fr; } }
</style>
