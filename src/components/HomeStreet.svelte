<script lang="ts">
  import RunBar from './RunBar.svelte';
  import LoadLine from './LoadLine.svelte';
  import Story from './Story.svelte';
  // v0.36.5: Home Street. Without a house: the cottage for sale and how a house grows. With one: the bed, the chest (items, materials), the rooms (v0.37.0), the guests (v0.37.3), the next size, the sale. Beside it: the houses of others.
  import { store } from '../lib/store';
  import { onMount } from 'svelte';
  import Info from './Info.svelte';
  import Fold from './Fold.svelte';
  import Tabs from './Tabs.svelte';
  import GuestBook from './GuestBook.svelte';
  import HomeRooms from './HomeRooms.svelte';
  import HomeVisit from './HomeVisit.svelte';
  import HouseArt from './HouseArt.svelte';
  import Stash from './Stash.svelte';
  import Why from './Why.svelte';
  import { confirm } from '../lib/ask.svelte';
  import { game, serverNow } from '../lib/game.svelte';
  import { goldShort, heldBy } from '../lib/held';
  import { __t, fmtDur, plural } from '../lib/i18n/index.svelte';
  import { num } from '../lib/num';
  import { buildHome, buyHome, DOOR_ORDER, DOORS, homes, loadHomes, pct, rested, restText, secsTo, sellHome, setDoor, sleepHome, storeHome, takeHome, type Door } from '../lib/homes.svelte';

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
  /** v0.42.1: one gold button. Sleep is free and comes first; once rested, the gold goes to what the open page is for. */
  const sleepFirst = $derived(rest.secs <= 0 && !me.character.action);

  /** The own house, or the doors of others. */
  let side_ = $state<'own' | 'others'>('own');
  const guestRoom = $derived(home?.more.rooms.find((r) => r.kind === 'guests' && r.level > 0) ?? null);
  type View = 'chest' | 'rooms' | 'guests' | 'grow';
  const seen = store.get('tv-home-view') as View | null;
  let view = $state<View>(seen && ['rooms', 'guests', 'grow'].includes(seen) ? seen : 'chest');
  function show(v: string) { view = v as View; store.set('tv-home-view', v); }

  const goodsUsed = $derived(Object.values(home?.goods ?? {}).reduce((a, b) => a + b, 0));
  const chestFull = $derived(!!home && (home.items.length >= chest.items || goodsUsed >= chest.goods));

  // ---- the next size ----
  const have = (id: string) => (me.resources?.[id] ?? 0) + (home?.goods[id] ?? 0);
  const canBuild = $derived(!!next && !buildLeft && !roomLeft && gold >= next.gold && Object.entries(next.mats).every(([id, n]) => have(id) >= n));
  const noBuild = $derived(!next ? null : roomLeft > 0 ? __t('The builders are busy with a room.') : goldShort(next.gold) ?? (canBuild ? null : __t('Something is missing: it stands in red.')));
  async function build() {
    if (next && (await confirm(__t('Pay {0} gold and the materials, and let the builders start? It takes {1}.', [next.gold.toLocaleString(), fmtDur(next.secs)])))) void buildHome();
  }
  async function buy() {
    if (st && (await confirm(__t('Buy a house in {0} for {1} gold?', [cityName, st.price.toLocaleString()])))) void buyHome();
  }
  const back = $derived(Math.floor((home?.paid ?? 0) * (st?.refund ?? 0.5)));
  const empty = $derived(!!home && !home.items.length && !goodsUsed);
  async function sell() {
    if (await confirm(__t('Sell your house in {0} with all its rooms? You get {1} gold back, half of what you paid for it.', [cityName, back.toLocaleString()]), { yes: 'Sell', danger: true })) void sellHome();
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
  <div class="panel"><LoadLine of="homes_state" again={loadHomes}>Petra looks for the right key…</LoadLine></div>
{:else}
  <Tabs label="Home Street" value={side_} onpick={(v) => (side_ = v as typeof side_)} tabs={[{ id: 'own', label: home ? __t('Your house') : __t('Buy a house') }, { id: 'others', label: __t('Other houses') }]} />
{/if}
{#if !st}{:else if side_ === 'others'}
  <HomeVisit {st} />
{:else if !home}
  <div class="panel stack">
    <h3>A house of your own<Info><p>One house in every city, as many cities as you like. Each further house costs twice as much as the one before.</p><p>A house has no upkeep. If you sell it, half of the gold you put into it comes back.</p></Info></h3>
    <Story>“The roof is tight and the stove draws. Mind the third step.”</Story>
    <div class="deed">
      <HouseArt size={1} width={132} near />
      <div class="dtext stack">
        <strong class="big">{st.sizes[0].name}</strong>
        <ul class="gets small">
          <li>A chest for {st.sizes[0].items} items and {st.sizes[0].goods.toLocaleString()} materials. It frees your bag and stays in {cityName}.</li>
          <li>A bed: full health and mana at once, then +{pct(st.sizes[0].rested)} XP from fights, gathering and crafting for {st.rested_hours} hours.</li>
          <li>Builders in {cityName} take materials straight from the chest, for your own workshop too.</li>
        </ul>
        <Why text={goldShort(st.price)}>{#snippet children(by)}<button class="primary" disabled={game.busy || gold < st!.price} aria-describedby={by} onclick={buy}>Buy for {st!.price.toLocaleString()} gold</button>{/snippet}</Why>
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
          {@const end = Date.parse(home.ready_at!)}
          <RunBar from={end - (z?.secs ?? 1) * 1000} to={end} tone="good" />
        {/if}
        <div class="row bed">
          <Why text={heldBy()}>{#snippet children(by)}<button class:primary={sleepFirst} disabled={game.busy || !!me.character.action} aria-describedby={by} onclick={() => void sleepHome()}>🛏 Sleep</button>{/snippet}</Why>
          <span class="small">{#if rest.secs > 0}<span class="good">Rested: {restText(rest)}, {fmtDur(Math.ceil(rest.secs / 60) * 60)} left</span>{:else}Full health and mana, then +{pct(now_!.rested)} XP for {st.rested_hours} hours.{/if}<Info>Sleeping takes no time. The bonus counts for fights (Auto-Battle too), gathering and crafting, wherever you go. Sleep again at any time to start the {st.rested_hours} hours anew.</Info></span>
        </div>
      </div>
    </div>
    <Tabs label="Your house" value={view} onpick={show} tabs={[
      { id: 'chest', label: __t('The chest'), count: chestFull ? __t('full') : undefined, full: true },
      { id: 'rooms', label: __t('Rooms'), dot: ripe > 0 },
      { id: 'guests', label: __t('Guests') },
      { id: 'grow', label: __t('Upgrade') }]} />

    {#if view === 'chest'}
      <Stash kind="chest" items={home.items} goods={home.goods} space={chest} store={storeHome} take={takeHome} />
    {:else if view === 'rooms'}
      <HomeRooms {st} main={!sleepFirst} />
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
            <Story small>{next.blurb}</Story>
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
            <Why text={noBuild}>{#snippet children(by)}<button class:primary={!sleepFirst} disabled={game.busy || !canBuild} aria-describedby={by} onclick={build}>Build</button>{/snippet}</Why>
          </div>
        </div>
      {:else}
        <p class="small good">There is no bigger house than yours.</p>
      {/if}
      <Fold id="home-sizes" plain title="All sizes">{@render growth()}</Fold>
      <Fold id="home-sell" plain title="Sell this house" note={__t('{0} gold', [num(back)])}>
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
  .line { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; border-bottom: 1px solid var(--line); }
  .line:last-child { border-bottom: none; }
  .ln { flex: 1; min-width: 0; text-align: left; text-decoration: none; overflow-wrap: anywhere; }
  .door { align-items: center; gap: 0.4rem 0.9rem; flex-wrap: wrap; }
  .fine { color: var(--accent); }
  .note { margin: 0; }
  @container (max-width: 30rem) {
    .deed { gap: 0.7rem; }
    .deed:not(.own) { flex-direction: column; align-items: stretch; gap: 0.5rem; }
    .deed:not(.own) > :global(svg) { margin: 0 auto; }
    .bed { row-gap: 0.35rem; }
    .bed > span { flex: 1 1 100%; }
  }
</style>
