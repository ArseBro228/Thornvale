<script lang="ts">
  /** v0.35.6: the suit of a card: Cups help, Blades cut, Suns burn, Moons are the rest. */
  import { __t } from '../lib/i18n/index.svelte';
  import type { Suit } from '../lib/omens';

  let { suit, size = 18 }: { suit: Suit; size?: number } = $props();
  const NAME: Record<Suit, string> = { c: 'Cups', b: 'Blades', s: 'Suns', m: 'Moons' };
  const COLOR: Record<Suit, string> = { c: '#7cc7ea', b: '#d9d4c7', s: '#f2a34c', m: '#b9a0ff' };
</script>

<svg viewBox="0 0 24 24" width={size} height={size} style="color:{COLOR[suit]}" role="img" aria-label={__t(NAME[suit])}>
  <title>{__t(NAME[suit])}</title>
  {#if suit === 'c'}<path d="M5 3h14c0 6-2.500 9.500-5.500 10.500V18H17v3H7v-3h3.500v-4.500C7.500 12.500 5 9 5 3z" />
  {:else if suit === 'b'}<path d="M12 1.500l3 5V15H9V6.500zM5.500 15.500h13V18h-5v4.500h-3V18h-5z" />
  {:else if suit === 's'}<circle cx="12" cy="12" r="4.800" /><path d="M12 1l1.600 4h-3.200zM12 23l1.600-4h-3.200zM1 12l4-1.600v3.200zM23 12l-4-1.600v3.200zM4.200 4.200l4 1.700-2.300 2.300zM19.800 4.200l-1.700 4-2.300-2.300zM4.200 19.800l1.700-4 2.300 2.300zM19.800 19.800l-4-1.700 2.300-2.300z" />
  {:else}<path d="M20.500 15A9.500 9.500 0 1 1 9.500 2.600 7.600 7.600 0 0 0 20.500 15z" />{/if}
</svg>

<style>
  svg { flex: none; display: inline-block; vertical-align: -0.2em; fill: currentColor; }
</style>
