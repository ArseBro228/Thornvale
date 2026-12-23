<script lang="ts">
  import Fold from './Fold.svelte';
  import Info from './Info.svelte';
  import { trObj } from '../lib/i18n/index.svelte';
  // v0.5.6: the hero's equipment as a paper doll (Arsen's reference: silhouette with apparel slots
  // around it, then accessories, then the two hands). Tap a slot to see what is worn there and
  // what in your bag fits it.
  import type { Snippet } from 'svelte';
  import { equip, game, unequip } from '../lib/game.svelte';
  import { GRIP_TEXT, gripKey, equipPlaces, handGrip, missingReqs, wearLevel, TOOL_INFO, TOOL_KINDS, type EquipSlot, type InventoryEntry } from '../lib/types';
  import SlotIcon from './SlotIcon.svelte';
  import ItemIcon from './ItemIcon.svelte';
  import { itemGlyph } from '../lib/icons';

  let { info }: { info: Snippet<[InventoryEntry]> } = $props();

  const me = $derived(game.me!);
  const level = $derived(me.character.level);
  const placeOf = (e: InventoryEntry): EquipSlot | undefined =>
    e.equip_slot ?? (e.item.slot === 'tool' ? (`tool_${e.item.tool_kind}` as EquipSlot) : equipPlaces(e.item.slot)[0]);
  const worn = $derived(
    Object.fromEntries(me.inventory.filter((i) => i.equipped).map((i) => [placeOf(i), i])) as Partial<Record<EquipSlot, InventoryEntry>>,
  );

  const LABEL: Record<EquipSlot, string> = trObj({
    head: 'Head', shoulders: 'Shoulders', chest: 'Chest', hands: 'Hands', belt: 'Belt', legs: 'Legs', feet: 'Feet',
    ring1: 'Ring', ring2: 'Ring', necklace: 'Necklace', artifact: 'Artifact', hand1: 'Main hand', hand2: 'Off hand',
    backpack: 'Backpack', mount: 'Mount',
    ...Object.fromEntries(TOOL_KINDS.map((k) => [`tool_${k}`, TOOL_INFO[k].name])),
  } as Record<EquipSlot, string>);
  const LEFT: EquipSlot[] = ['shoulders', 'hands', 'legs'];
  const RIGHT: EquipSlot[] = ['chest', 'belt', 'feet'];
  const ACCESSORIES: EquipSlot[] = ['necklace', 'ring1', 'ring2', 'artifact'];
  const HANDS: EquipSlot[] = ['hand1', 'hand2'];
  const TRAVEL: EquipSlot[] = ['backpack', 'mount'];
  // v0.12.2: a slot for every tool; only worn tools work.
  const TOOLS = TOOL_KINDS.map((k) => `tool_${k}` as EquipSlot);
  const isTool = (s: EquipSlot) => s.startsWith('tool_');

  let active = $state<EquipSlot | null>(null);
  // v0.15.5: the list for a slot stays beside the slot you tapped. On a wide screen it follows the
  // scroll (sticky); on a phone the sheet slides up and the tapped slot is scrolled clear of it.
  let detailEl = $state<HTMLElement | null>(null);
  function pick(s: EquipSlot, el: HTMLElement) {
    active = active === s ? null : s;
    if (!active) return;
    requestAnimationFrame(() => {
      if (detailEl) detailEl.scrollTop = 0;
      if (window.matchMedia('(max-width: 720px)').matches) {
        const r = el.getBoundingClientRect();
        const sheetTop = window.innerHeight * 0.42;
        if (r.bottom > sheetTop - 8 || r.top < 110) el.scrollIntoView({ block: 'start', behavior: 'smooth' });
      }
    });
  }
  const activeItem = $derived(active ? worn[active] : undefined);
  const titan = $derived(Boolean(me.gear?.titan));
  const grip = (e?: InventoryEntry) => (e ? handGrip(e.item, game.weaponTypes, titan) : null);
  const otherHand = (s: EquipSlot): EquipSlot => (s === 'hand1' ? 'hand2' : 'hand1');
  /** A two-hander in one hand also fills the other (shown faded). */
  const heldBy = (s: EquipSlot) => (s === 'hand1' || s === 'hand2') && !worn[s] && ['two', 'bow'].includes(grip(worn[otherHand(s)]) ?? '') ? worn[otherHand(s)] : undefined;
  function fitsHere(e: InventoryEntry, s: EquipSlot): boolean {
    if (e.item.slot === 'tool') return isTool(s) && `tool_${e.item.tool_kind}` === s;
    if (!equipPlaces(e.item.slot).includes(s)) return false;
    // v0.9.8: arrows live in the quiver.
    if (e.item.slot === 'arrows') return false;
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
    if (g === 'two' || og === 'two' || g === 'bow' || og === 'bow') return o.name ?? o.item.name;
    return null;
  }
  const broken = (e: InventoryEntry) => e.durability !== null && e.durability !== undefined && e.durability <= 0;
  /** Icon for what is worn: the weapon kind in the hands, the slot elsewhere. */
  function iconOf(s: EquipSlot, e?: InventoryEntry): string {
    if (isTool(s)) return s === 'tool_axe' ? 'axe' : s === 'tool_sickle' ? 'sickle' : 'tool';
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

  // v0.8.5: the mannequin. Limbs are stroked paths (outline pass + gradient pass); worn apparel is drawn
  // over the body in its rarity colour, and held weapons in the hands.
  const TORSO = 'M41 45 Q60 38 79 45 Q88 49 87 60 L81 90 Q78 101 81 116 Q60 124 39 116 Q42 101 39 90 L33 60 Q32 49 41 45 Z';
  const LIMBS: { d: string; w: number }[] = [
    { d: 'M38 52 L30 92 L24 128', w: 10 },
    { d: 'M82 52 L90 92 L96 128', w: 10 },
    { d: 'M49 116 L47 172 L46 222', w: 15 },
    { d: 'M71 116 L73 172 L74 222', w: 15 },
    { d: 'M23 130 L22 140', w: 9 },
    { d: 'M97 130 L98 140', w: 9 },
    { d: 'M46 226 L38 229', w: 9 },
    { d: 'M74 226 L82 229', w: 9 },
  ];
  type Region = { slot: EquipSlot; paths: string[]; strokes?: { d: string; w: number }[] };
  const REGIONS: Region[] = [
    { slot: 'legs', paths: ['M40 110 L80 110 L81 120 Q60 128 39 120 Z'], strokes: [{ d: 'M49 120 L47 172 L46.5 196', w: 17 }, { d: 'M71 120 L73 172 L73.5 196', w: 17 }] },
    { slot: 'feet', paths: ['M36 225 Q36 219 41 218 L51 218 L51 232 L36 232 Z', 'M84 225 Q84 219 79 218 L69 218 L69 232 L84 232 Z'], strokes: [{ d: 'M46 200 L46 220', w: 15 }, { d: 'M74 200 L74 220', w: 15 }] },
    { slot: 'chest', paths: ['M42 47 Q60 41 78 47 Q85 51 84 60 L79 90 L41 90 L36 60 Q35 51 42 47 Z'] },
    { slot: 'belt', paths: ['M40 89 L80 89 L80.5 98 L39.5 98 Z', 'M56 89.5 h8 v8 h-8 z'] },
    { slot: 'shoulders', paths: ['M28 53 Q29 42 41 43 Q48 45 47 52 Q38 50 28 58 Z', 'M92 53 Q91 42 79 43 Q72 45 73 52 Q82 50 92 58 Z'] },
    { slot: 'hands', paths: ['M17 131 Q18 126 23 126 Q28 126 28 131 L28 143 Q23 147 17 143 Z', 'M103 131 Q102 126 97 126 Q92 126 92 131 L92 143 Q97 147 103 143 Z'], strokes: [{ d: 'M26.5 112 L24.5 126', w: 11 }, { d: 'M93.5 112 L95.5 126', w: 11 }] },
    { slot: 'necklace', paths: [], strokes: [{ d: 'M53.5 41 Q60 51 66.5 41', w: 1.6 }] },
    { slot: 'head', paths: ['M47 24 Q46 8 60 8 Q74 8 73 24 L73 29 Q72 22 60 21 Q48 22 47 29 Z'] },
  ];
  /** Held weapons, drawn at the hand (right hand mirrored). */
  const HELD: Record<string, string[]> = {
    weapon: ['M0 -2 L-3 -58 L0 -66 L3 -58 Z', 'M-8 -2 h16 v3 h-16 z', 'M-1.5 1 h3 v9 h-3 z'],
    dagger: ['M0 -2 L-2.5 -34 L0 -40 L2.5 -34 Z', 'M-6 -2 h12 v3 h-12 z', 'M-1.5 1 h3 v8 h-3 z'],
    mace: ['M-1.5 10 L-1.5 -40 L1.5 -40 L1.5 10 Z', 'M0 -56 L8 -46 L0 -36 L-8 -46 Z'],
    spear: ['M-1.2 30 L-1.2 -80 L1.2 -80 L1.2 30 Z', 'M0 -98 L4 -82 L0 -78 L-4 -82 Z'],
    staff: ['M-1.6 34 L-1.6 -78 L1.6 -78 L1.6 34 Z', 'M0 -90 a6 6 0 1 0 0.1 0 Z'],
    wand: ['M-1.2 6 L-1 -30 L1 -30 L1.2 6 Z', 'M0 -36 l3 4 l-3 4 l-3 -4 Z'],
    grimoire: ['M-9 -12 h18 v22 h-18 z', 'M-7 -10 h14 v18 h-14 z'],
    shield: ['M-13 -16 h26 v12 Q13 12 0 20 Q-13 12 -13 -4 Z'],
    bow: ['M2 -46 Q-14 0 2 46 L0 46 Q-17 0 0 -46 Z', 'M1 -45 L1 45 L0.4 45 L0.4 -45 Z'],
    arrows: ['M-5 -26 h10 v34 h-10 z', 'M-3 -34 l1 8 h2 l1 -8 z'],
    // v0.35.9: the weapons of the newer classes; before, the figure held a sword for all of them.
    scythe: ['M-1.4 32 L-1.4 -78 L1.4 -78 L1.4 32 Z', 'M-2 -80 Q-22 -86 -36 -66 Q-20 -74 1.4 -70 Z', 'M0 -22 h8 v3 h-8 z'],
    totem: ['M-3 12 L-4 -46 L4 -46 L3 12 Z', 'M-8 -46 h16 v-16 h-16 z', 'M-8 -62 L-14 -72 L-4 -64 L0 -74 L4 -64 L14 -72 L8 -62 Z'],
    lute: ['M-1.6 -14 L-1.6 -46 L1.6 -46 L1.6 -14 Z', 'M0 -16 Q11 -10 11 4 Q11 18 0 18 Q-11 18 -11 4 Q-11 -10 0 -16 Z', 'M-4 -46 h8 v-8 h-8 z'],
    chain: ['M-1.5 9 h3 v-12 h-3 z', 'M0 -3 Q-10 -14 -2 -24 Q8 -34 -4 -46 L-1 -47 Q12 -34 1 -23 Q-6 -14 2 -4 Z', 'M-5 -46 L-8 -66 L2 -48 Z'],
    crossbow: ['M-1.8 10 L-1.8 -42 L1.8 -42 L1.8 10 Z', 'M-24 -26 Q0 -48 24 -26 L22 -23 Q0 -42 -22 -23 Z', 'M-23 -25 L0 -12 L23 -25 L0 -14 Z'],
    vowblade: ['M0 -2 L-4.5 -10 L-4 -66 L0 -78 L4 -66 L4.5 -10 Z', 'M-11 -4 h22 v4 h-22 z', 'M-1.8 0 h3.6 v12 h-3.6 z', 'M-4 12 h8 v4 h-8 z'],
    twinblade: ['M-1.6 14 h3.2 v-28 h-3.2 z', 'M-3 -14 L-3.5 -58 L0 -66 L3.5 -58 L3 -14 Z', 'M-3 14 L-3.5 58 L0 66 L3.5 58 L3 14 Z'],
    bannerspear: ['M-1.2 30 L-1.2 -86 L1.2 -86 L1.2 30 Z', 'M0 -102 L4 -88 L0 -84 L-4 -88 Z', 'M-1.2 -80 L-30 -76 L-22 -64 L-30 -52 L-1.2 -54 Z'],
    clockhand: ['M-1.4 12 L-2.5 -44 L0 -50 L2.5 -44 L1.4 12 Z', 'M0 -50 a7 7 0 1 0 0.1 0 Z', 'M-6 -56 L0 -84 L6 -56 Z'],
    gravespade: ['M-1.5 24 L-1.5 -54 L1.5 -54 L1.5 24 Z', 'M-9 -54 h18 v-16 Q8 -82 0 -88 Q-8 -82 -9 -70 Z', 'M-6 24 h12 v3 h-12 z'],
    trident: ['M-1.3 32 L-1.3 -72 L1.3 -72 L1.3 32 Z', 'M-1.3 -72 L0 -96 L1.3 -72 Z', 'M-11 -92 L-8.5 -74 Q-8 -68 0 -68 Q8 -68 8.5 -74 L11 -92 L6 -76 Q5 -72 0 -72 Q-5 -72 -6 -76 Z'],
    quill: ['M-0.8 14 L-1 -14 L1 -14 L0.8 14 L0 20 Z', 'M0 -12 Q-14 -28 -9 -52 Q-5 -70 8 -84 Q13 -58 9 -38 Q6 -22 0 -12 Z'],
    deck: ['M-9 -2 L-13 -20 L-2 -23 L3 -5 Z', 'M-5 -4 L-4 -23 L7 -22 L6 -3 Z', 'M-1 -4 L6 -21 L16 -17 L9 0 Z'],
  };
  const heldShape = (s: EquipSlot, e: InventoryEntry): string[] => HELD[game.weaponTypes[e.item.wtype ?? '']?.family ?? ''] ?? HELD[iconOf(s, e)] ?? HELD.weapon;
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
    onclick={(ev) => pick(s, ev.currentTarget as HTMLElement)}
  >
    <span class="ic">
      {#if e}<ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={34} />
      {:else}<SlotIcon kind={iconOf(s)} size={26} />{/if}
    </span>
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
        <svg class="figure" viewBox="0 0 120 250" aria-hidden="true">
          <defs>
            <radialGradient id="tv-doll-skin" cx="0.42" cy="0.3" r="0.8">
              <stop offset="0" stop-color="#f4ead0" /><stop offset="0.55" stop-color="#d9caa4" /><stop offset="1" stop-color="#a8987a" />
            </radialGradient>
            <linearGradient id="tv-doll-limb" x1="0" x2="1">
              <stop offset="0" stop-color="#b9aa88" /><stop offset="0.45" stop-color="#efe3c4" /><stop offset="1" stop-color="#a7977a" />
            </linearGradient>
            <radialGradient id="tv-doll-floor" cx="0.5" cy="0.5" r="0.5">
              <stop offset="0" stop-color="#000" stop-opacity="0.55" /><stop offset="1" stop-color="#000" stop-opacity="0" />
            </radialGradient>
          </defs>
          <ellipse cx="60" cy="238" rx="38" ry="7" fill="url(#tv-doll-floor)" />
          <!-- outline pass, then the body -->
          <g class="body-line" fill="none" stroke-linecap="round" stroke-linejoin="round">
            {#each LIMBS as l (l.d)}<path d={l.d} stroke-width={l.w + 2.4} />{/each}
            <path d={TORSO} stroke-width="2.4" /><ellipse cx="60" cy="24" rx="12.5" ry="14.5" stroke-width="2.4" />
          </g>
          <g class="body">
            {#each LIMBS as l (l.d)}<path d={l.d} stroke-width={l.w} fill="none" stroke="url(#tv-doll-limb)" stroke-linecap="round" stroke-linejoin="round" />{/each}
            <path d={TORSO} fill="url(#tv-doll-skin)" />
            <path d="M54 34h12v12H54z" fill="url(#tv-doll-limb)" />
            <ellipse cx="60" cy="24" rx="12" ry="14" fill="url(#tv-doll-skin)" />
            <!-- soft anatomy lines -->
            <g class="crease" fill="none">
              <path d="M60 58v30" /><path d="M46 60q7 5 13 2" /><path d="M74 60q-7 5-13 2" /><path d="M50 106q10 5 20 0" />
              <path d="M46 172q1 4 0 7" /><path d="M74 172q-1 4 0 7" />
            </g>
          </g>
          <!-- worn gear, coloured by rarity; the open slot glows -->
          {#each REGIONS as r (r.slot)}
            {@const e = worn[r.slot]}
            <g class="gear {e ? (e.rarity ?? e.item.rarity) : 'none'}" class:on={!!e} class:hl={active === r.slot}>
              {#each r.paths as d (d)}<path {d} />{/each}
              {#each r.strokes ?? [] as st (st.d)}<path d={st.d} class="band" stroke-width={st.w} />{/each}
            </g>
          {/each}
          {#each [['hand1', 22, 1], ['hand2', 98, -1]] as const as [s, x, dir] (s)}
            {@const e = worn[s]}
            {#if e}
              <g class="held {e.rarity ?? e.item.rarity}" class:hl={active === s} transform="translate({x} 140) scale({dir} 1)">
                {#each heldShape(s, e) as d (d)}<path {d} />{/each}
              </g>
            {/if}
          {/each}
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
        {#if me.gear}<p class="grip small muted">{GRIP_TEXT[gripKey(me)] ?? ''}</p>{/if}
      </div>
      <div>
        <h4>Travel gear</h4>
        <div class="line">{#each TRAVEL as s (s)}{@render cell(s)}{/each}</div>
      </div>
    </div>

    <Fold id="dolltools" title="Tools" note={`${TOOLS.filter((s) => worn[s]).length}/${TOOLS.length}`} plain>
      {#snippet info()}<Info>Only worn tools work, and they take no bag room. Gathering tools set your chance, and every tier adds 10% gathering speed and a 12% chance of one more unit; a skinning knife finds more hides; a crafting tool makes its trade's Workshop work cheaper (4% a tier) and resources and brews sometimes come out one extra (3% a tier). The Toolmaker in the market sells plain ones.</Info>{/snippet}
      <div class="line tools">{#each TOOLS as s (s)}{@render cell(s)}{/each}</div>
    </Fold>
  </div>

  <div class="detail" class:open={active} bind:this={detailEl}>
    {#if !active}
      <p class="muted small hint">Tap a slot to see what you wear there and what in your bag fits it.</p>
    {:else}
      <div class="spread">
        <h4 class="here">{LABEL[active]}</h4>
        <button class="link small" onclick={() => (active = null)}>Close</button>
      </div>
      {#if activeItem}
        <div class="it">
          <ItemIcon kind={itemGlyph(activeItem.item, game.weaponTypes)} rarity={activeItem.rarity ?? activeItem.item.rarity} size={38} />
          {@render info(activeItem)}
          <button disabled={game.busy} onclick={() => unequip(activeItem.id)}>Remove</button>
        </div>
      {:else if heldBy(active)}
        <p class="muted small">Your {heldBy(active)?.name ?? 'weapon'} needs both hands.</p>
      {:else}
        <p class="muted small">Nothing here.</p>
      {/if}
      <h4 class="sub">From your bag</h4>
      {#if fits.length === 0}
        <p class="muted small">
          Nothing in your bag fits here.{active === 'hand1' || active === 'hand2' ? ' Either hand takes a one-handed weapon, a shield or a grimoire. A bow takes both hands; its arrows sit in your quiver.' : ''} The market stalls in Hearthmoor sell plain gear of every kind.
        </p>
      {/if}
      {#each fits as e (e.id)}
        {@const off = displaced(e, active)}
        <div class="it">
          <ItemIcon kind={itemGlyph(e.item, game.weaponTypes)} rarity={e.rarity ?? e.item.rarity} size={38} locked={wearLevel(e.item.min_level) > level || missing(e).length > 0} />
          {@render info(e)}
          <div class="act">
            <button disabled={game.busy || wearLevel(e.item.min_level) > level || missing(e).length > 0} onclick={() => equip(e.id, active!)}>{activeItem ? 'Swap in' : 'Equip'}</button>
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
  h4 { margin: 0.4rem 0 0.1rem; font-size: max(0.78rem, var(--fs-min)); letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted);
    border-bottom: 1px solid var(--line); padding-bottom: 0.2rem; }
  .apparel { display: grid; grid-template-columns: auto 1fr auto; gap: 0.4rem; align-items: stretch; }
  .col { display: flex; flex-direction: column; justify-content: space-between; gap: 0.4rem; }
  .mid { display: flex; flex-direction: column; align-items: center; gap: 0.2rem; min-width: 0; }
  .figure { width: 100%; max-width: 150px; flex: 1; min-height: 190px; overflow: visible; filter: drop-shadow(0 3px 8px rgba(0, 0, 0, 0.55)); }
  .mid { position: relative; border-radius: 12px; padding: 0.2rem 0.2rem 0;
    background: radial-gradient(ellipse at 50% 38%, rgba(201, 161, 74, 0.13), transparent 62%), radial-gradient(ellipse at 50% 100%, rgba(0, 0, 0, 0.35), transparent 60%); }
  .body-line { stroke: #4a4132; }
  .crease { stroke: rgba(90, 76, 52, 0.45); stroke-width: 0.9; stroke-linecap: round; }
  .gear { color: var(--common); fill: currentColor; fill-opacity: 0; stroke: currentColor; stroke-opacity: 0; transition: fill-opacity 0.2s; }
  .gear .band { fill: none; stroke-linecap: round; stroke-opacity: 0; }
  .gear.on { fill-opacity: 0.5; stroke-opacity: 0.95; stroke-width: 1.1; }
  .gear.on .band { stroke-opacity: 0.5; }
  .gear.hl { stroke: var(--accent); stroke-opacity: 1; stroke-width: 1.4; stroke-dasharray: 3 2; fill: var(--accent); fill-opacity: 0.16; }
  .gear.on.hl { stroke-dasharray: none; fill: currentColor; fill-opacity: 0.65; filter: drop-shadow(0 0 3px var(--accent)); }
  .gear.hl .band { stroke: var(--accent); stroke-opacity: 0.35; }
  .gear.on.hl .band { stroke: currentColor; stroke-opacity: 0.65; }
  .held { color: var(--common); fill: currentColor; fill-opacity: 0.85; stroke: #2a241c; stroke-width: 0.6; }
  .held.hl { filter: drop-shadow(0 0 3px var(--accent)); }
  .gear.trash, .held.trash { color: var(--trash); } .gear.common, .held.common { color: #d8cfb8; } .gear.uncommon, .held.uncommon { color: var(--uncommon); }
  .gear.rare, .held.rare { color: var(--rare); } .gear.epic, .held.epic { color: var(--epic); } .gear.legendary, .held.legendary { color: var(--legendary); }
  .gear.mythical, .held.mythical { color: var(--mythical); }
  .line { display: flex; gap: 0.4rem; flex-wrap: wrap; }
  .pair { display: flex; gap: 1rem; flex-wrap: wrap; }
  .cell {
    width: 76px; min-height: 76px; padding: 0.35rem 0.2rem 0.25rem; display: flex; flex-direction: column; align-items: center; gap: 0.2rem;
    border: 2px solid currentColor; border-radius: 8px; background: linear-gradient(180deg, #2a241c, #1b1712); color: var(--common);
  }
  .cell { position: relative; transition: transform 0.12s, box-shadow 0.12s; }
  .cell:not(.empty) { background: radial-gradient(circle at 50% 28%, color-mix(in srgb, currentColor 16%, #2a241c), #1b1712 78%); }
  .cell:not(.empty):hover { transform: translateY(-1px); }
  .cell:not(.empty) .ic { filter: drop-shadow(0 0 4px color-mix(in srgb, currentColor 45%, transparent)); }
  .cell .ic { color: #efe3c4; }
  .cell.held { opacity: 0.45; border-style: dashed; }
  .ammo { position: absolute; top: 2px; right: 4px; font-size: max(0.62rem, var(--fs-min)); color: var(--accent); font-variant-numeric: tabular-nums; }
  .grip { margin: 0.2rem 0 0; max-width: 170px; }
  .act { display: flex; flex-direction: column; align-items: flex-end; gap: 0.15rem; }
  .cell .nm { font-size: max(0.66rem, var(--fs-min)); line-height: 1.15; text-align: center; color: var(--text); overflow: hidden; display: -webkit-box;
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
  /* Wide screens: the list follows the scroll, so it is beside the slot you tapped however low that slot is. */
  @media (min-width: 721px) {
    .detail { position: sticky; top: 3.4rem; align-self: start; max-height: calc(100dvh - 13.5rem); overflow-y: auto; overscroll-behavior: contain;
      border: 1px solid var(--line); border-radius: 10px; background: var(--panel-2); padding: 0.5rem 0.75rem 0.6rem; }
    .detail.open { border-color: color-mix(in srgb, var(--accent) 45%, var(--line)); }
    .detail .hint { margin: 0.4rem 0; }
  }
  .toolhead { display: flex; justify-content: space-between; align-items: baseline; gap: 0.5rem; }
  .toolhead button { text-transform: none; letter-spacing: 0; }
  /* Tools are small tiles: eleven of them fit in two rows instead of three tall ones. */
  .tools { gap: 0.3rem; }
  .tools :global(.cell) { width: 55px; min-height: 58px; padding: 0.25rem 0.1rem 0.2rem; gap: 0.1rem; }
  .tools :global(.cell .nm) { font-size: max(0.56rem, var(--fs-min)); -webkit-line-clamp: 2; line-clamp: 2; }
  .cell { scroll-margin-top: 4.2rem; }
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
  /* v0.22.17: phones. Tool tiles are four to a row and as wide as the row allows, so their names fit in readable letters. */
  @media (max-width: 860px) {
    .tools { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.35rem; }
    .tools :global(.cell) { width: auto; min-height: 4.4rem; }
    .cell .nm, .tools :global(.cell .nm) { hyphens: auto; overflow-wrap: break-word; }
  }
</style>
