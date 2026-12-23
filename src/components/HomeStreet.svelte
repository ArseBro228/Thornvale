<script lang="ts">
  // v0.36.5: Home Street. Without a house: the cottage for sale and how a house grows. With one: the bed, the chest (items, materials), the rooms (v0.37.0), the guests (v0.37.3), the next size, the sale. Beside it: the houses of others.
  import { onMount } from 'svelte';
  import Info from './Info.svelte';
  import Fold from './Fold.svelte';
  import Tabs from './Tabs.svelte';
  import Metal from './Metal.svelte';
  import GuestBook from './GuestBook.svelte';
  import HomeRooms from './HomeRooms.svelte';
  import HomeVisit from './HomeVisit.svelte';
  import HouseArt from './HouseArt.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow, toast } from '../lib/game.svelte';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { buildHome, buyHome, DOOR_ORDER, DOORS, homes, loadHomes, partMoved, pct, rested, restText, secsTo, sellHome, setDoor, sleepHome, storeHome, takeHome, type Door } from '../lib/homes.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT, itemGlyph } from '../lib/icons';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { RESOURCE_KIND, SLOT_LABEL, itemTier, tierName, type InventoryEntry } from '../lib/types';

  onMount(() => { void loadHomes(); });
  const me = $derived(game.me!);
  const st = $derived(homes.state?.city === me.character.location ? homes.state : null);
  const home = $derived(st?.home ?? null);
  const cityName = $derived(game.zones.find((z) => z.id === me.character.location)?.name ?? '');
  const zoneName = (id: string) => game.zones.find((z) => z.id === id)?.name ?? id;
  const now_ = $derived(home ? st!.sizes[home.size - 1] : null);
  const next = $derived(home ? (st!.sizes[home.size] ?? null) : null);
  /** What the chest holds, with the Cellar. */
  const chest = $derived(home?.more.space ?? { items: 0, goods: 0 });
  const gold = $derived(me.character.gold);

  let now = $state(serverNow());
  $effect(() => { const t = setInterval(() => (now = serverNow()), 1000); return () => clearInterval(t); });
  const buildLeft = $derived(home?.ready_at ? secsTo(home.ready_at, now) : 0);
  /** The builders do one thing at a time: the house or a room. */
  const roomLeft = $derived(Math.max(0, ...(home?.more.rooms ?? []).map((r) => secsTo(r.ready_at, now))));
  const ripe = $derived((home?.more.beds ?? []).filter((b) => secsTo(b.ready_at, now) === 0).length);
  let asked = '';
  $effect(() => { if (home?.ready_at && buildLeft === 0 && asked !== home.ready_at) { asked = home.ready_at; setTimeout(() => void loadHomes(), 1200); } });
  const rest = $derived(rested(now));

  /** The own house, or the doors of others. */
  let side_ = $state<'own' | 'others'>('own');
  const guestRoom = $derived(home?.more.rooms.find((r) => r.kind === 'guests' && r.level > 0) ?? null);
  type View = 'chest' | 'rooms' | 'guests' | 'grow';
  const seen = localStorage.getItem('tv-home-view') as View | null;
  let view = $state<View>(seen && ['rooms', 'guests', 'grow'].includes(seen) ? seen : 'chest');
  function show(v: string) { view = v as View; localStorage.setItem('tv-home-view', v); }

  // ---- items ----
  let side = $state<'chest' | 'bag' | 'goods'>('chest');
  const bag = $derived(me.inventory.filter((e) => !e.equipped));
  const chestView = new ItemView<InventoryEntry>('homechest', fromEntry);
  const bagView = new ItemView<InventoryEntry>('homebag', fromEntry);
  const list = $derived(side === 'chest' ? (home?.items ?? []) : bag);
  const iview = $derived(side === 'chest' ? chestView : bagView);
  const groups = $derived(iview.apply(list, game.weaponTypes));
  const shown = $derived(groups.flatMap((g) => g.items));
  const chestRoom = $derived(chest.items - (home?.items.length ?? 0));
  const bagRoom = $derived(me.bag ? Math.max(0, me.bag.capacity - me.bag.used) : 0);
  const canMove = $derived(Math.min(shown.length, side === 'chest' ? bagRoom : chestRoom));
  let openItem = $state<number | null>(null);
  async function move(ids: number[]) {
    openItem = null;
    await (side === 'chest' ? takeHome(ids) : storeHome(ids));
  }

  // ---- materials ----
  const goodsUsed = $derived(Object.values(home?.goods ?? {}).reduce((a, b) => a + b, 0));
  /** 1.3k on the button, where every letter counts; the whole number stands in its title and beside the list. */
  const short = (n: number) => (n < 1000 ? `${n}` : `${Math.floor(n / 100) / 10}k`);
  const resUsed = $derived(Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0));
  let kind = $state('all');
  let q = $state('');
  let amount = $state(0);   // 0 = everything
  const goods = $derived([...new Set([...Object.keys(me.resources ?? {}), ...Object.keys(home?.goods ?? {})])]
    .map((id) => ({ id, r: game.resources[id], bag: me.resources?.[id] ?? 0, box: home?.goods[id] ?? 0 }))
    .filter((x) => x.r && (x.r.kind as string) !== 'cargo' && x.bag + x.box > 0)
    .sort((a, b) => a.r.sort - b.r.sort || a.r.name.localeCompare(b.r.name)));
  const kinds = $derived([...new Set(goods.map((x) => x.r.kind))]);
  const goodsShown = $derived(goods.filter((x) => (kind === 'all' || x.r.kind === kind) && (!q || x.r.name.toLowerCase().includes(q.toLowerCase()))));
  const take = (n: number) => (amount ? Math.min(amount, n) : n);
  async function put(rows: typeof goods) {
    const g = Object.fromEntries(rows.filter((x) => x.bag > 0).map((x) => [x.id, take(x.bag)]));
    const r = await storeHome([], g);
    if (r) { const t = partMoved(Object.values(g).reduce((a, b) => a + b, 0), r.goods); if (t) toast(t); }
  }
  async function get(rows: typeof goods) {
    const g = Object.fromEntries(rows.filter((x) => x.box > 0).map((x) => [x.id, take(x.box)]));
    const r = await takeHome([], g);
    if (r) { const t = partMoved(Object.values(g).reduce((a, b) => a + b, 0), r.goods); if (t) toast(t); }
  }

  // ---- the next size ----
  const have = (id: string) => (me.resources?.[id] ?? 0) + (home?.goods[id] ?? 0);
  const canBuild = $derived(!!next && !buildLeft && !roomLeft && gold >= next.gold && Object.entries(next.mats).every(([id, n]) => have(id) >= n));
  async function build() {
    if (next && (await confirm(__t('Pay {0} gold and the materials, and let the builders start? It takes {1}.', [next.gold.toLocaleString(), fmtDur(next.secs)])))) void buildHome();
  }
  async function buy() {
    if (st && (await confirm(__t('Buy a house in {0} for {1} gold?', [cityName, st.price.toLocaleString()])))) void buyHome();
  }
  const back = $derived(Math.floor((home?.paid ?? 0) * (st?.refund ?? 0.5)));
  const empty = $derived(!!home && !home.items.length && !goodsUsed);
  async function sell() {
    if (await confirm(__t('Sell your house in {0} with all its rooms? You get {1} gold back, half of what you paid for it.', [cityName, back.toLocaleString()]))) void sellHome();
  }
