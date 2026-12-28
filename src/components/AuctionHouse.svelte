<script lang="ts">
  import { num } from '../lib/num';
  import { tick } from 'svelte';
  import { store } from '../lib/store';
  import TemperMark from './TemperMark.svelte';
  import Price from './Price.svelte';
  import Metal from './Metal.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import Info from './Info.svelte';
  import Tabs from './Tabs.svelte';
  import { confirm } from '../lib/ask.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry, itemCat } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  // v0.8.9: the auction house, redrawn as a market board: tabs for buying, selling and your own
  // listings, item cards tinted by rarity, slot chips with icons, quick prices and a clear payout.
  import ItemIcon from './ItemIcon.svelte';
  import ItemCompare from './ItemCompare.svelte';
  import MaterialMarket from './MaterialMarket.svelte';
  import PhoneBar from './PhoneBar.svelte';
  import PhoneSheet from './PhoneSheet.svelte';
  import { screen } from '../lib/screen.svelte';
  import AuctionScope from './AuctionScope.svelte';
  import SlotIcon from './SlotIcon.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { auctionCut, listingFee, SCOPE_ICON, SCOPE_LABEL, AH_SCOPES, browse, buyListing, cancelListing, city, listItem, loadMyMats, matMarket, type Listing } from '../lib/city.svelte';
  import { against, wornOf } from '../lib/gearslots';
  import { itemNums, numRows, numText } from '../lib/itemnums';
  import { baseStatList, bonusList, grandLine } from '../lib/itemtext';
  import { ARMOR_INFO, SLOTS, SLOT_LABEL, itemTier, rarityName, type InventoryEntry, type Slot } from '../lib/types';
  import type { AhFilters, AhScope } from '../lib/city.svelte';
  import { sideOf } from '../lib/sides.svelte';

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const cs = $derived(city.state!);
  const gold = $derived(c.gold);

  type Tab = 'buy' | 'sell' | 'mine';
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
  let comparing = $state<number | null>(null);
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
  const lotGroups = $derived.by(() => {
    if (!groupLots) return [{ key: 'all', label: '', items: city.listings }];
    const out: { key: string; label: string; items: typeof city.listings; o: number; s: number }[] = [];
    for (const l of city.listings) {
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
    const h = Math.floor(ms / 3600000), m = Math.ceil((ms % 3600000) / 60000);
    return h > 0 ? `${h}h ${m}m` : `${m}m`;
  }
  /** Share of the 48 h listing time still left, 0..1. */
  const leftShare = (l: Listing) =>
    Math.max(0, Math.min(1, (new Date(l.expires_at).getTime() - now) / Math.max(1, new Date(l.expires_at).getTime() - new Date(l.created_at).getTime())));

  const rarityOf = (e: InventoryEntry) => e.rarity ?? e.item.rarity;
  const wearing = $derived(wornOf(me.inventory));
  const VERSUS: Record<string, (n: string, name: string) => string> = {
    atk: (n, o) => __t('{0} attack vs {1}', [n, o]), def: (n, o) => __t('{0} armor vs {1}', [n, o]), spell_power: (n, o) => __t('{0} spell power vs {1}', [n, o]),
    belt_uses: (n, o) => __t('{0} uses per fight vs {1}', [n, o]), belt_carry: (n, o) => __t('{0} carried of each vs {1}', [n, o]),
    capacity: (n, o) => __t('{0} bag slots vs {1}', [n, o]),
  };
  /** The main numbers next to those of the piece you wear (v0.40.7: the same piece that the bag compares with, and named). */
  function versus(e: InventoryEntry): { text: string; up: boolean }[] {
    const o = against(wearing, e);
    if (!o) return [];
    const a = itemNums(e), b = itemNums(o.on), name = o.on.name ?? o.on.item.name;
    const on = o.at === 'hand1' ? __t('{0} (main hand)', [name]) : o.at === 'hand2' ? __t('{0} (off hand)', [name]) : name;
    return numRows(a, b).filter((r) => r.key in VERSUS && Math.abs((a[r.key] ?? 0) - (b[r.key] ?? 0)) > 1e-6).map((r) => {
      const d = (a[r.key] ?? 0) - (b[r.key] ?? 0);
      return { text: `${d > 0 ? '▲' : '▼'} ${VERSUS[r.key](numText(r, Math.abs(d)), on)}`, up: d > 0 };
    });
  }
  const CHIPS = $derived<string[]>(['', ...SLOTS, 'tome']);
  const chipLabel = (s: string) => (s ? (SLOT_LABEL[s as Slot] ?? s) : 'All');
</script>

{#snippet card(e: InventoryEntry)}
  {@const r = rarityOf(e)}
  <div class="top">
    <ItemIcon e={e} rarity={r} size={46} />
    <div class="ttl">
      <span class="nm {r}" class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
      <span class="meta">
        <span class="rtag {r}">{rarityName(r)}</span>
        {SLOT_LABEL[e.item.slot] ?? e.item.slot}
        · <Metal t={itemTier(e.item)} of={e.item} />
      </span>
    </div>
  </div>
  <div class="chips">
    {#each baseStatList(e) as s}<span class="st">{s}</span>{/each}
    {#if e.temper || e.heart}<span class="st"><TemperMark {e} /></span>{/if}
    {#each bonusList(e) as b}<span class="st bonus" class:grand={grandLine(b)}>{b}</span>{/each}
  </div>
  {#each versus(e) as v}<div class="small" class:good={v.up} class:bad={!v.up}>{v.text}</div>{/each}
  <ItemCompare {e} compare={comparing === e.id} />
  {#if e.item.slot !== 'tome'}
    <button class="link small cmpbtn" onclick={() => (comparing = comparing === e.id ? null : e.id)}>{comparing === e.id ? 'Hide comparison' : '⇄ Compare with what I wear'}</button>
  {/if}
  {#if e.max_durability}
    <div class="small muted" class:bad={e.durability !== null && e.durability <= 0}>Durability {e.durability}/{e.max_durability}</div>
  {/if}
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
                <span>Listing fee now</span><span class="bad">−{num(fee(sellPrice))}g</span>
                <span>House cut when sold</span><span class="bad">−{num(auctionCut(sellPrice))}g</span>
                <span><strong>You get when sold</strong></span><span class="good"><strong>{(sellPrice - auctionCut(sellPrice)).toLocaleString()}g</strong></span>
              </div>
            {/if}
            {#if openListings >= cs.auction_max_listings}<p class="small bad">You already have {cs.auction_max_listings} listings up.</p>{/if}
{/snippet}
{#snippet put()}
              <button class="primary" disabled={game.busy || sellPrice < 1 || gold < fee(sellPrice || 1) || openListings >= cs.auction_max_listings} onclick={confirmSell}>
                List for {Math.floor(sellPrice || 0).toLocaleString()}g
              </button>
{/snippet}

<div class="ah stack">
  {#if open}
    <Tabs fill label="Auction house" value={tab} onpick={(v) => (tab = v as typeof tab)} tabs={[
      { id: 'buy', label: 'Buy' }, { id: 'sell', label: 'Sell' },
      { id: 'mine', label: 'My listings', count: openListings + matOpen || undefined, points: waiting + matWaiting || undefined, title: __t('{0} of {1} items and {2} of {3} materials listed', [openListings, cs.auction_max_listings, matOpen, matMarket.max]) }]} />
  {/if}
  {#if open}
    <div class="what" role="radiogroup" aria-label="What to trade">
      <button class="chip" class:on={what === 'items'} role="radio" aria-checked={what === 'items'} onclick={() => (what = 'items')}>⚔ Items{#if tab === 'mine' && waiting}<span class="badge">{waiting}</span>{/if}</button>
      <button class="chip" class:on={what === 'mats'} role="radio" aria-checked={what === 'mats'} onclick={() => (what = 'mats')}>⛏ Materials{#if tab === 'mine' && matWaiting}<span class="badge">{matWaiting}</span>{/if}</button>
      <Info>{what === 'mats' ? 'Ore, wood, herbs, hides, gems, ingots, planks, leather and essence from the Resource Bag, and dishes and drinks from the Larder.' : 'Gear, tools and tomes from your bag.'} Listings last 48 hours.</Info>
    </div>
  {/if}

  {#if !open}
    <div class="panel locked">
      <span class="lock" aria-hidden="true">🔒</span>
      <p>The auction house opens to you at <strong>level {cs.auction_level}</strong>. You are level {c.level}.</p>
    </div>
  {:else if what === 'mats'}
    <MaterialMarket {tab} />
  {:else if tab === 'buy'}
    <div class="panel stack">
      <form class="row" onsubmit={(e) => { e.preventDefault(); doBrowse(0); }}>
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
        <button type="button" class="icon" title="Refresh" aria-label="Refresh" disabled={city.browsing} onclick={() => doBrowse(page)}>↻</button>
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
      {#if city.listings.length === 0}
        <p class="empty muted">{city.browsing ? 'Looking…' : 'Nothing for sale here yet.'}</p>
      {/if}
      {#each lotGroups as g (g.key)}
      {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
      <div class="grid" class:dim={city.browsing}>
        {#each g.items as l (l.id)}
          {@const mine = l.seller === c.name}
          {@const r = rarityOf(l.entry)}
          <article class="card {r}">
            {@render card(l.entry)}
            <footer>
              <div class="price">
                <strong class="gold"><Price n={l.price} /></strong>
                <span class="small muted">{#if l.scope && l.scope !== 'global'}<span class="scopetag" title="Only for {SCOPE_LABEL[l.scope].toLowerCase()}">{SCOPE_ICON[l.scope]} {l.scope === 'guild' ? 'Guild' : 'Kingdom'}</span>{" "}{/if}{mine ? 'your listing' : `by ${l.seller}`} · {left(l.expires_at) ?? 'ending'}</span>
              </div>
              <button disabled={game.busy || mine || gold < l.price}
                title={gold < l.price ? `You need ${(l.price - gold).toLocaleString()} more gold` : undefined}
                onclick={async () => { if (await confirm(`Buy ${l.entry.name} for ${l.price.toLocaleString()} gold?`, { yes: 'Buy' })) void buyListing(l.id); }}>
                {mine ? 'Yours' : gold < l.price ? 'Too dear' : 'Buy'}
              </button>
            </footer>
          </article>
        {/each}
      </div>
      {/each}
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
        <p class="small">Pick an item from your bag.<Info>The fee (2%, at least 1g; half for your guild only, one and a half times for everyone) is kept even if it doesn't sell; a sale pays you the price minus a 5% cut. Locked and worn items can't be listed.</Info></p>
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
            <span class="small muted">{e.value}g</span>
          </button>
        {/each}
      </div>
      {/each}
    </div>
  {:else}
    <div class="panel stack">
      {#if cs.my_listings.length === 0}<p class="empty muted">You have nothing listed. Use the Sell tab.</p>{/if}
      <div class="grid">
        {#each cs.my_listings as l (l.id)}
          {@const st = l.status === 'sold' ? 'sold' : l.status === 'returned' ? 'back' : l.expired ? 'expired' : 'live'}
          <article class="card {rarityOf(l.entry)} st-{st}">
            <span class="ribbon">{st === 'sold' ? 'Sold' : st === 'back' ? 'Taken back' : st === 'expired' ? 'Expired' : 'On sale'}</span>
            {@render card(l.entry)}
            {#if st === 'live'}<div class="timebar"><i style="width:{leftShare(l) * 100}%"></i></div>{/if}
            <footer>
              <div class="price">
                <strong class="gold"><Price n={l.price} /></strong>
                <span class="small muted">
                  {st === 'sold' ? `${l.buyer} paid; you got ${(l.price - auctionCut(l.price)).toLocaleString()}g`
                  : st === 'live' ? `ends in ${left(l.expires_at) ?? 'a moment'}`
                  : st === 'expired' ? 'Not sold. Collect it.' : 'Back in your bag'}
                </span>
              </div>
              {#if l.status === 'open'}
                <button class:primary={l.expired} disabled={game.busy} onclick={() => cancelListing(l.id)}>{l.expired ? 'Collect' : 'Take back'}</button>
              {/if}
            </footer>
          </article>
        {/each}
      </div>
    </div>
  {/if}
</div>

<style>
  .grouptoggle { display: inline-flex; gap: 0.35rem; align-items: center; }
  .head { display: flex; flex-direction: column; gap: 0.6rem; background:
    linear-gradient(135deg, color-mix(in srgb, var(--accent) 12%, var(--panel)) 0%, var(--panel) 55%); }
  .banner { display: flex; gap: 0.8rem; align-items: center; }
  .banner p { margin: 0; }
  .seal { width: 3rem; height: 3rem; flex: none; display: grid; place-items: center; font-size: 1.6rem; border-radius: 50%;
    border: 2px solid var(--accent); background: radial-gradient(circle, color-mix(in srgb, var(--accent) 25%, transparent), transparent 70%); }
  .pills { display: flex; flex-wrap: wrap; gap: 0.35rem; }
  .pill { font-size: 0.8rem; padding: 0.15rem 0.6rem; border-radius: 999px; border: 1px solid var(--line); background: var(--bg); }
  .pill.gold { color: var(--accent); border-color: color-mix(in srgb, var(--accent) 50%, transparent); }
  .pill.good { color: var(--good); }
  .tabs { display: flex; gap: 0.3rem; border-bottom: 1px solid var(--line); margin: 0 -1rem -1rem; padding: 0 0.6rem; }
  .tabs button { border: none; border-bottom: 2px solid transparent; border-radius: 0; background: none; position: relative; padding: 0.5rem 0.8rem; }
  .badge { margin-left: 0.35rem; font-size: max(0.7rem, var(--fs-min)); background: var(--accent); color: #1a1408; border-radius: 999px; padding: 0 0.4rem; }
  .what { display: flex; flex-wrap: wrap; gap: 0.35rem; align-items: center; }
  .locked { display: flex; gap: 0.7rem; align-items: center; }
  .locked p { margin: 0; }
  .lock { font-size: 1.6rem; }
  .icon { padding: 0.5rem 0.7rem; }
  .slotchips { display: flex; gap: 0.3rem; overflow-x: auto; padding-bottom: 0.2rem; scrollbar-width: thin; }
  .empty { text-align: center; padding: 1.5rem 0; margin: 0; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(15.5rem, 1fr)); gap: 0.6rem; transition: opacity 0.2s; }
  .grid.dim { opacity: 0.5; }
  .card { --rc: var(--common); color: var(--text); position: relative; display: flex; flex-direction: column; gap: 0.45rem; padding: 0.7rem 0.75rem;
    border-radius: 10px; border: 1px solid color-mix(in srgb, var(--rc) 35%, var(--line)); border-left: 4px solid var(--rc);
    background: linear-gradient(160deg, color-mix(in srgb, var(--rc) 8%, var(--panel-2)), var(--panel) 60%); }
  .card.big { max-width: 34rem; scroll-margin: 4rem 0 1rem; }
  .trash { --rc: var(--trash); } .common { --rc: var(--common); } .uncommon { --rc: var(--uncommon); } .rare { --rc: var(--rare); }
  .epic { --rc: var(--epic); } .legendary { --rc: var(--legendary); } .mythical { --rc: var(--mythical); }
  .top { display: flex; gap: 0.6rem; align-items: center; }
  .ttl { display: flex; flex-direction: column; min-width: 0; }
  .nm { font-weight: 600; color: var(--rc); overflow: hidden; text-overflow: ellipsis; }
  .ench { text-shadow: 0 0 8px rgba(201, 161, 74, 0.8); }
  .meta { font-size: max(0.78rem, var(--fs-min)); color: var(--muted); }
  .rtag { color: var(--rc); text-transform: capitalize; margin-right: 0.25rem; }
  .scopetag { color: var(--accent); font-weight: 600; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .st { font-size: max(0.75rem, var(--fs-min)); padding: 0.05rem 0.45rem; border-radius: 6px; background: var(--bg); border: 1px solid var(--line); }
  .st.grand.bonus { color: #f0c45c; border-color: color-mix(in srgb, #f0c45c 55%, var(--line)); }
  .st.bonus { color: var(--uncommon); border-color: color-mix(in srgb, var(--uncommon) 35%, var(--line)); }
  footer { margin-top: auto; display: flex; align-items: center; justify-content: space-between; gap: 0.5rem; padding-top: 0.45rem; border-top: 1px dashed var(--line); }
  .price { display: flex; flex-direction: column; min-width: 0; }
  .gold { color: var(--accent); font-size: 1.05rem; }
  .good { color: var(--good); } .bad { color: var(--bad-text); }
  .ribbon { position: absolute; top: 0.5rem; right: 0.5rem; font-size: max(0.68rem, var(--fs-min)); text-transform: uppercase; letter-spacing: 0.06em;
    padding: 0.05rem 0.45rem; border-radius: 4px; background: var(--bg); border: 1px solid var(--line); color: var(--muted); }
  .st-live .ribbon { color: var(--accent); border-color: var(--accent); }
  .st-sold .ribbon { color: var(--good); border-color: var(--good); }
  .st-expired .ribbon { color: var(--bad-text); border-color: var(--bad); }
  .st-back, .st-sold { opacity: 0.8; }
  article[class*='st-'] .top { padding-right: 4.6rem; }
  .timebar { height: 4px; border-radius: 2px; background: var(--bg); overflow: hidden; }
  .timebar i { display: block; height: 100%; background: var(--accent); }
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
  @media (max-width: 600px) {
    .grid { grid-template-columns: 1fr; }
    .seal { width: 2.4rem; height: 2.4rem; font-size: 1.25rem; }
  }
  .cmpbtn { align-self: flex-start; }
  .fbtn { background: transparent; border-style: dashed; }
  .fbtn.on { border-color: var(--accent); color: var(--accent); }
  .adv { display: flex; flex-direction: column; gap: 0.35rem; padding: 0.5rem 0.6rem; border: 1px solid var(--line); border-radius: 8px; background: rgba(0, 0, 0, 0.15); }
  .adv .fg { display: flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; }
  .adv .fl { min-width: 4.4rem; color: var(--muted); }
  .adv .fl2 { color: var(--muted); margin-left: 0.6rem; }
  .adv .lv { width: 4.5rem; } .adv .lv.wide { width: 6.5rem; }
</style>
