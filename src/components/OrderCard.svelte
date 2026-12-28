<script lang="ts">
  // v0.37.1: one order of a town: what is asked for, what it pays, how much of it is in the bag. The buttons come from where it is shown.
  import type { Snippet } from 'svelte';
  import ItemIcon from './ItemIcon.svelte';
  import Metal from './Metal.svelte';
  import { game } from '../lib/game.svelte';
  import { RESOURCE_GLYPH, RESOURCE_TINT } from '../lib/icons';
  import { matColor, matName, natureName, temperOf } from '../lib/temper';
  import { orderName, type TownOrder } from '../lib/townorders.svelte';
  import { PROF_LABEL, QUALITY_LABEL, rarityName } from '../lib/types';
  let { o, line = '', where = '', acts }: { o: TownOrder; /** the craftsman's words */ line?: string; where?: string; acts?: Snippet } = $props();
  const res = $derived(o.kind === 'resource' ? game.resources[o.what] : undefined);
  const icon = $derived(res ? (RESOURCE_GLYPH[res.kind] ?? 'ore') : o.kind === 'consumable' ? 'bandage' : (game.itemBrief[o.what]?.slot ?? 'scroll'));
  const temper = $derived(temperOf(o.temper));
  const ready = $derived(o.have >= o.qty);
</script>

<article class="order" class:special={o.slot === 3} class:ready class:done={o.done}>
  <ItemIcon e={o.kind === 'item' && game.itemBrief[o.what] ? { item: game.itemBrief[o.what], temper: o.temper, rarity: o.rarity } : undefined} kind={icon} tint={res ? RESOURCE_TINT[res.kind] : undefined} rarity={o.rarity ?? game.itemBrief[o.what]?.rarity ?? 'common'} size={38} />
  <div class="what">
    <div class="name"><strong>{o.qty} × {orderName(o)}</strong> <span class="small"><Metal t={o.tier} of={o.kind === 'item' ? game.itemBrief[o.what] : undefined} /></span></div>
    {#if temper || o.rarity || o.quality}
      <div class="wish small">
        {#if temper}<span class="chip" style:--c={matColor(temper.family, temper.tier)} title={game.resources[temper.id]?.name}><i aria-hidden="true"></i>{natureName(temper.word)} · {matName(temper.family, temper.tier)}</span>{/if}
        {#if o.rarity}<span class="chip {o.rarity}">{rarityName(o.rarity)} or rarer</span>{/if}
        {#if o.quality}<span class="chip">{QUALITY_LABEL[o.quality]} work or better</span>{/if}
      </div>
    {/if}
    {#if line}<p class="small line">“{line}”</p>{/if}
    {#if where}<p class="small muted where">{where}</p>{/if}
    <div class="small pay"><strong class="gold">{o.gold.toLocaleString()} gold</strong> <span class="muted">and {o.xp.toLocaleString()} XP in {PROF_LABEL[o.prof]}</span></div>
  </div>
  <div class="side">
    {#if o.done}<span class="good small">Handed in ✓</span>
    {:else}
      <span class="small nums {ready ? 'good' : 'muted'}">{Math.min(o.have, o.qty)}/{o.qty}{ready ? ' ✓' : ''}</span>
      {@render acts?.()}
    {/if}
  </div>
</article>

<style>
  .order { display: grid; grid-template-columns: auto minmax(0, 1fr) auto; gap: 0.2rem 0.6rem; align-items: start; padding: 0.55rem 0.6rem; border-radius: 9px;
    background: var(--panel-2); border: 1px solid var(--line); border-left: 3px solid var(--line); }
  .order.special { border-left-color: var(--accent); }
  .order.ready { border-left-color: var(--good); }
  .order.done { border-style: dashed; background: none; }
  .order.done strong { color: var(--muted); }
  .what { display: grid; gap: 0.2rem; min-width: 0; }
  .name { overflow-wrap: anywhere; line-height: 1.3; }
  .line, .where { margin: 0; }
  .line { font-style: italic; color: color-mix(in srgb, var(--text) 78%, transparent); }
  .wish { display: flex; flex-wrap: wrap; gap: 0.3rem; }
  .chip { --rc: var(--line); display: inline-flex; align-items: center; gap: 0.35em; padding: 0.05rem 0.45rem; border-radius: 999px; border: 1px solid var(--rc); background: color-mix(in srgb, var(--rc) 12%, transparent); }
  .chip.common { --rc: var(--common); } .chip.uncommon { --rc: var(--uncommon); } .chip.rare { --rc: var(--rare); } .chip.epic { --rc: var(--epic); } .chip.legendary { --rc: var(--legendary); }
  .chip i { width: 0.6em; height: 0.6em; flex: none; transform: rotate(45deg); background: var(--c); }
  .side { display: grid; justify-items: end; gap: 0.35rem; }
  .nums { font-variant-numeric: tabular-nums; }
  @media (max-width: 560px) {
    .side { grid-column: 1 / -1; display: flex; align-items: center; justify-content: space-between; }
  }
</style>
