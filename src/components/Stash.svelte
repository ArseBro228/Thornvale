<script lang="ts">
  // v0.37.5: a place that keeps items and materials: the chest of a house (HomeStreet), the vault at the bank (Bank). Three views: what lies in it, the bag, the materials of both.
  import Info from './Info.svelte';
  import MatMark from './MatMark.svelte';
  import Metal from './Metal.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import ItemTools from './ItemTools.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import { game, toast } from '../lib/game.svelte';
  import { screen } from '../lib/screen.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { partMoved } from '../lib/homes.svelte';
  import { resTint } from '../lib/hearts';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { RESOURCE_KIND, SLOT_LABEL, itemTier, type InventoryEntry } from '../lib/types';

  type Moved = Promise<{ items: number; goods: number } | null>;
  let { kind: what, items, goods: stored, space, store, take: fetch }: {
    kind: 'chest' | 'vault'; items: InventoryEntry[]; goods: Record<string, number>; /** how much fits in */ space: { items: number; goods: number };
    store: (items: number[], goods?: Record<string, number>) => Moved; take: (items: number[], goods?: Record<string, number>) => Moved;
  } = $props();
  const vault = $derived(what === 'vault');
  const me = $derived(game.me!);

  // ---- items ----
  let side = $state<'chest' | 'bag' | 'goods'>('chest');
  const bag = $derived(me.inventory.filter((e) => !e.equipped));
  // svelte-ignore state_referenced_locally
  const chestView = new ItemView<InventoryEntry>(what === 'vault' ? 'bankvault' : 'homechest', fromEntry);
  // svelte-ignore state_referenced_locally
  const bagView = new ItemView<InventoryEntry>(what === 'vault' ? 'bankbag' : 'homebag', fromEntry);
  const list = $derived(side === 'chest' ? items : bag);
  const iview = $derived(side === 'chest' ? chestView : bagView);
  const groups = $derived(iview.apply(list, game.weaponTypes));
  const shown = $derived(groups.flatMap((g) => g.items));
  // v0.42.1: the list is part of the page (no box that scrolls inside the panel): a phone shows the first ones and "Show all".
  const FIRST = 24;
  let all = $state(false);
  const cut = $derived(screen.phone && !all && shown.length > FIRST + 4 ? FIRST : Infinity);
  const visible = $derived.by(() => { let n = cut; return groups.map((g) => { const items = g.items.slice(0, n); n -= items.length; return { ...g, items, n: g.items.length }; }).filter((g) => g.items.length); });
  const chestRoom = $derived(Math.max(0, space.items - items.length));
  const bagRoom = $derived(me.bag ? Math.max(0, me.bag.capacity - me.bag.used) : 0);
  /** "All shown" is what can be seen, not what waits behind "Show all". */
  const inSight = $derived(shown.slice(0, cut));
  const canMove = $derived(Math.min(inSight.length, side === 'chest' ? bagRoom : chestRoom));
  let openItem = $state<number | null>(null);
  function open(v: typeof side) { side = v; openItem = null; all = false; }
  async function move(ids: number[]) {
    openItem = null;
    await (side === 'chest' ? fetch(ids) : store(ids));
  }

  // ---- materials ----
  const goodsUsed = $derived(Object.values(stored).reduce((a, b) => a + b, 0));
  /** 1.3k on the button, where every letter counts; the whole number stands in its title and beside the list. */
  const short = (n: number) => (n < 1000 ? `${n}` : `${Math.floor(n / 100) / 10}k`);
  const resUsed = $derived(Object.values(me.resources ?? {}).reduce((a, b) => a + b, 0));
  let kind = $state('all');
  let q = $state('');
  let amount = $state(0);   // 0 = everything
  const goods = $derived([...new Set([...Object.keys(me.resources ?? {}), ...Object.keys(stored)])]
    .map((id) => ({ id, r: game.resources[id], bag: me.resources?.[id] ?? 0, box: stored[id] ?? 0 }))
    .filter((x) => x.r && (x.r.kind as string) !== 'cargo' && x.bag + x.box > 0)
    .sort((a, b) => a.r.sort - b.r.sort || a.r.name.localeCompare(b.r.name)));
  const kinds = $derived([...new Set(goods.map((x) => x.r.kind))]);
  const goodsShown = $derived(goods.filter((x) => (kind === 'all' || x.r.kind === kind) && (!q || x.r.name.toLowerCase().includes(q.toLowerCase()))));
  const goodsCut = $derived(screen.phone && !all && goodsShown.length > FIRST + 4 ? FIRST : Infinity);
  const goodsSeen = $derived(goodsShown.slice(0, goodsCut));
  const some = (n: number) => (amount ? Math.min(amount, n) : n);
  async function put(rows: typeof goods) {
    const g = Object.fromEntries(rows.filter((x) => x.bag > 0).map((x) => [x.id, some(x.bag)]));
    const r = await store([], g);
    if (r) { const t = partMoved(Object.values(g).reduce((a, b) => a + b, 0), r.goods); if (t) toast(t); }
  }
  async function get(rows: typeof goods) {
    const g = Object.fromEntries(rows.filter((x) => x.box > 0).map((x) => [x.id, some(x.box)]));
    const r = await fetch([], g);
    if (r) { const t = partMoved(Object.values(g).reduce((a, b) => a + b, 0), r.goods); if (t) toast(t); }
  }