</script>

{#snippet growth()}
  <div class="sizes">
    {#each st!.sizes as z (z.size)}
      {@const mine = home?.size === z.size}
      <div class="size" class:mine>
        <HouseArt size={z.size} ghost={!home || home.size < z.size} width={84} />
        <div class="sinfo">
          <span><strong>{z.name}</strong>{#if mine}{' '}<span class="good small">yours</span>{/if}</span>
          <span class="small">Chest: {z.items} items, {z.goods.toLocaleString()} materials</span>
          <span class="small">Bed: +{pct(z.rested)} XP. {plural(z.rooms, 'room', 'rooms')}</span>
          {#if z.size > 1}<span class="small muted">{z.gold.toLocaleString()} gold{#each Object.entries(z.mats) as [id, n] (id)}, {n} × {game.resources[id]?.name ?? id}{/each}</span>{/if}
        </div>
      </div>
    {/each}
  </div>
{/snippet}

<div class="homes stack">
{#if !st}
  <div class="panel"><p class="muted small">Petra looks for the right key…</p></div>
{:else}
  <Tabs label="Home Street" value={side_} onpick={(v) => (side_ = v as typeof side_)} tabs={[{ id: 'own', label: home ? __t('Your house') : __t('Buy a house') }, { id: 'others', label: __t('Other houses') }]} />
{/if}
{#if !st}{:else if side_ === 'others'}
  <HomeVisit {st} />
{:else if !home}
  <div class="panel stack">
    <h3>A house of your own<Info><p>One house in every city, as many cities as you like. Each further house costs twice as much as the one before.</p><p>A house has no upkeep. If you sell it, half of the gold you put into it comes back.</p></Info></h3>
    <p class="story">“The roof is tight and the stove draws. Mind the third step.”</p>
    <div class="deed">
      <HouseArt size={1} width={132} near />
      <div class="dtext stack">
        <strong class="big">{st.sizes[0].name}</strong>
        <ul class="gets small">
          <li>A chest for {st.sizes[0].items} items and {st.sizes[0].goods.toLocaleString()} materials. It frees your bag and stays in {cityName}.</li>
          <li>A bed: full health and mana at once, then +{pct(st.sizes[0].rested)} XP from fights, gathering and crafting for {st.rested_hours} hours.</li>
          <li>Builders in {cityName} take materials straight from the chest, for your own workshop too.</li>
        </ul>
        <div class="row"><button class="primary" disabled={game.busy || gold < st.price} onclick={buy}>Buy for {st.price.toLocaleString()} gold</button>{#if gold < st.price}<span class="small bad">You have {gold.toLocaleString()}.</span>{/if}</div>
      </div>
    </div>
  </div>
  <Fold id="home-sizes" title="How a house grows" note={plural(st.sizes.length, 'size', 'sizes')}>{@render growth()}</Fold>
{:else}
  <div class="panel stack">
    <div class="deed own">
      <HouseArt size={home.size} width={104} near building={buildLeft > 0} />
      <div class="dtext stack">
        <div><strong class="big">{now_!.name}</strong> <span class="muted small">{cityName}</span> <span class="fine small" title="How fine the house is">✦ {home.renown}</span></div>
        {#if buildLeft > 0}
          {@const z = st.sizes[home.size]}
          <div class="small">The builders are at work: {z?.name ?? ''} in {fmtDur(buildLeft)}.</div>
          <div class="bar thin"><div style="width:{z ? Math.min(100, 100 - (buildLeft / Math.max(1, z.secs)) * 100) : 0}%;background:var(--good)"></div></div>
        {/if}
        <div class="row bed">
          <button class:primary={rest.secs <= 0} disabled={game.busy || !!me.character.action} onclick={() => void sleepHome()}>🛏 Sleep</button>
          <span class="small">{#if rest.secs > 0}<span class="good">Rested: {restText(rest)}, {fmtDur(Math.ceil(rest.secs / 60) * 60)} left</span>{:else}Full health and mana, then +{pct(now_!.rested)} XP for {st.rested_hours} hours.{/if}<Info>Sleeping takes no time. The bonus counts for fights (Auto-Battle too), gathering and crafting, wherever you go. Sleep again at any time to start the {st.rested_hours} hours anew.</Info></span>
        </div>
      </div>
    </div>
    <Tabs label="Your house" value={view} onpick={show} tabs={[
      { id: 'chest', label: __t('The chest'), count: chestRoom <= 0 || goodsUsed >= chest.goods ? __t('full') : undefined, full: true },
      { id: 'rooms', label: __t('Rooms'), dot: ripe > 0 },
      { id: 'guests', label: __t('Guests') },
      { id: 'grow', label: __t('Upgrade') }]} />

    {#if view === 'chest'}
      <div class="sides" role="group" aria-label="Chest or bag">
        <button class="side" class:on={side === 'chest'} aria-pressed={side === 'chest'} onclick={() => { side = 'chest'; openItem = null; }}>In the chest <span class="muted small">{home.items.length}/{chest.items}</span></button>
        <button class="side" class:on={side === 'bag'} aria-pressed={side === 'bag'} onclick={() => { side = 'bag'; openItem = null; }}>In your bag <span class="muted small">{me.bag?.used ?? bag.length}/{me.bag?.capacity ?? '?'}</span></button>
        <button class="side" class:on={side === 'goods'} aria-pressed={side === 'goods'} onclick={() => { side = 'goods'; openItem = null; }}>Materials <span class="muted small" title="{goodsUsed.toLocaleString()} / {chest.goods.toLocaleString()}">{short(goodsUsed)}/{short(chest.goods)}</span></button>
      </div>
    {/if}
    {#if view === 'chest' && side !== 'goods'}
      {#if list.length}
        <ItemTools view={iview} items={list} placeholder={side === 'chest' ? 'Search the chest' : 'Search your bag'} />
        <div class="row small">
          <button disabled={game.busy || canMove < 1} onclick={() => void move(shown.slice(0, canMove).map((e) => e.id))}>{side === 'chest' ? `Take all shown (${canMove})` : `Put all shown in (${canMove})`}</button>
          {#if canMove < shown.length}<span class="muted">{side === 'chest' ? `Your bag has room for ${bagRoom}.` : `The chest has room for ${Math.max(0, chestRoom)}.`}</span>{/if}
          <Info>Worn gear and gear with runes in it cannot go into the chest. Locked items stay locked.</Info>
        </div>
        <div class="list">
          {#each groups as g (g.key)}
            {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
            {#each g.items as e (e.id)}
              <div class="line">
                <ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={26} />
                <button class="ln link {e.rarity ?? e.item.rarity}" title="Show all details" aria-expanded={openItem === e.id} onclick={() => (openItem = openItem === e.id ? null : e.id)}>{e.locked ? '🔒 ' : ''}{e.name ?? e.item.name}{e.upgrade ? ` +${e.upgrade}` : ''} <span class="muted">{openItem === e.id ? '▴' : '▾'}</span></button>
                <span class="small muted"><span class="slot">{SLOT_LABEL[e.item.slot] ?? e.item.slot}</span> <Metal t={itemTier(e.item)} coin /></span>
                <button class="small" disabled={game.busy || (side === 'chest' ? bagRoom : chestRoom) < 1} onclick={() => void move([e.id])}>{side === 'chest' ? 'Take' : 'Put in'}</button>
              </div>
              {#if openItem === e.id}<div class="lined"><ItemDetails entry={e} head={false} /></div>{/if}
            {/each}
          {/each}
        </div>
      {:else}
        <p class="small muted">{side === 'chest' ? 'No items in the chest yet. Open "In your bag" to put some in.' : 'Your bag is empty.'}</p>
      {/if}
    {:else if view === 'chest'}
      {#if goods.length}
        <div class="row small filters">
          <select bind:value={kind} aria-label="Material kind"><option value="all">Every kind</option>{#each kinds as k (k)}<option value={k}>{RESOURCE_KIND[k] ?? k}</option>{/each}</select>
          <input type="search" bind:value={q} placeholder="Search materials" aria-label="Search materials" />
          <label>Move <select bind:value={amount}><option value={0}>all of it</option>{#each [10, 50, 100, 500, 1000] as n (n)}<option value={n}>{n.toLocaleString()}</option>{/each}</select></label>
        </div>
        <div class="row small">
          <button disabled={game.busy || !goodsShown.some((x) => x.bag) || goodsUsed >= chest.goods} onclick={() => void put(goodsShown)}>Put all shown in</button>
          <button disabled={game.busy || !goodsShown.some((x) => x.box) || resUsed >= (me.res_cap ?? 0)} onclick={() => void get(goodsShown)}>Take all shown</button>
          <span class="muted">Chest {goodsUsed.toLocaleString()}/{chest.goods.toLocaleString()}</span>
          <span class="muted">Resource Bag {resUsed.toLocaleString()}/{(me.res_cap ?? 0).toLocaleString()}</span>
        </div>
        <div class="list">
          {#each goodsShown as x (x.id)}
            <div class="line mat">
              <ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={RESOURCE_TINT[x.r.kind]} size={24} />
              <span class="ln">{x.r.name} <Metal t={x.r.tier} coin /></span>
              <span class="small nums"><span class="muted">bag</span> {x.bag.toLocaleString()} · <span class="muted">chest</span> <strong>{x.box.toLocaleString()}</strong></span>
              <button class="small" disabled={game.busy || !x.bag || goodsUsed >= chest.goods} onclick={() => void put([x])}>Put in</button>
              <button class="small" disabled={game.busy || !x.box || resUsed >= (me.res_cap ?? 0)} onclick={() => void get([x])}>Take</button>
            </div>
          {/each}
        </div>
      {:else}<p class="small muted">No materials in the chest or in your Resource Bag.</p>{/if}
    {:else if view === 'rooms'}
      <HomeRooms {st} />
    {:else if view === 'guests'}
      <div class="row small door">
        <label>Who may come in <select value={home.door} disabled={game.busy} onchange={(e) => void setDoor(e.currentTarget.value as Door)}>{#each DOOR_ORDER as d (d)}<option value={d}>{DOORS[d]}</option>{/each}</select></label>
        <Info><p>Guests see your rooms, your trophies and the guest book, never your chest. Heroes you have blocked stay outside.</p><p>✦ says how fine a house is: its size, its rooms, the trophies on the wall and the guests. The ten finest open houses of the city are listed under Other houses.</p></Info>
      </div>
      <p class="small muted note">{guestRoom ? __t('Guests can sleep in your Guest room.') : __t('With a Guest room (under Rooms) guests can sleep here and are Rested afterwards.')}</p>
      <h3>📖 Guest book</h3>
      {#if home.book.length}<GuestBook lines={home.book} owner />
      {:else}<p class="small muted note">Nobody has written anything yet.</p>{/if}
    {:else}
      {#if buildLeft > 0}
        <p class="small">You can plan the next step when the builders are done.</p>
      {:else if next}
        <div class="deed own next">
          <HouseArt size={next.size} width={110} near />
          <div class="dtext stack">
            <strong class="big">{next.name}</strong>
            <span class="small story">{next.blurb}</span>
            <ul class="gets small">
              <li>Chest: {now_!.items} → {next.items} items, {now_!.goods.toLocaleString()} → {next.goods.toLocaleString()} materials</li>
              <li>Bed: +{pct(now_!.rested)} → +{pct(next.rested)} XP</li>
              {#if next.rooms > now_!.rooms}<li>Rooms: {now_!.rooms} → {next.rooms}</li>{/if}
              <li>Building time: {fmtDur(next.secs)}. You can use the house meanwhile.</li>
            </ul>
            <div class="cost small">
              <span class:bad={gold < next.gold} class:good={gold >= next.gold}>{next.gold.toLocaleString()} gold</span>
              {#each Object.entries(next.mats) as [id, n] (id)}<span class:bad={have(id) < n} class:good={have(id) >= n}>{n} × {game.resources[id]?.name ?? id} <span class="muted">({have(id).toLocaleString()})</span></span>{/each}
              <Info>Materials are taken from your Resource Bag first, then from the chest.</Info>
            </div>
            <div class="row"><button class="primary" disabled={game.busy || !canBuild} onclick={build}>Build</button>{#if roomLeft > 0}<span class="small muted">The builders are busy with a room.</span>{/if}</div>
          </div>
        </div>
      {:else}
        <p class="small good">There is no bigger house than yours.</p>
      {/if}
      <Fold id="home-sizes" plain title="All sizes">{@render growth()}</Fold>
      <Fold id="home-sell" plain title="Sell this house" note={`${back.toLocaleString()}g`}>
        <div class="row small"><button disabled={game.busy || !empty || buildLeft > 0 || roomLeft > 0} onclick={sell}>Sell for {back.toLocaleString()} gold</button><span class="muted">{buildLeft > 0 || roomLeft > 0 ? 'Not while the builders are at work.' : empty ? 'Half of the gold you put into it and its rooms.' : 'Empty the chest first.'}</span></div>
      </Fold>
    {/if}
  </div>
{/if}
{#if st?.homes.length && side_ === 'own'}
  <div class="panel">
    <h3>Your other houses</h3>
    {#each st.homes as h (h.city)}
      <div class="line"><HouseArt size={h.size} width={44} /><span class="ln">{zoneName(h.city)} <span class="muted small">{st.sizes[h.size - 1]?.name}</span></span><span class="small muted">{plural(h.items, 'item', 'items')}, {h.goods.toLocaleString()} materials</span></div>
    {/each}
  </div>
{/if}
</div>

<style>
  /* The panel is narrow on a PC too, so the layout follows its own width, not the screen's. */
  .homes { container-type: inline-size; min-width: 0; }
  .deed { display: flex; gap: 1rem; align-items: center; padding: 0.7rem 0.9rem; border: 1px solid color-mix(in srgb, var(--accent) 40%, var(--line)); border-radius: 12px; background: var(--panel-2); }
  .deed.own { padding: 0; border: 0; background: none; }
  .deed.next { align-items: flex-start; }
  .dtext { flex: 1; min-width: 0; --gap: 0.4rem; }
  .big { font-size: 1.15rem; }
  .gets { margin: 0; padding-left: 1.1rem; display: grid; gap: 0.2rem; }
  .bed { align-items: center; gap: 0.6rem; }
  .bed span { flex: 1; min-width: 10rem; }
  .cost { display: flex; flex-wrap: wrap; gap: 0.2rem 0.8rem; align-items: center; }
  .sizes { display: grid; grid-template-columns: repeat(auto-fill, minmax(15.5rem, 1fr)); gap: 0.5rem; }
  .size { display: flex; gap: 0.6rem; align-items: center; padding: 0.45rem 0.55rem; border: 1px solid var(--line); border-radius: 10px; }
  .size.mine { border-color: var(--good); }
  .sinfo { display: flex; flex-direction: column; min-width: 0; }
  .sides { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.4rem; }
  .side { display: flex; flex-direction: column; align-items: center; gap: 0.05rem; line-height: 1.25; padding: 0.4rem 0.3rem; border-radius: 10px; min-width: 0; }
  .side.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 14%, var(--panel)); }
  .list { max-height: 26rem; overflow-y: auto; border: 1px solid var(--line); border-radius: 8px; }
  .ghead { margin: 0; padding: 0.35rem 0.5rem 0.15rem; }
  .line { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; border-bottom: 1px solid var(--line); }
  .line:last-child { border-bottom: none; }
  .ln { flex: 1; min-width: 0; text-align: left; text-decoration: none; overflow-wrap: anywhere; }
  .line button { min-height: 32px; padding: 0 0.7rem; }
  .line button.ln { padding: 0; }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); } .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); }
  .lined { padding: 0.3rem 0.5rem 0.5rem; border-bottom: 1px solid var(--line); }
  .nums { font-variant-numeric: tabular-nums; white-space: nowrap; }
  .door { align-items: center; gap: 0.4rem 0.9rem; flex-wrap: wrap; }
  .fine { color: var(--accent); }
  .note { margin: 0; }
  .filters { gap: 0.5rem; align-items: center; flex-wrap: wrap; }
  .filters input { flex: 1; min-width: 8rem; }
  @container (max-width: 30rem) {
    .deed { gap: 0.7rem; }
    .deed:not(.own) { flex-direction: column; align-items: stretch; gap: 0.5rem; }
    .deed:not(.own) > :global(svg) { margin: 0 auto; }
    .bed { row-gap: 0.35rem; }
    .bed > span { flex: 1 1 100%; }
    .line .slot { display: none; }
    .mat { flex-wrap: wrap; row-gap: 0.1rem; }
    .mat .ln { flex: 1 1 calc(100% - 3rem); }
    .mat .nums { flex: 1; }
    .filters label { flex: 1 1 100%; }
  }
</style>
