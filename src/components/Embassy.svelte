<script lang="ts">
  import LoadLine from './LoadLine.svelte';
  import { loadInto } from '../lib/loading.svelte';
  // v0.26.8: the Merchant Embassy: register as a merchant, rank by trade volume, pack beasts, delivery contracts.
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import ArtIcon from './ArtIcon.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import TradeRow from './TradeRow.svelte';
  import Why from './Why.svelte';
  import { goldShort } from '../lib/held';
  import { num } from '../lib/num';
  import { METAL_COLOR, levelTier } from '../lib/types';
  import { confirm } from '../lib/ask.svelte';
  import { act, game } from '../lib/game.svelte';
  import { __t, dateLocale, fmtDur, trData } from '../lib/i18n/index.svelte';
  import { endsIn } from '../lib/news.svelte';
  import type { EmbassyState } from '../lib/trade';

  let st = $state<EmbassyState | null>(null);
  const gold = $derived(game.me?.character.gold ?? 0);
  const level = $derived(game.me?.character.level ?? 1);

  async function load() {
    await loadInto<EmbassyState>('embassy_state', (d) => { st = d; }, { refused: () => (st = null) });
  }
  $effect(() => {
    void game.me?.character.city_spot;
    void load();
  });

  const rankName = (r: number) => trData(st?.ranks.find((x) => x.rank === r)?.name ?? '');
  const next = $derived(st ? st.ranks.find((r) => r.rank === st!.rank + 1) ?? null : null);
  const pct = (x: number) => `${Math.round(x * 100)}%`;

  /** v0.42.1: the button is gold now, so it asks before it takes the gold, and so do the beasts. */
  async function register() {
    if (!st || !await confirm(__t('Register as a merchant for {0} gold?', [num(st.fee)]))) return;
    if (await act('embassy_register')) game.toast = { text: 'You are now a Peddler of the merchants\' league.', kind: 'ok' };
    await load();
  }
  async function buyMount(id: string, name: string, price: number) {
    if (!await confirm(`Buy ${name} for ${num(price)} gold?`, { yes: 'Buy' })) return;
    if (await act('embassy_buy_mount', { p_id: id })) game.toast = { text: `The ${name} is yours.`, kind: 'ok' };
    await load();
  }
  async function take(offer: number) {
    await act('contract_take', { p_offer: offer });
    await load();
  }
  let hours = $state(2);
  async function hire() {
    if (await act('escort_hire', { p_hours: hours })) game.toast = { text: `Your guards ride with you.`, kind: 'ok' };
    await load();
  }
  async function drop() {
    await act('contract_drop');
    await load();
  }
</script>

