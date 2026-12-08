<script lang="ts">
  import { onMount } from 'svelte';
  import { game, repair } from '../lib/game.svelte';
  import {
    NPCS,
    abandonQuest,
    acceptQuest,
    auctionCut,
    auctionFee,
    browse,
    buyConsumable,
    buyListing,
    cancelListing,
    city,
    claimQuest,
    equipBelt,
    listItem,
    loadCity,
    upgradeItem,
    type Listing,
    type Quest,
    type QuestNpc,
  } from '../lib/city.svelte';
  import { SLOTS, STAT_NAMES, describeBonus, type BonusKey, type InventoryEntry, type StatId } from '../lib/types';

  type View = 'smith' | 'apothecary' | 'quests' | 'auction';
  let view = $state<View>((localStorage.getItem('tv-city-view') as View) || 'quests');
  $effect(() => localStorage.setItem('tv-city-view', view));

  onMount(() => {
    void loadCity();
  });

  const me = $derived(game.me!);
  const c = $derived(me.character);
  const cs = $derived(city.state);
  const gold = $derived(c.gold);
  const inFight = $derived(Boolean(me.battle));

  // ---- item display (same wording as the Hero tab) ----
  const statIds: StatId[] = ['str', 'agi', 'intellect', 'vit'];
  function baseStats(e: InventoryEntry): string {
    const t = e.item, q = e.quality_mult ?? 1;
    const parts: string[] = [];
    if (t.atk) parts.push(`+${Math.round(t.atk * q)} attack`);
    if (t.def) parts.push(`+${Math.round(t.def * q)} armor`);
    for (const s of statIds) if (t[s]) parts.push(`+${Math.round(t[s] * q)} ${STAT_NAMES[s]}`);
    if (t.speed) parts.push(`+${t.speed} attack speed`);
    if (t.capacity) parts.push(`+${Math.round(t.capacity * q)} bag slots`);
    if (t.slot === 'belt') {
      const up = e.upgrade ?? Number(e.name?.match(/ \+(\d+)$/)?.[1] ?? 0);
      const legend = ['legendary', 'mythical'].includes(e.rarity ?? t.rarity) ? 1 : 0;
      parts.push(`${(t.belt_uses ?? 0) + Math.floor(up / 2) + legend} uses per fight`);
      parts.push(`carries ${Math.round((t.belt_carry ?? 0) * q) + 4 * up} of each consumable`);
    }
    return parts.join(', ');
  }
  const bonusList = (e: InventoryEntry) =>
    Object.entries(e.bonus ?? {}).map(([k, v]) => describeBonus(k as BonusKey, Number(v)));

  // ---- smith ----
  const gear = $derived(
    me.inventory
      .filter((e) => e.item.slot !== 'tome')
      .sort((a, b) => Number(b.equipped) - Number(a.equipped) || SLOTS.indexOf(a.item.slot) - SLOTS.indexOf(b.item.slot) || b.id - a.id),
  );
  const totalRepair = $derived(me.inventory.reduce((a, e) => a + (e.repair_cost ?? 0), 0));
  const up = (e: InventoryEntry) => cs?.upgrades[String(e.id)] ?? { upgrade: 0, cost: 0 };
  async function doUpgrade(e: InventoryEntry) {
    const lvl = await upgradeItem(e.id);
    if (lvl) game.toast = { text: `${e.item.name} is now +${lvl}.`, kind: 'ok' };
  }

  // ---- apothecary ----
  let qty = $state<Record<string, number>>({});
  const pct = (x: number) => `${Math.round(x * 100)}%`;
  const beltItem = $derived(cs?.shop.find((k) => k.id === cs?.belt) ?? null);
  const beltQty = $derived(cs && cs.belt ? (cs.pouch[cs.belt] ?? 0) : 0);

  // ---- quests ----
  const targetName = (q: Quest) =>
    q.kind === 'kill'
      ? (game.monsters.find((m) => m.id === q.target)?.name ?? q.target)
      : (game.zones.find((z) => z.id === q.target)?.name ?? q.target);
  const goal = (q: Quest) =>
    q.kind === 'kill'
      ? q.need === 1 ? `Defeat ${targetName(q)}` : `Defeat ${q.need} × ${targetName(q)}`
      : `Win ${q.need} fights in ${targetName(q)}`;
  function rewards(q: Quest): string {
    const r = [`${q.reward_gold} gold`, `${q.reward_xp} XP`];
    if (q.reward_item) r.push(q.reward_item);
    if (q.reward_consumable) r.push(`${q.reward_qty} × ${q.reward_consumable}`);
    return r.join(' · ');
  }
  const activeCount = $derived(cs ? cs.quests.filter((q) => q.status === 'active' || q.status === 'ready').length : 0);
  const readyCount = $derived(cs ? cs.quests.filter((q) => q.status === 'ready').length : 0);
  const byNpc = (npc: QuestNpc) => (cs ? cs.quests.filter((q) => q.npc === npc) : []);
  const waitText = (iso: string) => {
    const ms = new Date(iso).getTime() - Date.now();
    if (ms <= 0) return null;
    const h = Math.floor(ms / 3600000), m = Math.ceil((ms % 3600000) / 60000);
    return h > 0 ? `${h}h ${m}m` : `${m}m`;
  };

  // ---- auction ----
  let search = $state('');
  let slot = $state('');
  let sort = $state('new');
  let page = $state(0);
  let sellId = $state<number | null>(null);
  let sellPrice = $state(0);
  const auctionOpen = $derived(cs ? c.level >= cs.auction_level : false);
  const sellable = $derived(me.inventory.filter((e) => !e.equipped && !e.locked));
  const openListings = $derived(cs ? cs.my_listings.filter((l) => l.status === 'open').length : 0);
  function doBrowse(p = 0) {
    page = p;
    void browse({ search, slot, sort, page: p });
  }
  let browsed = false;
  $effect(() => {
    if (view === 'auction' && auctionOpen && !browsed) {
      browsed = true;
      doBrowse(0);
    }
  });
  async function confirmSell() {
    if (sellId === null || sellPrice < 1) return;
    if (await listItem(sellId, Math.floor(sellPrice))) {
      sellId = null;
      sellPrice = 0;
      doBrowse(page);
    }
  }
  const listingState = (l: Listing) =>
    l.status === 'sold' ? `Sold to ${l.buyer} for ${l.price - auctionCut(l.price)}g` :
    l.status === 'returned' ? 'Taken back' :
    l.expired ? 'Expired, not sold' : `Ends in ${waitText(l.expires_at) ?? 'a moment'}`;

  const VIEWS: { id: View; label: string }[] = [
    { id: 'quests', label: 'Quests' },
    { id: 'apothecary', label: 'Apothecary' },
    { id: 'smith', label: 'Smith' },
    { id: 'auction', label: 'Auction house' },
  ];