</script>

<div class="stash stack">
  <div class="sides" role="group" aria-label={vault ? __t('Vault or bag') : __t('Chest or bag')}>
    <button class="side" class:on={side === 'chest'} aria-pressed={side === 'chest'} onclick={() => open('chest')}>{vault ? __t('In the vault') : __t('In the chest')} <span class="muted small">{items.length}/{space.items}</span></button>
    <button class="side" class:on={side === 'bag'} aria-pressed={side === 'bag'} onclick={() => open('bag')}>In your bag <span class="muted small">{me.bag?.used ?? bag.length}/{me.bag?.capacity ?? '?'}</span></button>
    <button class="side" class:on={side === 'goods'} aria-pressed={side === 'goods'} onclick={() => open('goods')}>Materials <span class="muted small" title="{goodsUsed.toLocaleString()} / {space.goods.toLocaleString()}">{short(goodsUsed)}/{short(space.goods)}</span></button>
  </div>
  {#if side !== 'goods'}
    {#if list.length}
      <ItemTools view={iview} items={list} placeholder={side === 'bag' ? __t('Search your bag') : vault ? __t('Search the vault') : __t('Search the chest')} />
      <div class="row small">
        <button disabled={game.busy || canMove < 1} onclick={() => void move(inSight.slice(0, canMove).map((e) => e.id))}>{side === 'chest' ? `Take all shown (${canMove})` : `Put all shown in (${canMove})`}</button>
        {#if canMove < inSight.length}<span class="muted">{side === 'chest' ? __t('Your bag has room for {0}.', [bagRoom]) : vault ? __t('The vault has room for {0}.', [chestRoom]) : __t('The chest has room for {0}.', [chestRoom])}</span>{/if}
        <Info>{vault ? __t('Worn gear and gear with runes in it cannot go into the vault. Locked items stay locked.') : __t('Worn gear and gear with runes in it cannot go into the chest. Locked items stay locked.')}</Info>
      </div>
      <div class="list">
        {#each visible as g (g.key)}
          {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.n}</span></h5>{/if}
          {#each g.items as e (e.id)}
            <div class="line">
              <ItemIcon e={e} size={26} />
              <button class="ln link {e.rarity ?? e.item.rarity}" title="Show all details" aria-expanded={openItem === e.id} onclick={() => (openItem = openItem === e.id ? null : e.id)}>{e.locked ? '🔒 ' : ''}{e.name ?? e.item.name}{e.upgrade ? ` +${e.upgrade}` : ''} <span class="muted">{openItem === e.id ? '▴' : '▾'}</span></button>
              <span class="small muted"><span class="slot">{SLOT_LABEL[e.item.slot] ?? e.item.slot}</span> <Metal t={itemTier(e.item)} of={e.item} coin /></span>
              <button class="small" disabled={game.busy || (side === 'chest' ? bagRoom : chestRoom) < 1} onclick={() => void move([e.id])}>{side === 'chest' ? 'Take' : 'Put in'}</button>
            </div>
            {#if openItem === e.id}<div class="lined"><ItemDetails entry={e} head={false} /></div>{/if}
          {/each}
        {/each}
      </div>
      {#if cut < shown.length}<button onclick={() => (all = true)}>{__t('Show all {0}', [shown.length])}</button>{/if}
    {:else}
      <p class="small muted">{side === 'bag' ? __t('Your bag is empty.') : vault ? __t('No items in the vault yet. Open "In your bag" to put some in.') : __t('No items in the chest yet. Open "In your bag" to put some in.')}</p>
    {/if}
  {:else if goods.length}
    <div class="row small filters">
      <select bind:value={kind} aria-label="Material kind"><option value="all">Every kind</option>{#each kinds as k (k)}<option value={k}>{RESOURCE_KIND[k] ?? k}</option>{/each}</select>
      <input type="search" bind:value={q} placeholder="Search materials" aria-label="Search materials" />
      <label>Move <select bind:value={amount}><option value={0}>all of it</option>{#each [10, 50, 100, 500, 1000] as n (n)}<option value={n}>{n.toLocaleString()}</option>{/each}</select></label>
    </div>
    <div class="row small">
      <button disabled={game.busy || !goodsSeen.some((x) => x.bag) || goodsUsed >= space.goods} onclick={() => void put(goodsSeen)}>Put all shown in</button>
      <button disabled={game.busy || !goodsSeen.some((x) => x.box) || resUsed >= (me.res_cap ?? 0)} onclick={() => void get(goodsSeen)}>Take all shown</button>
      <span class="muted">{vault ? __t('Vault') : __t('The chest')} {goodsUsed.toLocaleString()}/{space.goods.toLocaleString()}</span>
      <span class="muted">Resource Bag {resUsed.toLocaleString()}/{(me.res_cap ?? 0).toLocaleString()}</span>
    </div>
    <div class="list">
      {#each goodsSeen as x (x.id)}
        <div class="line mat">
          <ItemIcon kind={RESOURCE_GLYPH[x.r.kind] ?? 'ore'} tint={resTint(x.r, RESOURCE_TINT)} size={24} />
          <span class="ln">{x.r.name} <MatMark r={x.r} /></span>
          <span class="small nums"><span class="muted">bag</span> {x.bag.toLocaleString()} · <span class="muted">{vault ? __t('vault') : __t('chest')}</span> <strong>{x.box.toLocaleString()}</strong></span>
          <button class="small" disabled={game.busy || !x.bag || goodsUsed >= space.goods} onclick={() => void put([x])}>Put in</button>
          <button class="small" disabled={game.busy || !x.box || resUsed >= (me.res_cap ?? 0)} onclick={() => void get([x])}>Take</button>
        </div>
      {/each}
    </div>
    {#if goodsCut < goodsShown.length}<button onclick={() => (all = true)}>{__t('Show all {0}', [goodsShown.length])}</button>{/if}
  {:else}<p class="small muted">{vault ? __t('No materials in the vault or in your Resource Bag.') : __t('No materials in the chest or in your Resource Bag.')}</p>{/if}
</div>

<style>
  .stash { container-type: inline-size; min-width: 0; }
  .sides { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 0.4rem; }
  .side { display: flex; flex-direction: column; align-items: center; gap: 0.05rem; line-height: 1.25; padding: 0.4rem 0.3rem; border-radius: 10px; min-width: 0; }
  .side.on { border-color: var(--accent); background: var(--chosen); }
  .list { border: 1px solid var(--line); border-radius: 8px; }
  .ghead { margin: 0; padding: 0.35rem 0.5rem 0.15rem; }
  .line { display: flex; align-items: center; gap: 0.5rem; padding: 0.3rem 0.5rem; border-bottom: 1px solid var(--line); }
  .line:last-child { border-bottom: none; }
  .ln { flex: 1; min-width: 0; text-align: left; text-decoration: none; overflow-wrap: anywhere; }
  .line button { min-height: 36px; padding: 0 0.7rem; }
  .line button.ln { padding: 0; }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); } .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); } .secret { color: var(--secret); }
  .lined { padding: 0.3rem 0.5rem 0.5rem; border-bottom: 1px solid var(--line); }
  .nums { font-variant-numeric: tabular-nums; white-space: nowrap; }
  .filters { gap: 0.5rem; align-items: center; flex-wrap: wrap; }
  .filters input { flex: 1; min-width: 8rem; }
  @container (max-width: 30rem) {
    .line .slot { display: none; }
    .mat { flex-wrap: wrap; row-gap: 0.1rem; }
    .mat .ln { flex: 1 1 calc(100% - 3rem); }
    .mat .nums { flex: 1; }
    .filters label { flex: 1 1 100%; }
  }
</style>
