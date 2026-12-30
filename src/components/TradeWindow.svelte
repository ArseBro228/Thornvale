<script lang="ts">
  // v0.13.1: trading with a hero standing in the same place. Both sides put in items and gold;
  // the swap happens when both accept the same offer (any change clears both accepts).
  import MatMark from './MatMark.svelte';
  import Metal from './Metal.svelte';
  import Info from './Info.svelte';
  import Invitation from './Invitation.svelte';
  import { untrack } from 'svelte';
  import { serverNow, game } from '../lib/game.svelte';
  import { loadSets } from '../lib/gearsets.svelte';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { acceptTrade, answerTrade, cancelTrade, passTrade, setGoods, setOffer, trade, type Trade, type TradeGood } from '../lib/trade.svelte';
  import { cooking, dishName, loadLarder, QUALITY } from '../lib/cooking.svelte';
  import { __t, trData } from '../lib/i18n/index.svelte';
  import { emptyOffer, offerChanges, type OfferLook } from '../lib/tradechange';
  import { rarityName, SLOT_LABEL, type InventoryEntry } from '../lib/types';
  import ItemCompare from './ItemCompare.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import Price from './Price.svelte';
  import SetMark from './SetMark.svelte';
  import Window from './Window.svelte';
  import { num } from '../lib/num';
  import { AMMO_KINDS, ammoKind } from '../lib/ammo';
  import { ammoStore } from '../lib/gearslots';

  const t = $derived(trade.current);
  const me = $derived(game.me);
  const bag = $derived((me?.inventory ?? []).filter((e) => !e.equipped && !e.locked));
  const view = new ItemView<InventoryEntry>('trade', fromEntry, (e) => SLOT_LABEL[e.item.slot] ?? e.item.slot, 'value');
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
  /** What the box of gold comes to: a whole number you have. */
  const pay = $derived(Math.max(0, Math.min(me?.character.gold ?? 0, Math.floor(Number(gold) || 0))));
  const dirty = $derived(!!t && (pay !== t.my_gold || draft.size !== t.my_items.length || t.my_items.some((i) => !draft.has(i.id))));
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
  // v0.45.1: ammunition from the ammunition slot, by the piece.
  const quiver = $derived((me?.quiver ?? []).filter((a) => a.qty > 0 && game.arrowTypes[a.id]).map((a) => ({ key: 'ammo:' + a.id, n: a.qty, t: game.arrowTypes[a.id] })));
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
  $effect(() => { if (t?.joined) untrack(() => void loadSets()); });
  const goodsSent = $derived(Object.fromEntries((t?.my_goods ?? []).map((g) => [g.key, g.qty])));
  const goodsDirty = $derived(JSON.stringify(Object.entries(goods).filter(([, q]) => q > 0).sort()) !== JSON.stringify(Object.entries(goodsSent).sort()));
  const kinds = $derived(Object.values(goods).filter((q) => q > 0).length);
  function setQty(key: string, v: number, max: number) {
    const q = Math.max(0, Math.min(max, Math.floor(v || 0)));
    if (q > 0 && !(goods[key] > 0) && kinds >= 12) return;
    goods = { ...goods, [key]: q };
  }
  /** Materials and dishes you have picked, sent or not: they stand on your side like the pieces do. */
  const giving = $derived(Object.entries(goods).filter(([, q]) => q > 0).flatMap(([key, qty]): TradeGood[] => {
    const sent = t?.my_goods?.find((g) => g.key === key), d = larder.find((x) => 'dish:' + x.id === key), r = game.resources[key], a = quiver.find((x) => x.key === key);
    return sent ? [{ ...sent, qty }] : d ? [{ ...d, key, kind: 'dish', qty } as unknown as TradeGood] : r ? [{ key, kind: 'res', id: key, name: r.name, tier: r.tier, qty }]
      : a ? [{ key, kind: 'ammo', id: key.slice(5), name: a.t.name, tier: 0, qty }] : [];
  }));
  const goodName = (g: TradeGood) => g.kind === 'dish' ? dishName(g as never) + (g.quality ? ` (${QUALITY[g.quality]})` : '') : g.kind === 'ammo' ? game.arrowTypes[g.id]?.name ?? trData(g.name) : trData(g.name);
  /** The first kind of ammunition of which you would be handed more than you can carry. */
  const ammoOver = $derived(AMMO_KINDS.map((kind) => {
    const sum = (list?: TradeGood[]) => (list ?? []).filter((g) => g.kind === 'ammo' && ammoKind(String(g.id)) === kind).reduce((a, g) => a + g.qty, 0);
    const net = sum(t?.their_goods) - sum(t?.my_goods), s = net > 0 ? ammoStore(kind) : null;
    return s && s.carried + net > s.holds ? { net, room: Math.max(0, s.holds - s.carried + sum(t?.my_goods)) } : null;
  }).find(Boolean) ?? null);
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
  const nothing = $derived(!!t && !t.my_items.length && !t.my_gold && !t.their_items.length && !t.their_gold && !(t.my_goods ?? []).length && !(t.their_goods ?? []).length);
  let bagOpen = $state(true), goodsOpen = $state(false);
  async function sendAll() {
    if (dirty) { await setOffer([...draft], pay); if (trade.error) return; }
    if (goodsDirty) await sendGoods();
  }
  // v0.42.1: what the other side changed since you last looked at their offer (or since you accepted it): in words, until you say you saw it.
  const snap = (x: Trade): OfferLook => ({ id: x.id, gold: x.their_gold, items: x.their_items.map((i) => [i.id, i.name ?? i.item.name]), goods: (x.their_goods ?? []).map((g) => [g.key, goodName(g), g.qty]) });
  let seen = $state.raw<OfferLook | null>(null);
  /** Your last acceptance no longer counts because they changed something after it. */
  let undone = $state(false);
  let hadOk = false;
  $effect(() => {
    if (!t?.joined) { seen = null; undone = false; hadOk = false; return; }
    const now = untrack(() => snap(t)), was = untrack(() => seen);
    // The first things they put in are no change; from then on every change is told.
    if (!was || was.id !== t.id || emptyOffer(was)) seen = now;
    if (hadOk && !t.my_ok && JSON.stringify(now) !== JSON.stringify(was)) undone = true;
    hadOk = t.my_ok;
  });
  /** Those changes in words. */
  const changes = $derived(!t || !seen ? [] : offerChanges(seen, snap(t)).map((c) => c.k === 'in' ? __t('put in {0}', [c.name]) : c.k === 'out' ? __t('took back {0}', [c.name])
    : c.k === 'gold' ? (c.to > c.from ? __t('gold up from {0} to {1}', [num(c.from), num(c.to)]) : __t('gold down from {0} to {1}', [num(c.from), num(c.to)]))
      : !c.from ? __t('put in {0} × {1}', [num(c.to), c.name]) : !c.to ? __t('took back {0} × {1}', [num(c.from), c.name]) : __t('{0}: {1} instead of {2}', [c.name, num(c.to), num(c.from)])));
  function saw() { if (t) seen = snap(t); undone = false; }
  async function accept() { saw(); await acceptTrade(); }
  /** Who has agreed, in words, and why the gold button rests. */
  const word = $derived(!t ? '' : dirty || goodsDirty ? __t('You changed your side: send it first.')
    : t.my_ok ? __t('You have accepted. Now {0} has to accept.', [t.other.name])
      : t.their_ok ? __t('{0} has accepted. When you accept too, you trade.', [t.other.name])
        : changes.length || undone ? __t('{0} changed the offer: see above.', [t.other.name])
        : nothing ? __t('Nothing is in the trade yet.')
          : resting ? __t('Their offer has just changed: look at it first.') : __t('Nobody has accepted yet.'));
  const stateId = $props.id();
  const offers = $derived(trade.offers.filter((o) => !trade.passed.includes(o.id)));
  const left = $derived(t ? Math.max(0, Math.round((new Date(t.expires_at).getTime() - now) / 1000)) : 0);
