<script lang="ts">
  // v0.39.0: "Gear & bag": the hero on the left, dressed in the drawings of everything that is worn, with every place around; the bag on the right as drawn tiles.
  // A tap opens the card of a piece (GearCard) and the hero tries it on. Before: Paperdoll.svelte and the list in Hero.svelte.
  import { onMount } from 'svelte';
  import { num } from '../lib/num';
  import { store } from '../lib/store';
  import { confirm } from '../lib/ask.svelte';
  import { atJunk, dismantle, equip, game, lockItem, resText, sellMany, unequip } from '../lib/game.svelte';
  import { bestPlace, canWear, heldBy, isBetter, outfit, PLACE_LABEL, placesOf, TOOL_PLACES, wornOf } from '../lib/gearslots';
  import { inSets, loadSets, setLoss } from '../lib/gearsets.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { dearest } from '../lib/itemtext';
  import { fromEntry } from '../lib/itemsort';
  import { ItemView } from '../lib/itemview.svelte';
  import { prefs, savePrefs } from '../lib/prefs.svelte';
  import { gripText, holderHoldsText, holderPerkText, SLOT_LABEL, type EquipSlot, type InventoryEntry } from '../lib/types';
  import AmmoPanel from './AmmoPanel.svelte';
  import AmmoTile from './AmmoTile.svelte';
  import AutoDismantle from './AutoDismantle.svelte';
  import Fold from './Fold.svelte';
  import GearCard from './GearCard.svelte';
  import GearSets from './GearSets.svelte';
  import GearTile from './GearTile.svelte';
  import Info from './Info.svelte';
  import ItemTools from './ItemTools.svelte';
  import Mannequin from './Mannequin.svelte';
  import NavIcon from './NavIcon.svelte';
  import ReqTag from './ReqTag.svelte';

  let { part = 'both' }: { /** on a phone the figure and the bag are views of their own */ part?: 'both' | 'gear' | 'bag' } = $props();
  onMount(() => void loadSets());   // the mark on the tiles, also in the phone's view of the bag, which has no row of sets
  const me = $derived(game.me!);
  const c = $derived(me.character);
  const nameOf = (e: InventoryEntry) => e.name ?? e.item.name;
  const RANK = { trash: 0, common: 1, uncommon: 2, rare: 3, epic: 4, legendary: 5, mythical: 6, secret: 7 } as const;
  const rankOf = (e: InventoryEntry) => RANK[e.rarity ?? e.item.rarity] ?? 1;
  const valueOf = (e: InventoryEntry) => e.value ?? e.item.value;

  // ---- the hero ----
  const worn = $derived(wornOf(me.inventory));
  const who = $derived({ race: c.race, look: c.portrait });
  const LEFT: EquipSlot[] = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'hand1'];
  const RIGHT: EquipSlot[] = ['necklace', 'ring1', 'ring2', 'artifact', 'belt', 'backpack', 'hand2'];
  const SIGN: Partial<Record<EquipSlot, string>> = { ring1: 'ring', ring2: 'ring', hand1: 'weapon', hand2: 'shield', tool_axe: 'axe', tool_sickle: 'sickle' };
  const sign = (s: EquipSlot) => SIGN[s] ?? (s.startsWith('tool_') ? 'tool' : s);
  const totalRepair = $derived(me.inventory.reduce((a, e) => a + (e.repair_cost ?? 0), 0));

  // v0.43.6: the ammunition slot. Its list stands open while the weapon in hand shoots; a tap on the slot shows or hides it.
  let ammoTapped = $state<boolean | null>(null);
  const ammoOpen = $derived(ammoTapped ?? !!me.gear?.ammo_kind);

  // ---- the bag ----
  const bag = $derived(me.inventory.filter((i) => !i.equipped));
  const bagInfo = $derived(me.bag ?? { used: bag.length, capacity: 0, from_str: 0 });
  const bagFull = $derived(bagInfo.capacity > 0 && bagInfo.used >= bagInfo.capacity);
  // v0.43.1: what did not fit, the same things counted together.
  const waiting = $derived.by(() => {
    const by = new Map<string, number>();
    for (const w of me.bag?.waiting ?? []) by.set(w.name, (by.get(w.name) ?? 0) + w.qty);
    return [...by].map(([name, n]) => (n > 1 ? `${n.toLocaleString()} × ${name}` : name));
  });
  let usableOnly = $state(false);
  const usable = (e: InventoryEntry) => canWear(e);
  // v0.9.9: shared toolbar: category, type, search and sort ('By category' groups the list).
  const bagView = new ItemView<InventoryEntry>('bag', fromEntry, (e) => SLOT_LABEL[e.item.slot] ?? e.item.slot, 'newest');
  const groups = $derived(bagView.apply(bag.filter((e) => !usableOnly || usable(e)), game.weaponTypes));
  const shownCount = $derived(groups.reduce((a, g) => a + g.items.length, 0));
  const better = $derived(new Set(bag.filter((e) => isBetter(worn, e)).map((e) => e.id)));
  /** A handful of pieces needs no search and no filters. Once they are here they stay: one could be set. */
  // svelte-ignore state_referenced_locally
  let tools = $state(bag.length > 6);
  $effect(() => { if (bag.length > 6) tools = true; });
  const free = $derived(Math.max(0, Math.min(12, bagInfo.capacity - bagInfo.used)));
  // What came in since the last visit gets a small light.
  // svelte-ignore state_referenced_locally
  const SEEN = `tv-bag-seen-${c.id}`;
  const lastSeen = Number(store.get(SEEN) ?? Infinity);
  $effect(() => { const top = Math.max(0, ...me.inventory.map((e) => e.id)); store.set(SEEN, String(top)); });

  /** The one-line summary: the main numbers of a piece. */
  function brief(e: InventoryEntry): string {
    const t = e.item, q = e.quality_mult ?? 1;
    const parts: string[] = [];
    if (t.atk) parts.push(`${Math.round(t.atk * q)} atk`);
    if (t.def) parts.push(`${Math.round(t.def * q)} armor`);
    for (const [k, v] of Object.entries(t.mods ?? {})) {
      const n = Math.round(Number(v) * q * 100);
      if (k.startsWith('ally')) parts.push(k.endsWith('hp') ? __t('+{0}% companion HP', [n]) : __t('+{0}% companion damage', [n]));
      else if (k === 'summon_hp' || k === 'summon_dmg') parts.push(k.endsWith('hp') ? __t('+{0}% summon HP', [n]) : __t('+{0}% summon damage', [n]));
    }
    if (t.spell_power) parts.push(`+${Math.round(Number(t.spell_power) * q * 100)}% spell`);
    if (t.capacity) parts.push(`+${Math.round(t.capacity * q)} slots`);
    if (t.res_capacity) parts.push(`+${Math.round(t.res_capacity * q).toLocaleString()} res.`);
    if (t.mount_speed) parts.push(`+${Math.round(Number(t.mount_speed) * 100)}% speed`);
    if (t.slot === 'holder' && t.ammo_kind) parts.push(holderHoldsText(t.ammo_kind, t.holds ?? 0), holderPerkText(t.ammo_kind, Number(t.perk ?? 0)));
    const nb = Object.keys(e.bonus ?? {}).length;
    if (nb) parts.push(`${nb} bonus${nb > 1 ? 'es' : ''}`);
    return parts.join(' · ');
  }

  // ---- what is open ----
  let openId = $state<number | null>(null);
  let place = $state<EquipSlot | null>(null);
  let at = $state({ right: 0, top: 0 });
  let dragId = $state<number | null>(null);
  const openItem = $derived(openId === null ? undefined : me.inventory.find((e) => e.id === openId));
  const drag = $derived(dragId === null ? undefined : me.inventory.find((e) => e.id === dragId));
  const fits = $derived(place ? bag.filter((e) => placesOf(e).includes(place!)).sort((a, b) => Number(canWear(b)) - Number(canWear(a)) || b.item.min_level - a.item.min_level || rankOf(b) - rankOf(a) || b.id - a.id) : []);
  /** What the hero tries on: the open piece from the bag, or the one that is being dragged. */
  const tried = $derived.by(() => {
    const e = drag ?? openItem;
    if (!e || e.equipped) return null;
    const s = place && placesOf(e).includes(place) ? place : bestPlace(worn, e);
    return s && !s.startsWith('tool_') && s !== 'holder' && s !== 'mount' ? { e, at: s } : null;
  });
  const look = $derived(outfit(worn, tried));
  let stage = $state<HTMLElement | null>(null);
  function close() { openId = null; place = null; }
  function openPlace(s: EquipSlot, el?: Element) {
    if (place === s && (!openItem || openItem.equipped)) return close();
    const st = stage!.getBoundingClientRect(), t = el?.getBoundingClientRect();
    at = { right: st.right, top: t?.top ?? st.top + 40 };
    place = s; openId = worn[s]?.id ?? null;
  }
  function openPiece(e: InventoryEntry, el: Element) {
    if (openId === e.id) return close();
    const t = el.getBoundingClientRect();
    at = { right: t.right, top: t.top };
    place = null; openId = e.id;
  }
  /** Two quick taps: put on, or take off. */
  function quick(e?: InventoryEntry) {
    if (!e || game.busy || selecting) return;
    if (e.equipped) { void unequip(e.id); close(); } else if (canWear(e) && (placesOf(e).length || e.item.slot === 'camp')) { void equip(e.id, bestPlace(worn, e)); close(); }
  }
  const fitsHere = (s: EquipSlot) => !!drag && !drag.equipped && canWear(drag) && placesOf(drag).includes(s);
  let overBag = $state(false);

  // Quick sell: tick items (or use a shortcut), then sell them all at once.
  // v0.9.2: only while standing at a Junk Dealer.
  const canSell = $derived(atJunk());
  let selecting = $state(false);
  let picked = $state<Set<number>>(new Set());
  const sellable = (e: InventoryEntry) => !e.locked;
  const pickedList = $derived(bag.filter((e) => picked.has(e.id) && sellable(e)));
  const pickedGold = $derived(pickedList.reduce((a, e) => a + valueOf(e), 0));
  function toggle(e: InventoryEntry) {
    if (e.locked) return;
    const next = new Set(picked);
    if (next.has(e.id)) next.delete(e.id); else next.add(e.id);
    picked = next;
  }
  /** The ready-made picks tick what the search and the filters show, and leave out what stands in a saved set. */
  async function pickWhere(fn: (e: InventoryEntry) => boolean) {
    await loadSets();
    picked = new Set(groups.flatMap((g) => g.items).filter((e) => sellable(e) && !inSets(e.id) && fn(e)).map((e) => e.id));
  }
  /** What a question about many pieces names: the dearest of them, and those of a saved set. */
  const names = (list: InventoryEntry[]) => dearest(list.map((e) => ({ name: nameOf(e), gold: valueOf(e) }))) + setLoss(list);
  // v0.11.2: dismantle anywhere; the materials go to the Resource Bag.
  const salvageList = $derived(pickedList.filter((e) => Object.keys(e.salvage ?? {}).length > 0));
  const salvageSum = $derived.by(() => {
    const t: Record<string, number> = {};
    for (const e of salvageList) for (const [k, n] of Object.entries(e.salvage ?? {})) t[k] = (t[k] ?? 0) + n;
    return t;
  });
  const done = () => { picked = new Set(); selecting = false; };
  async function dismantlePicked() {
    if (!salvageList.length) return;
    if (!await confirm(`Dismantle ${salvageList.length} item${salvageList.length === 1 ? '' : 's'} into ${resText(salvageSum)}?` + names(salvageList), { yes: 'Dismantle', danger: true })) return;
    if (await dismantle(salvageList.map((e) => e.id))) done();
  }
  async function sellPicked() {
    if (!pickedList.length) return;
    if (!await confirm(`Sell ${pickedList.length} item${pickedList.length === 1 ? '' : 's'} for ${num(pickedGold)} gold?` + names(pickedList), { yes: 'Sell' })) return;
    if (await sellMany(pickedList.map((e) => e.id))) done();
  }
  /** Ready-made picks of the quick sell / dismantle box. */
  const PICKS: Record<string, () => void> = {
    junk: () => pickWhere((e) => rankOf(e) === 0 && !e.enchanted),
    common: () => pickWhere((e) => rankOf(e) <= 1 && !e.enchanted),
    uncommon: () => pickWhere((e) => rankOf(e) <= 2 && !e.enchanted),
    crude: () => pickWhere((e) => e.quality === 'crude'),
    low: () => pickWhere((e) => e.item.min_level <= c.level - 5 && rankOf(e) <= 2 && !e.enchanted),
    all: () => pickWhere(() => true),
    none: () => (picked = new Set()),
  };
  const pickedLook = (v: 'grid' | 'list') => { prefs.bagLook = v; savePrefs(); };
