<script lang="ts">
  // v0.22.20: the size and rarity a monster rolled for this fight, as badges. Nothing for a plain one.
  import { rarityName } from '../lib/types';
  import { sizeName, variantLine, type BattleVariant } from '../lib/variants.svelte';
  let { v, detail = false }: { v: BattleVariant | null | undefined; detail?: boolean } = $props();
  const special = $derived(!!v && (v.size !== 'normal' || v.rar !== 'common'));
</script>

{#if v && special}
  <span class="vt">
    {#if v.rar !== 'common'}<span class="vb {v.rar}">◆ {rarityName(v.rar)}</span>{/if}
    {#if v.size !== 'normal'}<span class="vb size {v.size}">{v.size === 'small' ? '▾' : v.size === 'huge' ? '▲▲' : '▲'} {sizeName(v.size)}</span>{/if}
    {#if detail}<span class="vd">{variantLine(v)}</span>{/if}
  </span>
{/if}

<style>
  .vt { display: inline-flex; flex-wrap: wrap; gap: 0.3rem; align-items: center; vertical-align: middle; }
  .vb { display: inline-flex; align-items: center; gap: 0.25rem; padding: 0.05rem 0.55rem; border-radius: 999px; white-space: nowrap; border: 1px solid currentColor;
    font-family: var(--font-body); font-size: max(0.78rem, var(--fs-min)); font-weight: 700; line-height: 1.4; letter-spacing: 0.01em;
    background: color-mix(in srgb, currentColor 14%, #14110d); text-shadow: none; }
  .vb.size { color: #d9cdb0; }
  .vb.size.small { color: #9db7c9; }
  .vb.size.huge { color: #f0b27a; }
  .vb.epic, .vb.legendary { box-shadow: 0 0 10px color-mix(in srgb, currentColor 45%, transparent); }
  .vd { flex-basis: 100%; color: var(--muted); font-family: var(--font-body); font-size: max(0.8rem, var(--fs-min)); font-weight: 400; }
</style>
