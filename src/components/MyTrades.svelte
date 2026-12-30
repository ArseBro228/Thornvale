<script lang="ts">
  // v0.42.3: "My own" in the auction house: your lots, your stacks of materials and what you asked for, a line each. What waits for you stands first.
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { auctionCut, cancelListing, cancelMaterial, city, listingFee, listingHome, loadMyMats, matMarket, type Listing, type MatListing } from '../lib/city.svelte';
  import { dishName } from '../lib/cooking.svelte';
  import { AMMO_LOT } from '../lib/ammo';
  import { game } from '../lib/game.svelte';
  import { num } from '../lib/num';
  import { sideOf } from '../lib/sides.svelte';
  import { cancelWanted, loadWanted, wanted, wantOpen, type WantOrder } from '../lib/wanted.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import LoadLine from './LoadLine.svelte';
  import MatIcon from './MatIcon.svelte';
  import TradeRow from './TradeRow.svelte';

  let { now, onwant }: { /** the clock of the page */ now: number; /** opens "Wanted" */ onwant: () => void } = $props();
  let begun = false;
  $effect(() => { if (!begun) { begun = true; void loadMyMats(); void loadWanted(); } });

  const cs = $derived(city.state!);
  const left = (iso: string) => { const ms = new Date(iso).getTime() - now; return ms <= 0 ? __t('a moment') : ms > 2 * 86400000 ? plural(Math.round(ms / 86400000), 'day', 'days') : fmtDur(Math.ceil(ms / 60000) * 60); };
  /** Waits for you, still runs, is over. */
  const rank = (l: { status: string; expired: boolean }) => (l.status !== 'open' ? 2 : l.expired ? 0 : 1);
  const byRank = <T extends { status: string; expired: boolean }>(list: T[]) => [...list].sort((a, b) => rank(a) - rank(b));
  const lots = $derived(byRank<Listing>(cs.my_listings));
  const mats = $derived(byRank<MatListing>(matMarket.mine));
  const orders = $derived([...wanted.mine].sort((a, b) => Number(b.kept > 0 && b.status !== 'open') - Number(a.kept > 0 && a.status !== 'open') || Number(b.status === 'open') - Number(a.status === 'open')));
  const open = (list: { status: string }[]) => list.filter((l) => l.status === 'open').length;
  /** One gold button on the page: at the first thing that waits for you. */
  const first = $derived(lots[0] && rank(lots[0]) === 0 ? 'lot' : mats[0] && rank(mats[0]) === 0 ? 'mat' : orders[0] && orders[0].kept > 0 && orders[0].status !== 'open' ? 'want' : '');

  const lotSays = (l: Listing) => (l.status === 'sold' ? __t('{0} paid; you got {1} gold.', [l.buyer ?? '', num(l.price - auctionCut(l.price))])
    : l.status === 'returned' ? __t('Back in your bag') : l.expired ? __t('Not sold. Collect it.') : __t('ends in {0}', [left(l.expires_at)]));
  /** v0.45.1: ammunition is listed in hundreds and counted in pieces. */
  const pieces = (l: MatListing, n: number) => num(l.ammo_id ? n * AMMO_LOT : n);
  const matSays = (l: MatListing) => (l.status === 'sold' ? __t('Every one sold') : l.status === 'returned' ? (l.dish_id ? __t('The rest is back in your Larder') : l.ammo_id ? __t('The rest is back in your ammunition slot') : __t('The rest is back in your Resource Bag'))
    : l.expired ? __t('{0} not sold. Collect them.', [pieces(l, l.qty)]) : __t('{0} left · ends in {1}', [pieces(l, l.qty), left(l.expires_at)]));
  const wantSays = (o: WantOrder) => (o.status === 'done' ? __t('All of them came, or are on their way to {0}.', [o.city_name]) : o.status === 'cancelled' ? __t('Taken back')
    : o.status === 'expired' ? (o.kept ? __t('It has run out. {0} gold waits for you here.', [num(o.kept)]) : __t('It has run out. The rest of the gold is back in your purse.'))
    : __t('{0} gold set aside · to {1} · ends in {2}', [num(o.kept), o.city_name, left(o.expires_at)]));
  async function takeBack(o: WantOrder) {
    const fee = listingFee(o.qty * o.price, 'kingdom', sideOf(game.me!.character.side)?.fx);
    const says = [num(o.qty), o.name, num(o.kept), num(fee)];
    if (o.status !== 'open' || await confirm(o.tax ? __t('Take back your order for {0} × {1}? The {2} gold set aside comes back to you, with the city tax in it. The fee of {3} gold does not.', says)
      : __t('Take back your order for {0} × {1}? The {2} gold set aside comes back to you, the fee of {3} gold does not.', says), { yes: 'Take back' })) void cancelWanted(o);
  }
