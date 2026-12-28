<script lang="ts">
  // v0.13.1: trading with a hero standing in the same place. Both sides put in items and gold;
  // the swap happens when both accept the same offer (any change clears both accepts).
  import { holdFocus } from '../lib/modal';
  import MatMark from './MatMark.svelte';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import { serverNow, game } from '../lib/game.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { acceptTrade, answerTrade, cancelTrade, setGoods, setOffer, trade, type Trade, type TradeGood } from '../lib/trade.svelte';
  import { cooking, dishName, loadLarder, QUALITY } from '../lib/cooking.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { rarityName, type InventoryEntry } from '../lib/types';
  import ItemCompare from './ItemCompare.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import PhoneBar from './PhoneBar.svelte';
  import { screen } from '../lib/screen.svelte';

  const t = $derived(trade.current);
  const me = $derived(game.me);
  const bag = $derived((me?.inventory ?? []).filter((e) => !e.equipped && !e.locked));
  const view = new ItemView<InventoryEntry>('trade', fromEntry, (e) => e.item.slot, 'value');
  const shown = $derived(view.apply(bag, game.weaponTypes).flatMap((g) => g.items));

  // My draft offer: starts from what the server has, edited locally, sent with "Update offer".
  let draft = $state<Set<number>>(new Set());
  let gold = $state(0);
  let syncedFor = '';
  $effect(() => {
    if (!t) return;
    const key = `${t.id}:${t.my_items.map((i) => i.id).join(',')}:${t.my_gold}`;
    if (key !== syncedFor) {
      syncedFor = key;
      draft = new Set(t.my_items.map((i) => i.id));
      gold = t.my_gold;
    }
  });
  const dirty = $derived(!!t && (gold !== t.my_gold || draft.size !== t.my_items.length || t.my_items.some((i) => !draft.has(i.id))));
  function toggle(id: number) {
    const n = new Set(draft);
    if (n.has(id)) n.delete(id);
    else if (n.size < 12) n.add(id);
    draft = n;
  }
  // v0.32.7: materials from the Resource Bag and dishes from the Larder, by stack (up to 12 kinds).
  const mats = $derived(Object.entries(me?.resources ?? {}).filter(([, n]) => n > 0)
    .map(([id, n]) => ({ key: id, n, name: trData(game.resources[id]?.name ?? id), tier: game.resources[id]?.tier ?? 0 }))
    .sort((a, b) => a.name.localeCompare(b.name)));
  const larder = $derived((cooking.larder?.dishes ?? []).filter((d) => (d.qty ?? 0) > 0));
  let goods = $state<Record<string, number>>({});
  let goodsFor = '';
  $effect(() => {
    if (!t) return;
    const key = `${t.id}:${JSON.stringify(t.my_goods ?? [])}`;
    if (key !== goodsFor) {
      goodsFor = key;
      goods = Object.fromEntries((t.my_goods ?? []).map((g) => [g.key, g.qty]));
    }
  });
  $effect(() => { if (t?.joined && !cooking.larder) void loadLarder(); });
  const goodsSent = $derived(Object.fromEntries((t?.my_goods ?? []).map((g) => [g.key, g.qty])));
  const goodsDirty = $derived(JSON.stringify(Object.entries(goods).filter(([, q]) => q > 0).sort()) !== JSON.stringify(Object.entries(goodsSent).sort()));
  const kinds = $derived(Object.values(goods).filter((q) => q > 0).length);
  function setQty(key: string, v: number, max: number) {
    const q = Math.max(0, Math.min(max, Math.floor(v || 0)));
    if (q > 0 && !(goods[key] > 0) && kinds >= 12) return;
    goods = { ...goods, [key]: q };
  }
  const goodName = (g: TradeGood) => g.kind === 'dish' ? dishName(g as never) + (g.quality ? ` (${QUALITY[g.quality]})` : '') : trData(g.name);
  async function sendGoods() {
    await setGoods(Object.fromEntries(Object.entries(goods).filter(([, q]) => q > 0)));
    if (Object.keys(goods).some((k) => k.startsWith('dish:'))) void loadLarder();
  }
  const resIn = $derived((t?.their_goods ?? []).filter((g) => g.kind === 'res').reduce((a, g) => a + g.qty, 0));
  const resOut = $derived((t?.my_goods ?? []).filter((g) => g.kind === 'res').reduce((a, g) => a + g.qty, 0));
  const resFree = $derived(me?.res_cap ? me.res_cap - Object.values(me.resources ?? {}).reduce((a, n) => a + n, 0) : Infinity);
  let cmp = $state<number | null>(null);
  const val = (xs: InventoryEntry[]) => xs.reduce((a, e) => a + (e.value ?? 0), 0);
  // v0.39.6: the other side's offer has just changed: Accept wakes up again two seconds later.
  let resting = $state(false);
  $effect(() => {
    const ms = trade.restUntil - Date.now();
    resting = ms > 0;
    if (ms <= 0) return;
    const w = setTimeout(() => (resting = false), ms);
    return () => clearTimeout(w);
  });
  let now = $state(serverNow());
  $effect(() => {
    const i = setInterval(() => (now = serverNow()), 1000);
    return () => clearInterval(i);
  });
  // v0.18.0: will my bag hold what I get? (the server checks both bags when the second side accepts)
  const free = $derived(t && me?.bag?.capacity ? me.bag.capacity - me.bag.used + t.my_items.length : Infinity);
  const room = $derived(t ? t.their_items.length - free : 0);
  const errLine = (e: string) =>
    e.replace(/\.?$/, '.') + (trade.bagFull ? ' Both bags need room for the items coming in; free some slots and accept again.' : '');
  const s = (n: number) => (n === 1 ? '' : 's');
  /** v0.40.3: one side of the swap in a few words: "3 + 500 gold". */
  const sum = (n: number, g: number) => [n ? n.toLocaleString() : '', g ? __t('{0} gold', [g.toLocaleString()]) : ''].filter(Boolean).join(' + ') || __t('nothing');
  const nothing = $derived(!!t && !t.my_items.length && !t.my_gold && !t.their_items.length && !t.their_gold && !(t.my_goods ?? []).length && !(t.their_goods ?? []).length);
  let bagOpen = $state(!screen.phone), goodsOpen = $state(false);
  $effect(() => { if (!screen.phone && t?.my_goods?.length) goodsOpen = true; });
  async function sendAll() {
    if (dirty) { await setOffer([...draft], gold); if (trade.error) return; }
    if (goodsDirty) await sendGoods();
  }
  const left = $derived(t ? Math.max(0, Math.round((new Date(t.expires_at).getTime() - now) / 1000)) : 0);