</script>

{#snippet itemInfo(e: InventoryEntry)}
  <div class="grow">
    <span class={e.rarity ?? e.item.rarity} class:ench={e.enchanted}>{e.enchanted ? '✦ ' : ''}{e.name ?? e.item.name}</span>
    <span class="muted small">{e.rarity ?? e.item.rarity} {e.item.slot}{e.item.min_level > 1 ? ` · lv ${e.item.min_level}` : ''}</span>
    <div class="muted small">{baseStats(e)}</div>
    {#each bonusList(e) as b (b)}<div class="small bonus">{b}</div>{/each}
    {#if e.max_durability}
      <div class="small muted" class:bad={e.durability !== null && e.durability <= 0}>Durability {e.durability}/{e.max_durability}</div>
    {/if}
  </div>
{/snippet}

<div class="stack">
  <div class="panel hero-panel">
    <h2>Hearthmoor <span class="muted small">· the Starting City</span></h2>
    <p class="muted small">
      The last walls before the thorns. Mend your gear, stock your belt, take work from the townsfolk and trade with other
      adventurers. You have <strong class="gold">{gold.toLocaleString()} gold</strong>.
    </p>
    <div class="subnav">
      {#each VIEWS as v (v.id)}
        <button class:active={view === v.id} onclick={() => (view = v.id)}>
          {v.label}{#if v.id === 'quests' && readyCount > 0}<span class="dot"></span>{/if}
        </button>
      {/each}
    </div>
  </div>

  {#if !cs}
    <div class="panel"><p class="muted">The city gates are still being built. (The server has not been updated for this version yet.)</p></div>
  {:else if view === 'quests'}
    <p class="muted small">Quests in progress: {activeCount}/{cs.quest_max_active}. Wins count from the moment you accept, in manual and auto fights alike.</p>
    {#each ['captain', 'mag', 'wren', 'board'] as const as npc (npc)}
      {@const list = byNpc(npc)}
      <div class="panel">
        <div class="spread"><h3>{NPCS[npc].name}</h3><span class="muted small">{NPCS[npc].role}</span></div>
        <p class="muted small"><em>{NPCS[npc].blurb}</em></p>
        {#if list.length === 0}
          <p class="muted small">{npc === 'board' ? 'No bounties for your level right now.' : 'Nothing for you right now. Come back stronger.'}</p>
        {/if}
        {#each list as q (q.id)}
          {@const wait = q.available_at ? waitText(q.available_at) : null}
          <div class="quest" class:ready={q.status === 'ready'}>
            <div class="spread">
              <strong>{q.title}</strong>
              {#if q.min_level > c.level}<span class="muted small">needs lv {q.min_level}</span>{/if}
            </div>
            <p class="small"><em>“{q.intro}”</em></p>
            <div class="small">{goal(q)}</div>
            {#if q.status === 'active' || q.status === 'ready'}
              <div class="bar thin"><div style="width:{(q.progress / q.need) * 100}%;background:var(--good)"></div></div>
              <div class="small muted">{q.progress}/{q.need}</div>
            {/if}
            <div class="small muted">Reward: {rewards(q)}</div>
            <div class="row">
              {#if q.status === 'ready'}
                <button class="primary" disabled={game.busy} onclick={() => claimQuest(q.id)}>Hand in</button>
              {:else if q.status === 'active'}
                <button class="small" disabled={game.busy} onclick={() => abandonQuest(q.id)}>Abandon</button>
              {:else if wait}
                <span class="muted small">Done{q.times_done > 1 ? ` ${q.times_done} times` : ''}. New bounty in {wait}.</span>
              {:else}
                <button disabled={game.busy || q.min_level > c.level || activeCount >= cs.quest_max_active} onclick={() => acceptQuest(q.id)}>Accept</button>
              {/if}
            </div>
          </div>
        {/each}
      </div>
    {/each}
  {:else if view === 'apothecary'}
    <div class="panel">
      <h3>Your belt</h3>
      <p class="small">
        {#if beltItem}
          <strong>{beltItem.name}</strong> × {beltQty} · heals {pct(beltItem.heal_pct)} HP{beltItem.mana_pct ? ` and ${pct(beltItem.mana_pct)} mana` : ''}.
        {:else}
          Nothing on your belt.
        {/if}
      </p>
      <p class="small">
        {#if cs.belt_item}You wear a <strong>{cs.belt_item}</strong>{:else}You wear no belt{/if}: <strong>{cs.belt_per_fight}</strong>
        use{cs.belt_per_fight === 1 ? '' : 's'} per fight, carries <strong>{cs.pouch_max}</strong> of each consumable.
      </p>
      <p class="muted small">
        Pick which consumable sits on your belt. In a fight the belt button uses it, and auto-combat uses it at your heal threshold.
        Consumables sit in your pouch and take no bag space. Better belts (loot, the auction house, Smith upgrades) give more uses per fight and
        carry more. Change belts on the Hero tab.
      </p>
      {#each cs.shop.filter((k) => (cs.pouch[k.id] ?? 0) > 0) as k (k.id)}
        <div class="item">
          <span class="grow">{k.name} × {cs.pouch[k.id]}</span>
          {#if cs.belt === k.id}<span class="good small">on belt</span>
          {:else}<button class="small" disabled={game.busy} onclick={() => equipBelt(k.id)}>Put on belt</button>{/if}
        </div>
      {/each}
    </div>
    <div class="panel">
      <h3>Apothecary</h3>
      {#each cs.shop as k (k.id)}
        {@const n = qty[k.id] ?? 5}
        {@const locked = k.min_level > c.level}
        <div class="item">
          <div class="grow">
            <strong>{k.name}</strong> <span class="muted small">{k.price}g each{locked ? ` · needs lv ${k.min_level}` : ''}</span>
            <div class="small">Heals {pct(k.heal_pct)} HP{k.mana_pct ? `, restores ${pct(k.mana_pct)} mana` : ''}</div>
            {#if k.flavor}<div class="muted small"><em>{k.flavor}</em></div>{/if}
          </div>
          <div class="row">
            <select class="small" aria-label="How many" value={n} onchange={(e) => (qty[k.id] = Number((e.target as HTMLSelectElement).value))}>
              {#each [1, 5, 10, 20] as o (o)}<option value={o}>{o}</option>{/each}
            </select>
            <button disabled={game.busy || locked || gold < k.price * n} onclick={() => buyConsumable(k.id, n, k.name)}>Buy {k.price * n}g</button>
          </div>
        </div>
      {/each}
    </div>
  {:else if view === 'smith'}
    <div class="panel">
      <div class="spread">
        <h3>Smith</h3>
        {#if totalRepair > 0}
          <button class="small" disabled={game.busy || gold < totalRepair} onclick={() => repair()}>Repair all ({totalRepair}g)</button>
        {/if}
      </div>
      <p class="muted small">
        Each upgrade adds {Math.round(cs.upgrade_step * 100)}% to an item's base stats (attack, armor, attributes, bag slots, belt carry). There is no limit, but every level costs a lot more than the last (about 1.5 times, on top of the item's growing value). Belts also carry 4 more of each consumable per level and get an extra use per fight every second level.
        Rolled bonuses stay the same. Upgrades always succeed and raise the item's sale value.
        {#if inFight}<span class="bad">Finish your fight first.</span>{/if}
      </p>
      {#if gear.length === 0}<p class="muted small">You have no gear yet.</p>{/if}
      {#each gear as e (e.id)}
        {@const u = up(e)}
        <div class="item">
          <span class="slot muted small">{e.equipped ? 'worn' : 'bag'}</span>
          {@render itemInfo(e)}
          <div class="row">
            {#if e.repair_cost > 0}<button disabled={game.busy || gold < e.repair_cost} onclick={() => repair(e.id)}>Repair {e.repair_cost}g</button>{/if}
            {#if cs.upgrade_max < 1000 && u.upgrade >= cs.upgrade_max}
              <span class="muted small">+{cs.upgrade_max} (max)</span>
            {:else}
              <button disabled={game.busy || inFight || gold < u.cost} onclick={() => doUpgrade(e)}>Upgrade to +{u.upgrade + 1} · {u.cost}g</button>
            {/if}
          </div>
        </div>
      {/each}
    </div>
  {:else if view === 'auction'}
    {#if !auctionOpen}
      <div class="panel">
        <h3>Auction house</h3>
        <p class="small">The auction house opens to you at level {cs.auction_level}. Here adventurers sell their finds to each other.</p>
      </div>
    {:else}
      <div class="panel stack">
        <h3>Sell</h3>
        <p class="muted small">
          Listing fee 2% (min 1g, kept even if it doesn't sell). When it sells you get the price minus a 5% cut. Listings last 48 hours.
          Up to {cs.auction_max_listings} at once ({openListings} now). Locked and worn items can't be listed.
        </p>
        <div class="row">
          <select bind:value={sellId} aria-label="Item to sell" style="flex:1;min-width:12rem">
            <option value={null}>Pick an item from your bag…</option>
            {#each sellable as e (e.id)}<option value={e.id}>{e.name} ({e.rarity ?? e.item.rarity}, shop value {e.value}g)</option>{/each}
          </select>
          <input type="number" min="1" max="100000000" bind:value={sellPrice} aria-label="Price in gold" placeholder="Price" style="width:8rem" />
          <button class="primary" disabled={game.busy || sellId === null || sellPrice < 1 || gold < auctionFee(sellPrice || 1)} onclick={confirmSell}>
            List{sellPrice >= 1 ? ` (fee ${auctionFee(sellPrice)}g)` : ''}
          </button>
        </div>
        {#if cs.my_listings.length}
          <h3>Your listings</h3>
          {#each cs.my_listings as l (l.id)}
            <div class="item">
              {@render itemInfo(l.entry)}
              <div class="stack-r">
                <strong class="gold">{l.price.toLocaleString()}g</strong>
                <span class="small muted">{listingState(l)}</span>
                {#if l.status === 'open'}
                  <button class="small" disabled={game.busy} onclick={() => cancelListing(l.id)}>{l.expired ? 'Collect' : 'Take back'}</button>
                {/if}
              </div>
            </div>
          {/each}
        {/if}
      </div>

      <div class="panel stack">
        <div class="spread"><h3>Buy</h3><button class="small" disabled={city.browsing} onclick={() => doBrowse(page)}>Refresh</button></div>
        <form class="row" onsubmit={(e) => { e.preventDefault(); doBrowse(0); }}>
          <input type="search" bind:value={search} placeholder="Search by name" style="flex:1;min-width:10rem" />
          <select bind:value={slot} aria-label="Slot" onchange={() => doBrowse(0)}>
            <option value="">All slots</option>
            {#each [...SLOTS, 'tome'] as s (s)}<option value={s}>{s}</option>{/each}
          </select>
          <select bind:value={sort} aria-label="Sort" onchange={() => doBrowse(0)}>
            <option value="new">Newest</option>
            <option value="cheap">Cheapest</option>
            <option value="dear">Most expensive</option>
            <option value="level">Highest level</option>
          </select>
          <button type="submit">Search</button>
        </form>
        {#if city.listings.length === 0}
          <p class="muted small">{city.browsing ? 'Looking…' : 'Nothing for sale here yet.'}</p>
        {/if}
        {#each city.listings as l (l.id)}
          {@const mine = l.seller === c.name}
          <div class="item">
            {@render itemInfo(l.entry)}
            <div class="stack-r">
              <strong class="gold">{l.price.toLocaleString()}g</strong>
              <span class="small muted">by {l.seller}</span>
              <button disabled={game.busy || mine || gold < l.price} onclick={() => { if (confirm(`Buy ${l.entry.name} for ${l.price} gold?`)) void buyListing(l.id); }}>
                {mine ? 'Yours' : 'Buy'}
              </button>
            </div>
          </div>
        {/each}
        {#if city.listings.length === 30 || page > 0}
          <div class="row">
            <button class="small" disabled={page === 0} onclick={() => doBrowse(page - 1)}>Previous</button>
            <span class="small muted">Page {page + 1}</span>
            <button class="small" disabled={city.listings.length < 30} onclick={() => doBrowse(page + 1)}>Next</button>
          </div>
        {/if}
      </div>
    {/if}
  {/if}
</div>

<style>
  .subnav { display: flex; gap: 0.4rem; flex-wrap: wrap; margin-top: 0.5rem; }
  .subnav button { position: relative; }
  .subnav button.active { border-color: var(--accent); color: var(--accent); }
  .dot { position: absolute; top: 4px; right: 4px; width: 8px; height: 8px; border-radius: 50%; background: var(--good); }
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.5rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  .item:last-child { border-bottom: none; }
  .slot { width: 2.5rem; }
  .grow { flex: 1; min-width: 10rem; }
  .bonus { color: var(--uncommon); }
  .ench { text-shadow: 0 0 8px rgba(201, 161, 74, 0.8); }
  .gold { color: var(--accent); }
  .quest { padding: 0.6rem 0; border-bottom: 1px solid var(--line); }
  .quest:last-child { border-bottom: none; }
  .quest p { margin: 0.25rem 0; }
  .quest .row { margin-top: 0.4rem; }
  .quest.ready strong { color: var(--good); }
  .stack-r { display: flex; flex-direction: column; align-items: flex-end; gap: 0.25rem; }
</style>
