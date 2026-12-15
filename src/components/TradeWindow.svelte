<script lang="ts">
  // v0.13.1: trading with a hero standing in the same place. Both sides put in items and gold;
  // the swap happens when both accept the same offer (any change clears both accepts).
  import { game } from '../lib/game.svelte';
  import { itemGlyph } from '../lib/icons';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { acceptTrade, answerTrade, cancelTrade, setOffer, trade } from '../lib/trade.svelte';
  import { rarityName, type InventoryEntry } from '../lib/types';
  import ItemCompare from './ItemCompare.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';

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
  let cmp = $state<number | null>(null);
  const val = (xs: InventoryEntry[]) => xs.reduce((a, e) => a + (e.value ?? 0), 0);
  let now = $state(Date.now());
  $effect(() => {
    const i = setInterval(() => (now = Date.now()), 1000);
    return () => clearInterval(i);
  });
  // v0.18.0: will my bag hold what I get? (the server checks both bags when the second side accepts)
  const free = $derived(t && me?.bag?.capacity ? me.bag.capacity - me.bag.used + t.my_items.length : Infinity);
  const room = $derived(t ? t.their_items.length - free : 0);
  const errLine = (e: string) =>
    e.replace(/\.?$/, '.') + (/bag is too full/i.test(e) ? ' Both bags need room for the items coming in; free some slots and accept again.' : '');
  const s = (n: number) => (n === 1 ? '' : 's');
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

{#if t && !trade.open}
  <button class="pill" onclick={() => (trade.open = true)}>🤝 Trade with {t.other.name}{t.their_ok ? ' · they accepted' : ''}</button>
{/if}

{#if t && trade.open}
  <div class="backdrop" role="presentation">
    <div class="panel win stack" role="dialog" aria-label="Trade" tabindex="-1" onkeydown={(e) => e.key === 'Escape' && (trade.open = false)}>
      <div class="spread">
        <h2>🤝 Trade with {t.other.name} <span class="muted small">lv {t.other.level}</span></h2>
        <button class="link" onclick={() => (trade.open = false)} title="Hide (the trade stays open)" aria-label="Hide">▁</button>
      </div>
      {#if !t.joined}
        <p class="muted">Waiting for {t.other.name} to accept your request… (they see it under Heroes here and as a card on their screen)</p>
      {:else}
        <p class="small muted tuck">Put in items and gold, then press <strong>Accept</strong>. The swap happens when you both accept the same offer; any change clears both accepts. Closes in {Math.floor(left / 60)}:{String(left % 60).padStart(2, '0')} without changes.</p>
        <div class="sides">
          <section class="side">
            <h3>You give {#if t.my_ok}<span class="good small">✓ accepted</span>{/if}</h3>
            <div class="row small"><label>Gold <input type="number" min="0" max={me?.character.gold ?? 0} bind:value={gold} /></label>
              <span class="muted">of {(me?.character.gold ?? 0).toLocaleString()}</span></div>
            <ul class="items">
              {#each bag.filter((e) => draft.has(e.id)) as e (e.id)}
                <li><ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={26} />
                  <span class={e.rarity ?? e.item.rarity}>{e.name ?? e.item.name}</span>
                  <button class="link small" onclick={() => toggle(e.id)} aria-label="Take back">✕</button></li>
              {:else}<li class="muted small">No items yet. Pick some below.</li>{/each}
            </ul>
            <details class="pickbox" open>
              <summary class="small">Add from your bag ({draft.size}/12)</summary>
              <ItemTools {view} items={bag} placeholder="Search your bag" />
              <div class="grid">
                {#each shown as e (e.id)}
                  <button class="cell {e.rarity ?? e.item.rarity}" class:on={draft.has(e.id)} onclick={() => toggle(e.id)} title="{e.name ?? e.item.name} · {e.value}g">
                    <ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={30} />
                    <span class="nm">{e.name ?? e.item.name}</span>
                  </button>
                {/each}
              </div>
            </details>
            <div class="row">
              <button disabled={game.busy || !dirty} class:primary={dirty} onclick={() => setOffer([...draft], gold)}>Update offer</button>
              {#if dirty}<span class="small warn">Not sent yet</span>{/if}
            </div>
          </section>
          <section class="side">
            <h3>{t.other.name} gives {#if t.their_ok}<span class="good small">✓ accepted</span>{/if}</h3>
            <p class="small"><strong class="goldc">{t.their_gold.toLocaleString()}</strong> gold</p>
            <ul class="items">
              {#each t.their_items as e (e.id)}
                <li class="theirs">
                  <div class="row1"><ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={26} />
                    <span class={e.rarity ?? e.item.rarity}>{e.name ?? e.item.name}</span>
                    <span class="muted small">{rarityName(e.rarity ?? e.item.rarity)} · {e.value}g</span>
                    <button class="link small" onclick={() => (cmp = cmp === e.id ? null : e.id)}>{cmp === e.id ? 'hide' : '⇄ compare'}</button></div>
                  <ItemCompare {e} compare={cmp === e.id} />
                </li>
              {:else}<li class="muted small">{t.their_gold > 0 ? 'No items, only gold.' : 'Nothing yet.'}</li>{/each}
            </ul>
            <p class="small muted">Shop value: you give {val(t.my_items).toLocaleString()}g in items, you get {val(t.their_items).toLocaleString()}g in items.</p>
          </section>
        </div>
      {/if}
      {#if t.joined && room > 0}
        <div class="alert warn" role="alert">
          <span class="ai">🎒</span>
          <span><strong>Your bag is too full for this trade.</strong> You would get {t.their_items.length} item{s(t.their_items.length)} but have only {Math.max(0, free)} free slot{s(free)} after giving yours. Free {room} more slot{s(room)} (sell, dismantle or drop items), or ask {t.other.name} to offer fewer items.</span>
        </div>
      {/if}
      {#if trade.error}
        <div class="alert bad" role="alert">
          <span class="ai">⚠</span>
          <span><strong>The trade did not go through.</strong> {errLine(trade.error)}</span>
          <button class="link small" onclick={() => (trade.error = null)} aria-label="Dismiss">✕</button>
        </div>
      {/if}
      <div class="row end">
        <button class="danger" disabled={game.busy} onclick={cancelTrade}>Call it off</button>
        {#if t.joined}
          <button class="primary" disabled={game.busy || dirty || t.my_ok || (!t.my_items.length && !t.my_gold && !t.their_items.length && !t.their_gold)} onclick={acceptTrade}>
            {t.my_ok ? 'Waiting for them…' : t.their_ok ? 'Accept and trade' : 'Accept'}
          </button>
        {/if}
      </div>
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
  @media (max-width: 760px) { .sides { grid-template-columns: 1fr; } }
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
  .warn { color: var(--accent); }
  .end { justify-content: flex-end; }
</style>
