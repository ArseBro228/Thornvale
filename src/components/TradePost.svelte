<script lang="ts">
  import { num } from '../lib/num';
  import { lazy } from '../lib/lazy';
  import LoadLine from './LoadLine.svelte';
  import { loadInto } from '../lib/loading.svelte';
  // v0.26.6: a trade post (a village's, or a city's Market): goods at this place's own prices, and the price ledger.
  import Metal from './Metal.svelte';
  import Tabs from './Tabs.svelte';
  import Info from './Info.svelte';
  import { onMount } from 'svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { act, game, serverNow } from '../lib/game.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { effectLine, TRADE_GROUP, TRADE_SIZE, type TradeBoard, type TradeGood, type TradeSeen } from '../lib/trade';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { endsIn } from '../lib/news.svelte';
  const WorldNews = lazy('WorldNews');
  import Price from './Price.svelte';
  import QtyInput from './QtyInput.svelte';
  import TradeRow from './TradeRow.svelte';

  let board = $state<TradeBoard | null>(null);
  let view = $state<'post' | 'ledger' | 'news'>('post');
  let ledger = $state<TradeSeen[]>([]);
  let qty = $state<Record<string, number>>({});
  const gold = $derived(game.me?.character.gold ?? 0);
  const full = $derived((board?.free ?? 0) <= 0);

  async function load() {
    await loadInto<TradeBoard>('trade_post', (d) => { board = d; }, { refused: () => (board = null) });
  }
  async function loadLedger() {
    await loadInto<TradeSeen[] | null>('trade_ledger', (d) => { ledger = d ?? []; });
  }
  onMount(() => void load());
  $effect(() => { if (view === 'ledger') void loadLedger(); });

  const groups = $derived(board ? ([
    { rel: 'makes', label: 'Made here: cheap to buy', goods: board.goods.filter((g) => g.rel === 'makes') },
    { rel: 'needs', label: 'Wanted here: they pay well', goods: board.goods.filter((g) => g.rel === 'needs') },
    { rel: 'other', label: 'Other goods', goods: board.goods.filter((g) => g.rel === 'other') },
  ] as const).filter((x) => x.goods.length) : []);

  function stockNote(g: TradeGood): string {
    if (g.stock <= 0.75) return 'glutted';
    if (g.stock >= 1.35) return 'scarce';
    return '';
  }
  // v0.27.2: the toast says how many changed hands (the server may take fewer than asked when the bag is nearly full).
  const haveOf = (id: string) => board?.goods.find((x) => x.id === id)?.have ?? 0;
  async function buy(g: TradeGood, n: number) {
    const before = haveOf(g.id);
    const paid = await act<number>('trade_buy', { p_res: g.id, p_qty: n });
    await load();
    const k = Math.max(0, haveOf(g.id) - before) || n;
    if (paid) game.toast = { text: `You buy ${k} × ${g.name} for ${num(paid)} gold.`, kind: 'ok' };
  }
  async function sell(g: TradeGood, n: number) {
    const before = haveOf(g.id);
    const got = await act<number>('trade_sell', { p_res: g.id, p_qty: Math.min(n, g.have) });
    await load();
    const k = Math.max(0, before - haveOf(g.id)) || Math.min(n, g.have);
    if (got) game.toast = { text: `You sell ${k} × ${g.name} for ${num(got)} gold.`, kind: 'ok' };
  }

  // v0.30.5: Buy max (as many as your gold and bag allow; the server works out the climbing price) and Sell all.
  async function buyMax(g: TradeGood) {
    const before = haveOf(g.id);
    const paid = await act<number>('trade_buy_max', { p_res: g.id });
    await load();
    const k = Math.max(0, haveOf(g.id) - before);
    if (paid) game.toast = { text: `You buy ${k} × ${g.name} for ${num(paid)} gold.`, kind: 'ok' };
  }
  async function sellAll(g: TradeGood) {
    const before = haveOf(g.id);
    let total = 0;
    for (let i = 0; i < 20 && haveOf(g.id) > 0; i++) {
      const got = await act<number>('trade_sell', { p_res: g.id, p_qty: Math.min(1000, haveOf(g.id)) }, false);
      if (!got) break;
      total += Number(got);
      await load();
    }
    await load();
    const k = Math.max(0, before - haveOf(g.id));
    if (k) game.toast = { text: `You sell ${k} × ${g.name} for ${num(total)} gold.`, kind: 'ok' };
  }

  async function deliver() {
    const paid = await act<number>('contract_deliver');
    if (paid) game.toast = { text: `Contract delivered. You are paid ${num(paid)} gold.`, kind: 'ok' };
    await load();
  }

  // The ledger: for each good you carry, the best offer you have seen and where.
  const carried = $derived(board ? board.goods.filter((g) => g.have > 0) : []);
  function best(id: string): { name: string; bid: number; seen: string } | null {
    let b: { name: string; bid: number; seen: string } | null = null;
    for (const l of ledger) {
      const p = l.prices[id];
      if (p && (!b || p[1] > b.bid)) b = { name: l.name, bid: p[1], seen: l.seen_at };
    }
    return b;
  }
  function ago(iso: string): string {
    const m = Math.max(0, Math.round((serverNow() - new Date(iso).getTime()) / 60000));
    return m < 60 ? `${m} min ago` : m < 48 * 60 ? `${Math.round(m / 60)} h ago` : `${Math.round(m / 1440)} days ago`;
  }
  const landName = (id: string) => game.regions?.find((r) => r.id === id)?.name ?? '';
