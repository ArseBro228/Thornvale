<script lang="ts">
  import { store } from '../lib/store';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import MatMark from './MatMark.svelte';
  import Price from './Price.svelte';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  // v0.15.4: materials at the auction house. Stacks are listed at a price per unit and buyers take
  // any part of a stack. Drawn inside AuctionHouse.svelte under the same Buy / Sell tabs; your own stacks stand in MyTrades.svelte.
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import MatIcon from './MatIcon.svelte';
  import QtyInput from './QtyInput.svelte';
  import TradeRow from './TradeRow.svelte';
  import { num } from '../lib/num';
  import { auctionCut, listingFee, SCOPE_ICON, SCOPE_LABEL, browseMats, buyMaterial, listDish, listMaterial, loadMyMats, matMarket, type AhScope, type MatListing } from '../lib/city.svelte';
  import { bonusText, cooking, dishName, loadLarder, METHOD_INFO, QUALITY, QUALITY_MULT, type Dish, type Method } from '../lib/cooking.svelte';
  import AuctionScope from './AuctionScope.svelte';
  import { sideOf } from '../lib/sides.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { resTint } from '../lib/hearts';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { RESOURCE_KIND, TIER_LEVELS, tierFull, type ResourceKind, tierName } from '../lib/types';

  let { tab, onmine }: { tab: 'buy' | 'sell'; /** opens "My own" */ onmine: () => void } = $props();

  const me = $derived(game.me!);
  const gold = $derived(me.character.gold);
  const room = $derived(Math.max(0, (me.res_cap ?? 10000) - Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0)));

  // ---- buy ----
  let search = $state('');
  let kind = $state('');
  let tier = $state(0);
  let sort = $state('cheap');
  let page = $state(0);
  let want = $state<Record<number, number>>({});
  let open = $state<number | null>(null);
  function doBrowse(p = 0) {
    page = p;
    void browseMats({ search, kind, tier, sort, page: p });
  }
  let started = false;
  $effect(() => {
    if (!started) {
      started = true;
      doBrowse(0);
      void loadMyMats();
      if (!cooking.larder) void loadLarder();
    }
  });
  const qtyOf = (l: MatListing) => Math.max(1, Math.min(l.qty, Math.floor(want[l.id] ?? Math.min(l.qty, 10))));
  /** The most of a listing the hero can pay for and carry. */
  const maxOf = (l: MatListing) => Math.max(1, Math.min(l.qty, Math.floor(gold / l.unit_price), l.dish_id ? l.qty : room));
  /** v0.32.1: dishes go to the Larder, which has no limit. */
  const roomFor = (l: MatListing) => (l.dish_id ? Infinity : room);
  const lname = (l: MatListing) => (l.dish_id ? dishName(l) : l.name);
  async function buy(l: MatListing) {
    const n = qtyOf(l), cost = n * l.unit_price;
    if (cost >= 10000 && !await confirm(`Buy ${n.toLocaleString()} × ${lname(l)} for ${cost.toLocaleString()} gold?`, { yes: 'Buy' })) return;
    if (await buyMaterial(l.id, n, !!l.dish_id)) delete want[l.id];
  }

  // ---- sell ----
  const held = $derived(
    Object.entries(me.resources ?? {})
      .filter(([, n]) => n > 0)
      .map(([id, n]) => ({ r: game.resources[id], id, n }))
      .filter((x) => x.r)
      .sort((a, b) => a.r.sort - b.r.sort),
  );
  let q = $state('');
  let heldTier = $state(0);
  const heldShown = $derived(held.filter((x) => (!heldTier || x.r.tier === heldTier) && (!q.trim() || x.r.name.toLowerCase().includes(q.trim().toLowerCase()))));
  const heldKinds = $derived([...new Set(heldShown.map((x) => x.r.kind))] as ResourceKind[]);
  let sellId = $state<string | null>(null);
  let sellQty = $state(1);
  let sellPrice = $state(1);
  let sellScope = $state<AhScope>((store.get('tv-ah-scope') as AhScope) || 'global');
  $effect(() => store.set('tv-ah-scope', sellScope));
  const auctionFee = (price: number) => listingFee(price, sellScope, sideOf(game.me?.character.side)?.fx);
  const picked = $derived(held.find((x) => x.id === sellId) ?? null);
  const total = $derived(Math.max(0, Math.floor(sellQty || 0)) * Math.max(0, Math.floor(sellPrice || 0)));
  const openMine = $derived(matMarket.mine.filter((l) => l.status === 'open').length);
  function pick(x: { id: string; n: number; r: { value: number } }) {
    sellDishId = null;
    sellId = x.id;
    sellQty = x.n;
    sellPrice = Math.max(1, x.r.value * 2);
  }
  const sellOk = $derived(!!picked && sellQty >= 1 && sellQty <= (picked?.n ?? 0) && sellPrice >= 1 && total <= 2_000_000_000 && gold >= auctionFee(total || 1) && openMine < matMarket.max);
  async function confirmSell() {
    if (!picked || !sellOk) return;
    if (await listMaterial(picked.id, Math.floor(sellQty), Math.floor(sellPrice), sellScope)) sellId = null;
  }
  // v0.32.1: dishes and drinks from the Larder.
  const dishes = $derived((cooking.larder?.dishes ?? []).filter((d) => (d.qty ?? 0) > 0));
  let sellDishId = $state<number | null>(null);
  const pickedDish = $derived(dishes.find((d) => d.id === sellDishId) ?? null);
  /** A first guess at a price: ten gold a tier, more for better quality. */
  const dishGuess = (d: Dish) => Math.max(5, Math.round(Math.max(1, d.tier) * 10 * (QUALITY_MULT[d.quality ?? 0] ?? 1)));
  function pickDish(d: Dish) {
    sellId = null;
    sellDishId = d.id;
    sellQty = d.qty ?? 1;
    sellPrice = dishGuess(d);
  }
  const dishOk = $derived(!!pickedDish && sellQty >= 1 && sellQty <= (pickedDish?.qty ?? 0) && sellPrice >= 1 && total <= 2_000_000_000 && gold >= auctionFee(total || 1) && openMine < matMarket.max);
  async function confirmDish() {
    if (!pickedDish || !dishOk) return;
    if (await listDish(pickedDish.id, Math.floor(sellQty), Math.floor(sellPrice), sellScope)) sellDishId = null;
  }
  /** The cheapest open listing of the picked material on the page the buyer sees (a hint, not a rule). */
  const rival = $derived(picked ? matMarket.listings.filter((l) => l.resource_id === picked.id && !l.mine).sort((a, b) => a.unit_price - b.unit_price)[0] ?? null : null);

  // ---- shared ----
  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 15000);
    return () => clearInterval(t);
  });
  function ends(iso: string): string | null {
    const ms = new Date(iso).getTime() - now;
    if (ms <= 0) return null;
    return fmtDur(Math.ceil(ms / 60000) * 60);
  }
  // Your own stacks stand under "My own": here is what others sell.
  const others = $derived(matMarket.listings.filter((l) => !l.mine));
  const KINDS = Object.entries(RESOURCE_KIND) as [ResourceKind, string][];
