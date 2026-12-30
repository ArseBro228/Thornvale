<script lang="ts">
  import { num } from '../lib/num';
  import { store } from '../lib/store';
  import MatMark from './MatMark.svelte';
  import Price from './Price.svelte';
  import Metal from './Metal.svelte';
  import NavIcon from './NavIcon.svelte';
  import Fold from './Fold.svelte';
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
  import SetMark from './SetMark.svelte';
  import { inSets, loadSets, setLoss } from '../lib/gearsets.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { onMount } from 'svelte';
  import { resTint } from '../lib/hearts';
  import { junkAmmoGold } from '../lib/ammo';
  import { itemGlyph, RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { game, sellBulk, serverNow } from '../lib/game.svelte';
  import { whileSeen } from '../lib/seen';
  import { JUNK_DEALER, bidJunk, city, junk, loadCity, loadJunk, type JunkOffer } from '../lib/city.svelte';
  import { baseStatList, dearest } from '../lib/itemtext';
  import { RESOURCE_KIND, SLOT_LABEL, itemTier, rarityName, type InventoryEntry, type ItemTemplate, tierName } from '../lib/types';
  const RARITY_RANK: Record<string, number> = { trash: 0, common: 1, uncommon: 2, rare: 3, epic: 4, legendary: 5, mythical: 6, secret: 7 };

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const gold = $derived(c.gold);
  // v0.12.4: lots are auctioned, so keep the cart fresh while it is open.
  onMount(() => {
    void loadJunk(); void loadSets();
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
  // v0.42.1: one table, the cheapest first (what is thrown out most), or the dearest; the search and the filters of the bag stand above it.
  const sellView = new ItemView<InventoryEntry>('junk-sell', fromEntry, (e) => SLOT_LABEL[e.item.slot] ?? e.item.slot);
  let dear = $state(store.get('tv-junk-dear') === '1');
  function turn() { dear = !dear; store.set('tv-junk-dear', dear ? '1' : ''); }
  /** A few things need no search and no filters: the prices stand right under the first line, also for the errand on the isle. */
  const tools = $derived(bag.length >= 8 || !!sellView.query || sellView.cat !== 'all' || sellView.sub !== 'all' || sellView.advCount > 0);
  const sellRows = $derived(bag.filter((e) => sellView.pass(e, game.weaponTypes)).sort((x, y) => (valueOf(x) - valueOf(y)) * (dear ? -1 : 1) || x.id - y.id));
  /** v0.41.0: on a phone the first twenty; the list is part of the page there, not a box that scrolls inside it. */
  let allSell = $state(false);
  const sellShown = $derived(allSell || !screen.phone || sellRows.length <= 24 ? sellRows : sellRows.slice(0, 20));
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
  /** Ticks what the search and the filters show, all of it on a phone too, and leaves out what stands in a saved set. */
  async function pickWhere(fn: (e: InventoryEntry) => boolean) {
    await loadSets();
    allSell = true;
    picked = new Set(sellRows.filter((e) => !e.locked && !inSets(e.id) && fn(e)).map((e) => e.id));
  }
  /** Ticked by hand before the filter was changed: still for sale, so the foot says it. */
  const unseen = $derived(pickedList.filter((e) => !sellRows.includes(e)).length);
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
  // v0.45.1: ammunition from the ammunition slot, any number of pieces. It is paid for as one sum, rounded down.
  let ammoPick = $state<Record<string, number>>({});
  const ammo = $derived((me.quiver ?? []).map((a) => ({ id: a.id, n: a.qty, t: game.arrowTypes[a.id] })).filter((x) => x.t && x.n > 0)
    .sort((a, b) => a.t.min_level - b.t.min_level || a.t.name.localeCompare(b.t.name)));
  const ammoHave = (id: string) => ammo.find((x) => x.id === id)?.n ?? 0;
  const ammoPicked = $derived(Object.fromEntries(Object.entries(ammoPick).map(([k, q]) => [k, clampQty(q, ammoHave(k))]).filter(([, q]) => (q as number) > 0)) as Record<string, number>);
  const ammoGold = $derived(junkAmmoGold(ammoPicked, game.arrowTypes));
  const ammoCount = $derived(Object.values(ammoPicked).reduce((a, q) => a + q, 0));
  const pickedCount = $derived(pickedList.length + Object.values(resPicked).reduce((a, q) => a + q, 0) + Object.values(consPicked).reduce((a, q) => a + q, 0) + ammoCount);
  const totalGold = $derived(pickedGold + resGold + consGold + ammoGold);
  const pickedWhat = $derived([
    pickedList.length ? `${pickedList.length} item${pickedList.length === 1 ? '' : 's'}` : '',
    Object.keys(resPicked).length ? `${Object.values(resPicked).reduce((a, q) => a + q, 0).toLocaleString()} material${Object.values(resPicked).reduce((a, q) => a + q, 0) === 1 ? '' : 's'}` : '',
    Object.keys(consPicked).length ? `${Object.values(consPicked).reduce((a, q) => a + q, 0).toLocaleString()} consumable${Object.values(consPicked).reduce((a, q) => a + q, 0) === 1 ? '' : 's'}` : '',
    ammoCount ? __t('{0} ammunition', [num(ammoCount)]) : '',
  ].filter(Boolean).join(' + '));
  async function sellPicked() {
    if (!pickedCount) return;
    await loadSets();
    const all = [...pickedList.map((e) => ({ name: e.name ?? e.item.name, gold: valueOf(e) })),
      ...Object.entries(resPicked).map(([k, q]) => ({ name: `${num(q)} × ${game.resources[k]?.name ?? k}`, gold: q * (game.resources[k]?.value ?? 0) })),
      ...Object.entries(consPicked).map(([k, q]) => ({ name: `${num(q)} × ${consInfo[k]?.name ?? k}`, gold: q * consPrice(k) })),
      ...Object.entries(ammoPicked).map(([k, q]) => ({ name: `${num(q)} × ${game.arrowTypes[k]?.name ?? k}`, gold: junkAmmoGold({ [k]: q }, game.arrowTypes) }))];
    if (!await confirm(`Sell ${all.length === 1 ? all[0].name : pickedWhat} for ${totalGold.toLocaleString()} gold?` + dearest(all) + setLoss(pickedList), { yes: 'Sell' })) return;
    if (await sellBulk(pickedList.map((e) => e.id), resPicked, consPicked, ammoPicked)) {
      picked = new Set(); resPick = {}; consPick = {}; ammoPick = {};
      void loadCity();
    }
  }
  const mats = $derived(
    Object.entries(me.resources ?? {})
      .filter(([, n]) => n > 0)
      .map(([id, n]) => ({ r: game.resources[id], id, n }))
      .filter((x) => x.r)
      .sort((a, b) => a.r.sort - b.r.sort),
  );
  const matsGold = $derived(mats.reduce((a, x) => a + x.n * x.r.value, 0));
  const sellItems = $derived(bag.filter((e) => !e.locked).length);
  // v0.13.1: filter the materials too (kind, tier, name).
  let matKind = $state('all');
  let matTier = $state(0);
  let matQ = $state('');
  const matKinds = $derived([...new Set(mats.map((x) => x.r.kind))]);
  const matTiers = $derived([...new Set(mats.map((x) => x.r.tier))].sort((a, b) => a - b));
  const matsShown = $derived(mats.filter((x) => (matKind === 'all' || x.r.kind === matKind) && (!matTier || x.r.tier === matTier) &&
    (!matQ.trim() || x.r.name.toLowerCase().includes(matQ.trim().toLowerCase()))));
  /** The ready-made picks over the table: each takes the place of what was ticked before. */
  const PICKS: Record<'junk' | 'common' | 'uncommon' | 'low' | 'none', () => unknown> = {
    junk: () => pickWhere((e) => rank(e) === 0 && !e.enchanted),
    common: () => pickWhere((e) => rank(e) <= 1 && !e.enchanted),
    uncommon: () => pickWhere((e) => rank(e) <= 2 && !e.enchanted),
    low: () => pickWhere((e) => e.item.min_level <= c.level - 5 && rank(e) <= 2 && !e.enchanted),
    none: () => { picked = new Set(); resPick = {}; consPick = {}; ammoPick = {}; },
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
    <p class="small">He buys items, materials, spare consumables and ammunition.<Info><p>Tick what you want to sell and press the button at the bottom once: it always asks first. Tap a name to see everything about the thing.</p><p>Locked items are never sold: lock what you want to keep in your bag. Other heroes often pay more at the auction house.</p><p>The buttons that tick many things at once take only what the list shows, and leave out your saved sets.</p></Info></p>
    {#if bag.length}
      {#if tools}
        <div class="chips" role="group" aria-label={__t('Pick many at once')}>
          <span class="small muted">{__t('Tick all:')}</span>
          <button class="chip small" onclick={PICKS.junk}>{__t('Junk')}</button>
          <button class="chip small" onclick={PICKS.common}>{__t('Junk + common')}</button>
          <button class="chip small" onclick={PICKS.uncommon}>{__t('Up to uncommon')}</button>
          <button class="chip small" title={__t('Up to uncommon, and 5 levels or more below yours')} onclick={PICKS.low}>{__t('Low level')}</button>
          <button class="chip small" disabled={!pickedCount} onclick={PICKS.none}>{__t('None')}</button>
        </div>
        <ItemTools view={sellView} items={bag} placeholder={__t('Search your bag')} modes={[]} />
      {/if}
      {#if !sellRows.length}<p class="small muted">Nothing in your bag matches.</p>
      {:else}
        <div class="tw"><table class="tab">
          <thead><tr><th class="c-t"><span class="sr">{__t('Sell')}</span></th><th class="c-i"></th><th>{__t('Thing')}</th><th class="c-k">{__t('Kind')}</th><th class="c-p"><button class="link" onclick={turn} title={dear ? __t('The dearest first') : __t('The cheapest first')} aria-label={dear ? __t('He pays: the dearest first. Turn around') : __t('He pays: the cheapest first. Turn around')}>{__t('He pays')} {dear ? '▾' : '▴'}</button></th></tr></thead>
          <tbody>
            {#each sellShown as e (e.id)}
              {@const nm = e.name ?? e.item.name}{@const kind = SLOT_LABEL[e.item.slot] ?? e.item.slot}
              <tr class:on={picked.has(e.id) && !e.locked} class:locked={e.locked}>
                <td class="c-t"><label class="tick"><input type="checkbox" checked={picked.has(e.id) && !e.locked} disabled={e.locked} onchange={() => toggle(e.id)} aria-label={e.locked ? __t('{0} is locked', [nm]) : __t('Sell {0}', [nm])} /></label></td>
                <td class="c-i">{#if e.locked}<span class="lk" title="Locked: it is never sold"><NavIcon name="lock" size={16} /></span>{:else}<ItemIcon {e} size={28} />{/if}</td>
                <td class="c-n"><button class="ln link {e.rarity ?? e.item.rarity}" title="Show all details" aria-expanded={openSell === e.id} onclick={() => (openSell = openSell === e.id ? null : e.id)}>{nm} <span class="muted" aria-hidden="true">{openSell === e.id ? '▴' : '▾'}</span></button><span class="small"><SetMark id={e.id} words /></span><span class="nk small muted">{kind} <Metal t={itemTier(e.item)} of={e.item} coin /></span></td>
                <td class="c-k small muted">{kind} <Metal t={itemTier(e.item)} of={e.item} coin /></td>
                <td class="c-p"><Price n={valueOf(e)} /></td>
              </tr>
              {#if openSell === e.id}<tr class="det"><td colspan="5"><ItemDetails entry={e} head={false} /></td></tr>{/if}
            {/each}
          </tbody>
        </table></div>
        {#if sellShown.length < sellRows.length}<button onclick={() => (allSell = true)}>{__t('Show all {0}', [sellRows.length])}</button>{/if}
      {/if}
    {:else}
      <p class="muted small">Your bag is empty. Worn gear can't be sold; take it off first.</p>
    {/if}
    {#if mats.length}
      <Fold id="junkmats" title={__t('Materials')} note={__t('{0}, worth {1} gold', [plural(mats.length, 'kind', 'kinds'), num(matsGold)])}>
        <div class="row small matf">
          <select bind:value={matKind} aria-label="Material kind"><option value="all">Every kind</option>{#each matKinds as k (k)}<option value={k}>{RESOURCE_KIND[k]}</option>{/each}</select>
          <select bind:value={matTier} aria-label="Tier"><option value={0}>Every tier</option>{#each matTiers as t (t)}<option value={t}>{tierName(t)}</option>{/each}</select>
          <input type="search" bind:value={matQ} placeholder="Search materials" aria-label="Search materials" />
          <button class="small" title="Put every material shown into the sale, all of each" onclick={() => { for (const x of matsShown) resPick[x.id] = x.n; }}>{__t('All shown: {0} gold', [num(matsShown.reduce((a, x) => a + x.n * x.r.value, 0))])}</button>
        </div>
        <div class="tw"><table class="tab amt">
          <tbody>
            {#each matsShown as x (x.id)}
              {@const q = clampQty(resPick[x.id] ?? 0, x.n)}
              <tr class:on={q > 0}>
                <td class="c-i"><ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={resTint(x.r, RESOURCE_TINT)} size={26} /></td>
                <td class="c-n">{x.r.name} <span class="small"><MatMark r={x.r} /></span><span class="nk small muted">{__t('{0} gold each', [num(x.r.value)])}</span></td>
                <td class="c-q"><input type="number" class="qty" min="0" max={x.n} placeholder="0" value={resPick[x.id] ?? ''} aria-label="How many {x.r.name} to sell"
                  oninput={(e) => (resPick[x.id] = clampQty(Number(e.currentTarget.value), x.n))} /><button class="small" onclick={() => (resPick[x.id] = x.n)}>{__t('of {0}', [num(x.n)])}</button></td>
                <td class="c-p">{#if q}<Price n={q * x.r.value} />{:else}<span class="muted small">{num(x.r.value)}</span>{/if}</td>
              </tr>
            {:else}<tr><td class="small muted" colspan="4">No material matches.</td></tr>{/each}
          </tbody>
        </table></div>
      </Fold>
    {/if}
    {#if pouch.length}
      <Fold id="junkcons" title={__t('Consumables from your pouch')} note={__t('{0}, he pays a quarter of the Apothecary price', [plural(pouch.length, 'kind', 'kinds')])}>
        <div class="tw"><table class="tab amt">
          <tbody>
            {#each pouch as k (k.id)}
              {@const q = clampQty(consPick[k.id] ?? 0, k.n)}
              <tr class:on={q > 0}>
                <td class="c-i"><BrewIcon {k} size={26} /></td>
                <td class="c-n">{k.name}<span class="nk small muted">{__t('{0} gold each', [num(consPrice(k.id))])}</span></td>
                <td class="c-q"><input type="number" class="qty" min="0" max={k.n} placeholder="0" value={consPick[k.id] ?? ''} aria-label="How many {k.name} to sell"
                  oninput={(e) => (consPick[k.id] = clampQty(Number(e.currentTarget.value), k.n))} /><button class="small" onclick={() => (consPick[k.id] = k.n)}>{__t('of {0}', [num(k.n)])}</button></td>
                <td class="c-p">{#if q}<Price n={q * consPrice(k.id)} />{:else}<span class="muted small">{num(consPrice(k.id))}</span>{/if}</td>
              </tr>
            {/each}
          </tbody>
        </table></div>
      </Fold>
    {/if}
    {#if ammo.length}
      <Fold id="junkammo" title={__t('Ammunition')} note={__t('{0}, he pays a sixth of the Fletcher price', [plural(ammo.length, 'kind', 'kinds')])}>
        <div class="tw"><table class="tab amt">
          <tbody>
            {#each ammo as x (x.id)}
              {@const q = clampQty(ammoPick[x.id] ?? 0, x.n)}
              <tr class:on={q > 0}>
                <td class="c-i"><ItemIcon of={x.t} size={26} /></td>
                <td class="c-n">{x.t.name}<span class="nk small muted">{__t('{0} gold for all of them', [num(junkAmmoGold({ [x.id]: x.n }, game.arrowTypes))])}</span></td>
                <td class="c-q"><input type="number" class="qty" min="0" max={x.n} placeholder="0" value={ammoPick[x.id] ?? ''} aria-label="How many {x.t.name} to sell"
                  oninput={(e) => (ammoPick[x.id] = clampQty(Number(e.currentTarget.value), x.n))} /><button class="small" onclick={() => (ammoPick[x.id] = x.n)}>{__t('of {0}', [num(x.n)])}</button></td>
                <td class="c-p">{#if q}<Price n={junkAmmoGold({ [x.id]: q }, game.arrowTypes)} />{/if}</td>
              </tr>
            {/each}
          </tbody>
        </table></div>
      </Fold>
    {/if}
    {#if bag.length || mats.length || pouch.length}
      <div class="foot" class:has={pickedCount > 0}>
        <span class="small">{#if pickedCount}{__t('{0} picked', [pickedWhat])}{#if unseen}{' '}<span class="muted">{__t('({0} not in the list now)', [unseen])}</span>{/if}{:else}<span class="muted">{__t('Tick what you want to sell. Locked items are never sold.')}</span>{/if}</span>
        <button class:primary={pickedCount > 0} disabled={game.busy || !pickedCount} onclick={sellPicked}>{pickedCount ? __t('Sell for {0} gold', [num(totalGold)]) : __t('Sell')}</button>
      </div>
    {/if}
  </div>
  {/if}
</div>

<style>
  .warn { color: #e58a77; }
  .clock { padding: 0.15rem 0.6rem; border-radius: 999px; border: 1px solid var(--line); background: var(--bg); font-variant-numeric: tabular-nums; }
  .cart { display: grid; grid-template-columns: repeat(auto-fill, minmax(15rem, 1fr)); gap: 0.6rem; }
  .offer { --rc: var(--common); color: var(--text); position: relative; display: flex; flex-direction: column; gap: 0.4rem; padding: 0.7rem;
    border-radius: 10px; border: 1px dashed color-mix(in srgb, var(--rc) 45%, var(--line));
    background: linear-gradient(170deg, color-mix(in srgb, var(--rc) 6%, var(--panel-2)), var(--panel) 65%); }
  .offer.out { border-style: dashed; filter: saturate(0.5); }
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
  .chips { align-items: center; }
  .tw { container-type: inline-size; }
  .tab { width: 100%; border-collapse: collapse; font-variant-numeric: tabular-nums; }
  .tab th { font-size: var(--fs-1); font-weight: 600; text-align: left; color: var(--muted); text-transform: uppercase; letter-spacing: 0.05em; padding: 0.25rem 0.4rem; border-bottom: 1px solid var(--line); }
  .tab th .link { font: inherit; color: var(--muted); min-height: 28px; padding: 0; text-transform: inherit; letter-spacing: inherit; }
  .tab td { height: 38px; padding: 0.15rem 0.4rem; border-bottom: 1px solid var(--line); vertical-align: middle; }
  .tab tr:last-child td { border-bottom: 0; }
  .tab .c-t { width: 40px; padding: 0; } .tab .c-i { width: 34px; padding: 0 0.2rem; line-height: 0; } .tab .c-p { text-align: right; white-space: nowrap; } .tab th.c-p { padding-right: 0.4rem; }
  .tab .c-n { width: 100%; } .tab .c-k { white-space: nowrap; } .tab .c-q { white-space: nowrap; text-align: right; }
  .tab .c-q button { min-width: 4rem; margin-left: 0.3rem; }
  .tick { display: grid; place-items: center; min-height: 38px; cursor: pointer; } .tick input { width: 18px; height: 18px; margin: 0; }
  .tab tr.on td:first-child { box-shadow: inset 3px 0 0 var(--accent); }
  .lk { display: grid; place-items: center; color: var(--muted); height: 28px; }
  .tab .ln { width: 100%; min-height: 32px; padding: 0; text-align: left; text-decoration: none; color: var(--rc, var(--text)); overflow-wrap: anywhere; line-height: 1.25; }
  .tab .ln.trash { --rc: var(--trash); } .tab .ln.common { --rc: var(--common); } .tab .ln.uncommon { --rc: var(--uncommon); } .tab .ln.rare { --rc: var(--rare); } .tab .ln.epic { --rc: var(--epic); } .tab .ln.legendary { --rc: var(--legendary); } .tab .ln.mythical { --rc: var(--mythical); } .tab .ln.secret { --rc: var(--secret); }
  .tab .nk { display: none; }
  .tab .det td { padding: 0.3rem 0 0.5rem; }
  .tab.amt .nk { display: inline; margin-left: 0.4rem; }
  .qty { width: 5rem; min-height: 34px; }
  .matf { flex-wrap: wrap; gap: 0.35rem; align-items: center; margin-bottom: 0.3rem; }
  .matf input { flex: 1; min-width: 8rem; }
  .foot { position: sticky; bottom: 0; z-index: 2; display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 0.4rem 0.8rem; margin: 0.2rem -0.2rem 0; padding: 0.5rem 0.6rem; border-radius: 10px; border: 1px solid var(--line); background: var(--panel-2); }
  .foot.has { border-color: color-mix(in srgb, var(--accent) 60%, var(--line)); }
  .foot button { min-height: var(--h-4); min-width: 9rem; }
  @media (max-width: 860px) { .foot { flex-wrap: nowrap; padding-block: 0.35rem; } .foot button { min-height: var(--h-3); min-width: 0; flex: none; } }   /* v0.42.5: one row, it lies over the list */
  .sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
  /* Beside the map and on a phone: what it is stands under the name. */
  @container (max-width: 480px) {
    .tab .c-k { display: none; }
    .tab .nk { display: block; margin: 0; }
    .tab td { height: 46px; }
    .qty { width: 4rem; } .tab .c-q button { min-width: 3.4rem; }
  }
</style>