</script>

{#if !(t && trade.open)}
  {#each offers as o (o.id)}
    <Invitation icon="trade" yes={__t('Open trade')} busy={game.busy} onyes={() => answerTrade(o.id, true)} onno={() => answerTrade(o.id, false)} ongone={() => passTrade(o)}>
      <strong>{o.from}</strong> (level {o.level}) wants to trade with you.
    </Invitation>
  {/each}
{/if}

<!-- What you put in: from the bag and the Resource Bag, under both sides. -->
{#snippet add()}
  <details class="pickbox" bind:open={bagOpen}>
    <summary>{__t('Add from your bag')} <span class="muted small">{__t('{0} of 12', [draft.size])}</span></summary>
    {#if bag.length}
      <ItemTools {view} items={bag} placeholder="Search your bag" />
      <div class="grid">
        {#each shown as e (e.id)}
          <button class="cell {e.rarity ?? e.item.rarity}" class:on={draft.has(e.id)} aria-pressed={draft.has(e.id)} disabled={!draft.has(e.id) && draft.size >= 12} onclick={() => toggle(e.id)} title="{e.name ?? e.item.name} · {e.value}g">
            <ItemIcon e={e} size={30} />
            <span class="nm">{e.name ?? e.item.name}</span>
          </button>
        {/each}
      </div>
    {:else}<p class="muted small">Nothing in your bag can be traded.</p>{/if}
  </details>
  <details class="pickbox" bind:open={goodsOpen}>
    <summary>{__t('Add materials, dishes and ammunition')} <span class="muted small">{__t('{0} of 12 kinds', [kinds])}</span></summary>
    {#if mats.length || larder.length || quiver.length}
      <ul class="mats">
        {#each quiver as a (a.key)}
          <li><span>{a.t.name} <span class="muted small">{num(a.n)} · {__t('Ammunition')}</span></span>
            <input type="number" min="0" max={a.n} value={goods[a.key] ?? 0} aria-label="How many {a.t.name}"
              oninput={(ev) => setQty(a.key, Number((ev.currentTarget as HTMLInputElement).value), a.n)} /></li>
        {/each}
        {#each mats as r (r.key)}
          <li><span>{r.name} <span class="muted small"><MatMark r={{ id: r.key, tier: r.tier }} /> {num(r.n)}</span></span>
            <input type="number" min="0" max={r.n} value={goods[r.key] ?? 0} aria-label="How many {r.name}"
              oninput={(ev) => setQty(r.key, Number((ev.currentTarget as HTMLInputElement).value), r.n)} /></li>
        {/each}
        {#each larder as d (d.id)}
          <li><span>{dishName(d)} <span class="muted small">{#if d.quality}{QUALITY[d.quality]} ·{' '}{/if}{d.qty} · Larder</span></span>
            <input type="number" min="0" max={d.qty} value={goods['dish:' + d.id] ?? 0} aria-label="How many {dishName(d)}"
              oninput={(ev) => setQty('dish:' + d.id, Number((ev.currentTarget as HTMLInputElement).value), d.qty ?? 0)} /></li>
        {/each}
      </ul>
    {:else}<p class="muted small">You have no materials, dishes or ammunition.</p>{/if}
  </details>
{/snippet}

{#snippet stacks(list: TradeGood[] | undefined, get: boolean)}
  {#if list?.length}
    <ul class="items">
      {#each list as g (g.key)}
        <li><span class="gi">{#if g.kind === 'ammo'}<ItemIcon of={game.arrowTypes[g.id]} size={22} />{:else}{g.kind === 'dish' ? (g.drink ? '🥤' : '🍲') : '📦'}{/if}</span><span class="grow">{goodName(g)} <span class="muted small">×{num(g.qty)}{#if g.kind === 'res'}{' '}<Metal t={g.tier} coin />{:else if get}{' '}· to your Larder{/if}</span></span></li>
      {/each}
    </ul>
  {/if}
{/snippet}

{#snippet ok(yes: boolean, who: string)}
  <span class="ok" class:yes>{yes ? `✓ ${__t('{0} accepted', [who])}` : __t('not accepted yet')}</span>
{/snippet}

{#snippet warnings(t: Trade)}
  {#if t.joined && room > 0}
    <div class="alert warn" role="alert">
      <span><strong>Your bag is too full for this trade.</strong> You would get {t.their_items.length} item{s(t.their_items.length)} but have only {Math.max(0, free)} free slot{s(free)} after giving yours. Free {room} more slot{s(room)} (sell, dismantle or drop items), or ask {t.other.name} to offer fewer items.</span>
    </div>
  {/if}
  {#if t.joined && resIn - resOut > resFree}
    <div class="alert warn" role="alert">
      <span><strong>Your Resource Bag is too full for this trade.</strong> {__t('You would get {0} units of materials but have room for {1}.', [resIn, Math.max(0, resFree + resOut)])}</span>
    </div>
  {/if}
  {#if t.joined && ammoOver}
    <div class="alert warn" role="alert">
      <span><strong>{__t('You cannot carry that much ammunition.')}</strong> {__t('You have room for {0} more of that kind.', [num(ammoOver.room)])}</span>
    </div>
  {/if}
  {#if changes.length || undone}
    <div class="alert change" role="status">
      <span><strong>{undone ? (changes.length ? __t('{0} changed the offer after you accepted:', [t.other.name]) : __t('{0} changed the offer after you accepted.', [t.other.name])) : __t('{0} changed the offer:', [t.other.name])}</strong>{changes.length ? ` ${changes.join(', ')}.` : ''}</span>
      <button class="small" onclick={saw}>{__t('Got it')}</button>
    </div>
  {/if}
  {#if trade.error}
    <div class="alert bad" role="alert">
      <span><strong>The trade did not go through.</strong> {errLine(trade.error)}</span>
      <button class="link small" onclick={() => (trade.error = null)} aria-label="Dismiss">✕</button>
    </div>
  {/if}
{/snippet}

{#if t && !trade.open}
  <button class="pill" onclick={() => (trade.open = true)}>🤝 Trade with {t.other.name}{t.their_ok ? ' · they accepted' : ''}</button>
{/if}

{#if t && trade.open}
  <Window title={__t('Trade with {0}', [t.other.name])} onclose={() => (trade.open = false)} width={760} steady={t.joined}>
    {#snippet info()}<Info><p>Put in items, materials, dishes, ammunition and gold, then press Accept. You trade when both of you have accepted the same offer: any change takes both acceptances back.</p><p>When their offer changes, Accept rests for two seconds, so that you can look first. ✕ only hides the window: the trade stays open until one of you cancels it or nothing changes for a while.</p></Info>{/snippet}
    {#if !t.joined}
      <p>{__t('Waiting for {0} to say yes.', [t.other.name])} <span class="muted">{__t('They see your request as a card on their screen, and under "Here now".')}</span></p>
    {:else}
      {@render warnings(t)}
      <div class="sides">
        <section class="side">
          <h3>{__t('You give')} {@render ok(t.my_ok, __t('you'))}</h3>
          <label class="gold">Gold <input type="number" min="0" max={me?.character.gold ?? 0} bind:value={gold} onchange={() => (gold = pay)} /> <span class="muted small">{__t('of {0}', [num(me?.character.gold ?? 0)])}</span></label>
          <ul class="items">
            {#each bag.filter((e) => draft.has(e.id)) as e (e.id)}
              <li><ItemIcon e={e} size={26} /><span class="grow {e.rarity ?? e.item.rarity}">{e.name ?? e.item.name}<span class="small own"><SetMark id={e.id} words /></span></span>
                <button class="link small x" onclick={() => toggle(e.id)} aria-label={__t('Take {0} back', [e.name ?? e.item.name])}>✕</button></li>
            {/each}
          </ul>
          {@render stacks(giving, false)}
          {#if !draft.size && !pay && !giving.length}<p class="muted small">{__t('Nothing yet. Pick below what you give.')}</p>{/if}
        </section>
        <section class="side">
          <h3>{__t('You get')} {@render ok(t.their_ok, t.other.name)}</h3>
          <p class="gold">Gold <strong class="goldc">{t.their_gold.toLocaleString()}</strong></p>
          <ul class="items">
            {#each t.their_items as e (e.id)}
              <li class="theirs">
                <div class="row1"><ItemIcon e={e} size={26} />
                  <span class="grow"><span class={e.rarity ?? e.item.rarity}>{e.name ?? e.item.name}</span> <span class="muted small">{rarityName(e.rarity ?? e.item.rarity)}, <Price n={e.value ?? 0} short={false} /></span></span>
                  <button class="small" aria-expanded={cmp === e.id} onclick={() => (cmp = cmp === e.id ? null : e.id)}>{cmp === e.id ? __t('Hide') : __t('Compare')}</button></div>
                <ItemCompare {e} compare={cmp === e.id} />
              </li>
            {/each}
          </ul>
          {@render stacks(t.their_goods, true)}
          {#if !t.their_items.length && !t.their_gold && !t.their_goods?.length}<p class="muted small">{__t('{0} has put nothing in yet.', [t.other.name])}</p>{/if}
        </section>
      </div>
      {#if t.my_items.length || t.their_items.length}<p class="small muted worth">{__t('The Junk Dealer would pay {0} gold for your items and {1} for theirs.', [num(val(t.my_items)), num(val(t.their_items))])}</p>{/if}
      {@render add()}
    {/if}
    {#snippet foot()}
      {#if t?.joined}
        {#if dirty || goodsDirty}<button class="primary" disabled={game.busy} onclick={sendAll}>Update offer</button>
        {:else}<button class="primary" disabled={game.busy || resting || t.my_ok || nothing} aria-describedby={stateId} onclick={accept}>{t.my_ok ? __t('Accepted') : t.their_ok ? 'Accept and trade' : 'Accept'}</button>{/if}
        <span class="word small" id={stateId}>{word}{#if left < 120}{' '}<span class="muted">{__t('Closes in {0}:{1} if nothing changes.', [Math.floor(left / 60), String(left % 60).padStart(2, '0')])}</span>{/if}</span>
      {/if}
      <button class="cancel" disabled={game.busy} onclick={cancelTrade}>{t?.joined ? __t('Cancel the trade') : __t('Take the request back')}</button>
    {/snippet}
  </Window>
{/if}

<style>
  .pill { position: fixed; right: calc(1rem + var(--notch-r)); bottom: 1rem; z-index: var(--z-call); border-radius: 999px; box-shadow: 0 6px 20px rgba(0, 0, 0, 0.5); }
  .alert { display: flex; gap: 0.6rem; align-items: center; justify-content: space-between; padding: 0.5rem 0.75rem; border-radius: var(--r-2); border: 1px solid var(--accent); background: color-mix(in srgb, var(--accent) 10%, var(--panel-2)); line-height: 1.35; }
  .alert.bad { border-color: var(--bad); background: color-mix(in srgb, var(--bad) 14%, var(--panel-2)); }
  .alert.change { border-left-width: 3px; } .alert button { flex: none; }
  .sides { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 0.7rem; }
  .side { border: 1px solid var(--line); border-radius: var(--r-3); padding: 0.6rem 0.75rem; display: flex; flex-direction: column; gap: 0.4rem; min-width: 0; }
  h3 { margin: 0; font-size: var(--fs-5); display: flex; flex-wrap: wrap; align-items: baseline; justify-content: space-between; gap: 0 0.5rem; }
  .ok { font-family: var(--font-body); font-size: var(--fs-2); font-weight: 400; color: var(--muted); text-transform: none; letter-spacing: normal; } .ok.yes { color: var(--good); font-weight: 600; }
  .gold { margin: 0; display: flex; flex-wrap: wrap; align-items: center; gap: 0.4rem; min-height: var(--h-3); font-variant-numeric: tabular-nums; }
  .gold input { width: 8rem; min-height: var(--h-3); }
  .goldc { color: var(--accent); font-size: var(--fs-5); }
  .items { list-style: none; margin: 0; padding: 0; display: flex; flex-direction: column; }
  .items li { display: flex; gap: 0.5rem; align-items: center; min-height: 40px; padding: 0.15rem 0; border-top: 1px solid var(--line); overflow-wrap: anywhere; }
  .items li.theirs { flex-direction: column; align-items: stretch; gap: 0.25rem; padding: 0.35rem 0; }
  .row1 { display: flex; gap: 0.5rem; align-items: center; }
  .grow { flex: 1; min-width: 0; line-height: 1.3; }
  .own { display: block; }
  .gi { width: 26px; text-align: center; }
  .x { min-width: 2.25rem; min-height: 36px; }
  .worth { margin: 0; }
  .pickbox { border: 1px solid var(--line); border-radius: var(--r-3); padding: 0 0.75rem; }
  .pickbox[open] { padding-bottom: 0.6rem; }
  .pickbox summary { min-height: var(--h-4); display: flex; align-items: center; gap: 0.5rem; cursor: pointer; font-weight: 600; }
  .pickbox summary::before { content: '▸'; color: var(--muted); } .pickbox[open] summary::before { content: '▾'; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(6.4rem, 1fr)); gap: 0.35rem; margin-top: 0.35rem; }
  .cell { display: flex; flex-direction: column; align-items: center; gap: 0.15rem; padding: 0.35rem 0.25rem; min-width: 0; min-height: 60px; color: var(--text); }
  .cell.on { border-color: var(--accent); background: var(--chosen); }
  .cell .nm { font-size: var(--fs-1); line-height: 1.2; max-width: 100%; overflow-wrap: anywhere; display: -webkit-box; -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
  .mats { list-style: none; margin: 0.3rem 0 0; padding: 0; display: grid; grid-template-columns: repeat(auto-fill, minmax(15rem, 1fr)); gap: 0 1rem; }
  .mats li { display: flex; justify-content: space-between; align-items: center; gap: 0.4rem; min-height: 40px; }
  .mats input { width: 5.5rem; min-height: 36px; }
  .word { flex: 1 1 12rem; min-width: 0; line-height: 1.35; }
  .cancel { margin-left: auto; }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); } .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); } .secret { color: var(--secret); }
  @media (max-width: 860px) {
    .pill { bottom: calc(4.9rem + env(safe-area-inset-bottom)); }   /* above the tab bar */
    .sides { grid-template-columns: minmax(0, 1fr); }
    .word { flex-basis: 100%; order: -1; }
  }
</style>