<div class="panel embassy">
  {#if !st}
    <LoadLine of="embassy_state" again={load} />
  {:else}
  <!-- v0.42.1: where there is room the league stands at the left, its beasts at the right. -->
  <div class="two">
  <div class="stack">
    {#if !st.merchant}
      <div class="card">
        <div><strong>Sign the ledger</strong><Info>The merchants' league keeps its books here. Registered merchants trade at every post at a narrower margin, rise in rank as their trade grows, may buy pack beasts that carry thousands of units, and take delivery contracts.
      The price of a pack beast: every road is slower, and with more than {st.load_limit} units of trade goods in your bag you cannot use Auto-Battle or enter dungeons, and you earn 20% less XP from fights.</Info></div>
        <p class="small">Registration costs {st.fee.toLocaleString()} gold and needs level {st.min_level}. You start as a {rankName(1)} and trade at a {pct(st.spread - 0.01)} margin instead of {pct(st.spread)}.</p>
        <Why text={level < st.min_level ? __t('Needs level {0}', [st.min_level]) : goldShort(st.fee)}>{#snippet children(by)}
          <button class:primary={level >= st!.min_level && gold >= st!.fee} disabled={game.busy || level < st!.min_level || gold < st!.fee} aria-describedby={by} onclick={register}>Register for {num(st!.fee)} gold</button>
        {/snippet}</Why>
      </div>
    {:else}
      <div class="card">
        <div class="spread">
          <span><strong>⚖ {rankName(st.rank)}</strong><Info><p>The merchants' league keeps its books here. Registered merchants trade at every post at a narrower margin, rise in rank as their trade grows, may buy pack beasts that carry thousands of units, and take delivery contracts.
      The price of a pack beast: every road is slower, and with more than {st.load_limit} units of trade goods in your bag you cannot use Auto-Battle or enter dungeons, and you earn 20% less XP from fights.</p><p>Every gold you pay or take at a trade post, and every contract you deliver, counts.</p></Info></span>
          <span class="small muted">{st.contracts_done} contracts · margin {pct(st.spread)}</span>
        </div>
        <div class="small">Trade volume: {st.volume.toLocaleString()} gold</div>
        {#if next}
          <div class="small muted">Next rank: {trData(next.name)} at {next.volume.toLocaleString()} gold</div>
          <div class="bar" aria-hidden="true"><span style:width={`${Math.min(100, (st.volume / next.volume) * 100)}%`}></span></div>
        {/if}
      </div>
    {/if}

    <Fold id="merchranks" title="Ranks" note={next ? __t('next: {0}', [trData(next.name)]) : ''} plain>
    <div class="ranks">
      {#each st.ranks as r (r.rank)}
        <div class="rank small" class:on={st.merchant && r.rank === st.rank} class:past={st.merchant && r.rank < st.rank}>
          <strong>{trData(r.name)}</strong>
          <span class="muted">{r.volume ? `${r.volume.toLocaleString()} gold traded` : 'on registering'} · margin {pct(Math.max(0.04, 0.12 - 0.01 * r.rank))}</span>
          <span class="muted">{trData(r.blurb)}</span>
        </div>
      {/each}
    </div>
    </Fold>

    {#if st.merchant}
      <h5 class="sub">Delivery contracts<Info><p>Three offers a day, one at a time. Each pays well over what the goods would sell for at the post. You have {st.hours} hours to deliver.</p><p>Buy the goods at any trade post, carry them there and hand them over at its trade post.</p></Info></h5>
      {#if st.contract}
        {@const k = st.contract}
        <div class="card open">
          <div><strong>{k.qty} × {trData(k.res_name)}</strong> to <strong>{k.zone_name}</strong> <span class="muted small">({k.land})</span></div>
          <div class="small good">Pays {k.reward.toLocaleString()} gold on delivery</div>
          <div class="small muted">Ends in {endsIn(k.expires_at)}</div>
          <button class="small" disabled={game.busy} onclick={drop}>Give it up</button>
        </div>
      {/if}
      {#each st.offers as o (o.offer)}
        <div class="item" class:done={o.taken}>
          <div class="grow">
            <strong>{o.qty} × {trData(o.res_name)}</strong> <span class="muted small">to {o.zone_name} · {o.land}</span>
            <div class="small good">Pays {o.reward.toLocaleString()} gold</div>
          </div>
          {#if o.taken}
            <span class="small muted">taken today</span>
          {:else}
            <button disabled={game.busy || !!st.contract} onclick={() => take(o.offer)}>{__t('Take the contract')}</button>
          {/if}
        </div>
      {:else}
        <p class="small muted">No posts near your level to send you to.</p>
      {/each}
    {/if}

    {#if st.wanted_until}
      <p class="small bad">⚠ You are Wanted for robbery until {new Date(st.wanted_until).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' })}. Anyone may attack you on the roads.</p>
    {/if}
    {#if st.merchant && st.escort_cost}
      <h5 class="sub">Escort<Info>Hired guards ride with your load. While they do, bandits find you half as often, and bandits or robbers who beat you carry off half as much. {st.escort_cost.toLocaleString()} gold an hour, up to {st.escort_max ?? 6} hours.</Info></h5>
      <div class="card">
        {#if st.escort_until}<div class="small good">🛡 Your guards ride with you until {new Date(st.escort_until).toLocaleTimeString(dateLocale(), { hour: '2-digit', minute: '2-digit' })}.</div>{/if}
        <div class="row">
          <select class="small" aria-label="Hours" bind:value={hours}>
            {#each [1, 2, 3, 4, 5, 6] as h (h)}<option value={h}>{fmtDur(h * 3600)}</option>{/each}
          </select>
          <button disabled={game.busy || gold < st.escort_cost * hours} onclick={hire}>Hire guards ({(st.escort_cost * hours).toLocaleString()} gold)</button>
        </div>
      </div>
    {/if}

  </div>
  <div class="beasts">
    <h5 class="sub">Pack beasts<Info>Worn in the Mount slot instead of a horse. They add to your Resource Bag, not your gear bag.</Info></h5>
    {#each st.mounts as m (m.id)}
      {@const locked = !st.merchant || st.rank < m.rank}
      <TradeRow price={m.owned ? 0 : m.price} why={m.owned ? '' : locked ? __t('{0} only', [rankName(m.rank)]) : level < m.min_level ? __t('Needs level {0}', [m.min_level]) : gold < m.price ? __t('Not enough gold.') : ''}>
        {#snippet pic()}<ArtIcon art={`mount-${m.id}`}><ItemIcon kind="mount" tint={METAL_COLOR[levelTier(m.min_level) - 1]} size={40} /></ArtIcon>{/snippet}
        {#snippet name()}{trData(m.name)}{/snippet}
        {#snippet sub()}level {m.min_level} · {rankName(m.rank)}{/snippet}
        <div>Resource Bag +{m.units.toLocaleString()} · roads {Math.round((m.drag - 1) * 100)}% slower</div>
        <div class="muted">{trData(m.flavor)}</div>
        {#snippet act()}{#if m.owned}<span class="small muted">owned</span>{:else}<button disabled={game.busy || locked || level < m.min_level || gold < m.price} onclick={() => buyMount(m.id, m.name, m.price)}>Buy</button>{/if}{/snippet}
      </TradeRow>
    {/each}
  </div>
  </div>
  {/if}
</div>

<style>
  .embassy { container-type: inline-size; }
  .two { display: grid; grid-template-columns: minmax(0, 1fr); gap: var(--s-3) var(--s-4); align-items: start; }
  .beasts { min-width: 0; }
  @container (min-width: 700px) { .two { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
  .card { display: grid; gap: 0.3rem; padding: 0.55rem 0.7rem; border-radius: 10px; background: rgba(224, 192, 106, 0.08); border: 1px solid rgba(224, 192, 106, 0.2); }
  .card.open { background: rgba(127, 200, 184, 0.08); border-color: rgba(127, 200, 184, 0.25); }
  .card button { justify-self: start; }
  .spread { display: flex; justify-content: space-between; gap: 0.5rem; flex-wrap: wrap; align-items: baseline; }
  .bar { height: 6px; border-radius: 3px; background: rgba(255, 255, 255, 0.08); overflow: hidden; }
  .bar span { display: block; height: 100%; background: #e0c06a; }
  .ranks { display: grid; gap: 0.25rem; }
  .rank { display: grid; padding: 0.3rem 0.5rem; border-radius: 8px; border-left: 3px solid rgba(255, 255, 255, 0.08); }
  .rank.past { border-left-color: rgba(224, 192, 106, 0.45); }
  .rank.on { border-left-color: #e0c06a; background: rgba(224, 192, 106, 0.08); }
  .item { display: flex; align-items: center; gap: 0.5rem; padding: 0.35rem 0; border-bottom: 1px solid rgba(255, 255, 255, 0.05); flex-wrap: wrap; }
  .item.done strong { color: var(--muted); font-weight: 400; }
  .grow { flex: 1; min-width: 10rem; }
  .row { display: flex; gap: 0.35rem; align-items: center; flex-wrap: wrap; }
</style>