</script>

<div class="panel">
  <h5 class="ghead">Items <span class="muted">{open(lots)}/{cs.auction_max_listings}</span></h5>
  {#each lots as l, i (l.id)}
    {@const r = l.entry.rarity ?? l.entry.item.rarity}
    <TradeRow price={l.price} mine={l.status === 'sold'}>
      {#snippet pic()}<ItemIcon e={l.entry} rarity={r} size={40} />{/snippet}
      {#snippet name()}<span class={r}>{l.entry.name ?? l.entry.item.name}</span>{/snippet}
      {#snippet sub()}{lotSays(l)}{/snippet}
      {#snippet act()}{#if l.status === 'open'}<button class:primary={i === 0 && first === 'lot'} disabled={game.busy} onclick={() => cancelListing(l.id)}>{l.expired ? 'Collect' : 'Take back'}</button>{/if}{/snippet}
    </TradeRow>
  {:else}<p class="small muted">You have nothing listed. Use the Sell tab.</p>{/each}

  <h5 class="ghead">Materials <span class="muted">{open(mats)}/{matMarket.max}</span></h5>
  {#each mats as l, i (l.id)}
    {@const sold = l.qty_start - l.qty}
    <TradeRow price={l.unit_price} mine={l.status === 'sold'}>
      {#snippet pic()}{#if l.dish_id}<span class="dish" aria-hidden="true">{l.drink ? '🍵' : '🍲'}</span>{:else if l.ammo_id}<ItemIcon of={game.arrowTypes[l.ammo_id]} size={40} />{:else}<MatIcon id={l.resource_id} kind={l.kind} />{/if}{/snippet}
      {#snippet name()}{pieces(l, l.qty_start)} × {l.dish_id ? dishName(l) : (l.ammo_id && game.arrowTypes[l.ammo_id]?.name) || l.name}{/snippet}
      {#snippet sub()}{matSays(l)}{/snippet}
      {#if sold}<span>{__t('Sold: {0} of {1}', [pieces(l, sold), pieces(l, l.qty_start)])}{#if l.earned}{' '}· {__t('you got {0} gold', [num(l.earned)])}{/if}</span>{/if}
      {#snippet act()}{#if l.status === 'open'}<button class:primary={i === 0 && first === 'mat'} disabled={game.busy} onclick={() => cancelMaterial(l.id, listingHome(l))}>{l.expired ? 'Collect' : 'Take back'}</button>{/if}{/snippet}
    </TradeRow>
  {:else}{#if matMarket.ready}<p class="small muted">You have no materials listed. Use the Sell tab.</p>{:else}<LoadLine of="auction_my_resources" again={loadMyMats} />{/if}{/each}

  <h5 class="ghead">{__t('What you asked for')} <span class="muted">{wantOpen()}/{wanted.max}</span></h5>
  {#each orders as o, i (o.id)}
    {@const waits = o.status !== 'open' && o.kept > 0}
    <TradeRow price={o.price} mine={o.status === 'done'}>
      {#snippet pic()}<MatIcon id={o.resource_id} kind={o.kind} />{/snippet}
      {#snippet name()}{num(o.qty)} × {o.name}{/snippet}
      {#snippet sub()}{wantSays(o)}{/snippet}
      <span class:good={o.filled > 0}>{__t('Came: {0} of {1}', [num(o.filled), num(o.qty)])}</span>
      {#snippet act()}{#if o.status === 'open' || waits}<button class:primary={i === 0 && first === 'want'} disabled={game.busy} onclick={() => takeBack(o)}>{waits ? __t('Take the gold') : 'Take back'}</button>{/if}{/snippet}
    </TradeRow>
  {:else}{#if wanted.ready}<p class="small muted">{__t('You have asked for nothing.')}{' '}<button class="link" onclick={onwant}>{__t('Ask for something')}</button></p>{:else}<LoadLine of="want_list" again={() => loadWanted()} />{/if}{/each}
</div>

<style>
  .good { color: var(--good); }
  .dish { font-size: 1.7rem; line-height: 1; }
  /* on a phone the button takes two lines and leaves the name its room */
  @media (max-width: 500px) { .panel :global(.act button) { width: min-content; } }
  .ghead:first-child { margin-top: 0; }
</style>
