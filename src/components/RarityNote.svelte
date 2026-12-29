<script lang="ts">
  // v0.43.1: what the rarity of a piece does to it, in its own numbers: each with and without it.
  import { numRow, numText, rarityEffect, type Changed } from '../lib/itemnums';
  import { __t } from '../lib/i18n/index.svelte';
  import { rarityName, type InventoryEntry } from '../lib/types';

  let { e }: { e: InventoryEntry } = $props();
  const fx = $derived(rarityEffect(e));
  const count = $derived(fx.count[0] === fx.count[1] ? String(fx.count[0]) : `${fx.count[0]}–${fx.count[1]}`);
  const pct = (m: number) => Math.round(Math.abs(m - 1) * 100);
  /** One number, finer than the card's when the two would read the same though they are not. */
  const say = (c: Changed, v: number) => {
    const r = numRow(c.key), a = numText(r, c.before), b = numText(r, c.after);
    return a === b && Math.abs(c.after - c.before) > 1e-6 ? `${Math.round(v * 10000) / 100}%` : v === 0 ? '0' : numText(r, v);
  };
  const same = (c: Changed) => say(c, c.before) === say(c, c.after);
</script>

{#snippet rows(list: Changed[])}
  <ul>
    {#each list as c (c.key)}
      <li><span>{numRow(c.key).label}</span> <span class="num">{say(c, c.before)} → <strong>{say(c, c.after)}</strong></span>{#if same(c)}{' '}<span class="muted">(rounding leaves it the same)</span>{/if}</li>
    {/each}
  </ul>
{/snippet}

<div class="rn small {fx.rarity}">
  <div class="h">{__t('What the rarity does: {0}', [rarityName(fx.rarity)])}</div>
  {#if e.item.slot === 'tool'}
    <div>{fx.count[1] > 0 ? __t('Work lines at this rarity: {0}.', [count]) : __t('No work lines at this rarity.')} Rarity does not change the tool’s tier or power.</div>
  {:else}
    {#if fx.mult !== 1}
      <div>{fx.mult > 1 ? __t('Rarities above the pattern’s own {0}: {1}. Base stats +{2}%.', [rarityName(e.item.rarity), fx.steps, pct(fx.mult)]) : __t('Junk made of a better pattern: base stats −{0}%.', [pct(fx.mult)])}</div>
    {:else}
      <div>This is the pattern’s own rarity: base stats as they are.</div>
    {/if}
    {#if fx.base.length}{@render rows(fx.base)}{/if}
    <div>{fx.count[1] > 0 ? __t('Random bonus lines at this rarity: {0}.', [count]) : __t('No random bonus lines at this rarity.')}</div>
  {/if}
  {#if fx.strong > 1}
    <div>{__t('Lines rolled at this rarity are {0}% stronger.', [pct(fx.strong)])}</div>
    {#if fx.lines.length}{@render rows(fx.lines)}{/if}
  {/if}
  {#if e.enchanted}<div>Thornblessed: one rarity higher, one more line, and one of the lines is doubled.</div>{/if}
</div>

<style>
  .rn { width: 100%; border-left: 2px solid currentColor; padding-left: 0.5rem; display: flex; flex-direction: column; gap: 0.15rem; }
  .rn > div, .rn li { color: var(--text); overflow-wrap: anywhere; }
  .rn > .h { color: inherit; font-weight: 700; }
  ul { margin: 0; padding: 0 0 0 0.7rem; list-style: none; }
  .num { white-space: nowrap; font-variant-numeric: tabular-nums; }
  .trash { color: var(--trash); } .common { color: var(--common); } .uncommon { color: var(--uncommon); } .rare { color: var(--rare); }
  .epic { color: var(--epic); } .legendary { color: var(--legendary); } .mythical { color: var(--mythical); }
</style>
