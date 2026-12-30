<script lang="ts">
  // v0.39.0: one place of the hero, or one piece in the bag: a tile with the drawing of the piece and small marks in its corners.
  import { dressed, gearUrl, isDrawn } from '../lib/gearlook';
  import { itemGlyph } from '../lib/icons';
  import { game } from '../lib/game.svelte';
  import { inSets } from '../lib/gearsets.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import type { InventoryEntry } from '../lib/types';
  import NavIcon from './NavIcon.svelte';
  import SetMark from './SetMark.svelte';
  import SlotIcon from './SlotIcon.svelte';
  interface Props {
    e?: InventoryEntry; /** the sign of an empty place */ kind?: string; label: string; active?: boolean; /** the other hand holds it too */ faded?: boolean; cant?: boolean; better?: boolean; fresh?: boolean;
    /** a piece that is being dragged would fit here */ fits?: boolean; picked?: boolean | null; level?: boolean; small?: boolean;
    onpick: (el: HTMLElement) => void; onquick?: () => void; ondrag?: (on: boolean) => void; ondropin?: () => void;
  }
  let { e, kind = 'other', label, active = false, faded = false, cant = false, better = false, fresh = false, fits = false, picked = null, level = false, small = false, onpick, onquick, ondrag, ondropin }: Props = $props();
  const rarity = $derived(e?.rarity ?? e?.item.rarity ?? 'empty');
  const broken = $derived(!!e && e.durability !== null && e.durability !== undefined && e.durability <= 0);
  const up = $derived(e ? e.upgrade ?? Number(/\+(\d+)(?= ·|$)/.exec(e.name ?? '')?.[1] ?? 0) : 0);
  const src = $derived(e && isDrawn(e.item) ? gearUrl(dressed(e), small) : '');
  /** In the bag it is worth knowing that a saved set needs it. */
  const sets = $derived(e && !e.equipped ? inSets(e.id) : '');
  const says = $derived(sets ? `${label} · ${__t('Saved set: {0}', [sets])}` : label);
  let over = $state(false);
</script>

<button class="gt {rarity}" class:active class:faded class:cant class:broken class:fits class:over={over && fits} class:small class:picked={picked === true} title={says} aria-label={says} aria-pressed={picked ?? active}
  draggable={!!ondrag && !!e} onclick={(ev) => onpick(ev.currentTarget)} ondblclick={onquick}
  ondragstart={(ev) => { ev.dataTransfer?.setData('text/plain', String(e?.id ?? '')); ondrag?.(true); }} ondragend={() => ondrag?.(false)}
  ondragover={(ev) => { if (fits) { ev.preventDefault(); over = true; } }} ondragleave={() => (over = false)} ondrop={(ev) => { ev.preventDefault(); over = false; if (fits) ondropin?.(); }}>
  {#if src}<img {src} alt="" draggable="false" />
  {:else}<span class="gl"><SlotIcon kind={e ? itemGlyph(e.item, game.weaponTypes) : kind} size={small ? 22 : 28} /></span>{/if}
  {#if e && !faded}
    {#if picked !== null}<span class="m tl tick">{picked ? '✓' : ''}</span>{:else if e.locked}<span class="m tl lk"><NavIcon name="lock" size={12} /></span>{:else if fresh}<span class="m tl new" title="New"></span>{/if}
    {#if better}<span class="m tr up" title="Better than what you wear">▲</span>{:else if e.enchanted}<span class="m tr en" title="Enchanted">✦</span>{/if}
    {#if level}<span class="m bl lv" class:no={cant}>{e.item.min_level}</span>{/if}
    {#if sets}<span class="m bc"><SetMark id={e.id} /></span>{/if}
    {#if up > 0}<span class="m br">+{up}</span>{/if}
    {#if e.item.forge}<span class="m tc ex" title="Exclusive">✦</span>{/if}
  {/if}
</button>

<style>
  .gt { --c: var(--line); position: relative; width: 100%; aspect-ratio: 1; min-width: 0; min-height: 0; padding: 0; display: grid; place-items: center; border-radius: 10px; overflow: hidden; scroll-margin: 5rem;
    border: 1.5px solid color-mix(in srgb, var(--c) 75%, #14100c); background: radial-gradient(circle at 50% 38%, color-mix(in srgb, var(--c) 30%, #2a221a), #15110d 82%); box-shadow: inset 0 0 0 1px #0006, inset 0 -10px 18px #0005; transition: border-color 0.12s, box-shadow 0.12s, transform 0.12s; }
  .gt:hover { transform: translateY(-1px); border-color: var(--c); }
  img { width: 100%; height: 100%; padding: 5%; box-sizing: border-box; display: block; pointer-events: none; -webkit-user-drag: none; }
  .gl { color: color-mix(in srgb, var(--c) 70%, #fff); display: grid; }
  .trash { --c: var(--trash); } .common { --c: #a99f8a; } .uncommon { --c: var(--uncommon); } .rare { --c: var(--rare); } .epic { --c: var(--epic); } .legendary { --c: var(--legendary); } .mythical { --c: var(--mythical); } .secret { --c: var(--secret); }
  .legendary, .mythical, .secret { box-shadow: inset 0 0 14px color-mix(in srgb, var(--c) 45%, transparent), 0 0 8px color-mix(in srgb, var(--c) 35%, transparent); }
  .empty { border-style: dashed; border-width: 1px; background: #17130fcc; }
  .empty .gl { color: #6f6553; }
  .faded { opacity: 0.4; border-style: dashed; }
  .cant img { opacity: 0.5; filter: grayscale(0.65); }
  .broken { border-style: dotted; } .broken img { opacity: 0.5; }
  .active, .active:hover { border-color: var(--accent); box-shadow: 0 0 0 2px var(--accent); }
  .fits { border-color: var(--good); box-shadow: 0 0 0 1px var(--good); opacity: 1; }
  .over { background: color-mix(in srgb, var(--good) 35%, #1b1712); }
  .picked { box-shadow: 0 0 0 2px var(--good); border-color: var(--good); }
  .m { position: absolute; font-size: 0.7rem; line-height: 1; font-family: var(--font-body); font-variant-numeric: tabular-nums; color: #e9dcc0; text-shadow: 0 0 3px #000, 0 1px 2px #000, 0 0 2px #000; pointer-events: none; }
  .tl { top: 4px; left: 4px; } .tr { top: 4px; right: 4px; } .bl { bottom: 4px; left: 5px; } .br { bottom: 4px; right: 4px; color: var(--accent); } .bc { bottom: 3px; left: 50%; transform: translateX(-50%); } .tc { top: 3px; left: 50%; transform: translateX(-50%); } .ex { color: var(--accent); font-size: 0.85rem; }
  .lv { opacity: 0.85; } .lv.no { color: #ffab99; opacity: 1; }
  .up { color: #8fe07a; font-size: 0.78rem; } .en { color: #f0c45c; }
  .new { width: 8px; height: 8px; border-radius: 50%; background: #ffd569; box-shadow: 0 0 5px #ffd569; }
  .tick { width: 1.05rem; height: 1.05rem; display: grid; place-items: center; border-radius: 5px; background: #14100ccc; border: 1px solid var(--muted); text-shadow: none; }
  .picked .tick { background: var(--good); border-color: var(--good); color: #10200c; font-weight: 700; }
  .small { border-radius: 8px; }
</style>
