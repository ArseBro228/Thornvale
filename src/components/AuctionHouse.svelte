<script lang="ts">
  import { num } from '../lib/num';
  import { tick } from 'svelte';
  import { store } from '../lib/store';
  import Metal from './Metal.svelte';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import Info from './Info.svelte';
  import Tabs from './Tabs.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { loadSets, setLoss } from '../lib/gearsets.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry, itemCat } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  // v0.8.9: the auction house: buying, selling, what is wanted (v0.42.3), and your own lots and orders.
  // v0.42.3: one line per lot, other heroes' goods only; a tap on the name opens everything about the piece.
  import ItemIcon from './ItemIcon.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import LoadLine from './LoadLine.svelte';
  import MyTrades from './MyTrades.svelte';
  import ReqTag from './ReqTag.svelte';
  import TradeRow from './TradeRow.svelte';
  import Versus from './Versus.svelte';
  import MaterialMarket from './MaterialMarket.svelte';
  import PhoneBar from './PhoneBar.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import Price from './Price.svelte';
  import { screen } from '../lib/screen.svelte';
  import AuctionScope from './AuctionScope.svelte';
  import SlotIcon from './SlotIcon.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { trouble } from '../lib/loading.svelte';
  import { auctionCut, feePct, listingFee, SCOPE_ICON, SCOPE_LABEL, AH_SCOPES, browse, buyListing, city, listItem, loadMyMats, matMarket, type Listing } from '../lib/city.svelte';
  import { wantOpen, wanted, wantWaits } from '../lib/wanted.svelte';
  import { ARMOR_INFO, SLOTS, SLOT_LABEL, itemTier, rarityName, wearLevel, type InventoryEntry, type Slot } from '../lib/types';
  import type { AhFilters, AhScope } from '../lib/city.svelte';
  import { loadSides, sideOf } from '../lib/sides.svelte';
  import { lazy } from '../lib/lazy';
  const Wanted = lazy('Wanted');

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const cs = $derived(city.state!);
  const gold = $derived(c.gold);

  type Tab = 'buy' | 'sell' | 'want' | 'mine';
  let tab = $state<Tab>((store.get('tv-ah-tab') as Tab) || 'buy');
  $effect(() => store.set('tv-ah-tab', tab));
  // v0.15.4: the house trades materials too. Each tab has an Items side and a Materials side.
  type What = 'items' | 'mats';
  let what = $state<What>((store.get('tv-ah-what') as What) || 'items');
  $effect(() => store.set('tv-ah-what', what));
  const matOpen = $derived(matMarket.mine.filter((l) => l.status === 'open').length);
  const matWaiting = $derived(matMarket.mine.filter((l) => l.status === 'open' && l.expired).length);

  let search = $state('');
  let slot = $state('');
  let sort = $state('new');
  let page = $state(0);
  let sellId = $state<number | null>(null);
  let form = $state<HTMLElement>();
  let shownLot = $state<number | null>(null);
  let sellPrice = $state(0);
  let sellScope = $state<AhScope>((store.get('tv-ah-scope') as AhScope) || 'global');
  $effect(() => store.set('tv-ah-scope', sellScope));
  const fee = (price: number) => listingFee(price, sellScope, sideOf(c.side)?.fx);

  const open = $derived(c.level >= cs.auction_level);
  const sellable = $derived(
    me.inventory
      .filter((e) => !e.equipped && !e.locked)
      .sort((a, b) => b.value - a.value),
  );
  // v0.9.9: the sell picker sorts and groups like the bag; the buy page can group by category too.
  const sellView = new ItemView<InventoryEntry>('ah-sell', fromEntry, (e) => SLOT_LABEL[e.item.slot] ?? e.item.slot, 'value');
  const sellGroups = $derived(sellView.apply(sellable, game.weaponTypes));
  let groupLots = $state(store.get('tv-ah-group') === '1');
  $effect(() => store.set('tv-ah-group', groupLots ? '1' : '0'));
  // Your own lots stand under "My own": here is what others sell.
  const others = $derived(city.listings.filter((l) => l.seller !== c.name));
  const lotGroups = $derived.by(() => {
    if (!groupLots) return [{ key: 'all', label: '', items: others }];
    const out: { key: string; label: string; items: typeof city.listings; o: number; s: number }[] = [];
    for (const l of others) {
      const k = itemCat(l.entry.item, game.weaponTypes);
      const key = `${k.cat}:${k.sub}`;
      let g = out.find((x) => x.key === key);
      if (!g) out.push((g = { key, label: k.catLabel === k.subLabel ? k.catLabel : `${k.catLabel} · ${k.subLabel}`, items: [], o: k.catOrder, s: k.subOrder }));
      g.items.push(l);
    }
    return out.sort((a, b) => a.o - b.o || a.s - b.s);
  });
  const picked = $derived(me.inventory.find((e) => e.id === sellId) ?? null);
  const openListings = $derived(cs.my_listings.filter((l) => l.status === 'open').length);
  const waiting = $derived(cs.my_listings.filter((l) => l.status === 'open' && l.expired).length);

  // v0.13.1: more ways to narrow the market down (sent to the server, remembered on this device).
  const RARS = ['trash', 'common', 'uncommon', 'rare', 'epic', 'legendary', 'mythical'];
  let f = $state<AhFilters>(store.json<AhFilters>('tv-ah-filters', {}));
  let showF = $state(false);
  $effect(() => store.setJson('tv-ah-filters', f));
  const fCount = $derived((f.rarities?.length ?? 0) + (f.lvl_min ? 1 : 0) + (f.lvl_max ? 1 : 0) + (f.price_max ? 1 : 0) + (f.kind ? 1 : 0) + (f.usable ? 1 : 0) + (f.affordable ? 1 : 0) + (f.enchanted ? 1 : 0) + (f.scope ? 1 : 0));
  const kinds = $derived.by(() => {
    const out: { id: string; name: string }[] = [];
    if (!slot || slot === 'weapon') for (const [id, w] of Object.entries(game.weaponTypes)) out.push({ id, name: w.name });
    if (!slot || ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet'].includes(slot))
      for (const [id, a] of Object.entries(ARMOR_INFO)) out.push({ id, name: a.name });
    return out.sort((a, b) => a.name.localeCompare(b.name));
  });
  const numOrNull = (v: string) => (v.trim() === '' ? null : Math.max(0, Math.floor(Number(v)) || 0));
  function toggleRar(r: string) {
    const cur = f.rarities ?? [];
    f = { ...f, rarities: cur.includes(r) ? cur.filter((x) => x !== r) : [...cur, r] };
    doBrowse(0);
  }
  function setF(patch: Partial<AhFilters>) {
    f = { ...f, ...patch };
    doBrowse(0);
  }
  function doBrowse(p = 0) {
    page = p;
    void browse({ search, slot, sort, page: p, filters: $state.snapshot(f) });
  }
  let browsed = false;
  $effect(() => {
    if (open && !browsed) {
      browsed = true;
      doBrowse(0);
      void loadMyMats();
      void loadSides();   // the fee is not the same for every side
    }
  });
  function pickSlot(s: string) {
    slot = s;
    doBrowse(0);
  }
  function pick(e: InventoryEntry) {
    sellId = e.id;
    sellPrice = Math.max(1, e.value * 2);
    // v0.40.7: on a phone the terms come in a window of their own; elsewhere the page brings them into view.
    if (!screen.phone) void tick().then(() => { form?.scrollIntoView({ block: 'nearest' }); [...(form?.querySelectorAll('.sellform > .row') ?? [])].at(-1)?.scrollIntoView({ block: 'nearest' }); });
  }
  async function confirmSell() {
    if (sellId === null || sellPrice < 1) return;
    await loadSets();
    const loss = picked ? setLoss([picked]) : '';   // v0.42.5: asked only for a piece of a saved set
    if (loss && !await confirm(`Sell ${picked!.name} at the auction?` + loss, { yes: 'Sell' })) return;
    if (await listItem(sellId, Math.floor(sellPrice), sellScope)) {
      sellId = null;
      sellPrice = 0;
      doBrowse(page);
    }
  }

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 15000);
    return () => clearInterval(t);
  });
  function left(iso: string): string | null {
    const ms = new Date(iso).getTime() - now;
    if (ms <= 0) return null;
    return fmtDur(Math.ceil(ms / 60000) * 60);
  }
  const rarityOf = (e: InventoryEntry) => e.rarity ?? e.item.rarity;
  async function buy(l: Listing) {
    if (await confirm(`Buy ${l.entry.name} for ${l.price.toLocaleString()} gold?`, { yes: 'Buy' })) void buyListing(l.id);
  }
  const CHIPS = $derived<string[]>(['', ...SLOTS, 'tome']);
  const chipLabel = (s: string) => (s ? (SLOT_LABEL[s as Slot] ?? s) : 'All');