</script>

{#snippet cell(s: EquipSlot, small = false)}
  {@const held = heldBy(worn, s)}
  {@const e = worn[s] ?? held}
  <GearTile {e} kind={sign(s)} faded={!!held} {small} label={held ? `${PLACE_LABEL[s]}: ${__t('Both hands')}` : `${PLACE_LABEL[s]}: ${e ? nameOf(e) : __t('empty')}`} active={place === s} fits={fitsHere(s)}
    onpick={(el) => openPlace(s, el)} onquick={() => quick(worn[s])} ondrag={held ? undefined : (on) => (dragId = on && e ? e.id : null)} ondropin={() => { if (drag) void equip(drag.id, s); dragId = null; close(); }} />
{/snippet}

{#snippet about()}<Info>{#if bagInfo.capacity}<p>20 slots, +{bagInfo.from_str} from Strength (1 per 5){worn.backpack ? ', plus your backpack' : ', and a backpack adds more'}{me.mount ? `, plus +${me.mount.bag} from your ${me.mount.name}'s saddlebags` : ', and a horse in the Mount slot adds more'}. Equipped gear does not count.</p><p>Reserved: slots that the job at a workbench and the Junk Dealer lots you lead in will need.</p>{/if}<p>Tap a piece to see everything about it, compare it with what you wear and see it on your hero. Two quick taps put it on or take it off. With a mouse you can also drag it.</p><p><span class="good">▲</span> is better than what you wear and worse in nothing. The number is the level a piece needs; red means you cannot wear it yet.</p><p>🦝 Selling: only the <strong>Junk Dealer</strong> buys items, at the market of Hearthmoor or any guild city. Walk to him and sell from his stall or from here.</p></Info>{/snippet}

{#snippet usableBox()}<label class="small usable"><input type="checkbox" bind:checked={usableOnly} /> Usable now</label>{/snippet}

<div class="room"><div class="gear">
  {#if part !== 'bag'}
  <section class="panel hero">
    <GearSets />
    <div class="stage" bind:this={stage}>
      <div class="col">{#each LEFT as s (s)}{@render cell(s)}{/each}</div>
      <div class="fig">
        <Mannequin {who} worn={look} active={place} onpick={(s) => openPlace(s)} label={__t('{0} and everything worn', [c.name])} />
      </div>
      <div class="col">{#each RIGHT as s (s)}{@render cell(s)}{/each}</div>
      {#if tried}<div class="try"><span class="small muted">Trying on</span><strong class={tried.e.rarity ?? tried.e.item.rarity}>{nameOf(tried.e)}</strong></div>{/if}
    </div>
    <div class="nums">
      <span>Attack <b>{me.stats.atk.toLocaleString()}</b></span>
      <span>Armor <b>{me.stats.def.toLocaleString()}</b></span>
      <span>Max HP <b>{me.stats.max_hp.toLocaleString()}</b></span>
    </div>
    <div class="under">
      <span class="mt">{@render cell('mount', true)}</span>
      <span class="mt"><AmmoTile open={ammoOpen} onpick={() => (ammoTapped = !ammoOpen)} /></span>
      <div class="small muted">
        {#if me.gear}<div>{gripText(me)}</div>{/if}
        {#if totalRepair > 0}<div title="Walk to the Enhancement Center in a city to repair">Repairs at the Enhancement Center: {num(totalRepair)}g</div>{/if}
      </div>
    </div>
    <Fold id="dolltools" title="Tools" note={`${TOOL_PLACES.filter((s) => worn[s]).length}/${TOOL_PLACES.length}`} plain>
      {#snippet info()}<Info>Only worn tools work, and they take no bag room. Gathering tools set your chance, and every tier adds 10% gathering speed and a 12% chance of one more unit; a skinning knife finds more hides; a crafting tool makes its trade's Workshop work cheaper (4% a tier) and resources and brews sometimes come out one extra (3% a tier). The Toolmaker in the market sells plain ones.</Info>{/snippet}
      <div class="tools">{#each TOOL_PLACES as s (s)}{@render cell(s, true)}{/each}</div>
    </Fold>
    {#if ammoOpen}<AmmoPanel>{#snippet storage()}{@render cell('holder', true)}{/snippet}</AmmoPanel>{/if}
  </section>
  {/if}

  {#if part !== 'gear'}
  <!-- A worn piece that is dropped on the bag comes off. -->
  <section class="panel bag" class:over={overBag && drag?.equipped} role="group" aria-label={__t('Bag')} ondragover={(ev) => { if (drag?.equipped) { ev.preventDefault(); overBag = true; } }} ondragleave={() => (overBag = false)}
    ondrop={(ev) => { overBag = false; if (drag?.equipped) { ev.preventDefault(); void unequip(drag.id); dragId = null; close(); } }}>
    {#if part !== 'bag' || bag.length || selecting}<div class="spread wrap">
      <h3 class={{ bad: bagFull, sr: part === 'bag' }}>Bag ({bagInfo.used}{bagInfo.capacity ? `/${bagInfo.capacity}` : ''}){#if part !== 'bag'}{@render about()}{/if}</h3>
      <div class="row">
        {#if tools && part !== 'bag'}{@render usableBox()}{/if}
        {#if part !== 'bag'}<button class="small" onclick={() => (game.pouchOpen = true)} title="Consumables you carry (key P)" aria-label="Consumables"><NavIcon name="pouch" size={16} /></button>{/if}
        {#if bag.length}
          <button class="small" class:on={selecting} onclick={() => { selecting = !selecting; picked = new Set(); close(); }} title="Tick several items, then sell or dismantle them together">{selecting ? 'Cancel' : canSell ? 'Sell / dismantle many' : 'Dismantle many'}</button>
        {/if}
        {#if part === 'bag'}{@render about()}{/if}
      </div>
    </div>{/if}
    {#if bagInfo.capacity}<p class="small muted slots"><span>Free: {Math.max(0, bagInfo.capacity - bagInfo.used)} · Taken: {bagInfo.used}</span>{#if me.bag?.reserved}{' · '}<span>Reserved: {me.bag.reserved}</span>{/if}</p>{/if}
    {#if waiting.length}
      <div class="waiting small" role="status">
        <p><strong>Waiting for room</strong> <span class="muted">It arrives by itself as soon as there is room.</span></p>
        <p>{waiting.join(', ')}</p>
      </div>
    {/if}
    {#if part !== 'bag'}<AutoDismantle />{/if}
    {#if bagFull}<p class="small bad full">{#if me.auto_salvage?.on}Your bag is full: drops your auto-dismantle rules don't take are left behind.{:else}Your bag is full: new loot is left behind. With auto-dismantle on, junk never needs a slot.{/if}</p>{/if}
    {#if selecting}
      <div class="quick stack">
        <div class="row small">
          <select aria-label="Pick items" value="" onchange={(ev) => { const s = ev.currentTarget as HTMLSelectElement; PICKS[s.value]?.(); s.value = ''; }}>
            <option value="">Pick…</option>
            <option value="junk">All junk</option>
            <option value="common">Junk + common</option>
            <option value="uncommon">Up to uncommon</option>
            <option value="crude">All crude</option>
            <option value="low">Low level</option>
            <option value="all">Everything</option>
            <option value="none">None</option>
          </select>
          <span class="muted">Locked 🔒 items are never sold or dismantled. These picks leave out your saved sets.</span>
        </div>
        <div class="row">
          {#if canSell}
            <button class="primary" disabled={game.busy || !pickedList.length} onclick={sellPicked}>
              Sell {pickedList.length} for {pickedGold}g
            </button>
          {/if}
          <button disabled={game.busy || !salvageList.length} onclick={dismantlePicked} title="Take them apart into materials for your Resource Bag">
            🔨 Dismantle {salvageList.length}
          </button>
        </div>
        {#if salvageList.length}<p class="small muted salv">Dismantling gives {resText(salvageSum)}.</p>{/if}
      </div>
    {/if}
    {#if bag.length === 0}<p class="muted small">Nothing yet. Monsters drop gear. No two drops are quite the same.{#if part === 'bag'}{@render about()}{/if}</p>
    {:else}
      {#if tools || bagView.advCount > 0}<ItemTools view={bagView} items={bag} placeholder="Search">
        {#snippet extra()}
          <div class="seg" role="group" aria-label="How the bag looks">
            <button class:on={prefs.bagLook === 'grid'} aria-pressed={prefs.bagLook === 'grid'} title="Tiles" aria-label="Tiles" onclick={() => pickedLook('grid')}><NavIcon name="grid" size={16} /></button>
            <button class:on={prefs.bagLook === 'list'} aria-pressed={prefs.bagLook === 'list'} title="List" aria-label="List" onclick={() => pickedLook('list')}><svg viewBox="0 0 24 24" width="16" height="16" aria-hidden="true"><path d="M4 6h16M4 12h16M4 18h16" stroke="currentColor" stroke-width="2" stroke-linecap="round" /></svg></button>
          </div>
          {#if part === 'bag'}{@render usableBox()}{/if}
        {/snippet}
      </ItemTools>{/if}
      {#if shownCount === 0}<p class="muted small">Nothing here matches.</p>{/if}
    {/if}
    {#each groups as g, gi (g.key)}
      {#if g.label}<h5 class="ghead">{g.label} <span class="muted">{g.items.length}</span></h5>{/if}
      {#if prefs.bagLook === 'grid'}
        <div class="grid">
          {#each g.items as e (e.id)}
            <GearTile {e} label={nameOf(e)} level active={openId === e.id} cant={!usable(e) && e.item.slot !== 'tome'} better={better.has(e.id)} fresh={e.id > lastSeen} picked={selecting ? picked.has(e.id) : null}
              onpick={(el) => (selecting ? toggle(e) : openPiece(e, el))} onquick={() => quick(e)} ondrag={selecting ? undefined : (on) => (dragId = on ? e.id : null)} />
          {/each}
          <!-- free slots, so that the room left is seen at a glance -->
          {#if gi === groups.length - 1 && shownCount === bag.length}{#each { length: free } as _, i (i)}<span class="hole" aria-hidden="true"></span>{/each}{/if}
        </div>
      {:else}
        {#each g.items as e (e.id)}
          {@const cant = !usable(e) && e.item.slot !== 'tome'}
          <div class="item" class:cant class:open={openId === e.id} class:picked={selecting && picked.has(e.id)}>
            <span class="t"><GearTile {e} label={nameOf(e)} small {cant} better={better.has(e.id)} fresh={e.id > lastSeen} picked={selecting ? picked.has(e.id) : null} onpick={(el) => (selecting ? toggle(e) : openPiece(e, el))} onquick={() => quick(e)} /></span>
            <button class="line bagrow" onclick={(ev) => (selecting ? toggle(e) : openPiece(e, ev.currentTarget))}>
              <span class="{e.rarity ?? e.item.rarity} n">{e.enchanted ? '✦ ' : ''}{nameOf(e)}{#if cant}{' '}<ReqTag item={e.item} short />{/if}</span>
              <span class="muted small">{brief(e)}</span>
            </button>
            {#if !selecting}
              <button class="icon" class:on={e.locked} title={e.item.forge && (e.item.forge.bound ?? true) ? 'Bound to you: it cannot be sold, traded, dropped or dismantled.' : e.locked ? 'Locked: cannot be sold, dismantled or dropped. Click to unlock.' : 'Lock so it cannot be sold, dismantled or dropped'} aria-label={e.locked ? 'Unlock' : 'Lock'} disabled={game.busy || e.locked === undefined || (!!e.item.forge && (e.item.forge.bound ?? true))} onclick={() => lockItem(e.id, !e.locked)}><NavIcon name="lock" size={15} /></button>
              {#if !cant && e.item.slot !== 'tome'}<button class="small" disabled={game.busy} onclick={() => equip(e.id, bestPlace(worn, e))}>{e.item.slot === 'camp' ? __t('⛺ Pack') : 'Equip'}</button>{/if}
            {/if}
          </div>
        {/each}
      {/if}
    {/each}
    <!-- on a phone the finds come first, and this setting after them -->
    {#if part === 'bag'}<div class="after"><AutoDismantle /></div>{/if}
  </section>
  {/if}
</div></div>

{#if openItem || place}
  <GearCard e={openItem} {place} {worn} {fits} look={tried ? look : null} {who} {at} {brief} onclose={close} onpick={(e) => (openId = e ? e.id : place ? worn[place]?.id ?? null : null)} />
{/if}

<style>
  .room { container-type: inline-size; }
  .gear { display: grid; grid-template-columns: minmax(330px, 400px) minmax(0, 1fr); gap: 0.75rem; align-items: start; }
  .hero { position: sticky; top: 3.4rem; padding: 0.7rem; max-height: calc(100dvh - 4rem); overflow-y: auto; scrollbar-width: thin; }
  .stage { position: relative; display: grid; grid-template-columns: 54px minmax(0, 1fr) 54px; border-radius: 14px; padding: 0.5rem; overflow: hidden;
    background: radial-gradient(ellipse 62% 48% at 50% 42%, #6b553466, transparent 72%), radial-gradient(ellipse 60% 14% at 50% 93%, #00000099, transparent 75%), linear-gradient(180deg, #211a14, #120e0b); border: 1px solid var(--line); }
  .col { display: flex; flex-direction: column; justify-content: space-between; gap: 0.35rem; z-index: 1; }
  /* The figure is wider than the room between the places: long weapons reach behind the tiles. */
  .fig { margin: 0 -52px; align-self: center; }
  .try { position: absolute; left: 50%; bottom: 0.55rem; transform: translateX(-50%); z-index: 2; max-width: calc(100% - 136px); padding: 0.2rem 0.7rem; border-radius: 10px; text-align: center; line-height: 1.2; background: #14100ce0; border: 1px solid color-mix(in srgb, var(--accent) 60%, transparent); display: flex; flex-direction: column; pointer-events: none; }
  .try strong { font-size: 0.85rem; }
  .nums { display: flex; flex-wrap: wrap; justify-content: center; gap: 0.2rem 1.1rem; padding: 0.55rem 0 0.2rem; font-variant-numeric: tabular-nums; }
  .nums span { color: var(--muted); white-space: nowrap; } .nums b { color: var(--text); }
  .under { display: flex; gap: 0.6rem; align-items: center; margin: 0.3rem 0; }
  .mt { width: 46px; flex: none; }
  .tools { display: grid; grid-template-columns: repeat(auto-fill, minmax(44px, 1fr)); gap: 0.35rem; }
  .hero :global(.ammo) { padding: 0.6rem 0 0; border: 0; border-top: 1px solid var(--line); border-radius: 0; }
  .wrap { flex-wrap: wrap; }
  .bag.over { border-color: var(--good); }
  .bag .on { border-color: var(--accent); color: var(--accent); }
  .bad { color: var(--bad-text); } .full { margin: 0.35rem 0 0; }
  .slots { margin: 0.2rem 0 0; }
  .waiting { margin: 0.4rem 0; padding: 0.45rem 0.6rem; border: 1px solid var(--accent); border-radius: 8px; background: var(--panel-2); overflow-wrap: anywhere; }
  .waiting p { margin: 0; }
  .bag > .spread { margin-bottom: 0.5rem; }
  .after { margin-top: 0.75rem; }
  .bag :global(.tools) { margin: 0.5rem 0 0.6rem; }
  /* first the search, the filters and how the bag looks; then sorting */
  .bag :global(.tools .line .q) { order: 1; } .bag :global(.tools .line .fbtn) { order: 2; } .bag .seg { order: 3; } .bag :global(.tools .line select) { order: 4; max-width: 11rem; }
  .bag .usable { order: 5; }
  /* all four on one line beside an open chat, in Ukrainian too */
  .bag :global(.tools .line .q) { flex: 1 1 6rem; min-width: 6rem; } .bag :global(.tools .line select) { flex: 0 1 9rem; min-width: 7rem; }
  /* One slim line for auto-dismantle: the bag itself is what this side is for. */
  .bag :global(.strip) { min-height: 40px; padding: 0.25rem 0.7rem; }
  .bag :global(.strip .tx) { flex-flow: row nowrap; align-items: baseline; gap: 0 0.6rem; } .bag :global(.strip .tx > :first-child) { flex: none; } .bag :global(.strip .tx > .muted) { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; } .bag :global(.strip .chev) { line-height: 1; }
  /* The kinds are signs with a number; only the open one says its name. */
  .bag :global(.tools .chip:not(.on):not(:first-child) > span:not(.n)) { display: none; }
  .bag :global(.adv .chip > span) { display: inline !important; }
  .bag :global(.tools > .chips) { gap: 0.25rem; flex-wrap: nowrap; overflow-x: auto; scrollbar-width: none; } .bag :global(.tools > .chips .chip) { padding: 0.2rem 0.42rem; flex: none; }
  .usable { white-space: nowrap; display: flex; gap: 0.3rem; align-items: center; }
  .seg { margin-left: auto; display: flex; border: 1px solid var(--line); border-radius: 8px; overflow: hidden; }
  .seg button { border: 0; border-radius: 0; min-height: 32px; padding: 0 0.6rem; display: grid; place-items: center; background: none; color: var(--muted); } .seg button.on { background: var(--panel-2); color: var(--accent); }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(62px, 1fr)); gap: 0.4rem; }
  .hole { aspect-ratio: 1; border-radius: 10px; border: 1px dashed var(--line); background: #17130f80; }
  .quick { background: var(--panel-2); border-radius: 8px; padding: 0.6rem; margin: 0.5rem 0; }
  .salv { margin: 0; }
  .item { display: flex; gap: 0.6rem; align-items: center; padding: 0.3rem 0; border-bottom: 1px solid var(--line); }
  .item.open, .item.picked { background: var(--chosen); }
  .t { width: 44px; flex: none; }
  .line { flex: 1; min-width: 0; min-height: 0; padding: 0.15rem 0; background: none; border: 0; text-align: left; display: flex; flex-direction: column; line-height: 1.25; }
  .line .n { overflow-wrap: anywhere; }
  .line > .muted { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; max-width: 100%; }
  .icon { min-width: 36px; padding: 0.3rem; display: grid; place-items: center; color: var(--muted); }
  /* Side by side only where both have the room: the chat may take a part of a small screen. */
  @container (max-width: 700px) {
    .gear { grid-template-columns: minmax(0, 1fr); }
    .hero { position: static; max-height: none; overflow: visible; display: flex; flex-direction: column; }
    .stage { width: 100%; max-width: 420px; margin: 0 auto; }
    /* the numbers first, then the figure with every place on the first page of a small phone */
    .hero > :global(.sets), .hero > :global(.left) { order: -2; }
    .nums { order: -1; justify-content: space-between; gap: 0.2rem 0.5rem; padding: 0 0.15rem 0.45rem; font-size: var(--fs-2); }
  }
  @media (max-width: 860px) {
    .grid { grid-template-columns: repeat(auto-fill, minmax(56px, 1fr)); }
    /* search, filters and look on the first line, the order and "Usable now" on the second */
    .bag :global(.tools .line .q) { flex-basis: 5rem; min-width: 5rem; padding-inline: 0.5rem; } .bag :global(.tools .line select) { flex: 1 1 8.2rem; }
    .bag .usable { flex: 1 1 8rem; min-width: 0; white-space: normal; line-height: 1.15; }
    .seg button { min-width: 40px; min-height: 40px; } .bag :global(.tools > .chips .chip) { min-height: 40px; }
    .after :global(.strip .tx) { flex-flow: row wrap; } .after :global(.strip .tx > .muted) { flex: 1 1 100%; white-space: normal; }
    /* 44 px for a finger, and all seven rows over the bar at the bottom */
    .hero { padding: 0.5rem 0.7rem; }
    .stage { grid-template-columns: 44px minmax(0, 1fr) 44px; padding: 0.35rem; }
    .col { gap: 0.28rem; }
    .fig { margin: 0 -42px; } .fig :global(.mq) { max-height: 340px; }
  }
</style>