</script>

{#if trade.offers.length && !(t && trade.open)}
  <div class="offers">
    {#each trade.offers as o (o.id)}
      <div class="panel offer">
        <span>🤝 <strong>{o.from}</strong> (lv {o.level}) wants to trade with you.</span>
        <div class="row">
          <button class="primary small" disabled={game.busy} onclick={() => answerTrade(o.id, true)}>Open trade</button>
          <button class="small" disabled={game.busy} onclick={() => answerTrade(o.id, false)}>No thanks</button>
        </div>
      </div>
    {/each}
  </div>
{/if}

<!-- v0.40.3: on a phone the two offers come first and Accept stays in sight with what changes hands; your bag is folded below them. -->
{#snippet add(t: Trade)}
  <details class="pickbox" bind:open={bagOpen}>
    <summary class="small">Add from your bag ({draft.size}/12)</summary>
    <ItemTools {view} items={bag} placeholder="Search your bag" />
    <div class="grid">
      {#each shown as e (e.id)}
        <button class="cell {e.rarity ?? e.item.rarity}" class:on={draft.has(e.id)} onclick={() => toggle(e.id)} title="{e.name ?? e.item.name} · {e.value}g">
          <ItemIcon e={e} size={30} />
          <span class="nm">{e.name ?? e.item.name}</span>
        </button>
      {/each}
    </div>
  </details>
  {#if !screen.phone}<div class="row">
    <button disabled={game.busy || !dirty} class:primary={dirty} onclick={() => setOffer([...draft], gold)}>Update offer</button>
    {#if dirty}<span class="small warn">Not sent yet</span>{/if}
  </div>{/if}
  <details class="pickbox" bind:open={goodsOpen}>
    <summary class="small">Materials and dishes ({kinds}/12 kinds)</summary>
    {#if mats.length || larder.length}
      <ul class="mats">
        {#each mats as r (r.key)}
          <li><span>{r.name} <span class="muted small"><MatMark r={{ id: r.key, tier: r.tier }} /> {r.n.toLocaleString()}</span></span>
            <input type="number" min="0" max={r.n} value={goods[r.key] ?? 0} aria-label="How many {r.name}"
              oninput={(ev) => setQty(r.key, Number((ev.currentTarget as HTMLInputElement).value), r.n)} /></li>
        {/each}
        {#each larder as d (d.id)}
          <li><span>{dishName(d)} <span class="muted small">{#if d.quality}{QUALITY[d.quality]} ·{' '}{/if}{d.qty} · Larder</span></span>
            <input type="number" min="0" max={d.qty} value={goods['dish:' + d.id] ?? 0} aria-label="How many {dishName(d)}"
              oninput={(ev) => setQty('dish:' + d.id, Number((ev.currentTarget as HTMLInputElement).value), d.qty ?? 0)} /></li>
        {/each}
      </ul>
    {:else}<p class="muted small">Your Resource Bag and Larder are empty.</p>{/if}
    {#if !screen.phone}<div class="row">
      <button disabled={game.busy || !goodsDirty} class:primary={goodsDirty} onclick={sendGoods}>Update goods</button>
      {#if goodsDirty}<span class="small warn">Not sent yet</span>{/if}
    </div>{/if}
  </details>
{/snippet}

{#snippet stacks(list: TradeGood[] | undefined, get: boolean)}
  {#if list?.length}
    <ul class="items">
      {#each list as g (g.key)}
        <li><span>{g.kind === 'dish' ? (g.drink ? '🥤' : '🍲') : '📦'}</span><span>{goodName(g)}</span>
          <span class="muted small">×{g.qty.toLocaleString()}{#if g.kind === 'res'}{' '}<Metal t={g.tier} coin />{:else if get}{' '}· to your Larder{/if}</span></li>
      {/each}
    </ul>
  {/if}
{/snippet}

{#snippet room_(t: Trade)}
  {#if t.joined && room > 0}
    <div class="alert warn" role="alert">
      <span class="ai">🎒</span>
      <span><strong>Your bag is too full for this trade.</strong> You would get {t.their_items.length} item{s(t.their_items.length)} but have only {Math.max(0, free)} free slot{s(free)} after giving yours. Free {room} more slot{s(room)} (sell, dismantle or drop items), or ask {t.other.name} to offer fewer items.</span>
    </div>
  {/if}
  {#if t.joined && resIn - resOut > resFree}
    <div class="alert warn" role="alert">
      <span class="ai">📦</span>
      <span><strong>Your Resource Bag is too full for this trade.</strong> {__t('You would get {0} units of materials but have room for {1}.', [resIn, Math.max(0, resFree + resOut)])}</span>
    </div>
  {/if}
{/snippet}

{#snippet refused()}
  {#if trade.error}
    <div class="alert bad" role="alert">
      <span class="ai">⚠</span>
      <span><strong>The trade did not go through.</strong> {errLine(trade.error)}</span>
      <button class="link small" onclick={() => (trade.error = null)} aria-label="Dismiss">✕</button>
    </div>
  {/if}
{/snippet}

{#snippet accept(t: Trade)}
  <button class="primary" disabled={game.busy || resting || dirty || goodsDirty || t.my_ok || nothing} onclick={acceptTrade}>
    {t.my_ok ? 'Waiting for them…' : t.their_ok ? 'Accept and trade' : 'Accept'}
  </button>
{/snippet}

{#if t && !trade.open}
  <button class="pill" onclick={() => (trade.open = true)}>🤝 Trade with {t.other.name}{t.their_ok ? ' · they accepted' : ''}</button>
{/if}

{#if t && trade.open}
  <div class="backdrop" role="presentation">
    <div class="panel win stack" role="dialog" aria-label="Trade" tabindex="-1" {@attach holdFocus} onkeydown={(e) => e.key === 'Escape' && (trade.open = false)}>
      <div class="spread">
        <h2>🤝 Trade with {t.other.name} <span class="muted small">lv {t.other.level}</span><Info>Put in items, materials, dishes and gold, then press <strong>Accept</strong>. The swap happens when you both accept the same offer; any change clears both accepts. When their offer changes, Accept rests for two seconds, so that you can look first.</Info></h2>
        <button class="link" onclick={() => (trade.open = false)} title="Hide (the trade stays open)" aria-label="Hide">▁</button>
      </div>
      {#if !t.joined}
        <p class="muted">Waiting for {t.other.name} to accept your request… (they see it under Heroes here and as a card on their screen)</p>
      {:else}
        <p class="small muted">Closes in {Math.floor(left / 60)}:{String(left % 60).padStart(2, '0')} without changes.</p>
        {#if screen.phone}{@render room_(t)}{/if}
        <div class="sides">
          <section class="side">
            <h3>You give {#if t.my_ok}<span class="good small">✓ accepted</span>{/if}</h3>
            <div class="row small"><label>Gold <input type="number" min="0" max={me?.character.gold ?? 0} bind:value={gold} /></label>
              <span class="muted">of {(me?.character.gold ?? 0).toLocaleString()}</span></div>
            <ul class="items">
              {#each bag.filter((e) => draft.has(e.id)) as e (e.id)}
                <li><ItemIcon e={e} size={26} />
                  <span class={e.rarity ?? e.item.rarity}>{e.name ?? e.item.name}</span>
                  <button class="link small" onclick={() => toggle(e.id)} aria-label="Take back">✕</button></li>
              {:else}{#if !t.my_goods?.length}<li class="muted small">No items yet. Pick some below.</li>{/if}{/each}
            </ul>
            {@render stacks(t.my_goods, false)}
            {#if !screen.phone}{@render add(t)}{/if}
          </section>
          <section class="side">
            <h3>{t.other.name} gives {#if t.their_ok}<span class="good small">✓ accepted</span>{/if}</h3>
            <p class="small"><strong class="goldc">{t.their_gold.toLocaleString()}</strong> gold</p>
            <ul class="items">
              {#each t.their_items as e (e.id)}
                <li class="theirs">
                  <div class="row1"><ItemIcon e={e} size={26} />
                    <span class={e.rarity ?? e.item.rarity}>{e.name ?? e.item.name}</span>
                    <span class="muted small">{rarityName(e.rarity ?? e.item.rarity)} · {e.value}g</span>
                    <button class="link small" onclick={() => (cmp = cmp === e.id ? null : e.id)}>{cmp === e.id ? 'hide' : '⇄ compare'}</button></div>
                  <ItemCompare {e} compare={cmp === e.id} />
                </li>
              {:else}{#if !t.their_goods?.length}<li class="muted small">{t.their_gold > 0 ? 'No items, only gold.' : 'Nothing yet.'}</li>{/if}{/each}
            </ul>
            {@render stacks(t.their_goods, true)}
            <p class="small muted">Shop value: you give {val(t.my_items).toLocaleString()}g in items, you get {val(t.their_items).toLocaleString()}g in items.</p>
          </section>
          {#if screen.phone}<section class="side">{@render add(t)}</section>{/if}
        </div>
      {/if}
      {#if !screen.phone}{@render room_(t)}{@render refused()}{/if}
      {#if screen.phone && t.joined}
        <PhoneBar>
          {@render refused()}
          <p class="small sum">{__t('You give: {0}', [sum(draft.size + kinds, gold)])} · {__t('you get: {0}', [sum(t.their_items.length + (t.their_goods?.length ?? 0), t.their_gold)])}{#if dirty || goodsDirty}{' · '}<span class="warn">Not sent yet</span>{/if}</p>
          <div class="row two">
            <button class="danger" disabled={game.busy} onclick={cancelTrade}>Call it off</button>
            {#if dirty || goodsDirty}<button class="primary" disabled={game.busy} onclick={sendAll}>Update offer</button>{:else}{@render accept(t)}{/if}
          </div>
        </PhoneBar>
      {:else}
        <div class="row end">
          <button class="danger" disabled={game.busy} onclick={cancelTrade}>Call it off</button>
          {#if t.joined}{@render accept(t)}{/if}
        </div>
      {/if}
    </div>
  </div>
{/if}

<style>
  .offers { position: fixed; right: 1rem; bottom: 1rem; z-index: 70; display: flex; flex-direction: column; gap: 0.5rem; max-width: min(360px, calc(100vw - 2rem)); }
  .offer { margin: 0; display: flex; flex-direction: column; gap: 0.4rem; box-shadow: 0 6px 24px rgba(0, 0, 0, 0.5); }
  .pill { position: fixed; right: 1rem; bottom: 1rem; z-index: 70; border-radius: 999px; box-shadow: 0 6px 20px rgba(0, 0, 0, 0.5); }
  .alert { display: flex; gap: 0.6rem; align-items: flex-start; padding: 0.6rem 0.8rem; border-radius: 10px; border: 2px solid var(--accent); background: rgba(201, 161, 74, 0.12); animation: alert-in 0.25s ease-out; }
  .alert.bad { border-color: var(--bad); background: rgba(200, 80, 60, 0.14); color: #f3d6cf; }
  .alert .ai { flex: none; font-size: 1.2rem; line-height: 1.2; }
  .alert .link { margin-left: auto; flex: none; }
  @keyframes alert-in { from { opacity: 0; transform: translateY(-4px); } to { opacity: 1; transform: none; } }
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.55); z-index: 65; display: flex; align-items: center; justify-content: center; padding: 0.6rem; }
  .win { width: min(980px, 100%); max-height: 92vh; overflow-y: auto; margin: 0; }
  h2 { margin: 0; font-size: 1.15rem; } h3 { margin: 0 0 0.3rem; font-size: 0.95rem; }
  .sides { display: grid; grid-template-columns: 1fr 1fr; gap: 0.8rem; }
  .sum { margin: 0; text-align: center; }
  .two > button { flex: 1; }
  @media (max-width: 860px) {
    .offers, .pill { bottom: calc(4.9rem + env(safe-area-inset-bottom)); }   /* above the tab bar */
    .backdrop { padding: 0; align-items: flex-end; }
    .win { padding: 0.9rem 0.9rem 0; border-radius: 14px 14px 0 0; }
    .sides { grid-template-columns: minmax(0, 1fr); }
    .win .grid, .win .mats { max-height: none; }   /* one part that scrolls, not two */
    .pickbox summary { min-height: 2.6rem; display: flex; align-items: center; }
    .pickbox summary::before { content: '▸'; width: 1.2rem; color: var(--muted); }
    .pickbox[open] summary::before { content: '▾'; }
  }
  .side { border: 1px solid var(--line); border-radius: 10px; padding: 0.6rem; display: flex; flex-direction: column; gap: 0.4rem; min-width: 0; }
  .side input[type='number'] { width: 7rem; }
  .items { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; gap: 0.25rem; }
  .items li { display: flex; gap: 0.4rem; align-items: center; }
  .items li.theirs { flex-direction: column; align-items: stretch; border-bottom: 1px solid rgba(255, 255, 255, 0.06); padding-bottom: 0.3rem; }
  .row1 { display: flex; gap: 0.4rem; align-items: center; flex-wrap: wrap; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(6.4rem, 1fr)); gap: 0.3rem; max-height: 15rem; overflow-y: auto; margin-top: 0.3rem; }
  .cell { display: flex; flex-direction: column; align-items: center; gap: 0.15rem; padding: 0.3rem 0.2rem; min-width: 0; color: var(--text); }
  .cell.on { border-color: var(--accent); box-shadow: 0 0 0 2px color-mix(in srgb, var(--accent) 40%, transparent); }
  .cell .nm { font-size: max(0.7rem, var(--fs-min)); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; max-width: 100%; }
  .goldc { color: var(--accent); }
  .mats { list-style: none; margin: 0.3rem 0; padding: 0; display: flex; flex-direction: column; gap: 0.2rem; max-height: 14rem; overflow-y: auto; }
  .mats li { display: flex; justify-content: space-between; align-items: center; gap: 0.4rem; }
  .mats input { width: 5.5rem; }
  .warn { color: var(--accent); }
  .end { justify-content: flex-end; }
</style>
