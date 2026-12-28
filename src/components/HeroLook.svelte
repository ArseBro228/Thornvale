<script lang="ts">
  // v0.39.0: another hero in full gear: the same mannequin as your own, and a tap on a piece tells what it is, beside what you wear yourself.
  import { holdFocus } from '../lib/modal';
  import { heldBy, outfit, PLACE_LABEL } from '../lib/gearslots';
  import { game } from '../lib/game.svelte';
  import { seen, wornBy } from '../lib/herolook.svelte';
  import { __t } from '../lib/i18n/index.svelte';
  import { raceName } from '../lib/races.svelte';
  import { sideOf } from '../lib/sides.svelte';
  import { className, type ClassId, type EquipSlot } from '../lib/types';
  import GearTile from './GearTile.svelte';
  import ItemDetails from './ItemDetails.svelte';
  import Mannequin from './Mannequin.svelte';

  const h = $derived(seen.hero!);
  const ROMAN = ['', 'I', 'II', 'III'];
  const mine = $derived(h.id === game.me?.character.id);
  const worn = $derived(wornBy(h));
  const look = $derived(outfit(worn));
  const LEFT: EquipSlot[] = ['head', 'shoulders', 'chest', 'hands', 'legs', 'feet', 'hand1'];
  const RIGHT: EquipSlot[] = ['necklace', 'ring1', 'ring2', 'artifact', 'belt', 'backpack', 'hand2'];
  const SIGN: Partial<Record<EquipSlot, string>> = { ring1: 'ring', ring2: 'ring', hand1: 'weapon', hand2: 'shield' };
  let place = $state<EquipSlot | null>(null);
  const open = $derived(place ? worn[place] ?? heldBy(worn, place) : undefined);
  const side = $derived(sideOf(h.side));
  const line = $derived([__t('Level {0}', [h.level]), h.race && raceName(h.race), game.subclasses.find((x) => x.id === h.subclass)?.name ?? className(h.class as ClassId | null)].filter(Boolean).join(' · '));
  const close = () => (seen.hero = null);
  const pick = (s: EquipSlot) => { if (worn[s] ?? heldBy(worn, s)) place = place === s ? null : s; };
  // "Where it comes from" opens the guide: this window makes room for it.
  $effect(() => { if (game.guideOpen) close(); });
</script>

{#snippet cell(s: EquipSlot)}
  {@const held = heldBy(worn, s)}
  {@const e = worn[s] ?? held}
  <GearTile {e} kind={SIGN[s] ?? s} faded={!!held} active={place === s} label={`${PLACE_LABEL[s]}: ${e ? e.name ?? e.item.name : __t('empty')}`} onpick={() => pick(s)} />
{/snippet}

<div class="backdrop" role="presentation" onclick={close}>
  <div class="panel modal" class:wide={!!open} role="dialog" aria-label={h.name} tabindex="-1" {@attach holdFocus} onclick={(e) => e.stopPropagation()} onkeydown={(e) => { if (e.key === 'Escape') { e.stopPropagation(); if (open) place = null; else close(); } }}>
    <header>
      <div>
        <h2>{#if h.guild}<span class="tag" style:border-color={h.guild.color ?? undefined} title={h.guild.name}>{h.guild.tag}</span>{' '}{/if}{h.name}</h2>
        {#if h.title}<div class="ttl">{h.title}{#if (h.title_step ?? 0) > 1}{' '}<span title={__t('{0} of 3 seals', [h.title_step])}>{ROMAN[h.title_step!]}</span>{/if}</div>{/if}
        <div class="small muted">{line}{#if side}{' · '}<span style:color={side.color}>{side.crest} {side.name}</span>{/if}</div>
      </div>
      <button class="x" onclick={close} aria-label="Close">✕</button>
    </header>
    <div class="body">
      <div class="stage">
        <div class="col">{#each LEFT as s (s)}{@render cell(s)}{/each}</div>
        <div class="fig"><Mannequin who={{ race: h.race, look: h.portrait }} worn={look} active={place} onpick={pick} label={__t('{0} and everything worn', [h.name])} /></div>
        <div class="col">{#each RIGHT as s (s)}{@render cell(s)}{/each}</div>
      </div>
      {#if open}
        <div class="info">{#key open.id}<ItemDetails entry={open} compare={!mine} />{/key}</div>
      {:else}
        <p class="small muted hint">{h.gear.length ? 'Tap a piece to see what it is.' : 'Nothing worn at all.'}</p>
      {/if}
    </div>
  </div>
</div>

<style>
  .backdrop { position: fixed; inset: 0; background: rgba(0, 0, 0, 0.7); display: grid; place-items: center; z-index: 66; padding: 0.75rem; }
  .modal { width: 100%; max-width: 430px; max-height: calc(100dvh - 1.5rem); display: flex; flex-direction: column; overflow: hidden; outline: none; }
  .modal.wide { max-width: 790px; }
  header { display: flex; justify-content: space-between; align-items: flex-start; gap: 0.75rem; margin-bottom: 0.6rem; }
  header h2 { margin: 0; overflow-wrap: anywhere; }
  .ttl { color: var(--accent); font-style: italic; line-height: 1.3; }
  .tag { font-size: 0.75rem; vertical-align: middle; border: 1px solid var(--line); border-radius: 5px; padding: 0.05rem 0.35rem; }
  .x { background: transparent; border: 0; font-size: 1.1rem; min-height: 0; width: 2.2rem; height: 2.2rem; padding: 0; flex: none; }
  .body { min-height: 0; overflow-y: auto; overscroll-behavior: contain; }
  .wide .body { display: grid; grid-template-columns: minmax(330px, 400px) minmax(0, 1fr); gap: 0.9rem; align-items: start; }
  .stage { position: relative; display: grid; grid-template-columns: 52px minmax(0, 1fr) 52px; border-radius: 14px; padding: 0.5rem; overflow: hidden; border: 1px solid var(--line);
    background: radial-gradient(ellipse 62% 48% at 50% 42%, #6b553466, transparent 72%), radial-gradient(ellipse 60% 14% at 50% 93%, #00000099, transparent 75%), linear-gradient(180deg, #211a14, #120e0b); }
  .col { display: flex; flex-direction: column; justify-content: space-between; gap: 0.35rem; z-index: 1; }
  .fig { margin: 0 -50px; align-self: center; }
  .hint { margin: 0.5rem 0 0; text-align: center; }
  @media (max-width: 860px) { .wide .body { grid-template-columns: minmax(0, 1fr); } .modal.wide { max-width: 430px; } }
</style>