</script>

<div class="panel stack trade">
  <Tabs label="Trade post" value={view} onpick={(v) => (view = v as typeof view)}
    tabs={[{ id: 'post', label: 'Prices here' }, { id: 'ledger', label: 'Price ledger' }, { id: 'news', label: 'World news' }]} />
  {#if view === 'post' && board}
    <p class="small">Your Resource Bag has room for <strong class:bad={full}>{num(board.free)}</strong>.{#if full}{' '}<span class="bad">It is full, so you cannot buy: sell something here first.</span>{/if}<Info>
      {TRADE_SIZE[board.size] ?? board.size} · {board.land}.
      Makes {board.makes.map((g) => TRADE_GROUP[g] ?? g).join(', ') || 'little'}; short of {board.needs.map((g) => TRADE_GROUP[g] ?? g).join(', ') || 'nothing'}.
      The post sells {Math.round(board.spread * 100)}% above its price and buys {Math.round(board.spread * 100)}% below it.
      Selling many of one good drives its price down here for a few hours. Resource Bag: {board.free} free.
      {#if board.rank}You trade here as a registered merchant.{/if}
    </Info></p>
    {#if (board.cargo ?? 0) > (board.load_limit ?? Infinity)}
      <p class="small note">🐂 You haul {board.cargo} units of trade goods (over {board.load_limit}): no Auto-Battle, no dungeons, and 20% less XP from fights until you sell down. Bandits watch the roads for caravans, and other heroes may rob you outside cities and villages.{board.escort_until ? ' 🛡 Your guards ride with you.' : ' Hire guards at a Merchant Embassy.'}</p>
    {/if}
    {#if board.contract}
      {@const k = board.contract}
      {@const here = k.zone === board.zone}
      {@const have = board.goods.find((g) => g.id === k.res)?.have ?? 0}
      <div class="ev k small">
        <span aria-hidden="true">📜</span>
        <span class="grow">
          <strong>Contract: {k.qty} × {trData(k.res_name)} to {k.zone_name} for {k.reward.toLocaleString()} gold.</strong>
          <span class="muted">{here ? `You carry ${have} of ${k.qty}.` : `Wanted at ${k.zone_name} (${k.land}).`} Ends in {endsIn(k.expires_at)}.</span>
        </span>
        {#if here}<button disabled={game.busy || have < k.qty} onclick={deliver}>Deliver</button>{/if}
      </div>
    {/if}
    {#each board.events ?? [] as e (e.id)}
      <div class="ev small">
        <span aria-hidden="true">{e.icon}</span>
        <span><strong>{trData(e.name)}</strong>{e.scope === 'nation' ? ' (across the kingdom)' : e.scope === 'land' ? ' (across this land)' : ''}: {effectLine(e.effects).join(', ')}. <span class="muted">{trData(e.blurb)} Ends in {endsIn(e.ends_at)}.</span></span>
      </div>
    {/each}
    {#each groups as grp (grp.rel)}
      <h5 class="sub">{grp.label}</h5>
      {#each grp.goods as g (g.id)}
        {@const n = qty[g.id] ?? 10}
        {@const note = stockNote(g)}
        <TradeRow two={g.have > 0} why={!full && gold < g.ask ? __t('Not enough gold.') : ''}>
          {#snippet pic()}<ItemIcon kind={RESOURCE_GLYPH[g.kind] ?? 'herb'} tint={RESOURCE_TINT[g.kind]} size={40} />{/snippet}
          {#snippet name()}{g.name}{/snippet}
          {#snippet sub()}<Metal t={g.tier} /> · {TRADE_GROUP[g.grp] ?? g.grp}{note === 'glutted' ? ' · glutted' : note === 'scarce' ? ' · scarce' : ''}{g.have ? ` · you have ${num(g.have)}` : ''}{/snippet}
          <div><span title="What you pay here">buy {num(g.ask)}g</span> · <span class="good" title="What you get here">sell {num(g.bid)}g</span>{#if (g.ev ?? 1) >= 1.05}<span class="evtag up" title="World events here make this dearer">▲ events</span>{:else if (g.ev ?? 1) <= 0.95}<span class="evtag" title="World events here make this cheaper">▼ events</span>{/if}</div>
          {#snippet left()}<QtyInput value={n} max={1000} label="How many {g.name}" onchange={(v) => (qty[g.id] = v)} />{/snippet}
          {#snippet act()}
            <button disabled={game.busy || full || gold < g.ask} onclick={() => buy(g, n)}>Buy</button>
            <button disabled={game.busy || full || gold < g.ask} title="Buy as many as your gold and Resource Bag allow" onclick={() => buyMax(g)}>Max</button>
            {#if g.have > 0}
              <button disabled={game.busy} onclick={() => sell(g, n)}>Sell</button>
              <button disabled={game.busy} title="Sell every one you carry" onclick={() => sellAll(g)}>Sell all</button>
            {/if}
          {/snippet}
        </TradeRow>
      {/each}
    {/each}
  {:else if view === 'news'}
    <WorldNews />
  {:else if view === 'ledger'}
    {#if carried.length}
      <h5 class="sub">Best offers you have seen for what you carry</h5>
      {#each carried as g (g.id)}
        {@const b = best(g.id)}
        <div class="small">{g.name} × {g.have}: {#if b}<Price n={b.bid} /> at {trData(b.name)} ({ago(b.seen)}){:else}<span class="muted">no other post seen</span>{/if}</div>
      {/each}
    {/if}
    <h5 class="sub">Posts you have visited ({ledger.length})<Info>Prices you saw at each trade post, with when you saw them. Prices move, so old notes may be wrong.</Info></h5>
    {#each ledger as l (l.zone)}
      <div class="small">{trData(l.name)} <span class="muted">· {landName(l.region)} · {ago(l.seen_at)} · {Object.keys(l.prices).length} goods</span></div>
    {:else}
      <p class="small muted">No trade posts visited yet.</p>
    {/each}
  {:else}
    <LoadLine of="trade_post" again={load} />
  {/if}
</div>

<style>
  .bad { color: var(--bad-text); }
  .grow { flex: 1; min-width: 9rem; }
  .ev { display: flex; gap: 0.45rem; align-items: flex-start; padding: 0.35rem 0.5rem; border-radius: 8px; background: rgba(224, 144, 106, 0.08); }
  .ev.k { background: rgba(127, 200, 184, 0.08); align-items: center; flex-wrap: wrap; }
  .note { padding: 0.35rem 0.5rem; border-radius: 8px; background: rgba(224, 192, 106, 0.08); }
  .evtag { margin-left: 0.35rem; color: #8fc27a; white-space: nowrap; }
  .evtag.up { color: #e0906a; }
</style>