</script>

{#snippet dishHead(l: { name: string; name_parts?: Dish['name_parts'] | null; tier: number; quality?: number; drink?: boolean; minutes?: number; bonus?: Record<string, number>; method?: string }, n: number)}
  <div class="top">
    <span class="dicon" aria-hidden="true">{l.drink ? '🍵' : '🍲'}</span>
    <div class="ttl">
      <span class="nm">{n.toLocaleString()} × {dishName(l)}{#if l.quality}<span class="q q{l.quality}">{QUALITY[l.quality]}</span>{/if}</span>
      <span class="meta">{l.drink ? 'Drink' : 'Meal'}{#if l.method && METHOD_INFO[l.method as Method]}{' '}· {METHOD_INFO[l.method as Method].name}{/if} · <Metal t={l.tier} />{#if l.minutes}{' '}· {l.minutes} min{/if}</span>
      {#if l.bonus}<span class="meta good">{bonusText(l.bonus)}</span>{/if}
    </div>
  </div>
{/snippet}

{#snippet matHead(l: MatListing | { name: string; kind: string; tier: number }, n: number)}
  {#if 'dish_id' in l && l.dish_id}{@render dishHead(l, n)}{:else}
  <div class="top">
    <ItemIcon kind={RESOURCE_GLYPH[l.kind] ?? 'ore'} tint={resTint({ id: 'resource_id' in l ? String(l.resource_id) : '', kind: l.kind }, RESOURCE_TINT)} size={40} />
    <div class="ttl">
      <span class="nm">{n.toLocaleString()} × {l.name}</span>
      <span class="meta">{#if l.kind === 'heart'}{RESOURCE_KIND.heart}{:else}<Metal t={l.tier} /> · {RESOURCE_KIND[l.kind as ResourceKind] ?? l.kind} · lv {TIER_LEVELS[l.tier - 1] ?? '90+'}{/if}</span>
    </div>
  </div>
  {/if}
{/snippet}

{#if tab === 'buy'}
  <div class="panel stack">
    <form class="row filters" onsubmit={(e) => { e.preventDefault(); doBrowse(0); }}>
      <input type="search" bind:value={search} placeholder="Search materials by name" aria-label="Search materials by name" />
      <button type="submit">Search</button>
      <select bind:value={kind} aria-label="Kind" onchange={() => doBrowse(0)}>
        <option value="">Every kind</option>
        {#each KINDS as [id, label] (id)}<option value={id}>{label}</option>{/each}
        <option value="dish">Dishes and drinks</option>
      </select>
      <select bind:value={tier} aria-label="Tier" onchange={() => doBrowse(0)}>
        <option value={0}>Every tier</option>
        {#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}
      </select>
      <select bind:value={sort} aria-label="Sort" onchange={() => doBrowse(0)}>
        <option value="cheap">Cheapest each</option>
        <option value="dear">Most expensive each</option>
        <option value="new">Newest</option>
        <option value="tier">Highest tier</option>
        <option value="amount">Biggest stack</option>
      </select>
      <button type="button" class="icon" title="Refresh" aria-label="Refresh" disabled={matMarket.browsing} onclick={() => doBrowse(page)}>↻</button>
    </form>
    <p class="small muted">Prices are for one unit, and you can buy any part of a stack. Your Resource Bag has room for {room.toLocaleString()} more. Dishes and drinks go to your Larder.</p>
    {#if others.length === 0}
      <p class="empty muted">{matMarket.browsing ? 'Looking…' : 'No materials for sale here yet. Be the first: list some on the Sell tab.'}</p>
    {/if}
    <div class:dim={matMarket.browsing}>
      {#each others as l (l.id)}
        {@const n = qtyOf(l)}
        {@const cost = n * l.unit_price}
        {@const full = roomFor(l) < n}
        <TradeRow price={l.unit_price} why={gold < cost ? __t('Not enough gold for {0}.', [num(n)]) : full ? __t('Not enough room in your Resource Bag') : ''}>
          {#snippet pic()}{#if l.dish_id}<span class="dicon" aria-hidden="true">{l.drink ? '🍵' : '🍲'}</span>{:else}<MatIcon id={l.resource_id} kind={l.kind} />{/if}{/snippet}
          {#snippet name()}{#if l.dish_id}{num(l.qty)} × {dishName(l)}{#if l.quality}<span class="q q{l.quality}">{QUALITY[l.quality]}</span>{/if}{:else}<button class="link nmb" aria-expanded={open === l.id} onclick={() => (open = open === l.id ? null : l.id)}>{num(l.qty)} × {l.name}</button>{/if}{/snippet}
          {#snippet sub()}{#if l.kind !== 'heart'}<Metal t={l.tier} />{' '}·{' '}{/if}{l.dish_id ? (l.drink ? 'Drink' : 'Meal') : (RESOURCE_KIND[l.kind as ResourceKind] ?? l.kind)}{#if l.minutes}{' '}· {l.minutes} min{/if}{#if l.scope && l.scope !== 'global'}{' '}· <span class="scopetag" title="Only for {SCOPE_LABEL[l.scope].toLowerCase()}">{SCOPE_ICON[l.scope]}</span>{/if} · {l.seller}{/snippet}
          {#if l.bonus}<span class="good">{bonusText(l.bonus)}</span>{/if}
          <span class="much"><QtyInput value={n} max={l.qty} label={__t('How many: {0}', [lname(l)])} onchange={(v) => (want[l.id] = v)} /><button class="link small" title="As many as you can pay for and carry" onclick={() => (want[l.id] = maxOf(l))}>Max</button>{#if n > 1}<span>= <Price n={cost} short={gold < cost} /></span>{/if}</span>
          {#snippet act()}<button disabled={game.busy || gold < cost || full} aria-label={__t('Buy {0} × {1}', [num(n), lname(l)])} onclick={() => buy(l)}>Buy</button>{/snippet}
        </TradeRow>
        {#if open === l.id && !l.dish_id}<div class="open"><p class="small">{__t('From {0}, on sale for another {1}.', [l.seller, ends(l.expires_at) ?? fmtDur(60)])}</p><ItemDetails resource={l.resource_id} head={false} /></div>{/if}
      {/each}
    </div>
    {#if others.length < matMarket.listings.length}<p class="small muted">{plural(matMarket.listings.length - others.length, 'lot of your own is', 'lots of your own are')} not shown here: <button class="link" onclick={onmine}>{__t('My own')}</button></p>{/if}
    {#if matMarket.listings.length === 30 || page > 0}
      <div class="row pager">
        <button class="small" disabled={page === 0} onclick={() => doBrowse(page - 1)}>‹ Previous</button>
        <span class="small muted">Page {page + 1}</span>
        <button class="small" disabled={matMarket.listings.length < 30} onclick={() => doBrowse(page + 1)}>Next ›</button>
      </div>
    {/if}
  </div>
{:else}
  <div class="panel stack">
    {#if pickedDish}
      <article class="card big">
        {@render dishHead(pickedDish, pickedDish.qty ?? 0)}
        <div class="sellform">
          <div class="row">
            <label class="small muted" for="dish-qty">How many</label>
            <input id="dish-qty" type="number" min="1" max={pickedDish.qty} bind:value={sellQty} style="width:7rem" />
            <button class="small" onclick={() => (sellQty = pickedDish!.qty ?? 1)}>All {(pickedDish.qty ?? 0).toLocaleString()}</button>
          </div>
          <div class="row">
            <label class="small muted" for="dish-price">Price for one</label>
            <input id="dish-price" type="number" min="1" max="10000000" bind:value={sellPrice} style="width:7rem" />
          </div>
          <AuctionScope bind:scope={sellScope} price={total} />
          {#if total >= 1}
            <div class="sum small">
              <span>{Math.floor(sellQty).toLocaleString()} × {Math.floor(sellPrice).toLocaleString()}g</span><span>{total.toLocaleString()}g</span>
              <span>Listing fee now</span><span class="bad">−{auctionFee(total).toLocaleString()}g</span>
              <span>House cut when all is sold (5%)</span><span class="bad">−{auctionCut(total).toLocaleString()}g</span>
              <span><strong>You get when all is sold</strong></span><span class="good"><strong>{(total - auctionCut(total)).toLocaleString()}g</strong></span>
            </div>
          {/if}
          <div class="row">
            <button class="primary" disabled={game.busy || !dishOk} onclick={confirmDish}>List {Math.floor(sellQty || 0).toLocaleString()} for {Math.floor(sellPrice || 0).toLocaleString()}g each</button>
            <button onclick={() => (sellDishId = null)}>Cancel</button>
          </div>
          {#if sellQty > (pickedDish.qty ?? 0)}<p class="small bad">You hold only {(pickedDish.qty ?? 0).toLocaleString()}.</p>{/if}
          {#if total >= 1 && gold < auctionFee(total)}<p class="small bad">The listing fee is {auctionFee(total).toLocaleString()} gold and you have {gold.toLocaleString()}.</p>{/if}
          {#if openMine >= matMarket.max}<p class="small bad">You already have {matMarket.max} material listings up.</p>{/if}
        </div>
      </article>
    {:else if picked}
      <article class="card big">
        {@render matHead(picked.r, picked.n)}
        <ItemDetails resource={picked.id} head={false} />
        <div class="sellform">
          <div class="row">
            <label class="small muted" for="mat-qty">How many</label>
            <input id="mat-qty" type="number" min="1" max={picked.n} bind:value={sellQty} style="width:7rem" />
            <button class="small" onclick={() => (sellQty = picked!.n)}>All {picked.n.toLocaleString()}</button>
            <button class="small" onclick={() => (sellQty = Math.max(1, Math.floor(picked!.n / 2)))}>Half</button>
          </div>
          <div class="row">
            <label class="small muted" for="mat-price">Price for one</label>
            <input id="mat-price" type="number" min="1" max="10000000" bind:value={sellPrice} style="width:7rem" />
            <button class="small" title="What the Junk Dealer pays" onclick={() => (sellPrice = Math.max(1, picked!.r.value))}>Dealer's price</button>
            <button class="small" onclick={() => (sellPrice = Math.max(1, picked!.r.value * 2))}>×2</button>
            <button class="small" onclick={() => (sellPrice = Math.max(1, picked!.r.value * 5))}>×5</button>
          </div>
          {#if rival}<p class="small muted">Cheapest on the board now: {rival.unit_price.toLocaleString()}g each ({rival.qty.toLocaleString()} from {rival.seller}).</p>{/if}
          <AuctionScope bind:scope={sellScope} price={total} />
          {#if total >= 1}
            <div class="sum small">
              <span>{Math.floor(sellQty).toLocaleString()} × {Math.floor(sellPrice).toLocaleString()}g</span><span>{total.toLocaleString()}g</span>
              <span>Listing fee now</span><span class="bad">−{auctionFee(total).toLocaleString()}g</span>
              <span>House cut when all is sold (5%)</span><span class="bad">−{auctionCut(total).toLocaleString()}g</span>
              <span><strong>You get when all is sold</strong></span><span class="good"><strong>{(total - auctionCut(total)).toLocaleString()}g</strong></span>
              <span class="muted">The Junk Dealer would pay</span><span class="muted">{(Math.floor(sellQty) * picked.r.value).toLocaleString()}g</span>
            </div>
          {/if}
          <div class="row">
            <button class="primary" disabled={game.busy || !sellOk} onclick={confirmSell}>List {Math.floor(sellQty || 0).toLocaleString()} for {Math.floor(sellPrice || 0).toLocaleString()}g each</button>
            <button onclick={() => (sellId = null)}>Cancel</button>
          </div>
          {#if sellQty > picked.n}<p class="small bad">You hold only {picked.n.toLocaleString()}.</p>{/if}
          {#if total > 2_000_000_000}<p class="small bad">A stack can cost at most 2,000,000,000 gold in all. List fewer, or ask less.</p>{/if}
          {#if total >= 1 && gold < auctionFee(total)}<p class="small bad">The listing fee is {auctionFee(total).toLocaleString()} gold and you have {gold.toLocaleString()}.</p>{/if}
          {#if openMine >= matMarket.max}<p class="small bad">You already have {matMarket.max} material listings up.</p>{/if}
        </div>
      </article>
    {:else}
      <p class="muted small">Pick what to sell.<Info>Pick a material from your Resource Bag or a dish from your Larder, then say how many and the price for one. Buyers can take any part of the stack. The fee (2% of the whole stack, at least 1g; half for your guild only, one and a half times for everyone) is kept even if nothing sells; each sale pays you the price minus a 5% cut. You can have {matMarket.max} material listings up, apart from your item listings.</Info></p>
    {/if}
    {#if dishes.length}
      <h5 class="ghead">From your Larder <span class="muted">{dishes.length}</span></h5>
      <div class="bag">
        {#each dishes as d (d.id)}
          <button class="bagitem" class:on={d.id === sellDishId} onclick={() => pickDish(d)} title={dishName(d)}>
            <span class="dicon" aria-hidden="true">{d.drink ? '🍵' : '🍲'}</span>
            <span class="bn">{dishName(d)}</span>
            <span class="small muted">{#if d.quality}<span class="q q{d.quality}">{QUALITY[d.quality]}</span>{' '}{/if}× {(d.qty ?? 0).toLocaleString()}</span>
          </button>
        {/each}
      </div>
    {/if}
    {#if held.length === 0}
      <p class="empty muted">Your Resource Bag is empty.</p>
    {:else}
      <div class="row small">
        <input type="search" bind:value={q} placeholder="Search your materials" aria-label="Search your materials" style="flex:1;min-width:8rem" />
        <select bind:value={heldTier} aria-label="Tier"><option value={0}>Every tier</option>{#each TIER_LEVELS as lv, i (i)}<option value={i + 1}>{tierName(i + 1)} (lv {lv})</option>{/each}</select>
      </div>
      {#each heldKinds as k (k)}
        <h5 class="ghead">{RESOURCE_KIND[k]} <span class="muted">{heldShown.filter((x) => x.r.kind === k).length}</span></h5>
        <div class="bag">
          {#each heldShown.filter((x) => x.r.kind === k) as x (x.id)}
            <button class="bagitem" class:on={x.id === sellId} onclick={() => pick(x)} title="{x.r.name} · {tierFull(x.r.tier)}">
              <ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={resTint(x.r, RESOURCE_TINT)} size={34} />
              <span class="bn">{x.r.name}</span>
              <span class="small muted"><MatMark r={x.r} /> {x.n.toLocaleString()}</span>
            </button>
          {/each}
        </div>
      {/each}
    {/if}
  </div>
{/if}

<style>
  .scopetag { color: var(--accent); font-weight: 600; }
  .icon { padding: 0.5rem 0.7rem; }
  .empty { text-align: center; padding: 1.5rem 0; margin: 0; }
  .dim { opacity: 0.5; }
  .nmb { color: inherit; font: inherit; font-weight: 600; text-align: left; text-decoration: none; min-height: 0; padding: 0; }
  .nmb:hover { text-decoration: underline; }
  @media (pointer: coarse) { .nmb { margin-inline: -0.4rem; } }
  .filters { flex-wrap: wrap; gap: var(--s-1); }
  .filters input { flex: 1 1 8rem; min-width: 0; }
  .filters select { max-width: 10.4rem; }
  @media (max-width: 500px) { .filters select { flex: 1 1 8rem; min-width: 0; max-width: none; } }
  .much { display: inline-flex; flex-wrap: wrap; align-items: center; gap: 0.15rem 0.5rem; }
  .open p { margin: 0 0 0.4rem; }
  .open { padding: 0.4rem 0.7rem 0.7rem; margin-bottom: 0.3rem; background: var(--panel-2); border-radius: var(--r-2); }
  .card { color: var(--text); display: flex; flex-direction: column; gap: 0.45rem; padding: 0.7rem 0.75rem;
    border-radius: 10px; border: 1px solid var(--line); border-left: 4px solid #8a6d3b;
    background: linear-gradient(160deg, color-mix(in srgb, #8a6d3b 10%, var(--panel-2)), var(--panel) 60%); }
  .card.big { max-width: 36rem; }
  .top { display: flex; gap: 0.6rem; align-items: center; }
  .ttl { display: flex; flex-direction: column; min-width: 0; }
  .nm { font-weight: 600; }
  .meta { font-size: max(0.78rem, var(--fs-min)); color: var(--muted); }
  .good { color: var(--good); } .bad { color: var(--bad-text); }
  .sellform { display: flex; flex-direction: column; gap: 0.45rem; border-top: 1px dashed var(--line); padding-top: 0.55rem; }
  .sellform .row { flex-wrap: wrap; align-items: center; }
  .sellform label { min-width: 5.5rem; }
  .sellform p { margin: 0; }
  .sum { display: grid; grid-template-columns: 1fr auto; gap: 0.15rem 1rem; max-width: 24rem; }
  .bag { display: grid; grid-template-columns: repeat(auto-fill, minmax(7.2rem, 1fr)); gap: 0.4rem; }
  .bagitem { color: var(--text); display: flex; flex-direction: column; align-items: center; gap: 0.15rem; padding: 0.5rem 0.3rem; min-width: 0; }
  .bagitem.on { border-color: var(--accent); box-shadow: 0 0 0 2px color-mix(in srgb, var(--accent) 40%, transparent); }
  .bn { font-size: max(0.78rem, var(--fs-min)); max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .pager { justify-content: center; }
  .dicon { display: inline-block; font-size: 1.7rem; line-height: 1; width: 40px; text-align: center; }
  .q { font-size: 0.75rem; border: 1px solid var(--line); border-radius: 4px; padding: 0 0.3rem; margin-left: 0.3rem; white-space: nowrap; }
  .q1 { color: #8fd18f; border-color: #4f7f4f; }
  .q2 { color: #7fb4ff; border-color: #3f6aa8; }
  .q3 { color: #e0b04f; border-color: #a07a2a; }
</style>
