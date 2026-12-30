<script lang="ts">
  // v0.39.0: the card of a piece or of a place on the hero. It opens beside what you tapped; on phones it slides up from the bottom and shows the hero trying the piece on.
  import { num } from '../lib/num';
  import { onBack } from '../lib/modal';
  import { onMount, untrack } from 'svelte';
  import { confirm } from '../lib/ask.svelte';
  import type { Figure, Outfit } from '../lib/dollart';
  import { atJunk, dismantle, equip, game, lockItem, resText, sell, unequip } from '../lib/game.svelte';
  import { alsoOff, bestPlace, canWear, heldBy, isBetter, oneHanded, PLACE_LABEL, placesOf, whyNot, type Worn } from '../lib/gearslots';
  import { inSets, loadSets, setLoss } from '../lib/gearsets.svelte';
  import { dropItem } from '../lib/ground.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { precious } from '../lib/precious';
  import { prefs } from '../lib/prefs.svelte';
  import { screen } from '../lib/screen.svelte';
  import { showPiece } from '../lib/showpiece.svelte';
  import { type EquipSlot, type InventoryEntry } from '../lib/types';
  import GearTile from './GearTile.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import Mannequin from './Mannequin.svelte';
  import NavIcon from './NavIcon.svelte';
  import SetMark from './SetMark.svelte';
  interface Props {
    e?: InventoryEntry; place?: EquipSlot | null; worn: Worn; fits: InventoryEntry[]; /** the hero in the piece, for phones */ look?: Outfit | null; who: Figure;
    /** what was tapped: the card stands to the right of `right`, at the height of `top` */ at: { right: number; top: number }; brief: (e: InventoryEntry) => string; onclose: () => void; onpick: (e: InventoryEntry | null) => void;
  }
  let { e, place = null, worn, fits, look = null, who, at, brief, onclose, onpick }: Props = $props();
  const nameOf = (x: InventoryEntry) => x.name ?? x.item.name;
  const rar = (x: InventoryEntry) => x.rarity ?? x.item.rarity;
  const valueOf = (x: InventoryEntry) => x.value ?? x.item.value;
  /** v0.44.3: a bound piece of the Free Forge stays locked. */
  const bound = $derived(!!e?.item.forge && (e.item.forge.bound ?? true));
  const inFight = $derived(!!game.me?.battle && game.me.battle.status === 'active');
  const wearable = $derived(!!e && canWear(e));
  const holds = $derived(place && !e ? heldBy(worn, place) : undefined);
  /** Where it goes with the gold button; the comparison above it is measured there. */
  const to = $derived(e && !e.equipped ? (place && placesOf(e).includes(place) ? place : bestPlace(worn, e)) : undefined);
  /** The places to choose between: only when it makes a difference. */
  const choices = $derived.by((): { s: EquipSlot; label: string }[] => {
    if (!e || !to) return [];
    const all = placesOf(e);
    if (to === place) return [{ s: to, label: worn[to] ? 'Swap in' : 'Equip' }];
    if (oneHanded(e)) return all.map((s) => ({ s, label: PLACE_LABEL[s] }));
    if (all[0] === 'ring1' && worn.ring1 && worn.ring2) return [{ s: 'ring1', label: __t('Swap the first ring') }, { s: 'ring2', label: __t('Swap the second ring') }];
    if (all[0] === 'ring1' && (worn.ring1 || worn.ring2)) return [{ s: to, label: __t('Put on the free finger') }];
    return [{ s: to, label: worn[to] ? 'Swap in' : 'Equip' }];
  });
  const off = $derived(e && choices.length ? alsoOff(worn, e, to!) : undefined);
  /** Under the buttons, in words: what keeps you from wearing it. */
  const why = $derived(e && !e.equipped && e.item.slot !== 'camp' && choices.length ? whyNot(e) : null);
  const whyId = $props.id();
  onMount(() => void loadSets());   // the mark and the questions name the saved sets, also where the row of the sets is not on the page

  let el = $state<HTMLElement | null>(null);
  let pos = $state({ x: 0, y: 0 });
  const phone = () => window.matchMedia('(max-width: 860px)').matches;
  // Beside the tile you tapped, always whole on the screen.
  $effect(() => {
    void e; void place;
    const c = el; if (!c) return;
    const put = () => untrack(() => {
      if (phone()) return;
      const w = c.offsetWidth, h = c.offsetHeight, gap = 10;
      pos = { x: Math.max(gap, Math.min(at.right + gap, innerWidth - w - gap)), y: Math.max(gap, Math.min(at.top - 30, innerHeight - h - gap)) };
    });
    put(); c.querySelector('.scroll')?.scrollTo(0, 0);
    const ro = new ResizeObserver(put); ro.observe(c);
    return () => ro.disconnect();
  });
  $effect(() => {
    const key = (ev: KeyboardEvent) => { if (ev.key === 'Escape') onclose(); };
    // A tap outside closes the card; a tap on another tile opens that one instead.
    const out = (ev: PointerEvent) => { const t = ev.target as Element; if (!t.closest('.gearcard, .gt, .mq, .ask-back, .bagrow')) onclose(); };
    addEventListener('keydown', key); addEventListener('pointerdown', out);
    return () => { removeEventListener('keydown', key); removeEventListener('pointerdown', out); };
  });

  const mine = (id: number) => game.me?.inventory.find((i) => i.id === id);
  async function wear(x: InventoryEntry, s?: EquipSlot) { await equip(x.id, s); const now = mine(x.id); if (!now || now.equipped) onclose(); }
  async function takeOff(x: InventoryEntry) { await unequip(x.id); if (!mine(x.id)?.equipped) onclose(); }
  async function sellIt(x: InventoryEntry) {
    if ((prefs.confirmSell || (prefs.confirmGood && precious(x)) || inSets(x.id)) && !await confirm(`Sell ${nameOf(x)} for ${num(valueOf(x))} gold?` + setLoss([x]), { yes: 'Sell' })) return;
    void sell(x.id); onclose();
  }
  async function breakIt(x: InventoryEntry) {
    if ((prefs.confirmDismantle || inSets(x.id)) && !await confirm(`Dismantle ${nameOf(x)} into ${resText(x.salvage)}?` + setLoss([x]), { yes: 'Dismantle', danger: true })) return;
    void dismantle([x.id]); onclose();
  }
  // v0.11.4: anyone here can pick it up for 30 minutes.
  async function dropIt(x: InventoryEntry) {
    if (!await confirm(`Drop ${nameOf(x)} on the ground here? Anyone in this place can pick it up, and after 30 minutes it is gone for good.` + setLoss([x]), { yes: 'Drop', danger: true })) return;
    void dropItem(x.id, nameOf(x)); onclose();
  }
