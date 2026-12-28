<script lang="ts">
  // v0.42.0: an amount of gold in a row, on a card, beside a button: the coin and the number, the same everywhere. The button
  // beside it is only the verb ("Buy"). In a sentence write the word instead: "Hire her for 1,200 gold".
  import { num } from '../lib/num';
  import { __t } from '../lib/i18n/index.svelte';
  import NavIcon from './NavIcon.svelte';
  let { n, short = false }: { n: number; /** you have less than this: red, and said aloud */ short?: boolean } = $props();
  /** "gold" as the language says it behind a number; a screen reader says it, the coin shows it. */
  const word = $derived(__t('{0} gold', ['']).trim());
</script>

<span class="price" class:short><NavIcon name="coin" /><span>{num(n)}</span><span class="sr">{' '}{word}{#if short}, more than you have{/if}</span></span>

<style>
  .price { display: inline-flex; align-items: center; gap: 0.3em; position: relative; color: var(--accent); font-variant-numeric: tabular-nums; white-space: nowrap; }
  .price > :global(.ni) { width: 0.95em; height: 0.95em; }
  .short { color: var(--bad-text); }
</style>
