<script lang="ts">
  // v0.36.2: a tier shown as the plate of its metal: a coin in the metal's color and its name. `coin` leaves only the coin, for tight rows.
  import { tierFull, tierName } from '../lib/types';
  interface Props { t: number; coin?: boolean }
  let { t, coin = false }: Props = $props();
  const COLOR = ['#c97c49', '#9aa1a7', '#dbe3e8', '#565a68', '#a4c2ea', '#dc5430', '#6f9d59', '#8a70bd', '#67b4d6', '#da4a6c'];
  const n = $derived(Math.min(10, Math.max(1, Math.round(t) || 1)));
</script>

<span class="metal" class:coin style:--m={COLOR[n - 1]} title={tierFull(n)}><i aria-hidden="true"></i><span class:sr={coin}>{tierName(n)}</span></span>

<style>
  .metal {
    display: inline-flex; align-items: center; gap: 0.32em; vertical-align: baseline; white-space: nowrap; line-height: 1.3; font-weight: 600; font-style: normal; text-transform: none;
    padding: 0 0.5em 0 0.32em; border-radius: 1em; color: color-mix(in srgb, var(--m) 45%, #fff);
    background: color-mix(in srgb, var(--m) 16%, transparent); box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--m) 55%, transparent);
  }
  i {
    width: 0.78em; height: 0.78em; border-radius: 50%; flex: none;
    background: radial-gradient(circle at 34% 28%, color-mix(in srgb, var(--m) 35%, #fff), var(--m) 48%, color-mix(in srgb, var(--m) 62%, #000));
    box-shadow: 0 0 0 1px rgb(255 255 255 / 0.28);
  }
  .coin { padding: 0; background: none; box-shadow: none; }
  .sr { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); }
</style>