</script>

<aside class="gearcard" {@attach onBack} bind:this={el} style:left="{pos.x}px" style:top="{pos.y}px" aria-label={e ? nameOf(e) : place ? PLACE_LABEL[place] : undefined}>
  <header class:trying={!!look && !!e && !e.equipped}>
    {#if e}
      <ItemIcon {e} size={screen.phone && !e.equipped && look ? 48 : 72} />
      <div class="ti">
        {#if place && !e.equipped}<button class="link small" onclick={() => onpick(null)}>‹ {PLACE_LABEL[place]}</button>{/if}
        <strong class={rar(e)}>{e.enchanted ? '✦ ' : ''}{nameOf(e)}</strong>
        <span class="small"><SetMark id={e.id} words /></span>
      </div>
    {:else if place}<h3>{PLACE_LABEL[place]}</h3>{/if}
    {#if look && e && !e.equipped}<div class="mini"><Mannequin {who} worn={look} /></div>{/if}
    <button class="x" onclick={onclose} aria-label="Close">✕</button>
  </header>

  <div class="scroll">
    {#if e}<ItemDetails entry={e} head={false} compareOpen place={to} />{/if}
    {#if place && (!e || e.equipped)}
      {#if !e}<p class="muted small">{#if holds}Your {nameOf(holds)} needs both hands.{:else}Nothing here.{/if}</p>{/if}
      <h4>From your bag</h4>
      {#if !fits.length}
        {#if place === 'holder'}<p class="muted small">Nothing in your bag fits here. The Fletcher sells them, the Ranged Workshop makes them with Leatherworking, and other players sell them too.</p>
        {:else}<p class="muted small">Nothing in your bag fits here.{place === 'hand1' || place === 'hand2' ? ' Either hand takes a one-handed weapon, a shield or a grimoire. A bow, a crossbow, a musket or a blunderbuss takes both hands; its ammunition sits in your ammunition slot.' : ''} The shops of every city sell plain gear.</p>{/if}
      {/if}
      <ul>
        {#each fits as x (x.id)}
          <li>
            <span class="t"><GearTile e={x} label={nameOf(x)} cant={!canWear(x)} better={isBetter(worn, x, place)} small onpick={() => onpick(x)} /></span>
            <button class="w bagrow" onclick={() => onpick(x)}><span class={rar(x)}>{nameOf(x)}</span><span class="small muted">lv {x.item.min_level}{brief(x) ? ` · ${brief(x)}` : ''}</span></button>
            {#if canWear(x)}<button class="small" disabled={game.busy} onclick={() => wear(x, place!)}>{worn[place!] ? 'Swap in' : 'Equip'}</button>{/if}
          </li>
        {/each}
      </ul>
    {/if}
  </div>

  {#if e}
    <footer>
      {#if e.equipped}
        <button disabled={game.busy} onclick={() => takeOff(e!)}>Take off</button>
      {:else if e.item.slot === 'camp'}
        <button class="primary" disabled={game.busy || !wearable} title="Into your Camp kit: out of the bag, working at your camp (sky window)" onclick={() => wear(e!)}>{__t('⛺ Pack')}</button>
      {:else if e.item.slot !== 'tome'}
        {#each choices as c (c.s)}<button class:primary={c.s === to} disabled={game.busy || !wearable} aria-describedby={why ? whyId : undefined} onclick={() => wear(e!, c.s)}>{c.label}</button>{/each}
      {/if}
      <span class="sp"></span>
      <button class="ic" title="Show it in the chat" aria-label="Show it in the chat" onclick={() => { showPiece(e!); onclose(); }}><NavIcon name="chat" size={16} /></button>
      <button class="ic" title={bound ? 'Bound to you: it cannot be sold, traded, dropped or dismantled.' : e.locked ? 'Locked: cannot be sold, dismantled or dropped. Click to unlock.' : 'Lock so it cannot be sold, dismantled or dropped'} aria-label={e.locked ? 'Unlock' : 'Lock'} class:on={e.locked} disabled={game.busy || e.locked === undefined || bound} onclick={() => lockItem(e!.id, !e!.locked)}><NavIcon name="lock" size={16} /></button>
      {#if !e.equipped}
        {#if atJunk()}<button disabled={game.busy || e.locked} onclick={() => sellIt(e!)}>Sell {num(valueOf(e))}g</button>{/if}
        {#if !e.locked && Object.keys(e.salvage ?? {}).length}<button class="ic" disabled={game.busy || inFight} title="Dismantle into {resText(e.salvage)}" aria-label="Dismantle" onclick={() => breakIt(e!)}>🔨</button>{/if}
        {#if !e.locked}<button class="ic" disabled={game.busy || inFight} title="Drop on the ground here (others can pick it up)" aria-label="Drop" onclick={() => dropIt(e!)}>⤓</button>{/if}
      {/if}
      {#if off}<span class="small muted off">{__t('Takes off {0} too.', [nameOf(off)])}</span>{/if}
      {#if why}<span class="small bad off" id={whyId}>{why}</span>{/if}
    </footer>
  {/if}
</aside>

<style>
  .gearcard { position: fixed; margin: 0; z-index: 24; width: 372px; max-width: calc(100vw - 20px); max-height: min(660px, calc(100dvh - 20px)); display: flex; flex-direction: column; border-radius: 14px; overflow: hidden;
    background: var(--panel); border: 1px solid color-mix(in srgb, var(--accent) 55%, var(--line)); box-shadow: 0 14px 44px #000c, 0 0 0 1px #0008; }
  header { display: flex; gap: 0.7rem; align-items: center; padding: 0.7rem 0.75rem 0.55rem; background: linear-gradient(180deg, color-mix(in srgb, var(--accent) 9%, var(--panel)), var(--panel)); }
  .ti { flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 0.15rem; }
  .ti strong { font-size: 1.05rem; line-height: 1.2; overflow-wrap: anywhere; }
  .ti .link { align-self: flex-start; min-height: 0; padding: 0; }
  header h3 { flex: 1; margin: 0; }
  .x { align-self: flex-start; min-height: 0; width: 2rem; height: 2rem; padding: 0; background: none; border: 0; color: var(--muted); }
  .scroll { overflow-y: auto; overscroll-behavior: contain; padding: 0 0.75rem 0.6rem; }
  .scroll > :global(.det) { border: 0; padding: 0; background: none; }
  h4 { margin: 0.8rem 0 0.2rem; font-size: max(0.78rem, var(--fs-min)); letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted); }
  ul { list-style: none; margin: 0; padding: 0; }
  li { display: flex; align-items: center; gap: 0.6rem; padding: 0.35rem 0; border-top: 1px solid var(--line); }
  .t { width: 46px; flex: none; }
  .w { flex: 1; min-width: 0; min-height: 0; padding: 0; background: none; border: 0; text-align: left; display: flex; flex-direction: column; line-height: 1.25; }
  .w > .muted { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; max-width: 100%; }
  footer { display: flex; flex-wrap: wrap; gap: 0.35rem; align-items: center; padding: 0.6rem 0.75rem; border-top: 1px solid var(--line); background: var(--panel-2); }
  footer .primary { padding: 0 0.75rem; }
  .sp { flex: 1; }
  .ic { min-width: 36px; padding: 0 0.4rem; display: grid; place-items: center; }
  .ic.on { color: var(--accent); border-color: var(--accent); }
  .off { width: 100%; }
  .mini { display: none; }
  @media (max-width: 860px) {
    .gearcard { left: 0 !important; right: 0; top: auto !important; bottom: 0; width: auto; max-width: none; max-height: 72dvh; border-radius: 16px 16px 0 0; border-width: 2px 0 0; animation: up 0.18s ease-out; }
    header { padding: 0.8rem calc(0.75rem + var(--notch-r)) 0.55rem calc(0.75rem + var(--notch-l)); }
    .scroll { padding-left: calc(0.75rem + var(--notch-l)); padding-right: calc(0.75rem + var(--notch-r)); }
    footer { padding: 0.6rem calc(0.75rem + var(--notch-r)) calc(0.6rem + env(safe-area-inset-bottom)) calc(0.75rem + var(--notch-l)); }
    .mini { display: block; width: 92px; flex: none; margin: -0.4rem 0 -0.3rem; }
    /* Beside the hero trying it on, the icon sits over the name: next to it the name had about 100px, and long words broke in two. */
    header.trying { display: grid; grid-template-columns: minmax(0, 1fr) auto auto; grid-template-rows: auto 1fr; row-gap: 0.25rem; }
    header.trying > :global(:first-child) { grid-area: 1 / 1; justify-self: start; }
    header.trying > .ti { grid-area: 2 / 1; align-self: start; }
    header.trying > .mini { grid-area: 1 / 2 / 3; }
    header.trying > .x { grid-area: 1 / 3 / 3; }
  }
  @keyframes up { from { transform: translateY(30%); } }
  @media (prefers-reduced-motion: reduce) { .gearcard { animation: none; } }
</style>
