<script lang="ts">
  import { num } from '../lib/num';
  import { store } from '../lib/store';
  import MatMark from './MatMark.svelte';
  import Price from './Price.svelte';
  import Metal from './Metal.svelte';
  import { __t, plural } from '../lib/i18n/index.svelte';
  import { screen } from '../lib/screen.svelte';
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import { confirm } from '../lib/ask.svelte';
  // v0.9.2: the Junk Dealer: the only buyer for items and materials, and an odd hourly stock.
  import ItemDetails from './ItemDetails.svelte';
  import BrewIcon from './BrewIcon.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { onMount } from 'svelte';
  import { resTint } from '../lib/hearts';
  import { itemGlyph, RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { game, sell, sellBulk, sellResource, serverNow } from '../lib/game.svelte';
  import { whileSeen } from '../lib/seen';
  import { JUNK_DEALER, bidJunk, city, junk, loadCity, loadJunk, type JunkOffer } from '../lib/city.svelte';
  import { baseStatList } from '../lib/itemtext';
  import { precious } from '../lib/precious';
  import { prefs } from '../lib/prefs.svelte';
  import { SLOT_LABEL, itemTier, rarityName, type InventoryEntry, type ItemTemplate, tierName } from '../lib/types';
  const RARITY_RANK: Record<string, number> = { trash: 0, common: 1, uncommon: 2, rare: 3, epic: 4, legendary: 5, mythical: 6 };

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const gold = $derived(c.gold);
  // v0.12.4: lots are auctioned, so keep the cart fresh while it is open.
  onMount(() => {
    void loadJunk();
    return whileSeen(() => { if (!game.busy) return loadJunk(); }, 15_000);
  });

  // v0.31.3: two sides of the stall, each a tab: what he buys from you (first: that is what most come for) and
  // his cart. Before, selling sat under the whole cart and many never found it.
  type Side = 'sell' | 'cart';
  let side = $state<Side>(store.get('tv-junk-side') === 'cart' ? 'cart' : 'sell');
  function pickSide(v: Side) { side = v; store.set('tv-junk-side', v); }

  let now = $state(serverNow());
  $effect(() => {
    const t = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(t);
  });
  const left = $derived(junk.next_at ? Math.max(0, Math.floor((new Date(junk.next_at).getTime() - now) / 1000)) : 0);
  let reloaded = '';
  $effect(() => {
    if (junk.next_at && left === 0 && reloaded !== junk.next_at) {
      reloaded = junk.next_at;
      setTimeout(() => void loadJunk(), 1500);
    }
  });
  const mmss = (s: number) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
  const lotKey = (o: JunkOffer) => `${o.hour}-${o.slot}`;
  const endsIn = (o: JunkOffer) => (o.ends_at ? Math.max(0, Math.floor((new Date(o.ends_at).getTime() - now) / 1000)) : null);
  // A lot that just closed: fetch the cart again so the winner sees it gone.
  let closedSeen = new Set<string>();
  $effect(() => {
    for (const o of junk.stock) {
      const k = `${lotKey(o)}@${o.ends_at}`;
      if (o.ends_at && endsIn(o) === 0 && !closedSeen.has(k)) {
        closedSeen.add(k);
        setTimeout(() => void loadJunk(), 1500);
      }
    }
  });
  // v0.15.4: the full details of a lot, or of a thing in your bag, open under its row.
  let openLot = $state<string | null>(null);
  let openSell = $state<number | null>(null);
  let amounts = $state<Record<string, number>>({});
  const amountOf = (o: JunkOffer) => Math.max(o.min_bid, amounts[lotKey(o)] ?? 0);
  async function bid(o: JunkOffer) {
    const a = amountOf(o);
    if (a >= 10000 && !await confirm(`Bid ${a.toLocaleString()} gold on ${o.qty > 1 ? `${o.qty} × ` : ''}${o.name}? The gold is held until someone outbids you.`, { yes: 'Bid' })) return;
    await bidJunk(o, a);
    delete amounts[lotKey(o)];
  }

  const KIND_LABEL: Record<JunkOffer['kind'], string> = {
    oddity: 'Oddity', find: 'Pawned find', crafted: 'Crafted', tool: 'Tool', consumable: 'Bundle', resource: 'Materials',
  };
  function glyph(o: JunkOffer): { kind: string; tint?: string } {
    if (o.item) return { kind: itemGlyph(o.item as ItemTemplate, game.weaponTypes) };
    if (o.kind === 'resource') {
      const r = game.resources[o.ref];
      return { kind: (r && RESOURCE_GLYPH[r.kind]) ?? 'ore', tint: r ? RESOURCE_TINT[r.kind] : undefined };
    }
    return { kind: 'potion', tint: '#7fb0d8' };
  }
  const stats = (t: ItemTemplate) =>
    baseStatList({ item: t, quality_mult: 1, rarity: t.rarity, name: t.name } as InventoryEntry);

  // ---- selling ----
  const bag = $derived(me.inventory.filter((e) => !e.equipped));
  // v0.9.9: sorted and grouped like the bag.
  const sellView = new ItemView<InventoryEntry>('junk-sell', fromEntry, (e) => SLOT_LABEL[e.item.slot] ?? e.item.slot);
  const sellGroups = $derived(sellView.apply(bag, game.weaponTypes));
  /** v0.41.0: on a phone the first twenty; the list is part of the page there, not a box that scrolls inside it. */
  let allSell = $state(false);
  const sellCount = $derived(sellGroups.reduce((a, g) => a + g.items.length, 0));
  const sellShown = $derived.by(() => {
    let left = allSell || !screen.phone || sellCount <= 24 ? Infinity : 20;
    return sellGroups.map((g) => { const items = g.items.slice(0, left); left -= items.length; return { ...g, items, n: g.items.length }; }).filter((g) => g.items.length);
  });
  const rank = (e: InventoryEntry) => RARITY_RANK[e.rarity ?? e.item.rarity] ?? 1;
  const valueOf = (e: InventoryEntry) => e.value ?? e.item.value;
  let picked = $state<Set<number>>(new Set());
  const pickedList = $derived(bag.filter((e) => picked.has(e.id) && !e.locked));
  const pickedGold = $derived(pickedList.reduce((a, e) => a + valueOf(e), 0));
  function toggle(id: number) {
    const n = new Set(picked);
    if (n.has(id)) n.delete(id);
    else n.add(id);
    picked = n;
  }
  const pickWhere = (fn: (e: InventoryEntry) => boolean) => (picked = new Set(bag.filter((e) => !e.locked && fn(e)).map((e) => e.id)));
  // v0.17.4: materials and spare consumables join the same sale, in any amount.
  let resPick = $state<Record<string, number>>({});
  let consPick = $state<Record<string, number>>({});
  const clampQty = (v: number, max: number) => Math.max(0, Math.min(max, Math.floor(Number(v) || 0)));
  const resPicked = $derived(Object.fromEntries(Object.entries(resPick).map(([k, q]) => [k, clampQty(q, me.resources?.[k] ?? 0)]).filter(([, q]) => (q as number) > 0)) as Record<string, number>);
  const resGold = $derived(Object.entries(resPicked).reduce((a, [k, q]) => a + q * (game.resources[k]?.value ?? 0), 0));
  /** What you carry, brews in every form too, comes with the state of the city (v0.38.7). */
  const consInfo = $derived(Object.fromEntries((city.state?.shop ?? []).map((k) => [k.id, k])));
  onMount(() => {
    if (!city.state) void loadCity();
  });
  const consPrice = (id: string) => Math.max(1, Math.floor((consInfo[id]?.price ?? 0) * 0.25));
  const pouch = $derived(Object.entries(city.state?.pouch ?? {}).filter(([id, n]) => n > 0 && consInfo[id]).map(([id, n]) => ({ ...consInfo[id], n })));
  const consPicked = $derived(Object.fromEntries(Object.entries(consPick).map(([k, q]) => [k, clampQty(q, city.state?.pouch?.[k] ?? 0)]).filter(([, q]) => (q as number) > 0)) as Record<string, number>);
  const consGold = $derived(Object.entries(consPicked).reduce((a, [k, q]) => a + q * consPrice(k), 0));
  let showCons = $state(false);
  const pickedCount = $derived(pickedList.length + Object.values(resPicked).reduce((a, q) => a + q, 0) + Object.values(consPicked).reduce((a, q) => a + q, 0));
  const totalGold = $derived(pickedGold + resGold + consGold);
  const pickedWhat = $derived([
    pickedList.length ? `${pickedList.length} item${pickedList.length === 1 ? '' : 's'}` : '',
    Object.keys(resPicked).length ? `${Object.values(resPicked).reduce((a, q) => a + q, 0).toLocaleString()} material${Object.values(resPicked).reduce((a, q) => a + q, 0) === 1 ? '' : 's'}` : '',
    Object.keys(consPicked).length ? `${Object.values(consPicked).reduce((a, q) => a + q, 0).toLocaleString()} consumable${Object.values(consPicked).reduce((a, q) => a + q, 0) === 1 ? '' : 's'}` : '',
  ].filter(Boolean).join(' + '));
  async function sellPicked() {
    if (!pickedCount) return;
    if (!await confirm(`Sell ${pickedWhat} for ${totalGold.toLocaleString()} gold?`, { yes: 'Sell' })) return;
    if (await sellBulk(pickedList.map((e) => e.id), resPicked, consPicked)) {
      picked = new Set(); resPick = {}; consPick = {};
      void loadCity();
    }
  }
  async function sellOne(e: InventoryEntry) {
    if ((prefs.confirmSell || (prefs.confirmGood && precious(e))) && !await confirm(`Sell ${e.name ?? e.item.name} for ${num(valueOf(e))} gold?`, { yes: 'Sell' })) return;
    void sell(e.id);
  }
  const mats = $derived(
    Object.entries(me.resources ?? {})
      .filter(([, n]) => n > 0)
      .map(([id, n]) => ({ r: game.resources[id], id, n }))
      .filter((x) => x.r)
      .sort((a, b) => a.r.sort - b.r.sort),
  );
  const matsGold = $derived(mats.reduce((a, x) => a + x.n * x.r.value, 0));
  let showMats = $state(false);
  const sellItems = $derived(bag.filter((e) => !e.locked).length);
  // v0.13.1: filter the materials too (kind, tier, name).
  let matKind = $state('all');
  let matTier = $state(0);
  let matQ = $state('');
  const matKinds = $derived([...new Set(mats.map((x) => x.r.kind))]);
  const matTiers = $derived([...new Set(mats.map((x) => x.r.tier))].sort((a, b) => a - b));
  const matsShown = $derived(mats.filter((x) => (matKind === 'all' || x.r.kind === matKind) && (!matTier || x.r.tier === matTier) &&
    (!matQ.trim() || x.r.name.toLowerCase().includes(matQ.trim().toLowerCase()))));
  /** The ready-made picks of the Sell tab. */
  const PICKS: Record<string, () => void> = {
    junk: () => pickWhere((e) => rank(e) === 0 && !e.enchanted),
    common: () => pickWhere((e) => rank(e) <= 1 && !e.enchanted),
    uncommon: () => pickWhere((e) => rank(e) <= 2 && !e.enchanted),
    low: () => pickWhere((e) => e.item.min_level <= c.level - 5 && rank(e) <= 2 && !e.enchanted),
    shown: () => pickWhere((e) => sellView.pass(e, game.weaponTypes)),
    none: () => { picked = new Set(); resPick = {}; consPick = {}; },
  };
</script>

<div class="stack">
  <Tabs fill label="Junk Dealer" value={side} onpick={(v) => pickSide(v as typeof side)}
    tabs={[{ id: 'sell', label: 'Sell to him', count: sellItems }, { id: 'cart', label: 'Buy from his cart', count: junk.stock.length }]} />
  {#if side === 'cart'}
  <div class="panel stack">
    <div class="spread">
      <h3>On the cart in {junk.city_name}<Info><p><em>“{JUNK_DEALER.hello}”</em> {junk.city === 'hearthmoor' ? JUNK_DEALER.name : `a cousin of ${JUNK_DEALER.name}, in ${junk.city_name}`}</p><p>He is the only one who buys your items and materials for ready gold (other heroes buy both at the auction house). Tap <strong>All details</strong> on a lot, or the name of a thing in your bag, to see its tier, every stat and what it needs. His cart changes every hour. <strong>Every city's dealer has his own cart</strong>: everyone in {junk.city_name} bids on this one, and a dealer in a guild city leans towards finds for his land's level. <strong>Everything is auctioned:</strong> the first bid must meet the starting price, each new bid must beat the last by 5%, and when nobody outbids for <strong>5 minutes</strong>, the top bidder wins. Your gold is held while you lead and comes back if you are outbid. A lot with bids stays up past the hour until it is won; the winner gets it even while away. Items are rolled when they are handed over, like a drop, so quality, rarity and bonuses may come out better than shown.</p></Info></h3>
      <span class="clock small" title="New junk at the top of every hour; lots nobody bid on go away">🕰 new junk in <strong>{mmss(left)}</strong></span>
    </div>
    <p class="small warn">☠ Some of his finds carry a hidden curse.<Info>☠ Buyer beware: his oddities and pawned finds sometimes carry a <strong>hidden curse</strong>. Nothing shows it at the cart or in your bag. It works as soon as you wear the thing (watch your numbers), and shows itself after your first fight in it. The Smith can lift a known curse, for a price.</Info></p>
    {#if junk.stock.length === 0}<p class="muted small">{junk.loading ? 'He is digging through the cart…' : 'The cart is empty.'}</p>{/if}
    <div class="cart">
      {#each junk.stock as o (lotKey(o))}
        {@const g = glyph(o)}
        {@const r = o.item?.rarity ?? 'common'}
        {@const out = o.bid != null && endsIn(o) === 0}
        <article class="offer {r}" class:out>
          <span class="kind k-{o.kind}">{KIND_LABEL[o.kind]}</span>
          <div class="top">
            {#if o.item || o.kind === 'resource'}<ItemIcon of={o.item as ItemTemplate | undefined} kind={g.kind} rarity={r} tint={g.tint} size={44} />{:else}<BrewIcon k={{ id: o.ref }} size={44} />{/if}
            <div class="ttl">
              <span class="nm">{o.qty > 1 ? `${o.qty} × ` : ''}{o.name}</span>
              {#if o.item}
                <span class="meta">{rarityName(r)} · {SLOT_LABEL[o.item.slot] ?? o.item.slot} · <Metal t={itemTier(o.item)} of={o.item} />{o.item.min_level > 1 ? ` · lv ${o.item.min_level}` : ''}</span>
              {:else if o.kind === 'resource' && game.resources[o.ref]}
                <span class="meta">Material · <Metal t={game.resources[o.ref].tier} /></span>
              {/if}
            </div>
          </div>
          {#if o.item}
            <div class="chips">{#each stats(o.item) as s}<span class="st" class:neg={s.startsWith('-') || s.startsWith('−')}>{s}</span>{/each}</div>
          {/if}
          {#if o.flavor}<p class="flavor small">{o.flavor}</p>{/if}
          <button class="link small more" aria-expanded={openLot === lotKey(o)} onclick={() => (openLot = openLot === lotKey(o) ? null : lotKey(o))}>{openLot === lotKey(o) ? 'Hide details ▴' : 'All details ▾'}</button>
          {#if openLot === lotKey(o)}
            {#if o.item}<ItemDetails item={o.item as ItemTemplate} head={false} />
            {:else if o.kind === 'resource'}<ItemDetails resource={o.ref} qty={o.qty} head={false} />
            {:else}<ItemDetails consumable={o.ref} qty={o.qty} head={false} />{/if}
          {/if}
          <footer>
            <div class="price">
              {#if o.bid != null}
                <strong class="gold"><Price n={o.bid} /></strong>
                <span class="small" class:lead={o.mine}>{o.mine ? 'You lead' : `${o.top ?? 'Someone'} leads`} · {plural(o.bids, 'bid', 'bids')}</span>
                <span class="small muted">{out ? 'sold' : `sold in ${mmss(endsIn(o) ?? 0)} unless outbid`}</span>
              {:else}
                <strong class="gold"><Price n={o.price} /></strong>
                <span class="small muted">starting bid · no bids yet</span>
              {/if}
            </div>
            {#if !out && !o.mine}
              <div class="bid">
                <input type="number" min={o.min_bid} step="1" value={amountOf(o)} aria-label="Your bid"
                  oninput={(e) => (amounts[lotKey(o)] = Math.floor(Number((e.currentTarget as HTMLInputElement).value) || 0))} />
                <button class="primary" disabled={game.busy || gold < amountOf(o)} onclick={() => bid(o)}>
                  {gold < amountOf(o) ? 'Too dear' : 'Bid'}
                </button>
              </div>
            {/if}
          </footer>
        </article>
      {/each}
    </div>
  </div>
  {:else}
  <div class="panel stack">
    {#if bag.length}
      <div class="row small">
        <select aria-label="Pick what to sell" value="" onchange={(ev) => { const s = ev.currentTarget as HTMLSelectElement; PICKS[s.value]?.(); s.value = ''; }}>
          <option value="" disabled>Pick for me…</option>
          <option value="junk">All junk</option>
          <option value="common">Junk + common</option>
          <option value="uncommon">Up to uncommon</option>
          <option value="low">Low level</option>
          <option value="shown">All shown below</option>
          <option value="none">None</option>
        </select>
        <button class="primary" disabled={game.busy || !pickedCount} onclick={sellPicked}>{pickedCount ? `Sell ${pickedWhat} for ${totalGold.toLocaleString()}g` : 'Sell'}</button>
        <Info><p>He pays ready gold for items, materials and spare consumables. Tap a price to sell one thing at once, or tick several and sell them together.</p><p>Locked 🔒 items are never sold. Lock items on the Hero tab.</p></Info>
      </div>
      <ItemTools view={sellView} items={bag} placeholder="Search your bag" />
      <div class="sell">
        {#each sellShown as g (g.key)}
        {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{num(g.n)}</span></h5>{/if}
        {#each g.items as e (e.id)}
          <div class="line" class:on={picked.has(e.id)}>
            <input type="checkbox" checked={picked.has(e.id)} disabled={e.locked} onchange={() => toggle(e.id)} aria-label="Pick {e.name}" />
            <ItemIcon e={e} size={26} />
            <button class="ln link {e.rarity ?? e.item.rarity}" title="Show all details" aria-expanded={openSell === e.id} onclick={() => (openSell = openSell === e.id ? null : e.id)}>{e.locked ? '🔒 ' : ''}{e.name ?? e.item.name} <span class="muted">{openSell === e.id ? '▴' : '▾'}</span></button>
            <span class="small muted">{SLOT_LABEL[e.item.slot] ?? e.item.slot} <Metal t={itemTier(e.item)} of={e.item} coin /></span>
            <button class="small" disabled={game.busy || e.locked} onclick={() => sellOne(e)}>{valueOf(e).toLocaleString()}g</button>
          </div>
          {#if openSell === e.id}<div class="lined"><ItemDetails entry={e} head={false} /></div>{/if}
        {/each}
        {/each}
      </div>
      {#if sellShown.reduce((a, g) => a + g.items.length, 0) < sellCount}<button onclick={() => (allSell = true)}>{__t('Show all {0}', [sellCount])}</button>{/if}
    {:else}
      <p class="muted small">Your bag is empty. Worn gear can't be sold; take it off first.</p>
    {/if}
    {#if mats.length}
      <div class="spread">
        <span class="small">Materials: {mats.length} {mats.length === 1 ? "kind" : "kinds"}, worth {matsGold.toLocaleString()}g</span>
        <button class="link small" onclick={() => (showMats = !showMats)}>{showMats ? 'Hide' : 'Sell materials'}</button>
      </div>
      {#if showMats}
        <div class="row small matf">
          <select bind:value={matKind} aria-label="Material kind"><option value="all">Every kind</option>{#each matKinds as k (k)}<option value={k}>{k[0].toUpperCase() + k.slice(1)}</option>{/each}</select>
          <select bind:value={matTier} aria-label="Tier"><option value={0}>Every tier</option>{#each matTiers as t (t)}<option value={t}>{tierName(t)}</option>{/each}</select>
          <input type="search" bind:value={matQ} placeholder="Search materials" aria-label="Search materials" />
          <span class="muted">{matsShown.length} shown, worth {matsShown.reduce((a, x) => a + x.n * x.r.value, 0).toLocaleString()}g</span>
          <button class="small" title="Put every material shown into the sale, all of each" onclick={() => { for (const x of matsShown) resPick[x.id] = x.n; }}>Pick all shown</button><Info>Type how many of each to sell (any amount), then use the Sell button above to sell them with everything else you picked, or sell one kind at once.</Info>
        </div>
        <div class="mats">
          {#each matsShown as x (x.id)}
            <span class="mat">
              <ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={resTint(x.r, RESOURCE_TINT)} size={22} />
              {x.r.name} <span class="small"><MatMark r={x.r} /></span> <strong>{x.n}</strong>
              <input type="number" class="qty" min="0" max={x.n} placeholder="0" value={resPick[x.id] ?? ''} aria-label="How many {x.r.name} to sell"
                oninput={(e) => (resPick[x.id] = clampQty(Number(e.currentTarget.value), x.n))} />
              <button class="link small" onclick={() => (resPick[x.id] = x.n)}>all</button>
              <button class="link small" disabled={game.busy} title="Sell this many now" onclick={() => { const q = clampQty(resPick[x.id] ?? 1, x.n) || 1; void sellResource(x.id, q).then(() => { delete resPick[x.id]; }); }}>sell {clampQty(resPick[x.id] ?? 1, x.n) || 1} ({((clampQty(resPick[x.id] ?? 1, x.n) || 1) * x.r.value).toLocaleString()}g)</button>
            </span>
          {/each}
        </div>
      {/if}
    {/if}
    {#if pouch.length}
      <div class="spread">
        <span class="small">Consumables in your pouch: {plural(pouch.length, 'kind', 'kinds')} <span class="muted">(he pays a quarter of the Apothecary price)</span></span>
        <button class="link small" onclick={() => (showCons = !showCons)}>{showCons ? 'Hide' : 'Sell consumables'}</button>
      </div>
      {#if showCons}
        <div class="mats">
          {#each pouch as k (k.id)}
            <span class="mat">
              <BrewIcon {k} size={24} />
              {k.name} <strong>{k.n}</strong> <span class="muted small">{num(consPrice(k.id))}g each</span>
              <input type="number" class="qty" min="0" max={k.n} placeholder="0" value={consPick[k.id] ?? ''} aria-label="How many {k.name} to sell"
                oninput={(e) => (consPick[k.id] = clampQty(Number(e.currentTarget.value), k.n))} />
              <button class="link small" onclick={() => (consPick[k.id] = k.n)}>all</button>
            </span>
          {/each}
        </div>
      {/if}
    {/if}
  </div>
  {/if}
</div>

<style>
  .warn { color: #e58a77; }
  .head { background: linear-gradient(135deg, color-mix(in srgb, #8a6d3b 18%, var(--panel)), var(--panel) 60%); }
  .who { display: flex; gap: 0.8rem; align-items: center; margin-bottom: 0.4rem; }
  .face { font-size: 2rem; width: 3rem; height: 3rem; display: grid; place-items: center; border-radius: 50%; border: 2px dashed #8a6d3b; flex: none; }
  .quote { margin: 0; font-style: italic; }
  .sides { display: grid; grid-template-columns: 1fr 1fr; gap: 0.5rem; }
  .side { display: flex; align-items: center; gap: 0.6rem; text-align: left; padding: 0.55rem 0.7rem; border-radius: 10px; min-width: 0; }
  .side.on { border-color: var(--accent); background: var(--chosen); }
  .side .coin { font-size: 1.5rem; line-height: 1; color: var(--accent); flex: none; }
  .side .cartc { font-size: 1.3rem; }
  .sl { display: flex; flex-direction: column; min-width: 0; }
  .sl .small { color: var(--muted); overflow-wrap: anywhere; }
  .also { margin-left: 0.3em; }
  @media (max-width: 500px) { .side { padding: 0.5rem; gap: 0.4rem; } }
  .clock { padding: 0.15rem 0.6rem; border-radius: 999px; border: 1px solid var(--line); background: var(--bg); font-variant-numeric: tabular-nums; }
  .cart { display: grid; grid-template-columns: repeat(auto-fill, minmax(15rem, 1fr)); gap: 0.6rem; }
  .offer { --rc: var(--common); color: var(--text); position: relative; display: flex; flex-direction: column; gap: 0.4rem; padding: 0.7rem;
    border-radius: 10px; border: 1px dashed color-mix(in srgb, var(--rc) 45%, var(--line));
    background: linear-gradient(170deg, color-mix(in srgb, var(--rc) 9%, var(--panel-2)), var(--panel) 65%); }
  .offer.out { opacity: 0.45; }
  .trash { --rc: var(--trash); } .common { --rc: var(--common); } .uncommon { --rc: var(--uncommon); } .rare { --rc: var(--rare); }
  .epic { --rc: var(--epic); } .legendary { --rc: var(--legendary); } .mythical { --rc: var(--mythical); }
  .kind { position: absolute; top: 0.45rem; right: 0.5rem; font-size: max(0.66rem, var(--fs-min)); text-transform: uppercase; letter-spacing: 0.06em;
    padding: 0.05rem 0.4rem; border-radius: 4px; border: 1px solid var(--line); color: var(--muted); background: var(--bg); }
  .k-oddity { color: #d9a5e8; border-color: #8a5a9c; }
  .k-find { color: var(--accent); border-color: var(--accent); }
  .top { display: flex; gap: 0.6rem; align-items: center; padding-right: 4.8rem; }
  .ttl { display: flex; flex-direction: column; min-width: 0; }
  .nm { font-weight: 600; color: var(--rc); }
  .meta { font-size: max(0.78rem, var(--fs-min)); color: var(--muted); text-transform: capitalize; }
  .chips { display: flex; flex-wrap: wrap; gap: 0.25rem; }
  .st { font-size: max(0.75rem, var(--fs-min)); padding: 0.05rem 0.45rem; border-radius: 6px; background: var(--bg); border: 1px solid var(--line); }
  .st.neg { color: var(--bad-text); }
  .flavor { margin: 0; font-style: italic; color: #cdbf9c; }
  footer { margin-top: auto; display: flex; align-items: center; justify-content: space-between; padding-top: 0.4rem; border-top: 1px dashed var(--line); }
  .price { display: flex; flex-direction: column; }
  footer { gap: 0.5rem; flex-wrap: wrap; }
  .lead { color: var(--good, #7fbf7f); font-weight: 600; }
  .bid { display: flex; gap: 0.3rem; align-items: center; }
  .bid input { width: 7.5rem; min-height: 36px; }
  .gold { color: var(--accent); font-size: 1.05rem; }
  .qty { width: 4.5rem; }
  .sell .ghead { padding-left: 0.5rem; padding-right: 0.5rem; }
  .sell { container-type: inline-size; max-height: 22rem; overflow-y: auto; border: 1px solid var(--line); border-radius: 8px; }
  @media (max-width: 860px) { .sell { max-height: none; overflow: visible; } }
  .line { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; border-bottom: 1px solid var(--line); }
  .line:last-child { border-bottom: none; }
  .line.on { background: rgba(201, 161, 74, 0.08); }
  .ln { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; color: var(--rc); text-align: left; text-decoration: none; }
  .line button.ln { min-height: 30px; padding: 0; }
  /* v0.22.12: on a phone, and since v0.41.0 beside the map too, the name has the row, what it is stands under it, and the price at the end of both. */
  @container (max-width: 500px) {
    .line { display: grid; grid-template-columns: auto auto minmax(0, 1fr) auto; row-gap: 0; }
    .ln { white-space: normal; overflow-wrap: anywhere; }
    .line > .small.muted { grid-area: 2 / 3; }
    .line > button.small { grid-area: 1 / 4 / 3; min-height: 38px; }
  }
  .lined { padding: 0.3rem 0.5rem 0.5rem; border-bottom: 1px solid var(--line); }
  .more { align-self: flex-start; }
  .line button { min-height: 30px; padding: 0 0.6rem; }
  .mats { display: flex; flex-wrap: wrap; gap: 0.35rem 0.9rem; }
  .mat { display: inline-flex; align-items: center; gap: 0.3rem; }
  .matf { flex-wrap: wrap; gap: 0.35rem; align-items: center; }
  .matf input { flex: 1; min-width: 8rem; }
</style>
