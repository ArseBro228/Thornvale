<script lang="ts">
  import { trObj } from '../lib/i18n/index.svelte';
  // v0.5.6: the hero's equipment as a paper doll (Arsen's reference: silhouette with apparel slots
  // around it, then accessories, then the two hands). Tap a slot to see what is worn there and
  // what in your bag fits it.
  import type { Snippet } from 'svelte';
  import { equip, game, unequip } from '../lib/game.svelte';
  import { GRIP_TEXT, equipPlaces, handGrip, missingReqs, type EquipSlot, type InventoryEntry } from '../lib/types';
  import SlotIcon from './SlotIcon.svelte';

  let { info }: { info: Snippet<[InventoryEntry]> } = $props();

  const me = $derived(game.me!);
  const level = $derived(me.character.level);
  const placeOf = (e: InventoryEntry): EquipSlot | undefined => e.equip_slot ?? equipPlaces(e.item.slot)[0];
  const worn = $derived(
    Object.fromEntries(me.inventory.filter((i) => i.equipped).map((i) => [placeOf(i), i])) as Partial<Record<EquipSlot, InventoryEntry>>,
  );

  const LABEL: Record<EquipSlot, string> = trObj({
    head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', belt: 'Belt', legs: 'Legs', feet: 'Feet',
    ring1: 'Ring', ring2: 'Ring', necklace: 'Necklace', artifact: 'Artifact', hand1: 'Main hand', hand2: 'Off hand',
    backpack: 'Backpack', mount: 'Mount',
  });
  const LEFT: EquipSlot[] = ['shoulders', 'hands', 'legs'];
  const RIGHT: EquipSlot[] = ['chest', 'belt', 'feet'];
  const ACCESSORIES: EquipSlot[] = ['necklace', 'ring1', 'ring2', 'artifact'];
  const HANDS: EquipSlot[] = ['hand1', 'hand2'];
  const TRAVEL: EquipSlot[] = ['backpack', 'mount'];

  let active = $state<EquipSlot | null>(null);
  const activeItem = $derived(active ? worn[active] : undefined);
  const titan = $derived(Boolean(me.gear?.titan));
  const grip = (e?: InventoryEntry) => (e ? handGrip(e.item, game.weaponTypes, titan) : null);
  const otherHand = (s: EquipSlot): EquipSlot => (s === 'hand1' ? 'hand2' : 'hand1');
  /** A two-hander in one hand also fills the other (shown faded). */
  const heldBy = (s: EquipSlot) => (s === 'hand1' || s === 'hand2') && !worn[s] && grip(worn[otherHand(s)]) === 'two' ? worn[otherHand(s)] : undefined;
  function fitsHere(e: InventoryEntry, s: EquipSlot): boolean {
    if (!equipPlaces(e.item.slot).includes(s)) return false;
    // Arrows only next to a bow.
    if (e.item.slot === 'arrows') return grip(worn[otherHand(s)]) === 'bow';
    return true;
  }
  const fits = $derived(
    active ? me.inventory.filter((i) => !i.equipped && fitsHere(i, active!)).sort((a, b) => b.item.min_level - a.item.min_level || b.id - a.id) : [],
  );
  const missing = (e: InventoryEntry) => missingReqs(e.item, me.stats, me.profs);
  /** What equipping e here will push back into the bag. */
  function displaced(e: InventoryEntry, s: EquipSlot): string | null {
    if (s !== 'hand1' && s !== 'hand2') return null;
    const g = grip(e), o = worn[otherHand(s)], og = grip(o);
    if (!o) return null;
    if (g === 'two' || og === 'two' || (g === 'bow' && og !== 'arrows') || (og === 'bow' && g !== 'arrows')) return o.name ?? o.item.name;
    return null;
  }
  const broken = (e: InventoryEntry) => e.durability !== null && e.durability !== undefined && e.durability <= 0;
  /** Icon for what is worn: the weapon kind in the hands, the slot elsewhere. */
  function iconOf(s: EquipSlot, e?: InventoryEntry): string {
    if (!e || (s !== 'hand1' && s !== 'hand2')) return s;
    const t = e.item;
    if (t.slot === 'arrows') return 'arrows';
    if (t.slot === 'shield') return 'shield';
    switch (game.weaponTypes[t.wtype ?? '']?.family ?? t.wtype) {
      case 'bow': return 'bow';
      case 'wand': return 'wand';
      case 'grimoire': return 'grimoire';
      case 'staff': return 'staff';
      case 'blunt': return 'mace';
      case 'pierce': return 'dagger';
      case 'polearm': return 'spear';
      default: return 'weapon';
    }
  }
  const short = (e: InventoryEntry) => (e.name ?? e.item.name).replace(/^(Crude|Fine|Superior|Masterwork) /, '');