</script>

{#snippet card(e: InventoryEntry)}
  {@const r = rarityOf(e)}
  <div class="top">
    <ItemIcon {e} rarity={r} size={46} />
    <div class="ttl">
      <span class="nm {r}" class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
      <span class="meta"><span class="rtag {r}">{rarityName(r)}</span>{SLOT_LABEL[e.item.slot] ?? e.item.slot} · <Metal t={itemTier(e.item)} of={e.item} /></span>
    </div>
  </div>
  <ItemDetails entry={e} head={false} />
{/snippet}

{#snippet lot(l: Listing)}
  {@const e = l.entry}
  {@const r = rarityOf(e)}
  {@const poor = gold < l.price}
  <TradeRow price={l.price} why={poor ? __t('Not enough gold.') : ''}>
    {#snippet pic()}<ItemIcon {e} rarity={r} size={40} />{/snippet}
    {#snippet name()}<button class="link nmb {r}" class:ench={e.enchanted} aria-expanded={shownLot === l.id} onclick={() => (shownLot = shownLot === l.id ? null : l.id)}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</button>{/snippet}
    {#snippet sub()}{rarityName(r)} · {SLOT_LABEL[e.item.slot] ?? e.item.slot} · <Metal t={itemTier(e.item)} of={e.item} /> · <span class="nb">lv {wearLevel(e.item.min_level)}</span>{#if l.scope && l.scope !== 'global'}{' '}· <span class="scopetag" title="Only for {SCOPE_LABEL[l.scope].toLowerCase()}">{SCOPE_ICON[l.scope]}</span>{/if}{/snippet}
    <div class="facts"><Versus {e} /><ReqTag item={e.item} short /></div>
    {#snippet act()}<button disabled={game.busy || poor} aria-label={__t('Buy {0}', [e.name ?? e.item.name])} onclick={() => buy(l)}>Buy</button>{/snippet}
  </TradeRow>
  {#if shownLot === l.id}<div class="open"><p class="small">{__t('From {0}, on sale for another {1}.', [l.seller, left(l.expires_at) ?? fmtDur(60)])}{#if l.scope && l.scope !== 'global'}{' '}{l.scope === 'guild' ? __t('Only for your guild') : __t('Only for your kingdom')}.{/if}</p><ItemDetails entry={e} head={false} compareOpen /></div>{/if}
{/snippet}

{#snippet terms(e: InventoryEntry)}
            <label class="small muted" for="ah-price">Your price</label>
            <div class="row">
              <input id="ah-price" type="number" inputmode="numeric" min="1" max="100000000" bind:value={sellPrice} style="width:9rem" />
              <button class="small" onclick={() => (sellPrice = Math.max(1, e.value))}>Shop value</button>
              <button class="small" onclick={() => (sellPrice = Math.max(1, e.value * 2))}>×2</button>
              <button class="small" onclick={() => (sellPrice = Math.max(1, e.value * 5))}>×5</button>
            </div>
            <AuctionScope bind:scope={sellScope} price={sellPrice} />
            {#if sellPrice >= 1}
              <div class="sum small">
                <span>Listing fee now</span><Price n={fee(sellPrice)} short={gold < fee(sellPrice)} />
                <span>House cut when sold</span><Price n={auctionCut(sellPrice)} />
                <strong>You get when sold</strong><strong><Price n={sellPrice - auctionCut(sellPrice)} /></strong>
              </div>
            {/if}
            {#if openListings >= cs.auction_max_listings}<p class="small bad">You already have {cs.auction_max_listings} listings up.</p>{/if}
{/snippet}
{#snippet put()}
              <button class="primary" disabled={game.busy || sellPrice < 1 || gold < fee(sellPrice || 1) || openListings >= cs.auction_max_listings} onclick={confirmSell}>
                List for {num(Math.floor(sellPrice || 0))} gold
              </button>
{/snippet}

<div class="ah stack">
  {#if open}
    <Tabs fill label="Auction house" value={tab} onpick={(v) => (tab = v as typeof tab)} tabs={[
      { id: 'buy', label: 'Buy' }, { id: 'sell', label: 'Sell' }, { id: 'want', label: __t('Wanted') },
      { id: 'mine', label: __t('My own'), count: openListings + matOpen + wantOpen() || undefined, points: waiting + matWaiting + wantWaits() || undefined, title: __t('{0} of {1} items and {2} of {3} materials listed, {4} of {5} orders', [openListings, cs.auction_max_listings, matOpen, matMarket.max, wantOpen(), wanted.max]) }]} />
  {/if}
  {#if open && (tab === 'buy' || tab === 'sell')}
    <div class="what" role="radiogroup" aria-label="What to trade">
      <button class="chip" class:on={what === 'items'} role="radio" aria-checked={what === 'items'} onclick={() => (what = 'items')}>Items</button>
      <button class="chip" class:on={what === 'mats'} role="radio" aria-checked={what === 'mats'} onclick={() => (what = 'mats')}>{__t('Materials and ammunition')}</button>
      <Info>{what === 'mats' ? 'Ore, wood, herbs, hides, gems, ingots, planks, leather and essence from the Resource Bag, dishes and drinks from the Larder, and arrows, bolts and shot from the ammunition slot.' : 'Gear, tools and tomes from your bag.'} Listings last 48 hours.</Info>
    </div>
  {/if}

  {#if !open}
    <div class="panel locked">
      <span class="lock" aria-hidden="true">🔒</span>
      <p>The auction house opens to you at <strong>level {cs.auction_level}</strong>. You are level {c.level}.</p>
    </div>
  {:else if tab === 'want'}
    <Wanted />
  {:else if tab === 'mine'}
    <MyTrades {now} onwant={() => (tab = 'want')} />
  {:else if what === 'mats'}
    <MaterialMarket {tab} onmine={() => (tab = 'mine')} />
  {:else if tab === 'buy'}
    <div class="panel stack">
      <form class="row find" onsubmit={(e) => { e.preventDefault(); doBrowse(0); }}>
        <input type="search" bind:value={search} placeholder="Search by name" aria-label="Search by name" style="flex:1;min-width:10rem" />
        <button type="submit">Search</button>
        <select bind:value={sort} aria-label="Sort" onchange={() => doBrowse(0)}>
          <option value="new">Newest</option>
          <option value="cheap">Cheapest</option>
          <option value="dear">Most expensive</option>
          <option value="level">Highest level</option>
          <option value="rarity">Best rarity</option>
        </select>
        <button type="button" class="small fbtn" class:on={fCount > 0} onclick={() => (showF = !showF)}>Filters{fCount ? ` (${fCount})` : ''} {showF ? '▴' : '▾'}</button>
        <button type="button" class="icon" title="Refresh" aria-label="Refresh" disabled={city.browsing && !trouble.auction_browse} onclick={() => doBrowse(page)}>↻</button>
      </form>
      <div class="slotchips" role="radiogroup" aria-label="Slot">
        {#each CHIPS as s (s)}
          <button class="chip" class:on={slot === s} role="radio" aria-checked={slot === s} onclick={() => pickSlot(s)}>
            {#if s}<SlotIcon kind={s} size={16} />{/if}{chipLabel(s)}
          </button>
        {/each}
      </div>
      {#if showF}
        <div class="adv small">
          <div class="fg"><label class="small grouptoggle"><input type="checkbox" bind:checked={groupLots} /> Group this page by category</label></div>
          <div class="fg"><span class="fl">Rarity</span>
            {#each RARS as r (r)}<button class="chip small {r}" class:on={f.rarities?.includes(r)} onclick={() => toggleRar(r)}>{rarityName(r)}</button>{/each}
          </div>
          <div class="fg"><span class="fl">Level</span>
            <input type="number" min="1" class="lv" placeholder="from" aria-label="Lowest item level" value={f.lvl_min ?? ''} onchange={(e) => setF({ lvl_min: numOrNull((e.target as HTMLInputElement).value) })} />
            <span class="muted">to</span>
            <input type="number" min="1" class="lv" placeholder="to" aria-label="Highest item level" value={f.lvl_max ?? ''} onchange={(e) => setF({ lvl_max: numOrNull((e.target as HTMLInputElement).value) })} />
            <span class="fl2">Price up to</span>
            <input type="number" min="1" class="lv wide" placeholder="any" aria-label="Highest price" value={f.price_max ?? ''} onchange={(e) => setF({ price_max: numOrNull((e.target as HTMLInputElement).value) })} />
          </div>
          {#if kinds.length}
            <div class="fg"><span class="fl">Type</span>
              <select value={f.kind ?? ''} onchange={(e) => setF({ kind: (e.target as HTMLSelectElement).value || undefined })} aria-label="Weapon or armor type">
                <option value="">Any type</option>
                {#each kinds as k (k.id)}<option value={k.id}>{k.name}</option>{/each}
              </select>
            </div>
          {/if}
          <div class="fg"><span class="fl">Only</span>
            <button class="chip small" class:on={f.usable} title="Your level, attributes and proficiency are high enough" onclick={() => setF({ usable: !f.usable })}>I can wear it</button>
            <button class="chip small" class:on={f.affordable} onclick={() => setF({ affordable: !f.affordable })}>I can afford it</button>
            <button class="chip small" class:on={f.enchanted} onclick={() => setF({ enchanted: !f.enchanted })}>Thornblessed</button>
          </div>
          <div class="fg"><span class="fl">Sold to</span>
            {#each AH_SCOPES as s (s)}<button class="chip small" class:on={f.scope === s} onclick={() => setF({ scope: f.scope === s ? undefined : s })}>{SCOPE_ICON[s]} {SCOPE_LABEL[s]}</button>{/each}
            {#if fCount}<button class="small" onclick={() => { f = {}; doBrowse(0); }}>Clear filters</button>{/if}
          </div>
        </div>
      {/if}
      {#if trouble.auction_browse || (city.browsing && !others.length)}<LoadLine of="auction_browse" again={() => doBrowse(page)}>Looking…</LoadLine>
      {:else if !others.length}<p class="empty muted">{fCount || slot || search ? __t('No lot fits that. Take a filter away.') : 'Nothing for sale here yet.'}</p>{/if}
      <div class:dim={city.browsing}>
        {#each lotGroups as g (g.key)}
          {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
          {#each g.items as l (l.id)}{@render lot(l)}{/each}
        {/each}
      </div>
      {#if others.length < city.listings.length}<p class="small muted">{plural(city.listings.length - others.length, 'lot of your own is', 'lots of your own are')} not shown here: <button class="link" onclick={() => (tab = 'mine')}>{__t('My own')}</button></p>{/if}
      {#if city.listings.length === 30 || page > 0}
        <div class="row pager">
          <button class="small" disabled={page === 0} onclick={() => doBrowse(page - 1)}>‹ Previous</button>
          <span class="small muted">Page {page + 1}</span>
          <button class="small" disabled={city.listings.length < 30} onclick={() => doBrowse(page + 1)}>Next ›</button>
        </div>
      {/if}
    </div>
  {:else if tab === 'sell'}
    <div class="panel stack">
      {#if picked && !screen.phone}
        <article class="card big {rarityOf(picked)}" bind:this={form}>
          {@render card(picked)}
          <div class="sellform">
            {@render terms(picked)}
            <div class="row">
              {@render put()}
              <button onclick={() => (sellId = null)}>Cancel</button>
            </div>
          </div>
        </article>
      {:else}
        <p class="small">Pick an item from your bag.<Info>The fee ({feePct(sideOf(c.side)?.fx)}%, at least 1 gold; half for your guild only, one and a half times for everyone) is kept even if it doesn't sell; a sale pays you the price minus a 5% cut. Locked and worn items can't be listed.</Info></p>
      {/if}
      {#if picked && screen.phone}
        <PhoneSheet title={__t('Sell at the auction')} at={String(picked.id)} onclose={() => (sellId = null)}>
          <article class="card {rarityOf(picked)}">{@render card(picked)}</article>
          <div class="sellform sheet">{@render terms(picked)}</div>
          <PhoneBar>{@render put()}</PhoneBar>
        </PhoneSheet>
      {/if}
      {#if sellable.length === 0}<p class="empty muted">Nothing in your bag can be listed.</p>{:else}<ItemTools view={sellView} items={sellable} placeholder="Filter your bag" />{/if}
      {#each sellGroups as g (g.key)}
      {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
      <div class="bag">
        {#each g.items as e (e.id)}
          <button class="bagitem {rarityOf(e)}" class:on={e.id === sellId} onclick={() => pick(e)} title={e.name}>
            <ItemIcon e={e} rarity={rarityOf(e)} size={36} />
            <span class="bn {rarityOf(e)}">{e.name ?? e.item.name}</span>
            <span class="small"><Price n={e.value} /></span>
          </button>
        {/each}
      </div>
      {/each}
    </div>
  {/if}
</div>

<style>
  .what { display: flex; flex-wrap: wrap; gap: 0.35rem; align-items: center; }
  .locked { display: flex; gap: 0.7rem; align-items: center; }
  .locked p { margin: 0; }
  .lock { font-size: 1.6rem; }
  .icon { padding: 0.5rem 0.7rem; }
  @media (max-width: 500px) { .find select { flex: 1 1 6rem; min-width: 0; } }   /* the order, the filters and ↻ on one line */
  .slotchips { display: flex; gap: 0.3rem; overflow-x: auto; padding-bottom: 0.2rem; scrollbar-width: thin; }
  .empty { text-align: center; padding: 1.5rem 0; margin: 0; }
  .dim { opacity: 0.5; }
  .trash { --rc: var(--trash); } .common { --rc: var(--common); } .uncommon { --rc: var(--uncommon); } .rare { --rc: var(--rare); }
  .epic { --rc: var(--epic); } .legendary { --rc: var(--legendary); } .mythical { --rc: var(--mythical); } .secret { --rc: var(--secret); }
  /* a lot: its name opens everything about the piece, right under the row */
  .nmb { color: var(--rc); font: inherit; font-weight: 600; text-align: left; text-decoration: none; overflow-wrap: anywhere; min-height: 0; padding: 0; }
  .nmb:hover { text-decoration: underline; }
  @media (pointer: coarse) { .nmb { margin-inline: -0.4rem; } }
  .facts { display: flex; flex-wrap: wrap; align-items: center; gap: 0.15rem 0.6rem; }
  .facts :global(.vs > [role='img'] + :last-child) { flex: 1 1 7rem; }   /* the arrow and the one thing it says stay on one line */
  .open p { margin: 0 0 0.4rem; }
  .open { padding: 0.4rem 0.7rem 0.7rem; margin-bottom: 0.3rem; background: var(--panel-2); border-radius: var(--r-2); }
  .scopetag { color: var(--accent); font-weight: 600; }
  .nb { white-space: nowrap; }
  /* the piece you are about to put up */
  .card { --rc: var(--common); color: var(--text); display: flex; flex-direction: column; gap: 0.45rem; padding: 0.7rem 0.75rem;
    border-radius: 10px; border: 1px solid color-mix(in srgb, var(--rc) 35%, var(--line)); border-left: 4px solid var(--rc);
    background: linear-gradient(160deg, color-mix(in srgb, var(--rc) 8%, var(--panel-2)), var(--panel) 60%); }
  .card.trash { --rc: var(--trash); } .card.uncommon { --rc: var(--uncommon); } .card.rare { --rc: var(--rare); }
  .card.epic { --rc: var(--epic); } .card.legendary { --rc: var(--legendary); } .card.mythical { --rc: var(--mythical); } .card.secret { --rc: var(--secret); }
  .card.big { max-width: 34rem; scroll-margin: 4rem 0 1rem; }
  .top { display: flex; gap: 0.6rem; align-items: center; }
  .ttl { display: flex; flex-direction: column; min-width: 0; }
  .nm { font-weight: 600; color: var(--rc); overflow: hidden; text-overflow: ellipsis; }
  .ench { text-shadow: 0 0 8px rgba(201, 161, 74, 0.8); }
  .meta { font-size: max(0.78rem, var(--fs-min)); color: var(--muted); }
  .rtag { color: var(--rc); text-transform: capitalize; margin-right: 0.25rem; }
  .bad { color: var(--bad-text); }
  .sellform { display: flex; flex-direction: column; gap: 0.45rem; border-top: 1px dashed var(--line); padding-top: 0.55rem; }
  .sellform.sheet { border: 0; padding: 0.7rem 0 0.9rem; }
  .sum { display: grid; grid-template-columns: 1fr auto; gap: 0.15rem 1rem; max-width: 20rem; }
  .bag { display: grid; grid-template-columns: repeat(auto-fill, minmax(7.2rem, 1fr)); gap: 0.4rem; }
  .bagitem { color: var(--text); display: flex; flex-direction: column; align-items: center; gap: 0.2rem; padding: 0.5rem 0.3rem; min-width: 0;
    border-color: color-mix(in srgb, var(--rc) 30%, var(--line)); }
  .bagitem.on { border-color: var(--accent); box-shadow: 0 0 0 2px color-mix(in srgb, var(--accent) 40%, transparent); }
  .bn { font-size: max(0.78rem, var(--fs-min)); color: var(--rc); max-width: 100%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  /* v0.22.12: on a phone a long name takes two lines instead of ending in "…" after a few letters. */
  @media (max-width: 500px) { .bn { white-space: normal; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; line-clamp: 2; overflow-wrap: anywhere; line-height: 1.2; } }
  .pager { justify-content: center; }
  .grouptoggle { display: inline-flex; gap: 0.35rem; align-items: center; }
  .fbtn { background: transparent; border-style: dashed; }
  .fbtn.on { border-color: var(--accent); color: var(--accent); }
  .adv { display: flex; flex-direction: column; gap: 0.35rem; padding: 0.5rem 0.6rem; border: 1px solid var(--line); border-radius: 8px; background: rgba(0, 0, 0, 0.15); }
  .adv .fg { display: flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; }
  .adv .fl { min-width: 4.4rem; color: var(--muted); }
  .adv .fl2 { color: var(--muted); margin-left: 0.6rem; }
  .adv .lv { width: 4.5rem; } .adv .lv.wide { width: 6.5rem; }
</style>