</script>

{#snippet cell(s: EquipSlot)}
  {@const held = heldBy(s)}
  {@const e = worn[s] ?? held}
  <button
    class:held={!!held}
    class="cell {e ? (e.rarity ?? e.item.rarity) : 'empty'}"
    class:active={active === s}
    class:broken={e && broken(e)}
    class:ench={e?.enchanted}
    title={e ? `${LABEL[s]}: ${e.name ?? e.item.name}` : `${LABEL[s]}: empty`}
    aria-label={e ? `${LABEL[s]}: ${e.name ?? e.item.name}` : `${LABEL[s]}: empty`}
    onclick={() => (active = active === s ? null : s)}
  >
    <span class="ic"><SlotIcon kind={iconOf(s, e)} size={26} /></span>
    <span class="nm">{held ? 'Both hands' : e ? short(e) : LABEL[s]}</span>
    {#if e?.item.slot === 'arrows'}<span class="ammo">{e.durability ?? 0}</span>{/if}
  </button>
{/snippet}

<div class="doll-wrap">
  <div class="doll">
    <h4>Apparel</h4>
    <div class="apparel">
      <div class="col">{#each LEFT as s (s)}{@render cell(s)}{/each}</div>
      <div class="mid">
        {@render cell('head')}
        <svg class="figure" viewBox="0 0 100 200" aria-hidden="true">
          <defs>
            <linearGradient id="tv-doll" x1="0" x2="1">
              <stop offset="0" stop-color="#cdbf9c" /><stop offset="0.5" stop-color="#f1e6c8" /><stop offset="1" stop-color="#cdbf9c" />
            </linearGradient>
          </defs>
          <g fill="url(#tv-doll)" stroke="url(#tv-doll)" stroke-linecap="round" stroke-linejoin="round">
            <ellipse cx="50" cy="16" rx="11" ry="13" stroke="none" />
            <path d="M43 26h14v9H43z" stroke="none" />
            <path d="M26 40q24-9 48 0l-4 28-2 22q-18 7-36 0l-2-22z" stroke-width="4" />
            <path d="M28 42L19 78L15 108" fill="none" stroke-width="12" />
            <path d="M72 42L81 78L85 108" fill="none" stroke-width="12" />
            <path d="M40 90L38 140L37 189" fill="none" stroke-width="16" />
            <path d="M60 90L62 140L63 189" fill="none" stroke-width="16" />
          </g>
        </svg>
      </div>
      <div class="col">{#each RIGHT as s (s)}{@render cell(s)}{/each}</div>
    </div>

    <h4>Accessories</h4>
    <div class="line">{#each ACCESSORIES as s (s)}{@render cell(s)}{/each}</div>

    <div class="pair">
      <div>
        <h4>Weapons</h4>
        <div class="line">{#each HANDS as s (s)}{@render cell(s)}{/each}</div>
        {#if me.gear}<p class="grip small muted">{GRIP_TEXT[me.gear.grip] ?? ''}</p>{/if}
      </div>
      <div>
        <h4>Travel gear</h4>
        <div class="line">{#each TRAVEL as s (s)}{@render cell(s)}{/each}</div>
      </div>
    </div>
  </div>

  <div class="detail" class:open={active}>
    {#if !active}
      <p class="muted small hint">Tap a slot to see what you wear there and what in your bag fits it.</p>
    {:else}
      <div class="spread">
        <h4 class="here">{LABEL[active]}</h4>
        <button class="link small" onclick={() => (active = null)}>Close</button>
      </div>
      {#if activeItem}
        <div class="it">
          {@render info(activeItem)}
          <button disabled={game.busy} onclick={() => unequip(activeItem.id)}>Remove</button>
        </div>
      {:else if heldBy(active)}
        <p class="muted small">Your two-handed {heldBy(active)?.name ?? 'weapon'} needs both hands.</p>
      {:else}
        <p class="muted small">Nothing here.</p>
      {/if}
      <h4 class="sub">From your bag</h4>
      {#if fits.length === 0}
        <p class="muted small">
          Nothing in your bag fits here.{active === 'hand1' || active === 'hand2' ? ' Either hand takes a one-handed weapon, a shield or a grimoire. Arrows go next to a bow.' : ''} The market stalls in Hearthmoor sell plain gear of every kind.
        </p>
      {/if}
      {#each fits as e (e.id)}
        {@const off = displaced(e, active)}
        <div class="it">
          {@render info(e)}
          <div class="act">
            <button disabled={game.busy || e.item.min_level > level || missing(e).length > 0} onclick={() => equip(e.id, active!)}>{activeItem ? 'Swap in' : 'Equip'}</button>
            {#if off}<span class="small muted">takes off {off}</span>{/if}
          </div>
        </div>
      {/each}
    {/if}
  </div>
</div>

<style>
  .doll-wrap { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 1rem; align-items: start; }
  @media (max-width: 720px) { .doll-wrap { grid-template-columns: minmax(0, 1fr); } }
  .doll { display: flex; flex-direction: column; gap: 0.35rem; max-width: 360px; width: 100%; margin: 0 auto; }
  h4 { margin: 0.4rem 0 0.1rem; font-size: 0.78rem; letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted);
    border-bottom: 1px solid var(--line); padding-bottom: 0.2rem; }
  .apparel { display: grid; grid-template-columns: auto 1fr auto; gap: 0.4rem; align-items: stretch; }
  .col { display: flex; flex-direction: column; justify-content: space-between; gap: 0.4rem; }
  .mid { display: flex; flex-direction: column; align-items: center; gap: 0.2rem; min-width: 0; }
  .figure { width: 100%; max-width: 110px; flex: 1; min-height: 150px; opacity: 0.9; filter: drop-shadow(0 2px 6px rgba(0, 0, 0, 0.5)); }
  .line { display: flex; gap: 0.4rem; flex-wrap: wrap; }
  .pair { display: flex; gap: 1rem; flex-wrap: wrap; }
  .cell {
    width: 76px; min-height: 76px; padding: 0.35rem 0.2rem 0.25rem; display: flex; flex-direction: column; align-items: center; gap: 0.2rem;
    border: 2px solid currentColor; border-radius: 8px; background: linear-gradient(180deg, #2a241c, #1b1712); color: var(--common);
  }
  .cell { position: relative; }
  .cell .ic { color: #efe3c4; }
  .cell.held { opacity: 0.45; border-style: dashed; }
  .ammo { position: absolute; top: 2px; right: 4px; font-size: 0.62rem; color: var(--accent); font-variant-numeric: tabular-nums; }
  .grip { margin: 0.2rem 0 0; max-width: 170px; }
  .act { display: flex; flex-direction: column; align-items: flex-end; gap: 0.15rem; }
  .cell .nm { font-size: 0.66rem; line-height: 1.15; text-align: center; color: var(--text); overflow: hidden; display: -webkit-box;
    -webkit-line-clamp: 2; line-clamp: 2; -webkit-box-orient: vertical; word-break: break-word; }
  .cell.empty { color: var(--line); border-style: dashed; border-width: 1px; }
  .cell.empty .ic { color: #6f6553; }
  .cell.empty .nm { color: var(--muted); }
  .cell.active { box-shadow: 0 0 0 2px var(--accent); }
  .cell.broken { opacity: 0.55; border-style: dotted; }
  .cell.ench { box-shadow: 0 0 10px rgba(201, 161, 74, 0.6); }
  .cell.active.ench { box-shadow: 0 0 0 2px var(--accent), 0 0 10px rgba(201, 161, 74, 0.6); }
  .cell.trash { color: var(--trash); } .cell.common { color: var(--common); } .cell.uncommon { color: var(--uncommon); }
  .cell.rare { color: var(--rare); } .cell.epic { color: var(--epic); } .cell.legendary { color: var(--legendary); }
  .cell.mythical { color: var(--mythical); }
  .detail { min-width: 0; }
  .hint { margin-top: 1.2rem; }
  .here { color: var(--accent); border: 0; font-size: 0.9rem; }
  .sub { margin-top: 0.8rem; }
  .it { display: flex; gap: 0.6rem; align-items: center; padding: 0.45rem 0; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
  /* Phones: the slot's details slide up from the bottom instead of sitting below the whole doll. */
  @media (max-width: 720px) {
    .detail:not(.open) { display: none; }
    .detail.open { position: fixed; left: 0; right: 0; bottom: 0; z-index: 35; max-height: 62vh; overflow-y: auto;
      background: var(--panel); border-top: 2px solid var(--accent); border-radius: 14px 14px 0 0;
      padding: 0.6rem 1rem calc(1rem + env(safe-area-inset-bottom)); box-shadow: 0 -8px 24px rgba(0, 0, 0, 0.6); }
  }
  @media (max-width: 380px) { .cell { width: 68px; min-height: 70px; } }
</style>
